defmodule EvolvingMinds.GlobalEventsTest do
  use ExUnit.Case, async: false

  alias EvolvingMinds.GlobalEvents

  test "a burst of mutations never pushes a death out of the feed" do
    GlobalEvents.report_event(%{type: :death, entity_id: "FEED", cause: :exhaustion})
    for i <- 1..200, do: GlobalEvents.report_event(%{type: :mutation, entity_id: "M#{i}"})

    events = GlobalEvents.get_recent_events(50)
    assert Enum.any?(events, &(&1.type == :death and &1.entity_id == "FEED"))
    assert Enum.count(events, &(&1.type == :mutation)) == 10
    assert hd(events).entity_id == "M200"

    times = Enum.map(events, & &1.timestamp)
    assert times == Enum.sort(times, {:desc, DateTime})
  end
end
