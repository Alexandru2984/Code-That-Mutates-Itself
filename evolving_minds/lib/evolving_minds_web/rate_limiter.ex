defmodule EvolvingMindsWeb.RateLimiter do
  @moduledoc """
  Bounded, node-wide sliding windows shared by all HTTP and LiveView connections.

  When the table is full, the entries closest to expiry make room. Refusing
  every new visitor instead would let one client with many addresses lock
  everybody else out. `{:global, _}` budgets are never evicted.
  """
  use GenServer

  @max_keys 10_000

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  def allow?(key, limit, window_ms, server \\ __MODULE__) do
    GenServer.call(server, {:allow, key, limit, window_ms})
  end

  @impl true
  def init(opts) do
    schedule_prune()
    {:ok, %{windows: %{}, max_keys: Keyword.get(opts, :max_keys, @max_keys)}}
  end

  @impl true
  def handle_call({:allow, key, limit, window}, _from, state) do
    now = now()
    {history, _expiry} = Map.get(state.windows, key, {[], now})
    recent = Enum.filter(history, &(&1 > now - window))

    if length(recent) >= limit do
      {:reply, false, state}
    else
      windows =
        if Map.has_key?(state.windows, key),
          do: state.windows,
          else: make_room(state.windows, state.max_keys, now)

      {:reply, true, %{state | windows: Map.put(windows, key, {[now | recent], now + window})}}
    end
  end

  @impl true
  def handle_info(:prune, state) do
    schedule_prune()
    {:noreply, %{state | windows: live(state.windows, now())}}
  end

  defp make_room(windows, max_keys, _now) when map_size(windows) < max_keys, do: windows

  # Evicting a tenth at a time keeps the cost of a flood amortized.
  defp make_room(windows, max_keys, now) do
    windows = live(windows, now)

    if map_size(windows) < max_keys do
      windows
    else
      windows
      |> Enum.reject(&match?({{:global, _}, _}, &1))
      |> Enum.sort_by(fn {_key, {_history, expiry}} -> expiry end)
      |> Enum.take(max(div(max_keys, 10), 1))
      |> Enum.map(&elem(&1, 0))
      |> then(&Map.drop(windows, &1))
    end
  end

  defp live(windows, now),
    do: Map.reject(windows, fn {_key, {_history, expiry}} -> expiry <= now end)

  defp now, do: System.monotonic_time(:millisecond)
  defp schedule_prune, do: Process.send_after(self(), :prune, 60_000)
end
