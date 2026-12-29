defmodule EvolvingMindsWeb.TreeLive do
  use EvolvingMindsWeb, :live_view
  alias EvolvingMindsWeb.Genealogy

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(page_title: "Dynasties & Genealogy") |> load(Genealogy.defaults()),
     layout: {EvolvingMindsWeb.Layouts, :screen}}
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
    <div class="observatory">
      <header class="site-header">
        <a href="/" class="brand"><span
          class="brand-mark"
          aria-hidden="true"
        >◎</span><span>Evolving <strong>Minds</strong><small>THE LIVING OBSERVATORY</small></span></a><nav aria-label="Main navigation">
          <.link navigate={~p"/"}>Observatory</.link><.link navigate={~p"/tree"} class="nav-active">Dynasties</.link>
          <.link navigate={~p"/lab"}>Evolution Lab</.link>
        </nav><span class="connection-state"><i></i>Ancestry book</span>
      </header>
      <main id="main-content" class="observatory-main tree-main">
        <section class="tree-intro">
          <p class="eyebrow">EVERY LIFE LEAVES A TRACE</p><h1>The Dynasties</h1><p>
            Meet the ancestors. Follow their descendants. Discover how a world remembers.
          </p><div class="tree-totals">
            <span><strong>{@book.total}</strong> minds recorded</span><span><strong>{@book.alive}</strong>
            alive</span><span><strong>{@book.total -
              @book.alive}</strong> past lives</span>
          </div>
        </section>
        <section
          :if={@book.families != []}
          class="dynasty-overview"
          aria-labelledby="families-heading"
        >
          <div class="section-heading">
            <h2 id="families-heading">Living legacies</h2><span>{@book.family_count} retained families</span>
          </div>
          <p class="muted">
            Families with the most living members appear first. Counts include only the retained history, including each family's earliest known mind.
          </p>
          <div class="dynasty-grid">
            <article :for={family <- @book.families} class="panel dynasty-card">
              <p class="eyebrow">
                {if family.alive > 0, do: "LIVING LINEAGE", else: "REMEMBERED LINEAGE"}
              </p><h3>{family.name}</h3>
              <dl>
                <div>
                  <dt>Living members</dt><dd>{family.alive}</dd>
                </div><div>
                  <dt>Recorded lives</dt><dd>{family.total}</dd>
                </div><div>
                  <dt>Highest generation</dt><dd>{family.max_generation}</dd>
                </div>
              </dl>
              <p :if={family.incomplete} class="muted">
                An earlier ancestor is no longer in the retained book.
              </p><p :if={family.cyclic} class="muted">
                A loop was found in this family's legacy records.
              </p>
              <button
                class="button button-quiet"
                phx-click="focus_family"
                phx-value-id={family.id}
                aria-pressed={to_string(@book.filters.family_id == family.id)}
              >Explore this family →</button>
            </article>
          </div>
        </section>
        <section class="panel genealogy-panel" aria-labelledby="book-heading">
          <div class="section-heading">
            <h2 id="book-heading">The ancestry book</h2><button
              class="button button-quiet"
              phx-click="refresh"
            >↻ Refresh</button>
          </div><p class="muted">
            Last refreshed {Calendar.strftime(@book.refreshed_at, "%H:%M:%S")} UTC. The book keeps up to 2,000 recent records; older ancestors may be pruned.
          </p>
          <div class="explore-toolbar">
            <div class="view-tabs" role="group" aria-label="Genealogy view">
              <button
                phx-click="view"
                phx-value-view="recent"
                class={if @book.filters.view == "recent", do: "active"}
                aria-pressed={to_string(@book.filters.view == "recent")}
              >Recent lives</button><button
                phx-click="view"
                phx-value-view="family"
                class={if @book.filters.view == "family", do: "active"}
                aria-pressed={to_string(@book.filters.view == "family")}
              >Family tree</button>
            </div><span class="muted">{@book.matches} matches</span>
          </div>
          <form id="tree-filter-form" phx-change="filter" phx-submit="filter" class="tree-filters">
            <div>
              <label class="sr-only" for="tree-search">Search ancestry by name or ID</label><input
                id="tree-search"
                type="search"
                name="filters[query]"
                value={@book.filters.query}
                maxlength="100"
                placeholder="Search name or ID"
                phx-debounce="250"
              />
            </div><div>
              <label class="sr-only" for="tree-life">Life status</label><select
                id="tree-life"
                name="filters[life]"
              ><option
                :for={
                  {v, label} <- [
                    {"all", "All lives"},
                    {"alive", "Living minds"},
                    {"dead", "Past lives"}
                  ]
                }
                value={v}
                selected={@book.filters.life == v}
              >
                {label}
              </option></select>
            </div><div>
              <label class="sr-only" for="tree-tribe">Tribe</label><select
                id="tree-tribe"
                name="filters[tribe]"
              ><option
                :for={{v, label} <- [{"all", "All tribes"}, {"solari", "Solari"}, {"umbra", "Umbra"}]}
                value={v}
                selected={@book.filters.tribe == v}
              >
                {label}
              </option></select>
            </div>
          </form>
          <div :if={@book.family} class="family-focus" role="status">
            <p>
              Showing the family of <strong>{@book.family.name}</strong>
              · {@book.family.total} retained lives. Search and filters apply within this family.
            </p><button phx-click="clear_family" class="text-button">Show all families</button>
          </div>
          <div class="ancestry-rows">
            <article
              :for={{r, depth} <- @book.rows}
              class={"ancestry-row #{if r.alive, do: "is-alive"}"}
              style={"--depth: #{min(depth, 4)}"}
            >
              <span class={"ancestry-dot #{if r.alive, do: "alive-dot"}"} aria-hidden="true"></span><div class="ancestry-identity">
                <h3>
                  <.link navigate={~p"/?#{[mind: r.id]}"}>{r.name || String.slice(r.id, 0, 8)}</.link><span class={
                    to_string(r.tribe)
                  }>{r.tribe}</span>
                </h3><p>
                  <%= if r.parent_id do %>
                    Child of
                    <.link navigate={~p"/?#{[mind: r.parent_id]}"}>{r.parent_name ||
                      String.slice(r.parent_id, 0, 8)}</.link>
                  <% else %>
                    First of its line
                  <% end %>
                </p>
              </div><span class="ancestry-generation">Gen {r.generation}</span><span class={"ancestry-status #{if r.alive, do: "cool"}"}>{if r.alive,
                do: "Alive",
                else: r.cause || "Past life"}</span>
            </article>
          </div>
          <div :if={@book.rows == []} class="empty-state">
            <h3>No records match</h3><p>The book is empty or your filters exclude every mind.</p>
          </div>
          <nav class="pagination" aria-label="Ancestry pages">
            <button
              class="button button-quiet"
              phx-click="page"
              phx-value-direction="previous"
              disabled={@book.filters.page == 1}
            >← Previous</button><span>Page {@book.filters.page} of {@book.pages}</span><button
              class="button button-quiet"
              phx-click="page"
              phx-value-direction="next"
              disabled={@book.filters.page >= @book.pages}
            >Next →</button>
          </nav>
        </section><footer class="site-footer">
          <span>EVOLVING MINDS · THE ANCESTRY BOOK</span><.link navigate={~p"/"}>Return to the living world ↗</.link>
        </footer>
      </main>
    </div>
    """
  end
end
