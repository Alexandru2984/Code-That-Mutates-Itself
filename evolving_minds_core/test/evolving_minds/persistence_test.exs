defmodule EvolvingMinds.PersistenceTest do
  use ExUnit.Case, async: false

  alias EvolvingMinds.Memory
  alias EvolvingMinds.Persistence
  alias EvolvingMinds.StateStore
  alias EvolvingMinds.World

  setup do
    tmp =
      Path.join(
        System.tmp_dir!(),
        "em-snapshot-#{System.unique_integer([:positive])}"
      )

    previous = Application.get_env(:evolving_minds_core, :snapshot_path)
    Application.put_env(:evolving_minds_core, :snapshot_path, tmp)

    on_exit(fn ->
      File.rm(tmp)

      if previous do
        Application.put_env(:evolving_minds_core, :snapshot_path, previous)
      else
        Application.delete_env(:evolving_minds_core, :snapshot_path)
      end
    end)

    %{tmp: tmp}
  end

  test "round-trips the world across a wipe" do
    id = "PRST-#{System.unique_integer([:positive])}"
    traits = %{aggression: 0.42, curiosity: 0.24}

    {:ok, pid} = World.spawn_entity(id, traits: traits, generation: 3)

    on_exit(fn ->
      case Registry.lookup(EvolvingMinds.EntityRegistry, id) do
        [{live_pid, _}] ->
          DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, live_pid)

        [] ->
          :ok
      end
    end)

    World.adjust_energy(id, -40)
    assert eventually(fn -> StateStore.get_state(id).energy == 60 end)
    Memory.remember(id, {:greet, "old-friend"})

    assert :ok = Persistence.save_now()

    # Wipe: stop the entity (terminate_child sends :shutdown, which
    # transient children do NOT restart from) and wait for the purge.
    :ok = DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
    assert eventually(fn -> StateStore.get_state(id) == nil end)
    # The memory purge follows the state purge inside the same :DOWN
    # handler, so it can lag by a call round-trip.
    assert eventually(fn -> Memory.get_memories(id) == [] end)

    assert {:ok, restored} = Persistence.restore_now()
    assert restored >= 1

    assert eventually(fn -> StateStore.get_state(id) != nil end)
    state = StateStore.get_state(id)
    assert state.energy == 60
    assert state.traits == traits
    assert state.generation == 3
    assert is_function(state.behavior_fn, 1)

    assert Memory.get_memories(id) == [{:greet, "old-friend"}]
  end

  test "restore without a snapshot is a clean no-op" do
    assert Persistence.restore_now() == :no_snapshot
  end

  test "a corrupt snapshot is ignored", %{tmp: tmp} do
    File.write!(tmp, "definitely not a snapshot")
    assert Persistence.restore_now() == :corrupt
  end

  test "valid ETF with invalid world data is rejected before spawning", %{tmp: tmp} do
    before_ids = World.get_all_entities() |> Enum.sort()

    snapshot = %{
      version: 1,
      saved_at: DateTime.utc_now(),
      epoch: :normal,
      entities: [%{id: "INVALID", traits: %{aggression: 99, curiosity: 0.5}, energy: 100}],
      memories: []
    }

    File.write!(tmp, :erlang.term_to_binary(snapshot))
    assert Persistence.restore_now() == :corrupt
    assert World.get_all_entities() |> Enum.sort() == before_ids
    assert Process.alive?(Process.whereis(Persistence))
  end

  test "compressed ETF and unknown atoms are rejected", %{tmp: tmp} do
    File.write!(tmp, :erlang.term_to_binary(List.duplicate(0, 10_000), [:compressed]))
    assert Persistence.restore_now() == :corrupt
    atom = "snapshot_unknown_#{System.unique_integer([:positive])}"
    File.write!(tmp, <<131, 119, byte_size(atom)>> <> atom)
    assert Persistence.restore_now() == :corrupt
    assert_raise ArgumentError, fn -> String.to_existing_atom(atom) end
  end

  test "an empty world never replaces the last good snapshot", %{tmp: tmp} do
    keep = "KEEP-#{System.unique_integer([:positive])}"
    {:ok, _} = World.spawn_entity(keep)
    assert :ok = Persistence.save_now()
    good = File.read!(tmp)

    for id <- World.get_all_entities(),
        {pid, _} <- Registry.lookup(EvolvingMinds.EntityRegistry, id) do
      DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
    end

    assert eventually(fn -> StateStore.get_all_states() == [] end)
    assert Persistence.save_now() == {:error, :empty_world}
    assert File.read!(tmp) == good
  end

  test "data that would be refused at boot is not written", %{tmp: tmp} do
    id = "GOOD-#{System.unique_integer([:positive])}"
    {:ok, pid} = World.spawn_entity(id)
    on_exit(fn -> DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid) end)
    assert :ok = Persistence.save_now()
    good = File.read!(tmp)

    original = EvolvingMinds.AllTimeStats.export()
    on_exit(fn -> EvolvingMinds.AllTimeStats.import(original) end)
    EvolvingMinds.AllTimeStats.import(%{original | births: -1})

    assert Persistence.save_now() == {:error, :invalid_snapshot}
    assert File.read!(tmp) == good
  end

  test "a crashed store is refilled from the snapshot instead of erasing history" do
    id = "HIST-#{System.unique_integer([:positive])}"
    {:ok, _} = World.spawn_entity(id, name: "Remembered")
    assert eventually(fn -> EvolvingMinds.Ancestry.get(id) != nil end)
    assert :ok = Persistence.save_now()

    Application.put_env(:evolving_minds_core, :persistence, true)
    on_exit(fn -> Application.put_env(:evolving_minds_core, :persistence, false) end)

    ancestry = Process.whereis(EvolvingMinds.Ancestry)
    persistence = Process.whereis(Persistence)
    Process.exit(ancestry, :kill)

    assert eventually(fn ->
             Process.whereis(Persistence) not in [nil, persistence] and
               :ets.whereis(:ancestry) != :undefined and
               match?(%{name: "Remembered"}, EvolvingMinds.Ancestry.get(id)) and
               StateStore.get_state(id) != nil
           end)

    Application.put_env(:evolving_minds_core, :persistence, false)

    for {pid, _} <- Registry.lookup(EvolvingMinds.EntityRegistry, id),
        do: DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
  end

  defp eventually(fun, attempts \\ 50) do
    cond do
      fun.() ->
        true

      attempts == 0 ->
        false

      true ->
        Process.sleep(20)
        eventually(fun, attempts - 1)
    end
  end
end
