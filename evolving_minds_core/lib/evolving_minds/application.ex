defmodule EvolvingMinds.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children =
      [
        {Registry, keys: :unique, name: EvolvingMinds.EntityRegistry},
        EvolvingMinds.Memory,
        EvolvingMinds.StateStore,
        EvolvingMinds.GlobalEvents,
        EvolvingMinds.Stats,
        EvolvingMinds.AllTimeStats,
        EvolvingMinds.Ancestry,
        EvolvingMinds.Chronicle,
        EvolvingMinds.Environment,
        {DynamicSupervisor,
         strategy: :one_for_one,
         name: EvolvingMinds.EntitySupervisor,
         max_children: EvolvingMinds.EvolutionEngine.max_population()},
        # Persistence restores the world before the EvolutionEngine decides
        # whether seeding is needed, and snapshots it on shutdown (children
        # stop in reverse order, so entities are still alive when it saves).
        EvolvingMinds.Persistence
      ] ++ evolution_children()

    # Everything after a store depends on its contents. Restarting only the
    # crashed store would leave an empty table that the next snapshot persists
    # over the real world; restarting the rest restores it from disk instead.
    opts = [strategy: :rest_for_one, name: EvolvingMinds.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # The EvolutionEngine seeds and continuously mutates the population.
  # Tests disable it so they run against a world they fully control.
  defp evolution_children do
    if Application.get_env(:evolving_minds_core, :start_evolution, true) do
      [EvolvingMinds.EvolutionEngine]
    else
      []
    end
  end
end
