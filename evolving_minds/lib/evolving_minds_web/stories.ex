defmodule EvolvingMindsWeb.Stories do
  @moduledoc "Turns simulation data into sentences. Every clause tolerates records from older versions."

  alias EvolvingMinds.Ancestry
  alias EvolvingMindsWeb.Observatory

  def headline(0), do: "The pond is empty for now."
  def headline(1), do: "One mind is alive right now."
  def headline(count), do: "#{count} minds are alive right now."

  def weather(:famine), do: "Famine. Every action costs 8 energy instead of 5."
  def weather(:abundance), do: "Abundance. Every action costs 3 energy instead of 5."
  def weather(_), do: "Normal weather. Every action costs 5 energy."

  @doc "One journal line."
  def event(%{type: :death} = event) do
    victim = name(event)

    cond do
      event[:killer_name] -> "#{victim} was slain by #{event.killer_name}"
      event[:killer_id] -> "#{victim} was slain by #{String.slice(event.killer_id, 0, 8)}"
      true -> "#{victim} died of #{event[:cause] || :exhaustion}"
    end
  end

  def event(%{type: :mutation} = event), do: "#{name(event)} changed its mind"

  def event(%{type: :reproduction} = event) do
    parent = event[:parent_name] || (event[:parent_id] && String.slice(event.parent_id, 0, 8))

    "#{parent || "A mind"} had a child, #{name(event)}, in generation #{event[:generation] || "?"}"
  end

  def event(%{type: :birth, cause: :visitor} = event), do: "A visitor released #{name(event)}"
  def event(%{type: :birth} = event), do: event[:detail] || "New minds emerged"
  def event(event), do: event[:detail] || "The world stirred"

  defp name(%{name: name}) when is_binary(name), do: name
  defp name(%{entity_id: id}) when is_binary(id), do: String.slice(id, 0, 8)
  defp name(_), do: "A mind"

  @doc "What somebody who follows `watched` minds should hear about, newest event first."
  def news(events, watched) do
    Enum.find_value(events, fn event ->
      cond do
        event[:type] == :death and event[:entity_id] in watched ->
          "#{event(event)}. You were following #{name(event)}."

        event[:type] == :reproduction and event[:parent_id] in watched ->
          event(event) <> "."

        true ->
          nil
      end
    end)
  end

  def memory(:greet), do: "greeted by"
  def memory(:attack), do: "attacked by"
  def memory(:share_knowledge), do: "taught by"
  def memory(_), do: "met"

  @doc "The rules a mind follows, derived from the same thresholds as the engine."
  def temperament(%{aggression: aggression, curiosity: curiosity}) do
    [
      {"When greeted",
       "It #{if aggression > 0.7, do: "attacks", else: "greets back"} half of the time and #{if curiosity > 0.6, do: "shares what it knows", else: "ignores the visitor"} the other half."},
      {"When attacked", if(aggression > 0.5, do: "It fights back.", else: "It runs away.")},
      {"When it meets the other tribe",
       "It attacks #{Observatory.percent(aggression)}% of the time."}
    ]
  end

  def obituary(record) do
    [
      "#{record.name || "This mind"} lived for #{Observatory.age(record.age)}",
      case record.cause do
        :killed -> killer(record.killer_id)
        :exhaustion -> " and died of exhaustion"
        :crash -> " and was lost to a fault in the simulation"
        :terminated -> " and was removed by the keeper of the world"
        nil -> ""
        cause -> " and died of #{cause}"
      end,
      "."
    ]
    |> Enum.join()
  end

  defp killer(nil), do: " and was slain"

  defp killer(id) do
    case Ancestry.get(id) do
      %{name: name} when is_binary(name) -> " and was slain by #{name}"
      _ -> " and was slain"
    end
  end
end
