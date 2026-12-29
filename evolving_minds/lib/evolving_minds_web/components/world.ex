defmodule EvolvingMindsWeb.WorldComponents do
  @moduledoc "The parts of the observatory page."
  use EvolvingMindsWeb, :html

  alias EvolvingMindsWeb.{Observatory, Stories}

  @weather [abundance: "Abundance", normal: "Normal", famine: "Famine"]

  attr :epoch, :atom, required: true
  attr :population, :integer, required: true
  attr :observers, :integer, required: true
  attr :forecast, :map, required: true
  attr :vote, :atom, required: true
  attr :public_controls, :boolean, required: true

  def habitat(assigns) do
    assigns = assign(assigns, :weather, @weather)

    ~H"""
    <section class="habitat" data-epoch={@epoch} aria-labelledby="world-title">
      <div class="habitat-text" data-quiet>
        <h1 id="world-title">{Stories.headline(@population)}</h1>
        <p>
          They meet, help, rob and fight each other. The strongest have children, who inherit their parent's temper and curiosity with small changes. Nobody steers them. Tap one to follow its life.
        </p>
      </div>
      <div id="habitat" class="pond" phx-hook="Habitat" phx-update="ignore">
        <canvas role="img" aria-label="Live drawing of the pond. The same minds are listed below."></canvas>
      </div>
      <div class="habitat-side" data-quiet>
        <p class="observers">
          {if @observers <= 1,
            do: "You are the only one watching",
            else: "#{@observers} people are watching"}
        </p>
        <button
          :if={@public_controls}
          type="button"
          class="button button-primary"
          phx-click="spawn_mind"
        >Release a mind</button>
      </div>
      <div id="pond-controls" class="pond-controls" phx-update="ignore" data-quiet>
        <div class="switch" role="group" aria-label="Arrange the pond">
          <button type="button" data-arrange="roam" aria-pressed="true">Roam</button>
          <button type="button" data-arrange="temper" aria-pressed="false">Temper</button>
          <button type="button" data-arrange="energy" aria-pressed="false">Energy</button>
          <button type="button" data-arrange="generation" aria-pressed="false">Generation</button>
        </div>
      </div>
      <div class="forecast" data-quiet>
        <p>{Stories.weather(@epoch)}</p>
        <p :if={@forecast.changes_at}>
          Changes in <strong
            id="countdown"
            phx-hook="Countdown"
            phx-update="ignore"
            data-until={@forecast.changes_at}
          >a moment</strong>. What should come next?
        </p>
        <div
          :if={@forecast.changes_at}
          class="votes"
          role="group"
          aria-label="Vote for the next weather"
        >
          <button
            :for={{epoch, label} <- @weather}
            type="button"
            phx-click="vote"
            phx-value-epoch={epoch}
            aria-pressed={to_string(@vote == epoch)}
            disabled={!@public_controls}
            style={"--chance: #{@forecast.chances[epoch]}%"}
          ><span>{label}</span><span class="chance">{@forecast.chances[epoch]}%</span></button>
        </div>
        <p :if={@forecast.changes_at} class="fine">Votes tilt the odds. The draw still decides.</p>
      </div>
    </section>
    """
  end

  attr :summary, :map, required: true

  def key_figures(assigns) do
    ~H"""
    <section class="key-figures" aria-label="World at a glance">
      <dl>
        <div>
          <dt>Tribes</dt>
          <dd>
            <.tribe tribe={:solari} /> <strong>{@summary.solari}</strong>
            <.tribe tribe={:umbra} /> <strong>{@summary.umbra}</strong>
          </dd>
        </div>
        <div>
          <dt>Room for</dt>
          <dd>
            <strong>{EvolvingMinds.EvolutionEngine.max_population() - @summary.population}</strong>
            more minds
          </dd>
        </div>
        <div>
          <dt>Average energy</dt>
          <dd><strong>{@summary.energy}%</strong></dd>
        </div>
        <div>
          <dt>Close to death</dt>
          <dd><strong>{@summary.critical}</strong></dd>
        </div>
        <div>
          <dt>Newest generation</dt>
          <dd><strong>{@summary.generation}</strong></dd>
        </div>
      </dl>
    </section>
    """
  end

  attr :mind, :map, required: true
  attr :names, :map, required: true
  attr :public_controls, :boolean, required: true

  def mind_card(assigns) do
    ~H"""
    <article id={"entity-#{@mind.id}"} class="mind-card" data-critical={@mind.energy <= 25}>
      <.mind_figure mind={@mind} />
      <div class="mind-who">
        <h3><.link patch={~p"/?#{[mind: @mind.id]}"}>{@mind.name || "Unnamed"}</.link></h3>
        <p>
          <.tribe tribe={@mind.tribe} /> {Observatory.personality(@mind.traits)}, generation {@mind.generation}
        </p>
      </div>
      <button
        type="button"
        class="star-button"
        phx-click="toggle_watch"
        phx-value-id={@mind.id}
        aria-label={"Follow #{@mind.name}"}
        aria-pressed={to_string(@mind.watched)}
      ><.icon name="star" /></button>
      <dl class="mind-measures">
        <div class="energy-label">
          <dt>Energy</dt>
          <dd><strong>{@mind.energy}%</strong></dd>
        </div>
        <div>
          <dt>Aggression</dt>
          <dd>{Observatory.percent(@mind.traits.aggression)}%</dd>
        </div>
        <div>
          <dt>Curiosity</dt>
          <dd>{Observatory.percent(@mind.traits.curiosity)}%</dd>
        </div>
      </dl>
      <p class="mind-memory">
        <%= case @mind.memories do %>
          <% [{type, sender} | _] -> %>
            Last {Stories.memory(type)} {@names[sender] || "somebody now gone"}
          <% _ -> %>
            Has not met anybody yet
        <% end %>
      </p>
      <div class="mind-actions">
        <button
          :if={@public_controls}
          type="button"
          class="chip energy-button"
          phx-click="inject_energy"
          phx-value-id={@mind.id}
          aria-label={"Feed #{@mind.name}, 20 energy"}
        >Feed</button>
        <button
          type="button"
          class="chip"
          phx-click="toggle_compare"
          phx-value-id={@mind.id}
          aria-label={"Compare #{@mind.name}"}
          aria-pressed={to_string(@mind.compared)}
        >Compare</button>
      </div>
    </article>
    """
  end

  attr :ids, :list, required: true
  attr :lookup, :any, required: true

  def comparison(assigns) do
    ~H"""
    <section :if={@ids != []} id="comparison" class="sheet" aria-labelledby="compare-heading">
      <div class="heading-row">
        <h2 id="compare-heading">Side by side</h2>
        <button type="button" class="text-button" phx-click="clear_comparison">Clear comparison</button>
      </div>
      <p :if={length(@ids) == 1} class="quiet">Pick one or two more minds to compare.</p>
      <div class="comparison-grid">
        <article :for={id <- @ids} class="comparison-item">
          <% mind = @lookup.(id) %>
          <.mind_figure mind={mind} />
          <h3><.link patch={~p"/?#{[mind: id]}"}>{mind.name || String.slice(id, 0, 8)}</.link></h3>
          <dl :if={mind[:energy]}>
            <div>
              <dt>Energy</dt><dd>{mind.energy}%</dd>
            </div>
            <div>
              <dt>Aggression</dt><dd>{Observatory.percent(mind.traits.aggression)}%</dd>
            </div>
            <div>
              <dt>Curiosity</dt><dd>{Observatory.percent(mind.traits.curiosity)}%</dd>
            </div>
            <div>
              <dt>Generation</dt><dd>{mind.generation}</dd>
            </div>
            <div>
              <dt>Kills</dt><dd>{mind.kills}</dd>
            </div>
          </dl>
          <p :if={!mind[:energy]}>This mind has died</p>
          <button type="button" class="text-button" phx-click="toggle_compare" phx-value-id={id}>Remove</button>
        </article>
      </div>
    </section>
    """
  end

  attr :interactions, :list, required: true
  attr :minds, :list, required: true

  def network(assigns) do
    assigns = assign(assigns, :graph, Observatory.network(assigns.interactions, assigns.minds))

    ~H"""
    <section id="social-network" class="network" aria-labelledby="network-heading">
      <h3 id="network-heading">Who keeps running into whom</h3>
      <p class="quiet">
        The {length(@graph.links)} busiest pairs among the listed minds, counted from the meetings they still remember. Thicker lines mean more meetings.
      </p>
      <svg
        :if={@graph.links != []}
        viewBox="0 0 600 400"
        class="network-map"
        role="group"
        aria-label="Network of recent meetings"
      >
        <line
          :for={{[from, to], count} <- @graph.links}
          x1={@graph.nodes[from].x}
          y1={@graph.nodes[from].y}
          x2={@graph.nodes[to].x}
          y2={@graph.nodes[to].y}
          stroke-width={min(1 + count / 6, 8)}
        />
        <.link
          :for={{id, node} <- @graph.nodes}
          patch={~p"/?#{[mind: id]}"}
          aria-label={"Open #{node.name}"}
          class="network-node"
        >
          <circle class={"tribe-#{node.tribe}"} cx={node.x} cy={node.y} r="12" />
          <text x={node.x} y={node.y + node.label} text-anchor="middle">{node.name}</text>
        </.link>
      </svg>
      <p :if={@graph.links == []} class="empty-state">
        No meetings in this selection yet. Show all minds, or wait for the next ones.
      </p>
      <details :if={@graph.links != []} class="data-table">
        <summary>Show as a list</summary>
        <ol class="connection-list">
          <li :for={{[from, to], count} <- @graph.links}>
            <.link patch={~p"/?#{[mind: from]}"}>{@graph.nodes[from].name}</.link>
            and <.link patch={~p"/?#{[mind: to]}"}>{@graph.nodes[to].name}</.link>: {count}
            {if count == 1, do: "meeting", else: "meetings"}
          </li>
        </ol>
      </details>
    </section>
    """
  end

  attr :minds, :list, required: true

  def leaders(assigns) do
    percent = &"#{Observatory.percent(&1)}%"

    boards =
      for {title, value, label} <- [
            {"Most energetic", & &1.energy, &"#{&1}%"},
            {"Most curious", & &1.traits.curiosity, percent},
            {"Most aggressive", & &1.traits.aggression, percent},
            {"Most kills", & &1.kills, &to_string/1}
          ] do
        ranked = assigns.minds |> Enum.filter(&(value.(&1) > 0)) |> Enum.sort_by(value, :desc)
        {title, for(mind <- Enum.take(ranked, 5), do: {mind, label.(value.(mind))})}
      end

    assigns = assign(assigns, :boards, boards)

    ~H"""
    <div class="leaderboards">
      <section :for={{title, ranked} <- @boards}>
        <h3>{title}</h3>
        <ol :if={ranked != []} class="ranking">
          <li :for={{mind, value} <- ranked}>
            <.mind_figure mind={mind} />
            <.link patch={~p"/?#{[mind: mind.id]}"}>{mind.name}</.link>
            <strong>{value}</strong>
          </li>
        </ol>
        <p :if={ranked == []} class="empty-state">Nobody so far.</p>
      </section>
    </div>
    """
  end

  attr :events, :list, required: true
  attr :filter, :string, required: true

  def journal(assigns) do
    ~H"""
    <section id="world-journal" class="journal" aria-labelledby="journal-heading">
      <h2 id="journal-heading">What just happened</h2>
      <form id="event-filter-form" phx-change="filter_events">
        <.choice
          id="event-type"
          name="type"
          label="Show"
          value={@filter}
          options={[
            {"stories", "Main events"},
            {"reproduction", "Births from parents"},
            {"birth", "New arrivals"},
            {"death", "Deaths"},
            {"mutation", "Changes of mind"},
            {"epoch_change", "Weather"},
            {"migration", "Migrations"},
            {"all", "Everything"}
          ]}
        />
      </form>
      <ol class="journal-list">
        <li :for={event <- Observatory.events(@events, @filter)} class={"event-#{event.type}"}>
          <p>{Stories.event(event)}</p>
          <local-time datetime={DateTime.to_iso8601(event.timestamp)} seconds>
            {Calendar.strftime(event.timestamp, "%H:%M:%S")} UTC
          </local-time>
        </li>
      </ol>
      <p :if={Observatory.events(@events, @filter) == []} class="quiet">
        Nothing of this kind recently. Keep watching.
      </p>
      <p><.link navigate={~p"/chronicle"}>Read the big moments in the chronicle</.link></p>
    </section>
    """
  end

  attr :minds, :list, required: true

  def population(assigns) do
    ~H"""
    <section id="population-analysis" class="population" aria-labelledby="analysis-heading">
      <h2 id="analysis-heading">The shape of the population</h2>
      <div class="histograms">
        <.histogram
          :for={{trait, label} <- [aggression: "Aggression", curiosity: "Curiosity"]}
          title={label}
          colour={"series-#{trait}"}
          buckets={Observatory.histogram(@minds, trait)}
          low="0%"
          high="100%"
        />
        <.histogram
          title="Generations alive"
          colour="series-ink"
          buckets={Observatory.generations(@minds)}
        />
      </div>
    </section>
    """
  end

  attr :title, :string, required: true
  attr :colour, :string, required: true
  attr :buckets, :list, required: true
  attr :low, :string, default: nil
  attr :high, :string, default: nil

  defp histogram(assigns) do
    ~H"""
    <figure class="histogram">
      <figcaption>{@title}</figcaption>
      <div
        class={"bars #{@colour}"}
        role="img"
        aria-label={"#{@title}. " <> Enum.map_join(@buckets, ", ", &"#{&1.label}: #{&1.count}")}
      >
        <div :for={bucket <- @buckets} title={"#{bucket.label}: #{bucket.count} minds"}>
          <span :if={bucket.count > 0} class="bar-value">{bucket.count}</span>
          <span class="bar" style={"height: #{bucket.height}%"}></span>
        </div>
      </div>
      <div class="bar-labels">
        <span :if={@low}>{@low}</span><span :if={@high}>{@high}</span>
        <span :for={bucket <- if(@low, do: [], else: @buckets)}>{bucket.label}</span>
      </div>
    </figure>
    """
  end

  attr :all_time, :map, required: true

  def records(assigns) do
    ~H"""
    <section class="records" aria-labelledby="records-heading">
      <h2 id="records-heading">All-time records</h2>
      <dl>
        <div
          :for={
            {label, record, value} <- [
              {"Longest life", @all_time.oldest, &Observatory.age(&1.age)},
              {"Most kills", @all_time.most_feared, &to_string(&1.kills)},
              {"Most children", @all_time.most_prolific, &to_string(&1.children)}
            ]
          }
          :if={record}
        >
          <dt>{label}</dt>
          <dd>
            <strong>{value.(record)}</strong>
            <.link patch={~p"/?#{[mind: record.id]}"}>{record[:name] || String.slice(record.id, 0, 8)}</.link>
          </dd>
        </div>
        <div>
          <dt>Births</dt><dd><strong>{Observatory.count(@all_time.births)}</strong></dd>
        </div>
        <div>
          <dt>Deaths</dt><dd><strong>{Observatory.count(@all_time.deaths)}</strong></dd>
        </div>
        <div>
          <dt>Changes of mind</dt><dd><strong>{Observatory.count(@all_time.mutations)}</strong></dd>
        </div>
        <div>
          <dt>Highest generation</dt><dd><strong>{@all_time.max_generation}</strong></dd>
        </div>
      </dl>
    </section>
    """
  end

  attr :id, :string, required: true
  attr :mind, :map, default: nil
  attr :names, :map, required: true
  attr :median_life, :integer, default: nil, doc: "seconds"
  attr :watched, :boolean, required: true
  attr :public_controls, :boolean, required: true

  def dossier(assigns) do
    ~H"""
    <div class="dialog-backdrop" id="dossier-dialog" phx-hook="Dialog" data-close-event="close_entity">
      <button
        type="button"
        class="dialog-overlay"
        phx-click="close_entity"
        aria-label="Close"
        tabindex="-1"
      ></button>
      <aside
        id="entity-detail"
        class="dossier"
        role="dialog"
        aria-modal="true"
        aria-labelledby="dossier-title"
        tabindex="-1"
      >
        <button type="button" class="close-button" phx-click="close_entity" aria-label="Close dossier"><.icon name="close" /></button>
        <header class="dossier-head">
          <.mind_figure mind={@mind || %{id: @id, alive: false}} />
          <h2 id="dossier-title">{(@mind && @mind.name) || String.slice(@id, 0, 16)}</h2>
          <p :if={@mind}>
            <.tribe tribe={@mind.tribe} />
            {if @mind.alive, do: Observatory.personality(@mind.traits) <> ", "}generation {@mind.generation}
          </p>
        </header>
        <div class="dossier-actions">
          <button
            type="button"
            class="button"
            phx-click="toggle_watch"
            phx-value-id={@id}
            aria-pressed={to_string(@watched)}
          >{if @watched, do: "Following", else: "Follow"}</button>
          <button
            :if={@mind && @mind.alive && @public_controls}
            type="button"
            class="button"
            phx-click="inject_energy"
            phx-value-id={@id}
          >Feed</button>
          <button
            id="share-mind"
            type="button"
            class="button"
            phx-hook="ShareLink"
            phx-update="ignore"
          >Share link</button>
          <button
            :if={@mind && @mind.alive}
            id={"picture-#{@id}"}
            type="button"
            class="button"
            phx-hook="SpecimenCard"
            data-mind={
              Jason.encode!(%{
                id: @id,
                name: @mind.name,
                tribe: @mind.tribe,
                aggression: @mind.traits.aggression,
                curiosity: @mind.traits.curiosity,
                energy: @mind.energy,
                generation: @mind.generation,
                kind: Observatory.personality(@mind.traits)
              })
            }
          >Save picture</button>
        </div>
        <%= if @mind && @mind.alive do %>
          <.living_mind id={@id} mind={@mind} names={@names} median_life={@median_life} />
        <% else %>
          <div class="obituary">
            <h3>This mind has died</h3>
            <p :if={@mind}>{Stories.obituary(@mind)}</p>
            <p :if={!@mind}>
              Its record is no longer in the ancestry book, which keeps the latest 2,000 lives.
            </p>
          </div>
        <% end %>
        <section :if={@mind}>
          <h3>Family</h3>
          <p :if={@mind.ancestors == []}>
            First of its line, or its parents are no longer in the ancestry book.
          </p>
          <ol :if={@mind.ancestors != []} class="lineage-list">
            <li :for={ancestor <- @mind.ancestors}>
              <.link patch={~p"/?#{[mind: ancestor.id]}"}>{ancestor.name || String.slice(ancestor.id, 0, 8)}</.link>, generation {ancestor.generation}
            </li>
          </ol>
        </section>
        <p><.link navigate={~p"/tree"}>Open the ancestry book</.link></p>
        <p class="fine">ID <code class="dossier-id">{@id}</code></p>
      </aside>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :mind, :map, required: true
  attr :names, :map, required: true
  attr :median_life, :integer, required: true

  defp living_mind(assigns) do
    ~H"""
    <dl class="dossier-stats">
      <div>
        <dt>Energy</dt><dd>{@mind.energy}%</dd>
      </div>
      <div>
        <dt>Age</dt><dd>{Observatory.age(@mind.age)}</dd>
      </div>
      <div>
        <dt>Aggression</dt><dd>{Observatory.percent(@mind.traits.aggression)}%</dd>
      </div>
      <div>
        <dt>Curiosity</dt><dd>{Observatory.percent(@mind.traits.curiosity)}%</dd>
      </div>
      <div>
        <dt>Children</dt><dd>{@mind.children}</dd>
      </div>
      <div>
        <dt>Kills</dt><dd>{@mind.kills}</dd>
      </div>
    </dl>
    <section
      id={"prediction-#{@id}"}
      class="prediction"
      phx-hook="Prediction"
      phx-update="ignore"
      data-id={@id}
      data-name={@mind.name}
    >
      <h3>How much longer will {@mind.name} live?</h3>
      <div class="switch" role="group" aria-label="Your prediction">
        <button type="button" data-guess="short">Under a minute</button>
        <button type="button" data-guess="medium">1 to 3 minutes</button>
        <button type="button" data-guess="long">Longer</button>
      </div>
      <p class="fine" data-prediction-note role="status">
        <span :if={@median_life}>Half of the recent minds died before reaching {Observatory.age(
          @median_life
        )}.</span> Your guesses stay in this browser.
      </p>
    </section>
    <section>
      <h3>How it decides</h3>
      <dl class="temperament">
        <div :for={{situation, reaction} <- Stories.temperament(@mind.traits)}>
          <dt>{situation}</dt><dd>{reaction}</dd>
        </div>
      </dl>
      <details class="heuristic">
        <summary>Show its rules as code</summary>
        <pre tabindex="0">{EvolvingMinds.MutationEngine.generate_behavior(@mind.traits)}</pre>
      </details>
    </section>
    <section>
      <h3>What it remembers</h3>
      <ol class="memory-list">
        <li :for={{type, sender} <- Enum.take(@mind.memories, 12)}>
          {String.capitalize(Stories.memory(type))}
          <.link patch={~p"/?#{[mind: sender]}"}>{@names[sender] || String.slice(sender, 0, 8)}</.link>
        </li>
      </ol>
      <p :if={@mind.memories == []}>It has not met anybody yet.</p>
    </section>
    """
  end
end
