defmodule EvolvingMindsWeb.CoreComponents do
  @moduledoc "Page furniture shared by the live pages, the static lab and the admin area."
  use Phoenix.Component

  use Phoenix.VerifiedRoutes,
    endpoint: EvolvingMindsWeb.Endpoint,
    router: EvolvingMindsWeb.Router,
    statics: EvolvingMindsWeb.static_paths()

  alias Phoenix.LiveView.JS

  @pages [
    {"/", "Observatory", "Pond"},
    {"/tree", "Dynasties", "Families"},
    {"/chronicle", "Chronicle", "History"},
    {"/lab", "Lab", "Lab"},
    {"/guide", "Guide", "Guide"}
  ]

  attr :flash, :map, required: true

  def flash_group(assigns) do
    ~H"""
    <div id="flash-group" class="toasts" aria-live="polite">
      <div
        :for={kind <- [:info, :error]}
        :if={message = Phoenix.Flash.get(@flash, kind)}
        id={"flash-#{kind}"}
        class={"toast toast-#{kind}"}
        role="alert"
      >
        <p>{message}</p>
        <button
          type="button"
          aria-label="Dismiss message"
          phx-click={JS.push("lv:clear-flash", value: %{key: kind}) |> JS.hide(to: "#flash-#{kind}")}
        ><.icon name="close" /></button>
      </div>
      <div
        id="connection-lost"
        class="toast toast-error"
        role="alert"
        hidden
        phx-disconnected={
          JS.show(to: ".phx-client-error #connection-lost, .phx-server-error #connection-lost")
        }
        phx-connected={JS.hide(to: "#connection-lost")}
      >
        <p>Connection lost. Trying to reach the pond again…</p>
      </div>
    </div>
    """
  end

  @doc "Top bar on every page, plus the tab bar small screens use instead of its links."
  attr :current, :string, required: true

  def site_header(assigns) do
    assigns = assign(assigns, :pages, @pages)

    ~H"""
    <header class="site-header">
      <a href="/" class="brand" aria-label="Evolving Minds home"><.brand_mark />Evolving Minds</a>
      <nav class="site-nav" aria-label="Main navigation">
        <.nav_link :for={{path, label, _} <- @pages} path={path} current={@current}>{label}</.nav_link>
      </nav>
    </header>
    <nav class="tab-bar" aria-label="Sections">
      <.nav_link :for={{path, _, short} <- @pages} path={path} current={@current}><.icon name={
        tab_icon(path)
      } />{short}</.nav_link>
    </nav>
    """
  end

  attr :path, :string, required: true
  attr :current, :string, required: true
  slot :inner_block, required: true

  # The lab is a separate document without LiveView.
  defp nav_link(%{path: "/lab"} = assigns) do
    ~H"""
    <a href={@path} aria-current={if @path == @current, do: "page"}>{render_slot(@inner_block)}</a>
    """
  end

  defp nav_link(assigns) do
    ~H"""
    <.link navigate={@path} aria-current={if @path == @current, do: "page"}>{render_slot(@inner_block)}</.link>
    """
  end

  defp tab_icon("/"), do: "pond"
  defp tab_icon("/tree"), do: "family"
  defp tab_icon("/chronicle"), do: "history"
  defp tab_icon("/lab"), do: "lab"
  defp tab_icon("/guide"), do: "guide"

  def site_footer(assigns) do
    ~H"""
    <footer class="site-footer">
      <p>
        Evolving Minds is a persistent artificial-life simulation. Its minds follow simple inherited rules. Nobody scripts them, and no language model is involved.
      </p>
      <nav aria-label="More">
        <a href="/guide">How it works</a>
        <a href="/feed.xml">Atom feed</a>
        <a href="/api/world" download="evolving-minds.json">Download the world as JSON</a>
        <a href="https://github.com/Alexandru2984/Code-That-Mutates-Itself" rel="noopener">Source code</a>
      </nav>
    </footer>
    """
  end

  defp brand_mark(assigns) do
    ~H"""
    <svg class="brand-mark" viewBox="0 0 32 32" aria-hidden="true"><path
      d="M12 9C11 5 9 4 7 4M20 9c1-4 3-5 5-5"
      fill="none"
      stroke="currentColor"
      stroke-width="2"
      stroke-linecap="round"
    /><circle cx="16" cy="18" r="11" fill="var(--solari)" stroke="currentColor" stroke-width="2" /><circle
      cx="12"
      cy="16.5"
      r="3.4"
      fill="#fff"
      stroke="currentColor"
      stroke-width="1.8"
    /><circle cx="20" cy="16.5" r="3.4" fill="#fff" stroke="currentColor" stroke-width="1.8" /><circle
      cx="12.8"
      cy="17"
      r="1.5"
    /><circle cx="20.8" cy="17" r="1.5" /></svg>
    """
  end

  attr :name, :string, required: true

  def icon(assigns) do
    ~H"""
    <svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d={icon_path(@name)} /></svg>
    """
  end

  defp icon_path("close"), do: "M6 6l12 12M18 6L6 18"

  defp icon_path("star"),
    do: "M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.9L12 16.9l-5.2 2.8 1-5.9L3.5 9.7l5.9-.8z"

  defp icon_path("pond"),
    do: "M12 4a6 6 0 100 12 6 6 0 000-12zM3 20c2-1.6 4-1.6 6 0s4 1.6 6 0 4-1.6 6 0"

  defp icon_path("family"), do: "M12 4v6M5 20v-4c0-3 3-6 7-6s7 3 7 6v4M12 10v10"
  defp icon_path("history"), do: "M3 18l5-7 4 4 4-9 5 8M3 21h18"
  defp icon_path("lab"), do: "M9 3h6M10 3v6l-5 9a2 2 0 002 3h10a2 2 0 002-3l-5-9V3M8 15h8"

  defp icon_path("guide"),
    do: "M12 6c-2-2-5-2-8-2v14c3 0 6 0 8 2 2-2 5-2 8-2V4c-3 0-6 0-8 2zM12 6v14"

  @doc "A mind drawn from its traits by the `<mind-figure>` element (assets/js/mind_figure.js)."
  attr :mind, :map, required: true
  attr :class, :string, default: nil

  def mind_figure(assigns) do
    ~H"""
    <mind-figure
      class={@class}
      aria-hidden="true"
      seed={@mind.id}
      tribe={@mind[:tribe]}
      aggression={trait(@mind, :aggression)}
      curiosity={trait(@mind, :curiosity)}
      energy={@mind[:energy]}
      alive={to_string(Map.get(@mind, :alive, true))}
    >
    </mind-figure>
    """
  end

  defp trait(%{traits: %{} = traits}, name), do: traits |> Map.get(name, 0.5) |> Float.round(2)
  defp trait(_, _), do: 0.5

  @doc "Tribe name with its colour swatch."
  attr :tribe, :atom, required: true

  def tribe(assigns) do
    ~H"""
    <span class={"tribe tribe-#{@tribe}"}>{tribe_name(@tribe)}</span>
    """
  end

  def tribe_name(:solari), do: "Solari"
  def tribe_name(:umbra), do: "Umbra"
  def tribe_name(_), do: "Unknown tribe"

  @doc "A labelled select inside a filter form."
  attr :id, :string, required: true
  attr :name, :string, required: true
  attr :label, :string, required: true
  attr :value, :string, required: true
  attr :options, :list, required: true, doc: "`{value, label}` pairs"

  def choice(assigns) do
    ~H"""
    <div class="field">
      <label for={@id}>{@label}</label>
      <select id={@id} name={@name}>
        <option :for={{value, label} <- @options} value={value} selected={@value == value}>
          {label}
        </option>
      </select>
    </div>
    """
  end

  @doc "A row of mutually exclusive buttons."
  attr :event, :string, required: true
  attr :param, :string, required: true
  attr :label, :string, required: true
  attr :value, :string, required: true
  attr :options, :list, required: true, doc: "`{value, label}` pairs"

  def switch(assigns) do
    ~H"""
    <div class="switch" role="group" aria-label={@label}>
      <button
        :for={{value, label} <- @options}
        type="button"
        phx-click={JS.push(@event, value: %{@param => value})}
        aria-pressed={to_string(@value == value)}
      >{label}</button>
    </div>
    """
  end
end
