defmodule EvolvingMinds.EvolutionEngine do
  @moduledoc """
  Keeps the population alive and evolving.

  Reproduction is fitness-weighted: parents are drawn with probability
  proportional to their current energy, and children inherit jittered
  traits, so selection pressure from the interaction economy actually
  shapes the gene pool.

  Children inherit their parent's tribe and minds never attack their own,
  so a tribe that dies out could not come back and conflict would end for
  good. When that happens, wanderers of the missing tribe eventually arrive.
  """

  use GenServer
  require Logger

  alias EvolvingMinds.MutationEngine
  alias EvolvingMinds.StateStore
  alias EvolvingMinds.World

  @max_population 50
  @tribes [:solari, :umbra]
  @migrants 4
  # A missing tribe returns after about a minute (one evaluation per 10 s).
  @migration_chance 1 / 6

  def max_population, do: @max_population

  def start_link(_) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end

  def init(state) do
    Logger.info("Evolution Engine starting. Creating initial population.")

    # Needs to run async so application supervisor doesn't block waiting for init
    send(self(), :seed)
    {:ok, state}
  end

  def handle_info(:seed, state) do
    # A restored world keeps its population; only seed when empty.
    if World.get_all_entities() == [] do
      for _ <- 1..5 do
        World.spawn_entity()
      end
    end

    Process.send_after(self(), :evaluate, 10000)
    {:noreply, state}
  end

  def handle_info(:evaluate, state) do
    if World.paused?() do
      Process.send_after(self(), :evaluate, 10000)
      {:noreply, state}
    else
      evaluate(state)
    end
  end

  defp evaluate(state) do
    states = StateStore.get_all_states()
    population_size = length(states)

    Logger.debug("Evaluating world. Population size: #{population_size}")

    if population_size < 3 do
      Logger.debug("Population low. Spawning new entities.")
      World.spawn_entity()
      World.spawn_entity()

      EvolvingMinds.GlobalEvents.report_event(%{
        type: :birth,
        detail: "New minds emerged as the population ran low"
      })
    end

    if :rand.uniform() < @migration_chance do
      for tribe <- missing_tribes(states), do: migrate(tribe)
    end

    if population_size > 0 do
      for _ <- 1..birth_chances(population_size)//1, :rand.uniform() > 0.5, do: reproduce(states)
    end

    Process.send_after(self(), :evaluate, 10000)
    {:noreply, state}
  end

  @doc """
  How many children may be born in one evaluation, each with an even chance.

  Most minds live for one to three minutes, so a single birth every ten
  seconds could only sustain a handful. The emptier the world, the more room
  there is for children, which settles it at about twenty minds.
  """
  def birth_chances(population) when population >= @max_population, do: 0
  def birth_chances(population), do: max(div(@max_population - population, 10), 1)

  @doc "Tribes with no living member in a populated world."
  def missing_tribes([]), do: []
  def missing_tribes(states), do: @tribes -- Enum.map(states, & &1.tribe)

  @doc "Brings in unrelated minds of one tribe, as far as the population cap allows."
  def migrate(tribe, count \\ @migrants) when tribe in @tribes do
    arrived =
      Enum.count(1..count, fn _ -> match?({:ok, _}, World.spawn_entity(tribe: tribe)) end)

    if arrived > 0 do
      EvolvingMinds.GlobalEvents.report_event(%{
        type: :migration,
        detail:
          "#{arrived} #{tribe |> to_string() |> String.capitalize()} wanderers " <>
            "arrived from beyond the horizon"
      })
    end

    arrived
  end

  @doc """
  Spawns a child of a fitness-weighted parent picked from `states`.

  Both tribes have the same chance, whatever their size. Otherwise the smaller
  one also gets fewer children, and it dies out again within a minute or two.
  Children inherit jittered traits and the parent's generation + 1.
  """
  def reproduce([]), do: :noop

  def reproduce(states) do
    parent =
      states |> Enum.group_by(& &1[:tribe]) |> Map.values() |> Enum.random() |> weighted_parent()

    child_generation = parent.generation + 1

    result =
      World.spawn_entity(
        traits: MutationEngine.inherit(parent.traits),
        generation: child_generation,
        parent_id: parent.id,
        tribe: Map.get(parent, :tribe)
      )

    case result do
      {:ok, pid} -> record_birth(pid, parent, child_generation)
      {:error, :max_children} -> :full
      error -> error
    end
  end

  defp record_birth(pid, parent, child_generation) do
    child_id = World.id_of(pid)
    child = StateStore.get_state(child_id)

    EvolvingMinds.GlobalEvents.report_event(%{
      type: :reproduction,
      entity_id: child_id,
      name: child && child.name,
      parent_id: parent.id,
      parent_name: parent[:name],
      generation: child_generation
    })

    Logger.debug("Entity #{parent.id} reproduced -> #{child_id} (gen #{child_generation}).")
    {:ok, child_id, parent.id}
  end

  # Draws a parent with probability proportional to its energy.
  defp weighted_parent(states) do
    total = states |> Enum.map(& &1.energy) |> Enum.sum()
    pick = :rand.uniform() * total

    result =
      Enum.reduce_while(states, pick, fn entity_state, remaining ->
        if remaining <= entity_state.energy do
          {:halt, entity_state}
        else
          {:cont, remaining - entity_state.energy}
        end
      end)

    # Float edge: if no bucket halted, fall back to the last candidate.
    if is_map(result), do: result, else: List.last(states)
  end
end
