defmodule EvolvingMinds.ChronicleTest do
  use ExUnit.Case, async: false

  alias EvolvingMinds.Chronicle

  setup do
    original = Chronicle.export()
    on_exit(fn -> Chronicle.import(original) end)
    Chronicle.import(%{})
    :ok
  end

  defp minds(count, tribe, opts \\ []) do
    for i <- 1..count//1 do
      %{
        id: "#{tribe}-#{i}",
        tribe: tribe,
        energy: opts[:energy] || 50,
        generation: i,
        traits: %{aggression: 0.25, curiosity: 0.75}
      }
    end
  end

  defp blank, do: %{minutes: [], quarters: [], moments: [], tribes: nil, level: nil}
  defp kinds(state), do: state.moments |> Enum.map(&Enum.at(&1, 1)) |> Enum.reverse()

  test "samples once per aligned minute and quarter with whole percentages" do
    population = minds(3, :solari) ++ minds(1, :umbra)

    state =
      Enum.reduce(0..1800//5, blank(), &Chronicle.observe(&2, population, 9_000_000 + &1))

    assert length(state.minutes) == 31
    assert length(state.quarters) == 3
    assert [_, 4, 3, 1, 50, 25, 75, 3] = hd(state.minutes)
  end

  test "history is bounded and an empty world is not measured" do
    state =
      Enum.reduce(0..300, blank(), &Chronicle.observe(&2, minds(5, :solari), &1 * 60))

    assert length(state.minutes) == 180
    assert Chronicle.observe(state, [], 99_999_999) == state
  end

  test "tells when a tribe dies out and returns, once each" do
    both = minds(6, :solari) ++ minds(6, :umbra)

    state =
      [both, both, minds(12, :umbra), minds(12, :umbra), both]
      |> Enum.with_index()
      |> Enum.reduce(blank(), fn {population, i}, acc -> Chronicle.observe(acc, population, i) end)

    assert kinds(state) == ["extinction", "return"]
    assert [_, _, "The Solari walk the world again", nil] = hd(state.moments)
  end

  test "a population hovering around a threshold is one story, not many" do
    state =
      [12, 4, 5, 4, 6, 3, 12, 4]
      |> Enum.with_index()
      |> Enum.reduce(blank(), fn {n, i}, acc -> Chronicle.observe(acc, minds(n, :solari), i) end)

    assert kinds(state) == ["bottleneck"]

    later =
      Enum.reduce([12, 4], hours_later(state, 4), &Chronicle.observe(&2, minds(&1, :solari), 9))

    assert kinds(later) == ["bottleneck", "bottleneck"]
  end

  test "a tribe that keeps dying out and returning is told as one pair" do
    both = minds(6, :solari) ++ minds(6, :umbra)
    churn = List.duplicate([both, minds(12, :solari)], 20) |> Enum.concat()
    tell = fn state -> Enum.reduce(churn ++ [both], state, &Chronicle.observe(&2, &1, 9)) end

    state = tell.(blank())
    assert kinds(state) == ["extinction", "return"]

    assert state |> hours_later(4) |> tell.() |> kinds() ==
             ["extinction", "return", "extinction", "return"]
  end

  test "a famous name that contains a tribe's name does not hide its return" do
    both = minds(6, :solari) ++ minds(6, :umbra)
    gone = Enum.reduce([both, minds(12, :umbra)], blank(), &Chronicle.observe(&2, &1, 9))
    legend = [System.system_time(:second), "legend", "Solariel, who killed 6, died", "ID"]

    state = Chronicle.observe(%{gone | moments: [legend | gone.moments]}, both, 9)
    assert kinds(state) == ["extinction", "legend", "return"]
  end

  defp hours_later(state, hours) do
    shift = fn [at | rest] -> [at - hours * 3600 | rest] end
    %{state | moments: Enum.map(state.moments, shift)}
  end

  test "famous deaths and records are remembered, ordinary deaths are not" do
    death = fn metadata ->
      :telemetry.execute(
        [:evolving_minds, :entity, :death],
        %{count: 1},
        Map.merge(%{id: "D", name: "Nobody", cause: :exhaustion, kills: 0, age: 60}, metadata)
      )
    end

    death.(%{})
    death.(%{id: "L", name: "Jorak", kills: 9, cause: :killed, killer_name: "Ilya"})

    :telemetry.execute([:evolving_minds, :record, :broken], %{count: 1}, %{
      text: "A record",
      id: "R"
    })

    assert [%{kind: "record", text: "A record", mind: "R"}, legend] = Chronicle.moments()
    assert legend.text == "Jorak, who killed 9, was slain by Ilya"
    assert legend.kind == "legend"
  end

  test "exports survive a round trip and stay readable without new atoms" do
    :telemetry.execute([:evolving_minds, :record, :broken], %{count: 1}, %{text: "Kept", id: nil})
    assert [%{text: "Kept"}] = Chronicle.moments()

    exported = Chronicle.export()
    assert Chronicle.valid?(exported)
    refute contains_atom?(exported)

    Chronicle.import(%{})
    assert Chronicle.moments() == []
    Chronicle.import(exported)
    assert [%{text: "Kept"}] = Chronicle.moments()
  end

  test "malformed chronicles are rejected" do
    row = [1, 2, 1, 1, 50, 50, 50, 1]
    base = %{"minutes" => [row], "quarters" => [], "moments" => []}
    assert Chronicle.valid?(base)

    for broken <- [
          %{base | "minutes" => [tl(row)]},
          %{base | "minutes" => [[-1 | tl(row)]]},
          %{base | "minutes" => List.duplicate(row, 181)},
          %{base | "moments" => [[1, "unknown", "text", nil]]},
          %{base | "moments" => [[1, "record", String.duplicate("x", 301), nil]]},
          %{"minutes" => []},
          :nope
        ],
        do: refute(Chronicle.valid?(broken))
  end

  defp contains_atom?(term) when is_atom(term), do: not is_nil(term)
  defp contains_atom?(term) when is_list(term), do: Enum.any?(term, &contains_atom?/1)
  defp contains_atom?(term) when is_map(term), do: term |> Map.to_list() |> contains_atom?()
  defp contains_atom?({k, v}), do: contains_atom?(k) or contains_atom?(v)
  defp contains_atom?(_), do: false
end
