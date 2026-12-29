defmodule EvolvingMindsWeb.WorldLiveTest do
  use EvolvingMindsWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias EvolvingMinds.StateStore
  alias EvolvingMinds.World
  alias EvolvingMindsWeb.WorldPublisher

  # Each test gets its own prefix: the UI renders only the first 8 chars of
  # an id, so a shared prefix would make entities from other tests (e.g. in
  # the Global Events feed) satisfy assertions about this test's entity.
  defp spawn_test_entity(prefix) do
    id = "#{prefix}-#{System.unique_integer([:positive])}"
    {:ok, pid} = World.spawn_entity(id)
    WorldPublisher.refresh()

    on_exit_kill = fn ->
      if Process.alive?(pid) do
        DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
      end
    end

    {id, pid, on_exit_kill}
  end

  test "GET / renders the dashboard shell (disconnected render)", %{conn: conn} do
    conn = get(conn, ~p"/")
    response = html_response(conn, 200)

    assert response =~ ~r/alive right now|empty for now/
    assert response =~ "Search by name or ID"
    assert response =~ "Most energy"
    assert response =~ "Showing"
  end

  test "renders the world dashboard with entities", %{conn: conn} do
    {id, _pid, cleanup} = spawn_test_entity("RNDR")
    on_exit(cleanup)

    {:ok, _view, html} = live(conn, "/")

    assert html =~ "entity-#{id}"
  end

  test "world updates re-render entity data", %{conn: conn} do
    {id, _pid, cleanup} = spawn_test_entity("UPDT")
    on_exit(cleanup)

    {:ok, view, _html} = live(conn, "/")

    send(view.pid, {:world_update, WorldPublisher.refresh()})
    assert render(view) =~ String.slice(id, 0, 8)
  end

  test "dead entities drop out of the grid on world updates", %{conn: conn} do
    {id, pid, cleanup} = spawn_test_entity("GONE")
    on_exit(cleanup)

    {:ok, view, html} = live(conn, "/")
    assert html =~ String.slice(id, 0, 8)

    DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
    assert eventually(fn -> StateStore.get_state(id) == nil end)

    send(view.pid, {:world_update, WorldPublisher.refresh()})
    refute render(view) =~ String.slice(id, 0, 8)
  end

  test "filter narrows visible entities", %{conn: conn} do
    {id, _pid, cleanup} = spawn_test_entity("FLTR")
    on_exit(cleanup)

    {:ok, view, _html} = live(conn, "/")

    html =
      view
      |> element("form[phx-change=filter_entities]")
      |> render_change(%{"filters" => %{"query" => "no-such-entity", "sort" => "energy_desc"}})

    refute html =~ String.slice(id, 0, 8)
    assert html =~ "No minds match"

    html =
      view
      |> element("form[phx-change=filter_entities]")
      |> render_change(%{"filters" => %{"query" => id, "sort" => "energy_desc"}})

    assert html =~ String.slice(id, 0, 8)
  end

  test "inject_energy is applied when public controls are enabled", %{conn: conn} do
    {id, _pid, cleanup} = spawn_test_entity("NRGY")
    on_exit(cleanup)

    {:ok, view, _html} = live(conn, "/")

    # Entities spawn at 100 energy and injection is capped there, so drain
    # first to make the +20 observable. Draining goes through adjust_energy:
    # acts now send messages with energy consequences to other entities.
    World.adjust_energy(id, -25)
    assert eventually(fn -> energy_of(id) == 75 end)

    # test.exs sets public_controls: true
    render_click(view, "inject_energy", %{"id" => id})

    # inject_energy is a cast; wait for the entity to process it.
    assert eventually(fn -> energy_of(id) == 95 end)
  end

  test "detail panel opens, tracks, and closes", %{conn: conn} do
    {id, _pid, cleanup} = spawn_test_entity("DTLS")
    on_exit(cleanup)

    {:ok, view, _html} = live(conn, "/")

    render_click(view, "select_entity", %{"id" => id})
    assert has_element?(view, "#entity-detail", "First of its line")
    assert has_element?(view, "#entity-detail .heuristic pre", "{:greet, sender_id}")

    render_click(view, "close_entity", %{})
    refute has_element?(view, "#entity-detail")
  end

  test "detail panel reports a death while open", %{conn: conn} do
    {id, pid, cleanup} = spawn_test_entity("DEAD")
    on_exit(cleanup)

    {:ok, view, _html} = live(conn, "/")
    render_click(view, "select_entity", %{"id" => id})
    assert has_element?(view, "#entity-detail .dossier-stats")

    DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
    assert eventually(fn -> StateStore.get_state(id) == nil end)

    send(view.pid, {:world_update, WorldPublisher.refresh()})
    assert render(view) =~ "This mind has died"
  end

  test "the page shows the population's shape and the all-time records", %{conn: conn} do
    {_id, _pid, cleanup} = spawn_test_entity("CHRT")
    on_exit(cleanup)

    {:ok, view, _html} = live(conn, "/")

    assert has_element?(view, "#population-analysis .histogram", "Aggression")
    assert has_element?(view, "#population-analysis [role=img][aria-label*='Generations alive']")
    assert has_element?(view, ".records", "Highest generation")
  end

  test "votes for the next weather count once per visitor and can change", %{conn: conn} do
    round = System.system_time(:millisecond) + 60_000
    {:ok, view, _html} = live(conn, "/")
    refute has_element?(view, ".votes")

    forecast = %{votes: %{}, chances: %{abundance: 25, normal: 50, famine: 25}, changes_at: round}
    send(view.pid, {:world_update, %{WorldPublisher.refresh() | forecast: forecast}})
    assert has_element?(view, ".votes button[phx-value-epoch=famine]", "25%")

    before = EvolvingMinds.Environment.forecast().votes
    render_click(view, "vote", %{"epoch" => "famine"})
    # Epochs do not cycle in tests, so the real forecast has nothing to vote on.
    refute has_element?(view, ".votes")
    render_click(view, "vote", %{"epoch" => "abundance"})
    render_click(view, "vote", %{"epoch" => "meteor"})

    votes = EvolvingMinds.Environment.forecast().votes
    assert votes.abundance == before.abundance + 1
    assert votes.famine == before.famine
  end

  test "followers hear about deaths and children of their minds", %{conn: conn} do
    {id, _pid, cleanup} = spawn_test_entity("NEWS")
    on_exit(cleanup)
    {:ok, view, _html} = live(conn, "/")
    render_click(view, "toggle_watch", %{"id" => id})

    event = %{
      type: :reproduction,
      entity_id: "KID",
      name: "Junior",
      parent_id: id,
      parent_name: "Senior",
      generation: 2,
      timestamp: DateTime.utc_now()
    }

    snapshot = WorldPublisher.refresh()
    send(view.pid, {:world_update, %{snapshot | global_events: [event | snapshot.global_events]}})
    assert has_element?(view, "#flash-info", "Senior had a child, Junior")

    other = %{
      type: :death,
      entity_id: "STRANGER",
      name: "Stranger",
      cause: :exhaustion,
      timestamp: DateTime.utc_now()
    }

    send(view.pid, {:world_update, %{snapshot | global_events: [other, event]}})
    refute has_element?(view, "#flash-info", "Stranger")
  end

  test "predictions are resolved from the ancestry book", %{conn: conn} do
    {id, pid, cleanup} = spawn_test_entity("FATE")
    on_exit(cleanup)
    {:ok, view, _html} = live(conn, "/")

    render_hook(view, "fates", %{"ids" => [id, "never-existed", 5]})
    assert_reply(view, %{fates: %{^id => %{alive: true}, "never-existed" => %{unknown: true}}})

    GenServer.call(pid, :terminate_mind)

    assert eventually(fn ->
             match?(%{died_at: at} when is_integer(at), EvolvingMinds.Ancestry.get(id))
           end)

    assert eventually(fn -> StateStore.get_state(id) == nil end)
    render_hook(view, "fates", %{"ids" => [id]})
    assert_reply(view, %{fates: %{^id => %{alive: false, died_at: died_at}}})
    assert is_integer(died_at)
  end

  test "the pond receives full descriptions once and only energy afterwards", %{conn: conn} do
    {id, _pid, cleanup} = spawn_test_entity("POND")
    on_exit(cleanup)
    World.pause()
    on_exit(fn -> World.resume() end)
    snapshot = WorldPublisher.refresh()

    {:ok, view, _html} = live(conn, "/")
    assert_push_event(view, "habitat", %{fresh: fresh, minds: minds})
    assert Enum.any?(fresh, &(hd(&1) == id))
    assert [id, 100] in minds

    encounter = %{id: id, sender_id: "SENDER", type: :greet, response: :share_knowledge}
    send(view.pid, {:world_update, %{snapshot | encounters: [encounter]}})

    assert_push_event(view, "habitat", %{
      encounters: [["SENDER", ^id, :greet, :share_knowledge]],
      fresh: again
    })

    refute Enum.any?(again, &(hd(&1) == id))
  end

  test "long lists start short and expand on request", %{conn: conn} do
    for i <- 1..14 do
      {_id, _pid, cleanup} = spawn_test_entity("LONG#{i}")
      on_exit(cleanup)
    end

    {:ok, view, html} = live(conn, "/")
    assert html |> Floki.parse_document!() |> Floki.find(".mind-card") |> length() == 12
    html = render_click(view, "toggle_expanded", %{})
    assert html |> Floki.parse_document!() |> Floki.find(".mind-card") |> length() >= 14
  end

  test "inject_energy is rate limited per client", %{conn: conn} do
    entities =
      for i <- 1..6 do
        {id, pid, cleanup} = spawn_test_entity("RL#{i}")
        on_exit(cleanup)
        {id, pid}
      end

    {:ok, view, _html} = live(conn, "/")

    # Drain everyone to 75 so injections are observable below the cap.
    # Draining goes through adjust_energy: acts now send messages with
    # energy consequences to other entities.
    for {id, _pid} <- entities, do: World.adjust_energy(id, -25)
    assert eventually(fn -> Enum.all?(entities, fn {id, _} -> energy_of(id) == 75 end) end)

    results =
      for {id, _pid} <- entities do
        render_click(view, "inject_energy", %{"id" => id})
      end

    # The first five injections land (+20; acts can only lower energy, so
    # anything above 75 proves the injection happened)...
    {first_five, [{last_id, _}]} = Enum.split(entities, 5)

    for {id, _} <- first_five do
      assert eventually(fn -> energy_of(id) > 75 end)
    end

    # ...while the sixth is rejected and the client is told why.
    Process.sleep(100)
    assert energy_of(last_id) <= 75
    assert List.last(results) =~ "That is a lot of food"
  end

  test "the event feed tells the story with names", %{conn: conn} do
    EvolvingMinds.GlobalEvents.report_event(%{
      type: :death,
      entity_id: "STORY-VICTIM",
      name: "Testor",
      cause: :killed,
      killer_id: "STORY-KILLER",
      killer_name: "Slayer"
    })

    EvolvingMinds.GlobalEvents.report_event(%{
      type: :reproduction,
      entity_id: "STORY-CHILD",
      name: "Novix",
      parent_id: "STORY-PARENT",
      parent_name: "Velna",
      generation: 12
    })

    WorldPublisher.refresh()
    {:ok, _view, html} = live(conn, "/")

    assert html =~ "Testor was slain by Slayer"
    assert html =~ "Velna had a child, Novix, in generation 12"
  end

  test "cards and the key figures name both tribes", %{conn: conn} do
    id = "TRBU-#{System.unique_integer([:positive])}"
    {:ok, pid} = World.spawn_entity(id, name: "Solarian", tribe: :solari)
    WorldPublisher.refresh()

    on_exit(fn ->
      if Process.alive?(pid) do
        DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
      end
    end)

    {:ok, _view, html} = live(conn, "/")

    assert html =~ "Solari"
    assert html =~ "Umbra"
  end

  test "cards show the mind's name", %{conn: conn} do
    id = "CNAM-#{System.unique_integer([:positive])}"
    {:ok, pid} = World.spawn_entity(id, name: "Korvax")
    WorldPublisher.refresh()

    on_exit(fn ->
      if Process.alive?(pid) do
        DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
      end
    end)

    {:ok, _view, html} = live(conn, "/")
    assert html =~ "Korvax"
    assert html =~ "entity-#{id}"
  end

  test "visitors can spawn minds, rate limited with a population cap", %{conn: conn} do
    before_ids = MapSet.new(World.get_all_entities())

    on_exit(fn ->
      for id <- World.get_all_entities(), not MapSet.member?(before_ids, id) do
        case Registry.lookup(EvolvingMinds.EntityRegistry, id) do
          [{pid, _}] -> DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
          [] -> :ok
        end
      end
    end)

    {:ok, view, _html} = live(conn, "/")

    html = render_click(view, "spawn_mind", %{})
    assert html =~ "You released"

    html = render_click(view, "spawn_mind", %{})
    assert html =~ "You released"

    assert eventually(fn ->
             World.get_all_entities()
             |> MapSet.new()
             |> MapSet.difference(before_ids)
             |> MapSet.size() >= 2
           end)

    # Third spawn inside the window hits the limit.
    html = render_click(view, "spawn_mind", %{})
    assert html =~ "two minds a minute"
  end

  defp energy_of(id) do
    case StateStore.get_state(id) do
      nil -> nil
      state -> state.energy
    end
  end

  defp eventually(fun, attempts \\ 50) do
    cond do
      fun.() ->
        true

      attempts == 0 ->
        false

      true ->
        Process.sleep(20)
        eventually(fun, attempts - 1)
    end
  end
end
