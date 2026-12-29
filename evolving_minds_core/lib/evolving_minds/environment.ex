defmodule EvolvingMinds.Environment do
  @moduledoc """
  The world's climate: epochs change how expensive it is to act.

  | epoch      | act cost |
  |------------|----------|
  | :abundance | 3        |
  | :normal    | 5        |
  | :famine    | 8        |

  The current epoch lives in `:persistent_term` so entities read it for
  free on every act. Epochs cycle automatically (weighted toward
  `:normal`) unless `:cycle_epochs` is disabled — tests and the admin
  panel drive it manually through `set_epoch/1`.

  Observers can vote on the next epoch. Votes tilt the odds, they never
  decide: see `chances/1`.
  """

  use GenServer
  require Logger

  @epochs [:abundance, :normal, :famine]
  @act_costs %{abundance: 3, normal: 5, famine: 8}
  @default_interval_ms 60_000
  @key {__MODULE__, :epoch}

  # Weighted toward stability: with no votes, half the rolls stay normal.
  @base_weights %{abundance: 1, normal: 2, famine: 1}
  # All votes together weigh at most this much, so a crowd cannot fix the result.
  @max_influence 6
  @max_voters 5_000

  def start_link(_) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end

  def current_epoch do
    :persistent_term.get(@key, :normal)
  end

  def act_cost(epoch \\ current_epoch()) do
    Map.fetch!(@act_costs, epoch)
  end

  def epochs, do: @epochs

  def set_epoch(epoch) when epoch in @epochs do
    GenServer.call(__MODULE__, {:set_epoch, epoch})
  end

  @doc "Records or changes one voter's wish for the next epoch."
  def vote(epoch, voter) when epoch in @epochs do
    GenServer.call(__MODULE__, {:vote, epoch, voter})
  end

  @doc """
  What observers know about the next epoch: vote counts, the resulting
  chance of each epoch in percent, and when it is drawn (unix ms, `nil`
  when epochs do not cycle).
  """
  def forecast, do: GenServer.call(__MODULE__, :forecast)

  @doc "Chance of each epoch, in whole percent, for the given vote counts."
  def chances(tally) do
    weights = weights(tally)
    total = weights |> Map.values() |> Enum.sum()
    Map.new(weights, fn {epoch, weight} -> {epoch, round(weight / total * 100)} end)
  end

  @impl true
  def init(_) do
    :persistent_term.put(@key, :normal)
    {:ok, schedule(%{votes: %{}, changes_at: nil})}
  end

  @impl true
  def handle_call({:set_epoch, epoch}, _from, state) do
    apply_epoch(epoch)
    {:reply, :ok, state}
  end

  def handle_call({:vote, epoch, voter}, _from, state) do
    if Map.has_key?(state.votes, voter) or map_size(state.votes) < @max_voters,
      do: {:reply, :ok, put_in(state.votes[voter], epoch)},
      else: {:reply, {:error, :full}, state}
  end

  def handle_call(:forecast, _from, state) do
    tally = tally(state.votes)
    {:reply, %{votes: tally, chances: chances(tally), changes_at: state.changes_at}, state}
  end

  @impl true
  def handle_info(:cycle, state) do
    tally = tally(state.votes)
    epoch = tally |> weights() |> draw()
    apply_epoch(epoch, Map.fetch!(tally, epoch))
    {:noreply, schedule(%{state | votes: %{}})}
  end

  defp schedule(state) do
    if Application.get_env(:evolving_minds_core, :cycle_epochs, true) do
      Process.send_after(self(), :cycle, interval_ms())
      %{state | changes_at: System.system_time(:millisecond) + interval_ms()}
    else
      state
    end
  end

  defp tally(votes) do
    counts = votes |> Map.values() |> Enum.frequencies()
    Map.new(@epochs, &{&1, Map.get(counts, &1, 0)})
  end

  defp weights(tally) do
    total = tally |> Map.values() |> Enum.sum()
    influence = min(total, @max_influence)

    Map.new(@base_weights, fn {epoch, base} ->
      share = if total > 0, do: Map.get(tally, epoch, 0) / total, else: 0
      {epoch, base + influence * share}
    end)
  end

  defp draw(weights) do
    pick = :rand.uniform() * (weights |> Map.values() |> Enum.sum())

    Enum.reduce_while(weights, pick, fn {epoch, weight}, left ->
      if left <= weight, do: {:halt, epoch}, else: {:cont, left - weight}
    end)
    |> then(&if(&1 in @epochs, do: &1, else: :normal))
  end

  defp apply_epoch(epoch, supporters \\ 0) do
    previous = current_epoch()

    if epoch != previous do
      :persistent_term.put(@key, epoch)

      EvolvingMinds.GlobalEvents.report_event(%{
        type: :epoch_change,
        detail: epoch_narrative(epoch) <> supporters_narrative(supporters)
      })

      :telemetry.execute([:evolving_minds, :epoch, :change], %{count: 1}, %{
        epoch: epoch,
        previous: previous
      })

      Logger.info("Epoch shifted: #{previous} -> #{epoch}")
    end
  end

  defp epoch_narrative(:famine), do: "The world slipped into famine"
  defp epoch_narrative(:abundance), do: "An age of abundance began"
  defp epoch_narrative(:normal), do: "The world returned to balance"

  defp supporters_narrative(0), do: ""
  defp supporters_narrative(1), do: ", as one observer hoped"
  defp supporters_narrative(count), do: ", as #{count} observers hoped"

  defp interval_ms do
    Application.get_env(:evolving_minds_core, :epoch_interval_ms, @default_interval_ms)
  end
end
