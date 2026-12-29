defmodule EvolvingMinds.GlobalEvents do
  @moduledoc """
  The recent past, newest first.

  Minds change slightly all the time. Those mutations are kept in their own
  short list, otherwise a few seconds of them would push every birth and
  death out of the feed.
  """
  use GenServer

  @stories_kept 50
  @mutations_kept 10

  def start_link(_), do: GenServer.start_link(__MODULE__, [], name: __MODULE__)

  def report_event(event), do: GenServer.cast(__MODULE__, {:report, event})

  @doc "Up to `limit` events, plus the latest few mutations."
  def get_recent_events(limit \\ 10), do: GenServer.call(__MODULE__, {:get_recent, limit})

  @impl true
  def init(_), do: {:ok, %{stories: [], mutations: []}}

  @impl true
  def handle_cast({:report, event}, state) do
    event = Map.put(event, :timestamp, DateTime.utc_now())

    if event[:type] == :mutation,
      do: {:noreply, %{state | mutations: Enum.take([event | state.mutations], @mutations_kept)}},
      else: {:noreply, %{state | stories: Enum.take([event | state.stories], @stories_kept)}}
  end

  @impl true
  def handle_call({:get_recent, limit}, _from, state) do
    recent =
      Enum.sort_by(Enum.take(state.stories, limit) ++ state.mutations, & &1.timestamp, {
        :desc,
        DateTime
      })

    {:reply, recent, state}
  end
end
