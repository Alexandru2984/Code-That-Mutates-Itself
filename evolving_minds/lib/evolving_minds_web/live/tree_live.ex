defmodule EvolvingMindsWeb.TreeLive do
  use EvolvingMindsWeb, :live_view
  alias EvolvingMindsWeb.{Genealogy, Observatory}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket |> assign(page_title: "Dynasties and family trees") |> load(Genealogy.defaults())}
  end

  @impl true
  def handle_event("refresh", _, socket),
    do: {:noreply, load(socket, socket.assigns.book.filters, fresh: true)}

  def handle_event("filter", %{"filters" => params}, socket) when is_map(params),
    do: {:noreply, update_filters(socket, Map.put(Genealogy.filters(params), :page, 1))}

  def handle_event("view", %{"view" => view}, socket) when view in ["recent", "family"],
    do: {:noreply, update_filters(socket, %{view: view, page: 1})}

  def handle_event("page", %{"direction" => direction}, socket)
      when direction in ["next", "previous"] do
    step = if direction == "next", do: 1, else: -1
    {:noreply, update_filters(socket, %{page: socket.assigns.book.filters.page + step})}
  end

  def handle_event("focus_family", %{"id" => id}, socket)
      when is_binary(id) and byte_size(id) <= 128 do
    book = Genealogy.page(%{socket.assigns.book.filters | family_id: id, page: 1})
    {:noreply, if(book.family, do: assign(socket, :book, book), else: socket)}
  end

  def handle_event("clear_family", _, socket),
    do: {:noreply, update_filters(socket, %{family_id: nil, page: 1})}

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp update_filters(socket, changes),
    do: load(socket, Map.merge(socket.assigns.book.filters, changes))

  defp load(socket, filters, opts \\ []),
    do: assign(socket, :book, Genealogy.page(filters, opts))

  @impl true
  def render(assigns) do
    ~H"""
    <.site_header current="/tree" />
    <main id="main-content" class="page">
      <header class="page-head">
        <h1>Dynasties</h1>
        <p>
          Every mind that ever lived here is written down with its parent, up to the latest 2,000 lives. The book now holds {Observatory.count(
            @book.total
          )} of them, and {@book.alive} are still alive.
        </p>
      </header>
      <section :if={@book.families != []} class="dynasty-overview" aria-labelledby="families-heading">
        <h2 id="families-heading">The strongest families today</h2>
        <div class="dynasty-grid">
          <article :for={family <- @book.families} class="dynasty-card">
            <.mind_figure mind={%{id: family.id, tribe: family.tribe}} />
            <h3>House of {family.name}</h3>
            <p>
              <strong>{family.alive}</strong>
              alive of {family.total} recorded, up to generation {family.max_generation}.
              <span :if={family.incomplete}>Its older ancestors have left the book.</span>
              <span :if={family.cyclic}>Its oldest records contradict each other.</span>
            </p>
            <button
              type="button"
              class="button"
              phx-click={
                JS.push("focus_family", value: %{id: family.id})
                |> JS.dispatch("minds:scroll", to: "#book")
              }
              aria-pressed={to_string(@book.filters.family_id == family.id)}
              aria-label={"Show this family, House of #{family.name}"}
            >Show this family</button>
          </article>
        </div>
      </section>
      <section id="book" aria-labelledby="book-heading">
        <div class="heading-row">
          <h2 id="book-heading">The ancestry book</h2>
          <.switch
            event="view"
            param="view"
            label="Order of the book"
            value={@book.filters.view}
            options={[{"recent", "Latest lives"}, {"family", "Family tree"}]}
          />
        </div>
        <form id="tree-filter-form" class="filters" phx-change="filter" phx-submit="filter">
          <div class="field field-wide">
            <label for="tree-search">Search by name or ID</label>
            <input
              id="tree-search"
              type="search"
              name="filters[query]"
              value={@book.filters.query}
              maxlength="100"
              autocomplete="off"
              phx-debounce="250"
            />
          </div>
          <.choice
            id="tree-life"
            name="filters[life]"
            label="Status"
            value={@book.filters.life}
            options={[{"all", "Any"}, {"alive", "Alive"}, {"dead", "Dead"}]}
          />
          <.choice
            id="tree-tribe"
            name="filters[tribe]"
            label="Tribe"
            value={@book.filters.tribe}
            options={[{"all", "Both"}, {"solari", "Solari"}, {"umbra", "Umbra"}]}
          />
        </form>
        <div class="list-status">
          <p role="status">
            {Observatory.count(@book.matches)} {if @book.matches == 1, do: "record", else: "records"}
          </p>
          <button type="button" class="text-button" phx-click="refresh">Refresh</button>
        </div>
        <div :if={@book.family} class="notice family-focus" role="status">
          <p>
            Showing the family of <strong>{@book.family.name}</strong>, {@book.family.total} lives.
          </p>
          <button type="button" class="text-button" phx-click="clear_family">Show all families</button>
        </div>
        <ol class="ancestry-rows">
          <li
            :for={{r, depth} <- @book.rows}
            class="ancestry-row"
            data-alive={r.alive}
            style={"--depth: #{min(depth, 6)}"}
          >
            <.mind_figure mind={r} />
            <div class="ancestry-identity">
              <h3>
                <.link navigate={~p"/?#{[mind: r.id]}"}>{r.name || String.slice(r.id, 0, 8)}</.link>
              </h3>
              <p>
                <.tribe tribe={r.tribe} /> generation {r.generation},
                <%= if r.parent_id do %>
                  child of
                  <.link navigate={~p"/?#{[mind: r.parent_id]}"}>{r.parent_name ||
                    String.slice(r.parent_id, 0, 8)}</.link>
                <% else %>
                  first of its line
                <% end %>
              </p>
            </div>
            <p class="ancestry-status">{status(r)}</p>
          </li>
        </ol>
        <div :if={@book.rows == []} class="empty-state">
          <h3>No records match</h3>
          <p>Try another name, status or tribe.</p>
        </div>
        <nav :if={@book.pages > 1} class="pagination" aria-label="Pages of the ancestry book">
          <button
            type="button"
            class="button"
            phx-click="page"
            phx-value-direction="previous"
            disabled={@book.filters.page == 1}
          >Previous</button>
          <span>Page {@book.filters.page} of {@book.pages}</span>
          <button
            type="button"
            class="button"
            phx-click="page"
            phx-value-direction="next"
            disabled={@book.filters.page >= @book.pages}
          >Next</button>
        </nav>
      </section>
    </main>
    <.site_footer />
    """
  end

  defp status(%{alive: true}), do: "Alive"

  defp status(%{died_at: at, born_at: born} = record) when is_integer(at),
    do: "#{cause(record.cause)} at #{Observatory.age(max(at - born, 0))}"

  defp status(_), do: "Dead"

  defp cause(:killed), do: "Slain"
  defp cause(:exhaustion), do: "Exhausted"
  defp cause(_), do: "Died"
end
