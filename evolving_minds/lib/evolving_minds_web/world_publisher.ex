defmodule EvolvingMindsWeb.WorldPublisher do
  @moduledoc """
  Single world ticker for the UI.

  Every `@interval` it builds one snapshot of the simulation and broadcasts
  it over PubSub to every connected LiveView, instead of each client polling
  the stores on its own timer. Page loads read the published snapshot too,
  so the cost of observing is constant in the number of visitors.
  """

  use GenServer

  alias EvolvingMinds.GlobalEvents
  alias EvolvingMinds.Memory
  alias EvolvingMinds.StateStore
  alias EvolvingMinds.Stats
  alias EvolvingMindsWeb.Observers

  @topic "world:update"
  @interval 2_000
  @memories_per_entity 2
  @connections 24
  # A full world produces about 30 interactions per tick.
  @max_encounters 60
  @handler_id "evolving-minds-publisher"

  def start_link(_) do
    GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  end

  def subscribe do
    Phoenix.PubSub.subscribe(EvolvingMinds.PubSub, @topic)
  end

  @doc "The latest published snapshot, at most one interval old."
  def current_snapshot do
    case :ets.lookup(__MODULE__, :snapshot) do
      [{:snapshot, snapshot, _at}] -> snapshot
      [] -> refresh()
    end
  end

  @doc "Rebuilds the published snapshot now, for immediate feedback after an action."
  def refresh, do: GenServer.call(__MODULE__, :refresh)

  def ready? do
    case :ets.lookup(__MODULE__, :snapshot) do
      [{:snapshot, _, at}] -> System.monotonic_time(:millisecond) - at < 15_000
      _ -> false
    end
  rescue
    ArgumentError -> false
  end

  @doc false
  def handle_interaction(_event, _measurements, metadata, _config) do
    GenServer.cast(__MODULE__, {:encounter, metadata})
  end

  @impl true
  def init(_) do
    :ets.new(__MODULE__, [:named_table, :protected, read_concurrency: true])

    :telemetry.detach(@handler_id)

    :telemetry.attach(
      @handler_id,
      [:evolving_minds, :entity, :interaction],
      &__MODULE__.handle_interaction/4,
      nil
    )

    :timer.send_interval(@interval, :tick)
    publish([])
    {:ok, []}
  end

  @impl true
  def handle_call(:refresh, _from, encounters), do: {:reply, publish(encounters), encounters}

  @impl true
  def handle_cast({:encounter, metadata}, encounters) do
    encounter = Map.take(metadata, [:id, :sender_id, :type, :response])
    {:noreply, Enum.take([encounter | encounters], @max_encounters)}
  end

  @impl true
  def handle_info(:tick, encounters) do
    snapshot = publish(encounters)
    Phoenix.PubSub.broadcast(EvolvingMinds.PubSub, @topic, {:world_update, snapshot})
    {:noreply, []}
  end

  defp publish(encounters) do
    snapshot = build(encounters)
    :ets.insert(__MODULE__, {:snapshot, snapshot, System.monotonic_time(:millisecond)})
    snapshot
  end

  defp build(encounters) do
    # The compiled behavior closure is process-internal; pages render the
    # equivalent source, so it stays out of broadcast payloads.
    entities = Enum.map(StateStore.get_all_states(), &Map.delete(&1, :behavior_fn))

    %{
      entities: entities,
      memories:
        Map.new(entities, fn entity ->
          {entity.id, Enum.take(Memory.get_memories(entity.id), @memories_per_entity)}
        end),
      encounters: Enum.reverse(encounters),
      global_events: GlobalEvents.get_recent_events(30),
      stats: Stats.get_history(),
      top_interactions: Memory.get_top_interactions(@connections),
      epoch: EvolvingMinds.Environment.current_epoch(),
      forecast: EvolvingMinds.Environment.forecast(),
      observers: Observers.count(),
      all_time: EvolvingMinds.AllTimeStats.get_stats() |> Map.drop([:kills_by, :children_by])
    }
  end
end
