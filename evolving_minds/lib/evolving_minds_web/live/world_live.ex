defmodule EvolvingMindsWeb.WorldLive do
  use EvolvingMindsWeb, :live_view

  import EvolvingMindsWeb.WorldComponents

  alias EvolvingMinds.{Ancestry, Environment, GlobalEvents, Memory, StateStore, World}
  alias EvolvingMindsWeb.{Genealogy, Observatory, Observers, RateLimiter, Stories, WorldPublisher}

  @max_watched 12
  @max_compared 3

  @impl true
  def mount(_params, session, socket) do
    if connected?(socket) do
      Observers.join(session["visitor_key"])
      WorldPublisher.subscribe()
    end

    snapshot = WorldPublisher.current_snapshot()

    {:ok,
     socket
     |> assign(
       page_title: "Watch artificial life evolve",
       visitor_key: session["visitor_key"],
       public_controls: Application.get_env(:evolving_minds, :public_controls, false),
       filters: Observatory.filters(%{}),
       only_watched: false,
       watched: [],
       compared: [],
       view: "minds",
       expanded: false,
       event_filter: "stories",
       observation_paused: false,
       latest_snapshot: nil,
       vote: nil,
       vote_round: nil,
       news_since: latest_event(snapshot),
       habitat_known: %{},
       selected_id: nil,
       selected: nil
     )
     |> apply_snapshot(snapshot)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    id = if Observatory.id?(params["mind"]), do: params["mind"]
    selected = build_selected(id)

    title =
      if selected,
        do: "#{selected.name}, #{tribe_name(selected.tribe)} mind",
        else: "Watch artificial life evolve"

    {:noreply, assign(socket, selected_id: id, selected: selected, page_title: title)}
  end

  @impl true
  def handle_info({:world_update, snapshot}, socket) do
    socket = tell_news(socket, snapshot)

    if socket.assigns.observation_paused,
      do: {:noreply, assign(socket, :latest_snapshot, snapshot)},
      else: {:noreply, apply_snapshot(socket, snapshot)}
  end

  @impl true
  def handle_event("inject_energy", %{"id" => id}, socket)
      when is_binary(id) and byte_size(id) <= 128 do
    cond do
      not controls_enabled?(socket) ->
        {:noreply, socket}

      is_nil(StateStore.get_state(id)) ->
        {:noreply, put_flash(socket, :error, "This mind is no longer alive.")}

      not allowed?(socket, :inject, 5, 10_000) ->
        {:noreply, put_flash(socket, :error, "That is a lot of food. Wait a few seconds.")}

      true ->
        World.inject_energy(id)
        {:noreply, socket}
    end
  end

  def handle_event("spawn_mind", _params, socket) do
    cond do
      not controls_enabled?(socket) ->
        {:noreply, socket}

      not allowed?(socket, :spawn, 2, 60_000) ->
        {:noreply,
         put_flash(socket, :error, "You can release two minds a minute. Give it a moment.")}

      true ->
        spawn_mind(socket)
    end
  end

  def handle_event("vote", %{"epoch" => name}, socket) do
    epoch = Enum.find(Environment.epochs(), &(to_string(&1) == name))

    if epoch && controls_enabled?(socket) && allowed?(socket, :vote, 10, 10_000) do
      Environment.vote(epoch, socket.assigns.visitor_key)
      forecast = Environment.forecast()

      {:noreply, assign(socket, vote: epoch, vote_round: forecast.changes_at, forecast: forecast)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("select_entity", %{"id" => id}, socket)
      when is_binary(id) and byte_size(id) <= 128,
      do: {:noreply, push_patch(socket, to: ~p"/?#{[mind: id]}")}

  def handle_event("close_entity", _, socket), do: {:noreply, push_patch(socket, to: ~p"/")}

  def handle_event("filter_entities", %{"filters" => filters}, socket) when is_map(filters),
    do: {:noreply, socket |> assign(:filters, Observatory.filters(filters)) |> list_minds()}

  def handle_event("clear_filters", _, socket),
    do:
      {:noreply,
       socket |> assign(filters: Observatory.filters(%{}), only_watched: false) |> list_minds()}

  def handle_event("set_view", %{"view" => view}, socket)
      when view in ["minds", "network", "leaders"],
      do: {:noreply, assign(socket, :view, view)}

  def handle_event("toggle_expanded", _, socket),
    do: {:noreply, assign(socket, :expanded, not socket.assigns.expanded)}

  def handle_event("filter_events", %{"type" => type}, socket),
    do: {:noreply, assign(socket, :event_filter, Observatory.event_type(type))}

  def handle_event("toggle_observation", _, socket) do
    paused = not socket.assigns.observation_paused
    socket = assign(socket, :observation_paused, paused)

    if paused,
      do: {:noreply, socket},
      else:
        {:noreply,
         apply_snapshot(
           socket,
           socket.assigns.latest_snapshot || WorldPublisher.current_snapshot()
         )}
  end

  def handle_event("toggle_watch", %{"id" => id}, socket)
      when is_binary(id) and byte_size(id) <= 128 do
    watched = socket.assigns.watched

    cond do
      id in watched ->
        {:noreply, socket |> assign(:watched, List.delete(watched, id)) |> list_minds()}

      length(watched) >= @max_watched ->
        {:noreply, put_flash(socket, :error, "You can follow up to #{@max_watched} minds.")}

      true ->
        {:noreply, socket |> assign(:watched, watched ++ [id]) |> list_minds()}
    end
  end

  def handle_event("restore_watchlist", %{"ids" => ids}, socket) when is_list(ids) do
    watched = ids |> Enum.take(@max_watched) |> Enum.filter(&Observatory.id?/1) |> Enum.uniq()
    {:reply, %{restored: true}, socket |> assign(:watched, watched) |> list_minds()}
  end

  def handle_event("only_watched", _, socket),
    do:
      {:noreply, socket |> assign(:only_watched, not socket.assigns.only_watched) |> list_minds()}

  def handle_event("clear_watchlist", _, socket),
    do: {:noreply, socket |> assign(watched: [], only_watched: false) |> list_minds()}

  def handle_event("toggle_compare", %{"id" => id}, socket)
      when is_binary(id) and byte_size(id) <= 128 do
    ids = socket.assigns.compared

    cond do
      id in ids ->
        {:noreply, socket |> assign(:compared, List.delete(ids, id)) |> list_minds()}

      length(ids) >= @max_compared ->
        {:noreply, put_flash(socket, :error, "Compare up to three minds at a time.")}

      true ->
        {:noreply, socket |> assign(:compared, ids ++ [id]) |> list_minds()}
    end
  end

  def handle_event("clear_comparison", _, socket),
    do: {:noreply, socket |> assign(:compared, []) |> list_minds()}

  # The browser keeps predictions; the ancestry book says how they turned out.
  def handle_event("fates", %{"ids" => ids}, socket) when is_list(ids) do
    fates = for id <- Enum.take(ids, 20), Observatory.id?(id), into: %{}, do: {id, fate(id)}
    {:reply, %{fates: fates}, socket}
  end

  def handle_event(_, _, socket), do: {:noreply, put_flash(socket, :error, "Invalid action.")}

  defp spawn_mind(socket) do
    case World.spawn_entity() do
      {:ok, pid} ->
        id = World.id_of(pid)
        name = (StateStore.get_state(id) || %{})[:name] || String.slice(id, 0, 8)
        GlobalEvents.report_event(%{type: :birth, entity_id: id, name: name, cause: :visitor})

        {:noreply,
         socket
         |> put_flash(:info, "You released #{name}. Follow it to hear how its life goes.")
         |> apply_snapshot(WorldPublisher.refresh())}

      {:error, :max_children} ->
        {:noreply, put_flash(socket, :error, "The pond is full. Wait for natural selection.")}

      _ ->
        {:noreply, put_flash(socket, :error, "That did not work. Try again shortly.")}
    end
  end

  defp fate(id) do
    cond do
      StateStore.get_state(id) -> %{alive: true}
      record = Ancestry.get(id) -> %{alive: is_nil(record.died_at), died_at: record.died_at}
      true -> %{unknown: true}
    end
  end

  defp controls_enabled?(socket),
    do:
      socket.assigns.public_controls and
        Application.get_env(:evolving_minds, :public_controls, false) and
        is_binary(socket.assigns.visitor_key)

  defp allowed?(socket, action, limit, window),
    do:
      RateLimiter.allow?({action, socket.assigns.visitor_key}, limit, window) and
        RateLimiter.allow?({:global, action}, limit * 100, window)

  defp latest_event(%{global_events: [event | _]}), do: event.timestamp
  defp latest_event(_), do: nil

  defp tell_news(socket, snapshot) do
    since = socket.assigns.news_since

    fresh =
      Enum.take_while(
        snapshot.global_events,
        &(is_nil(since) or DateTime.compare(&1.timestamp, since) == :gt)
      )

    socket = assign(socket, :news_since, latest_event(snapshot) || since)

    case Stories.news(fresh, socket.assigns.watched) do
      nil -> socket
      news -> put_flash(socket, :info, news)
    end
  end

  defp apply_snapshot(socket, snapshot) do
    entities =
      Enum.map(snapshot.entities, &Map.put(&1, :memories, Map.get(snapshot.memories, &1.id, [])))

    vote =
      if socket.assigns.vote_round == snapshot.forecast.changes_at, do: socket.assigns.vote

    socket
    |> assign(
      entities: entities,
      names: Map.new(entities, &{&1.id, &1.name}),
      global_events: snapshot.global_events,
      top_interactions: snapshot.top_interactions,
      epoch: snapshot.epoch,
      forecast: snapshot.forecast,
      vote: vote,
      observers: snapshot.observers,
      all_time: snapshot.all_time,
      summary: Observatory.summary(entities),
      selected: build_selected(socket.assigns.selected_id),
      latest_snapshot: nil
    )
    |> list_minds()
    |> push_habitat(snapshot)
  end

  defp list_minds(socket) do
    %{entities: entities, filters: filters, watched: watched, compared: compared} = socket.assigns

    minds =
      entities
      |> Observatory.visible(filters, watched, socket.assigns.only_watched)
      |> Enum.map(&Map.merge(&1, %{watched: &1.id in watched, compared: &1.id in compared}))

    assign(socket, :minds, minds)
  end

  # Names and traits change rarely, so only new or changed minds are described
  # in full; the rest is one number per mind.
  defp push_habitat(socket, snapshot) do
    if connected?(socket) do
      looks =
        Map.new(snapshot.entities, fn mind ->
          {mind.id,
           [
             mind.id,
             mind.name,
             mind.tribe,
             Float.round(mind.traits.aggression / 1, 2),
             Float.round(mind.traits.curiosity / 1, 2),
             mind.generation
           ]}
        end)

      known = socket.assigns.habitat_known

      socket
      |> assign(:habitat_known, looks)
      |> push_event("habitat", %{
        epoch: snapshot.epoch,
        minds: Enum.map(snapshot.entities, &[&1.id, &1.energy]),
        fresh: for({id, look} <- looks, known[id] != look, do: look),
        followed: socket.assigns.watched,
        encounters: Enum.map(snapshot.encounters, &[&1.sender_id, &1.id, &1.type, &1.response])
      })
    else
      socket
    end
  end

  defp build_selected(nil), do: nil

  defp build_selected(id) do
    now = System.system_time(:second)
    ancestors = fn -> Enum.drop(Ancestry.lineage(id), 1) end

    case StateStore.get_state(id) do
      nil ->
        with %{} = record <- Ancestry.get(id) do
          Map.merge(record, %{
            alive: false,
            age: max((record.died_at || now) - record.born_at, 0),
            ancestors: ancestors.()
          })
        end

      state ->
        state
        |> Map.delete(:behavior_fn)
        |> Map.merge(%{
          alive: true,
          memories: Memory.get_memories(id),
          children: length(Ancestry.children(id)),
          age: max(now - state.born_at, 0),
          ancestors: ancestors.()
        })
    end
  end

  defp lookup(entities, id) do
    Enum.find(entities, &(&1.id == id)) ||
      Map.merge(%{id: id, name: String.slice(id, 0, 8)}, Ancestry.get(id) || %{})
      |> Map.put(:alive, false)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id="observatory" phx-hook="Watchlist" data-watchlist={Jason.encode!(@watched)}>
      <.site_header current="/" />
      <main id="main-content">
        <.habitat
          epoch={@epoch}
          population={@summary.population}
          observers={@observers}
          forecast={@forecast}
          vote={@vote}
          public_controls={@public_controls}
        />
        <.key_figures summary={@summary} />
        <div class="world-layout">
          <section id="explore" class="explore" aria-labelledby="explore-heading">
            <div class="heading-row">
              <h2 id="explore-heading">Meet the minds</h2>
              <.switch
                event="set_view"
                param="view"
                label="View"
                value={@view}
                options={[{"minds", "Minds"}, {"network", "Network"}, {"leaders", "Leaders"}]}
              />
            </div>
            <form
              id="filter-form"
              class="filters"
              phx-change="filter_entities"
              phx-submit="filter_entities"
            >
              <div class="field field-wide">
                <label for="mind-search">Search by name or ID</label>
                <input
                  id="mind-search"
                  type="search"
                  name="filters[query]"
                  value={@filters.query}
                  maxlength="100"
                  autocomplete="off"
                  phx-debounce="250"
                />
              </div>
              <.choice
                id="tribe-filter"
                name="filters[tribe]"
                label="Tribe"
                value={@filters.tribe}
                options={[{"all", "Both"}, {"solari", "Solari"}, {"umbra", "Umbra"}]}
              />
              <.choice
                id="status-filter"
                name="filters[status]"
                label="Condition"
                value={@filters.status}
                options={[
                  {"all", "Any"},
                  {"thriving", "Thriving, 75% or more"},
                  {"critical", "Close to death"},
                  {"descendants", "Born from a parent"}
                ]}
              />
              <.choice
                id="sort-filter"
                name="filters[sort]"
                label="Order"
                value={@filters.sort}
                options={[
                  {"energy_desc", "Most energy"},
                  {"energy_asc", "Least energy"},
                  {"aggression_desc", "Most aggressive"},
                  {"curiosity_desc", "Most curious"},
                  {"generation_desc", "Newest generation"},
                  {"oldest", "Oldest first"}
                ]}
              />
            </form>
            <div class="list-status">
              <p role="status">Showing {length(@minds)} of {@summary.population}</p>
              <button
                type="button"
                class="chip"
                phx-click="only_watched"
                aria-pressed={to_string(@only_watched)}
              >
                Only followed ({length(@watched)})
              </button>
              <button
                type="button"
                class="chip"
                phx-click="toggle_observation"
                aria-pressed={to_string(@observation_paused)}
              >
                {if @observation_paused, do: "Resume updates", else: "Hold still"}
              </button>
              <button
                :if={@filters != Observatory.filters(%{}) or @only_watched}
                type="button"
                class="text-button"
                phx-click="clear_filters"
              >Show all minds</button>
            </div>
            <p :if={@observation_paused} class="notice" role="status">
              Your view is on hold. The world goes on without you, and you will catch up when you resume.
            </p>
            <.comparison ids={@compared} lookup={&lookup(@entities, &1)} />
            <div :if={@view == "minds"} id="minds" class="minds-grid">
              <.mind_card
                :for={mind <- if(@expanded, do: @minds, else: Enum.take(@minds, 12))}
                :key={mind.id}
                mind={mind}
                names={@names}
                public_controls={@public_controls}
              />
            </div>
            <button
              :if={@view == "minds" and length(@minds) > 12}
              type="button"
              class="button show-more"
              phx-click="toggle_expanded"
              aria-expanded={to_string(@expanded)}
              aria-controls="minds"
            >{if @expanded, do: "Show the first 12", else: "Show all #{length(@minds)}"}</button>
            <.network :if={@view == "network"} interactions={@top_interactions} minds={@minds} />
            <.leaders :if={@view == "leaders"} minds={@minds} />
            <div :if={@minds == []} class="empty-state">
              <h3>No minds match</h3>
              <p>Try another name or show all minds again.</p>
              <button type="button" class="button" phx-click="clear_filters">Show all minds</button>
            </div>
          </section>
          <aside class="world-side" aria-label="Your minds and the journal">
            <section :if={@watched != []} id="watchlist" aria-labelledby="watchlist-heading">
              <div class="heading-row">
                <h2 id="watchlist-heading">Minds you follow</h2>
                <button type="button" class="text-button" phx-click="clear_watchlist">Clear watchlist</button>
              </div>
              <ul class="watchlist-items">
                <li :for={id <- @watched}>
                  <% mind = lookup(@entities, id) %>
                  <.mind_figure mind={mind} />
                  <.link patch={~p"/?#{[mind: id]}"}>{mind.name || String.slice(id, 0, 8)}</.link>
                  <span>{if mind[:energy], do: "#{mind.energy}%", else: "Died"}</span>
                  <button
                    type="button"
                    class="text-button"
                    phx-click="toggle_watch"
                    phx-value-id={id}
                    aria-label={"Unfollow #{mind.name}"}
                  >Unfollow</button>
                </li>
              </ul>
            </section>
            <section
              id="predictions"
              class="predictions"
              phx-hook="Predictions"
              phx-update="ignore"
              hidden
              aria-labelledby="predictions-heading"
            >
              <h2 id="predictions-heading">Your predictions</h2>
              <p data-score role="status"></p>
              <ul data-list></ul>
            </section>
            <.journal events={@global_events} filter={@event_filter} />
            <.records all_time={@all_time} />
          </aside>
        </div>
        <.population minds={@entities} />
        <section class="invitation">
          <h2>Want to change the rules?</h2>
          <p>
            The lab gives you a private world with your own seed, mood and weather. Same seed, same story, so you can share what you find.
          </p>
          <a href="/lab" class="button button-primary">Open the lab</a>
        </section>
      </main>
      <.site_footer />
      <.dossier
        :if={@selected_id}
        id={@selected_id}
        mind={@selected}
        names={@names}
        median_life={Genealogy.median_life()}
        watched={@selected_id in @watched}
        public_controls={@public_controls}
      />
    </div>
    """
  end
end
