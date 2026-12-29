defmodule EvolvingMindsWeb.AdminLive do
  @moduledoc """
  God-mode panel behind basic auth: pause/resume the world, set the
  epoch, spawn minds, kill a mind by id, and force a snapshot.
  """

  use EvolvingMindsWeb, :live_view

  import EvolvingMindsWeb.AdminAuth, only: [audit: 2]

  alias EvolvingMinds.Environment
  alias EvolvingMinds.Persistence
  alias EvolvingMinds.World
  alias EvolvingMindsWeb.WorldPublisher

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: WorldPublisher.subscribe()

    {:ok, socket |> assign(:page_title, "World administration") |> refresh()}
  end

  @impl true
  def handle_info({:world_update, _snapshot}, socket) do
    {:noreply, refresh(socket)}
  end

  @impl true
  def handle_event("pause", _params, socket) do
    World.pause()
    {:noreply, socket |> audit("pause") |> put_flash(:info, "World paused.") |> refresh()}
  end

  @impl true
  def handle_event("resume", _params, socket) do
    World.resume()
    {:noreply, socket |> audit("resume") |> put_flash(:info, "World resumed.") |> refresh()}
  end

  @impl true
  def handle_event("set_epoch", %{"epoch" => epoch}, socket) do
    case Map.fetch(%{"normal" => :normal, "abundance" => :abundance, "famine" => :famine}, epoch) do
      {:ok, value} ->
        Environment.set_epoch(value)

        {:noreply,
         socket
         |> audit("epoch #{epoch}")
         |> put_flash(:info, "Epoch set to #{epoch}.")
         |> refresh()}

      :error ->
        {:noreply, put_flash(socket, :error, "Invalid epoch.")}
    end
  end

  @impl true
  def handle_event("spawn", %{"count" => count}, socket) when count in ["1", "5"] do
    results = for _ <- 1..String.to_integer(count), do: World.spawn_entity()
    spawned = Enum.count(results, &match?({:ok, _}, &1))

    {:noreply,
     socket
     |> audit("spawn #{spawned}")
     |> put_flash(:info, "Spawned #{spawned} minds (population limit applies).")
     |> refresh()}
  end

  @impl true
  def handle_event("kill", %{"kill" => %{"id" => id}}, socket)
      when is_binary(id) and byte_size(id) <= 128 do
    id = String.trim(id)

    case World.terminate_entity(id) do
      :ok ->
        {:noreply,
         socket
         |> audit("terminate #{inspect(id)}")
         |> put_flash(:info, "Mind #{id} terminated.")
         |> refresh()}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, "No living mind with id #{id}.")}
    end
  end

  @impl true
  def handle_event("save_snapshot", _params, socket) do
    case Persistence.save_now() do
      :ok ->
        {:noreply, put_flash(socket, :info, "World snapshot saved.")}

      {:error, :empty_world} ->
        {:noreply, put_flash(socket, :error, "Not saved: the world is empty.")}

      error ->
        {:noreply, put_flash(socket, :error, "Snapshot failed: #{inspect(error)}")}
    end
  end

  @impl true
  def handle_event(_event, _params, socket),
    do: {:noreply, put_flash(socket, :error, "Invalid command.")}

  defp refresh(socket) do
    socket
    |> assign(:population, length(World.get_all_entities()))
    |> assign(:paused, World.paused?())
    |> assign(:epoch, Environment.current_epoch())
    |> assign(:all_time, EvolvingMinds.AllTimeStats.get_stats())
    |> assign(:operations, EvolvingMindsWeb.OperationalStatus.read())
  end

  defp status_label(:ok), do: "Healthy"
  defp status_label(:stale), do: "Overdue"
  defp status_label(:error), do: "Transfer failed"
  defp status_label(:disabled), do: "Not configured"
  defp status_label(:missing), do: "No record yet"
  defp status_label(_), do: "Check required"

  @impl true
  def render(assigns) do
    ~H"""
    <header class="site-header">
      <a href="/" class="brand">Evolving Minds</a>
      <nav class="site-nav site-nav-always" aria-label="Administration navigation">
        <a href="/admin/world" aria-current="page">World</a>
        <a href="/admin/dashboard">LiveDashboard</a>
        <a href="/">Observatory</a>
      </nav>
    </header>
    <main id="main-content" class="page">
      <header class="page-head">
        <h1>World administration</h1>
        <p>
          Everything here changes the shared world for everybody and is written to the server log.
        </p>
      </header>
      <section class="key-figures" aria-label="Simulation status">
        <dl>
          <div>
            <dt>Status</dt><dd><strong>{if @paused, do: "Paused", else: "Running"}</strong></dd>
          </div>
          <div>
            <dt>Population</dt><dd><strong>{@population}</strong> minds</dd>
          </div>
          <div>
            <dt>Weather</dt><dd><strong>{String.capitalize(to_string(@epoch))}</strong></dd>
          </div>
          <div>
            <dt>Births</dt><dd><strong>{@all_time.births}</strong></dd>
          </div>
          <div>
            <dt>Deaths</dt><dd><strong>{@all_time.deaths}</strong></dd>
          </div>
        </dl>
      </section>
      <section aria-labelledby="operations-heading">
        <h2 id="operations-heading">Persistence & recovery</h2>
        <div class="operations-grid">
          <article
            :for={
              {key, label, explanation} <- [
                {:snapshot, "World snapshot", "Written about every 30 seconds."},
                {:local_backup, "Local backup", "Verified gzip archive on this server."},
                {:offsite, "Encrypted offsite backup", "Google Drive copy, verified by download."}
              ]
            }
            id={"operation-#{key}"}
          >
            <h3>{label}</h3>
            <strong class={"operation-status status-#{@operations[key].status}"}>{status_label(
              @operations[key].status
            )}</strong>
            <p :if={is_integer(@operations[key].age)}>
              Last {if key == :offsite, do: "verified", else: "written"} {EvolvingMindsWeb.Observatory.age(
                @operations[key].age
              )} ago
            </p>
            <p :if={is_nil(@operations[key].age)}>No usable timestamp available.</p>
            <p class="fine">{explanation}</p>
          </article>
        </div>
        <p class="fine">
          Expected freshness: 2 minutes for snapshots, 30 hours for local archives, 8 hours for verified offsite copies. These checks do not send alerts.
        </p>
      </section>
      <div class="admin-controls">
        <section>
          <h2>Simulation</h2>
          <p>Pausing freezes actions and reproduction for everyone.</p>
          <div class="button-row">
            <button :if={!@paused} type="button" phx-click="pause" class="button">Pause World</button>
            <button :if={@paused} type="button" phx-click="resume" class="button button-primary">Resume World</button>
            <button type="button" phx-click="spawn" phx-value-count="1" class="button">Spawn 1</button>
            <button type="button" phx-click="spawn" phx-value-count="5" class="button">Spawn 5</button>
            <button type="button" phx-click="save_snapshot" class="button">Save Snapshot</button>
          </div>
        </section>
        <section>
          <h2>Weather</h2>
          <p>The new cost of acting applies to the whole population at once.</p>
          <.switch
            event="set_epoch"
            param="epoch"
            label="Weather"
            value={to_string(@epoch)}
            options={
              for epoch <- Environment.epochs(),
                  do: {to_string(epoch), String.capitalize(to_string(epoch))}
            }
          />
        </section>
        <section>
          <h2>Terminate a mind</h2>
          <p>Ends its life and records the cause in the ancestry book.</p>
          <form id="kill-form" phx-submit="kill">
            <div class="field">
              <label for="kill-id">Full entity ID</label>
              <input
                id="kill-id"
                type="text"
                name="kill[id]"
                maxlength="128"
                required
                autocomplete="off"
              />
            </div>
            <button type="submit" class="button button-danger">Terminate</button>
          </form>
        </section>
      </div>
    </main>
    """
  end
end
