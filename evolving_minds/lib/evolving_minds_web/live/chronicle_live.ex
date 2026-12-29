defmodule EvolvingMindsWeb.ChronicleLive do
  use EvolvingMindsWeb, :live_view

  import EvolvingMindsWeb.Charts

  alias EvolvingMinds.{Ancestry, Chronicle}

  @refresh_ms 60_000
  @ranges %{"hours" => :hours, "week" => :week}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: :timer.send_interval(@refresh_ms, :refresh)

    {:ok, assign(socket, page_title: "Chronicle of the pond")}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    range = if params["range"] in Map.keys(@ranges), do: params["range"], else: "hours"
    {:noreply, socket |> assign(:range, range) |> load()}
  end

  @impl true
  def handle_info(:refresh, socket), do: {:noreply, load(socket)}

  @impl true
  def handle_event("range", %{"range" => range}, socket) when is_map_key(@ranges, range),
    do: {:noreply, push_patch(socket, to: ~p"/chronicle?#{[range: range]}")}

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp load(socket) do
    assign(socket,
      rows: Chronicle.series(Map.fetch!(@ranges, socket.assigns.range)),
      moments: Chronicle.moments(60)
    )
  end

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns, :format, if(assigns.range == "week", do: "%d %b %H:%M", else: "%H:%M"))

    ~H"""
    <.site_header current="/chronicle" />
    <main id="main-content" class="page">
      <header class="page-head">
        <h1>Chronicle</h1>
        <p>
          How the pond has changed, and the moments worth remembering: tribes dying out and coming back, records, and the deaths of famous minds.
        </p>
      </header>
      <section aria-labelledby="curves-heading">
        <div class="heading-row">
          <h2 id="curves-heading">Measured from the world</h2>
          <.switch
            event="range"
            param="range"
            label="Time span"
            value={@range}
            options={[{"hours", "Last 3 hours"}, {"week", "Last 7 days"}]}
          />
        </div>
        <div class="charts">
          <.line_chart
            id="chart-tribes"
            title="Minds alive, by tribe"
            rows={@rows}
            series={[{:solari, "Solari", "series-solari"}, {:umbra, "Umbra", "series-umbra"}]}
            max={50}
            time_format={@format}
          />
          <.line_chart
            id="chart-traits"
            title="Average temper"
            rows={@rows}
            series={[
              {:aggression, "Aggression", "series-aggression"},
              {:curiosity, "Curiosity", "series-curiosity"}
            ]}
            unit="%"
            max={100}
            time_format={@format}
          />
          <.line_chart
            id="chart-energy"
            title="Average energy"
            rows={@rows}
            series={[{:energy, "Energy", "series-ink"}]}
            unit="%"
            max={100}
            time_format={@format}
          />
          <.line_chart
            id="chart-generation"
            title="Newest generation"
            rows={@rows}
            series={[{:generation, "Generation", "series-ink"}]}
            time_format={@format}
          />
        </div>
      </section>
      <section class="moments" aria-labelledby="moments-heading">
        <div class="heading-row">
          <h2 id="moments-heading">Big moments</h2>
          <a href="/feed.xml">Follow as Atom feed</a>
        </div>
        <ol>
          <li :for={moment <- @moments} class={"moment-#{moment.kind}"}>
            <p>
              {moment.text}.
              <.link
                :if={moment.mind && Ancestry.get(moment.mind)}
                navigate={~p"/?#{[mind: moment.mind]}"}
              >See its record</.link>
            </p>
            <local-time datetime={iso(moment.at)}>
              {Calendar.strftime(DateTime.from_unix!(moment.at), "%d %b %H:%M")} UTC
            </local-time>
          </li>
        </ol>
        <p :if={@moments == []} class="empty-state">
          Nothing remarkable yet. The first big moment will appear here and in the feed.
        </p>
      </section>
    </main>
    <.site_footer />
    """
  end

  defp iso(unix), do: unix |> DateTime.from_unix!() |> DateTime.to_iso8601()
end
