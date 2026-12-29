defmodule EvolvingMinds.Chronicle do
  @moduledoc """
  The world's long memory: population measurements and notable moments,
  kept across restarts inside the world snapshot.

  Measurements exist at two resolutions, so a week of history stays small:
  one per minute for the last three hours, and one per fifteen minutes for
  the last seven days. Moments are the events worth telling: a tribe dying
  out or returning, a record broken, a famous mind's death.

  Persisted data uses only strings, integers and `nil`. Snapshots are read
  with `binary_to_term(_, [:safe])`, so an atom introduced here would make
  them unreadable for the previous release and break rollbacks.
  """

  use GenServer

  alias EvolvingMinds.Ancestry
  alias EvolvingMinds.StateStore

  @handler_id "evolving-minds-chronicle"
  @snapshot_key "chronicle"

  @minute 60
  @quarter 15 * @minute
  @minutes_kept 180
  @quarters_kept 7 * 24 * 4
  @moments_kept 200
  @observe_every_ms 5_000

  @fields ~w(at population solari umbra energy aggression curiosity generation)a
  @kinds ~w(extinction return record legend bottleneck crowded)

  @retell_after 3 * 3600
  @famous_kills 6
  @famous_children 6
  @famous_age 20 * 60

  def start_link(_), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)

  def snapshot_key, do: @snapshot_key

  @doc """
  Measurements, oldest first, as maps with the keys
  `#{inspect(@fields)}`. Traits and energy are whole percentages.
  """
  def series(:hours), do: GenServer.call(__MODULE__, {:series, :minutes})
  def series(:week), do: GenServer.call(__MODULE__, {:series, :quarters})

  @doc "Notable moments, newest first: `%{at, kind, text, mind}`."
  def moments(limit \\ @moments_kept), do: GenServer.call(__MODULE__, {:moments, limit})

  def export, do: GenServer.call(__MODULE__, :export)
  def import(data) when is_map(data), do: GenServer.call(__MODULE__, {:import, data})

  @doc "Whether `data` is an importable chronicle. An empty map is a new one."
  def valid?(data) when data == %{}, do: true

  def valid?(%{"minutes" => minutes, "quarters" => quarters, "moments" => moments}) do
    rows?(minutes, @minutes_kept) and rows?(quarters, @quarters_kept) and
      is_list(moments) and length(moments) <= @moments_kept and Enum.all?(moments, &moment?/1)
  end

  def valid?(_), do: false

  defp rows?(rows, cap) do
    is_list(rows) and length(rows) <= cap and
      Enum.all?(rows, fn row ->
        is_list(row) and length(row) == length(@fields) and
          Enum.all?(row, &(is_integer(&1) and &1 in 0..0xFFFFFFFF))
      end)
  end

  defp moment?([at, kind, text, mind]) do
    is_integer(at) and at >= 0 and kind in @kinds and text?(text, 300) and
      (is_nil(mind) or text?(mind, 128))
  end

  defp moment?(_), do: false

  defp text?(value, max),
    do: is_binary(value) and byte_size(value) <= max and String.valid?(value)

  @doc false
  def handle_telemetry(event, _measurements, metadata, _config) do
    GenServer.cast(__MODULE__, {:event, List.last(event), metadata})
  end

  @impl true
  def init(_) do
    :telemetry.attach_many(
      @handler_id,
      [
        [:evolving_minds, :entity, :death],
        [:evolving_minds, :record, :broken]
      ],
      &__MODULE__.handle_telemetry/4,
      nil
    )

    Process.send_after(self(), :observe, @observe_every_ms)
    {:ok, %{minutes: [], quarters: [], moments: [], tribes: nil, level: nil}}
  end

  @impl true
  def terminate(_reason, _state), do: :telemetry.detach(@handler_id)

  @impl true
  def handle_call({:series, resolution}, _from, state) do
    rows = state |> Map.fetch!(resolution) |> Enum.reverse()
    {:reply, Enum.map(rows, fn row -> @fields |> Enum.zip(row) |> Map.new() end), state}
  end

  def handle_call({:moments, limit}, _from, state) do
    moments =
      state.moments
      |> Enum.take(limit)
      |> Enum.map(fn [at, kind, text, mind] -> %{at: at, kind: kind, text: text, mind: mind} end)

    {:reply, moments, state}
  end

  def handle_call(:export, _from, state) do
    {:reply,
     %{"minutes" => state.minutes, "quarters" => state.quarters, "moments" => state.moments},
     state}
  end

  def handle_call({:import, data}, _from, state) do
    {:reply, :ok,
     %{
       state
       | minutes: Map.get(data, "minutes", []),
         quarters: Map.get(data, "quarters", []),
         moments: Map.get(data, "moments", [])
     }}
  end

  @impl true
  def handle_cast({:event, :death, death}, state) do
    {:noreply, remember_legend(state, death)}
  end

  def handle_cast({:event, :broken, record}, state) do
    {:noreply, record(state, "record", record.text, record[:id])}
  end

  @impl true
  def handle_info(:observe, state) do
    Process.send_after(self(), :observe, @observe_every_ms)
    {:noreply, observe(state, StateStore.get_all_states(), System.system_time(:second))}
  end

  @doc false
  def observe(state, [], _now), do: state

  def observe(state, minds, now) do
    state |> watch_tribes(minds) |> watch_population(length(minds)) |> measure(minds, now)
  end

  defp measure(state, minds, now) do
    if due?(state.minutes, now, @minute) do
      row = row(minds, now)
      state = %{state | minutes: Enum.take([row | state.minutes], @minutes_kept)}

      if due?(state.quarters, now, @quarter),
        do: %{state | quarters: Enum.take([row | state.quarters], @quarters_kept)},
        else: state
    else
      state
    end
  end

  # Compare aligned periods, not elapsed time, so late ticks never drift.
  defp due?([], _now, _period), do: true
  defp due?([[at | _] | _], now, period), do: div(now, period) > div(at, period)

  defp row(minds, now) do
    count = length(minds)
    mean = fn fun -> round(Enum.sum(Enum.map(minds, fun)) / count) end

    [
      now,
      count,
      Enum.count(minds, &(&1.tribe == :solari)),
      Enum.count(minds, &(&1.tribe == :umbra)),
      mean.(& &1.energy),
      mean.(&(&1.traits.aggression * 100)),
      mean.(&(&1.traits.curiosity * 100)),
      minds |> Enum.map(& &1.generation) |> Enum.max()
    ]
  end

  defp watch_tribes(state, minds) do
    present = minds |> Enum.map(& &1.tribe) |> Enum.uniq() |> Enum.sort()
    before = state.tribes || present
    state = %{state | tribes: present}

    state =
      Enum.reduce(before -- present, state, fn tribe, acc ->
        if told_recently?(acc, "extinction", name(tribe)),
          do: acc,
          else:
            record(
              acc,
              "extinction",
              "The last of the #{name(tribe)} died. Their tribe is gone",
              nil
            )
      end)

    Enum.reduce(present -- before, state, fn tribe, acc ->
      # Only answers an extinction that was told, so the two always come in pairs.
      last =
        Enum.find(acc.moments, fn [_, kind, text, _] ->
          kind in ["extinction", "return"] and text =~ name(tribe)
        end)

      if match?([_, "extinction", _, _], last),
        do: record(acc, "return", "The #{name(tribe)} walk the world again", nil),
        else: acc
    end)
  end

  # A small tribe can come and go many times an hour. That is one story, not twenty.
  defp told_recently?(state, kind, name) do
    since = System.system_time(:second) - @retell_after

    Enum.any?(state.moments, fn [at, told, text, _] ->
      told == kind and at > since and text =~ name
    end)
  end

  # The band between the thresholds keeps one crisis from being told repeatedly.
  defp watch_population(state, count) do
    level =
      cond do
        count <= 4 -> :low
        count >= 45 -> :high
        count in 10..35 -> :middle
        true -> state.level
      end

    state =
      case {state.level, level} do
        {previous, :low} when previous not in [nil, :low] ->
          if told_recently?(state, "bottleneck", "minds"),
            do: state,
            else: record(state, "bottleneck", "Only #{count} minds were left alive", nil)

        {previous, :high} when previous not in [nil, :high] ->
          record(state, "crowded", "The world filled up with #{count} living minds", nil)

        _ ->
          state
      end

    %{state | level: level}
  end

  defp remember_legend(state, %{id: id, name: mind} = death) when is_binary(mind) do
    kills = Map.get(death, :kills, 0)
    age = Map.get(death, :age, 0)
    children = length(Ancestry.children(id))

    deed =
      cond do
        kills >= @famous_kills -> "who killed #{kills}"
        children >= @famous_children -> "parent of #{children}"
        age >= @famous_age -> "who lived #{div(age, 60)} minutes"
        true -> nil
      end

    if deed, do: record(state, "legend", "#{mind}, #{deed}, #{fate(death)}", id), else: state
  end

  defp remember_legend(state, _death), do: state

  defp fate(%{killer_name: killer}) when is_binary(killer), do: "was slain by #{killer}"
  defp fate(%{cause: :killed}), do: "was slain"
  defp fate(%{cause: :exhaustion}), do: "died of exhaustion"
  defp fate(_), do: "died"

  defp record(state, kind, text, mind) do
    moment = [System.system_time(:second), kind, text, mind]
    %{state | moments: Enum.take([moment | state.moments], @moments_kept)}
  end

  defp name(tribe), do: tribe |> to_string() |> String.capitalize()
end
