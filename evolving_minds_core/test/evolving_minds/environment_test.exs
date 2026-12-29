defmodule EvolvingMinds.EnvironmentTest do
  use ExUnit.Case, async: false

  alias EvolvingMinds.Environment
  alias EvolvingMinds.GlobalEvents
  alias EvolvingMinds.StateStore
  alias EvolvingMinds.World

  setup do
    on_exit(fn -> Environment.set_epoch(:normal) end)
    :ok
  end

  test "epochs change the cost of acting" do
    assert Environment.current_epoch() == :normal
    assert Environment.act_cost() == 5

    Environment.set_epoch(:famine)
    assert Environment.act_cost() == 8

    Environment.set_epoch(:abundance)
    assert Environment.act_cost() == 3
  end

  test "epoch changes are reported to the event feed" do
    Environment.set_epoch(:famine)

    assert Enum.any?(
             GlobalEvents.get_recent_events(50),
             &(&1.type == :epoch_change and &1.detail =~ "famine")
           )
  end

  test "acting during a famine drains more energy" do
    # The exact-energy assertion needs an otherwise-empty world: any
    # live foreign entity could answer a greeting with an energy bonus.
    wipe_world()

    Environment.set_epoch(:famine)

    id = "FMNE-#{System.unique_integer([:positive])}"
    {:ok, pid} = World.spawn_entity(id, traits: %{aggression: 0.1, curiosity: 0.1})

    on_exit(fn ->
      if Process.alive?(pid) do
        DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
      end
    end)

    send(pid, :act)

    assert eventually(fn -> StateStore.get_state(id).energy == 92 end)
  end

  test "votes tilt the odds of the next epoch without deciding it" do
    assert Environment.chances(%{}) == %{abundance: 25, normal: 50, famine: 25}

    one = Environment.chances(%{abundance: 1, normal: 0, famine: 0})
    assert one == %{abundance: 40, normal: 40, famine: 20}

    crowd = Environment.chances(%{abundance: 10_000, normal: 0, famine: 0})
    assert crowd.abundance == 70
    assert crowd.famine == 10
  end

  test "each voter counts once, can change their mind, and starts over next epoch" do
    voter = "voter-#{System.unique_integer([:positive])}"
    assert :ok = Environment.vote(:famine, voter)
    assert :ok = Environment.vote(:abundance, voter)
    assert :ok = Environment.vote(:abundance, voter)
    assert Environment.forecast().votes == %{abundance: 1, normal: 0, famine: 0}

    send(Process.whereis(Environment), :cycle)
    assert Environment.forecast().votes == %{abundance: 0, normal: 0, famine: 0}
    assert Environment.current_epoch() in Environment.epochs()
  end

  test "unknown epochs cannot be voted for" do
    assert_raise FunctionClauseError, fn -> Environment.vote(:apocalypse, "voter") end
  end

  defp wipe_world do
    for id <- World.get_all_entities() do
      case Registry.lookup(EvolvingMinds.EntityRegistry, id) do
        [{pid, _}] -> DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
        [] -> :ok
      end
    end

    assert eventually(fn -> World.get_all_entities() == [] end)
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
