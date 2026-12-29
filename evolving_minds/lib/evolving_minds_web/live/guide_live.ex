defmodule EvolvingMindsWeb.GuideLive do
  @moduledoc "Explains the simulation. The encounter table is computed by the engine itself."
  use EvolvingMindsWeb, :live_view

  alias EvolvingMinds.{Entity, Environment, MutationEngine}
  alias EvolvingMindsWeb.Observatory

  @default %{"type" => "greet", "aggression" => "30", "curiosity" => "70"}

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(page_title: "How the simulation works") |> meet(@default)}
  end

  @impl true
  def handle_event("meet", %{"meeting" => params}, socket) when is_map(params),
    do: {:noreply, meet(socket, params)}

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp meet(socket, params) do
    type = Observatory.allowed(params["type"], ~w(greet attack), "greet")
    traits = %{aggression: share(params["aggression"]), curiosity: share(params["curiosity"])}

    assign(socket,
      type: type,
      traits: traits,
      outcomes: outcomes(String.to_existing_atom(type), traits)
    )
  end

  defp share(value) do
    case is_binary(value) && Integer.parse(value) do
      {number, _} -> number |> max(0) |> min(100) |> Kernel./(100)
      _ -> 0.5
    end
  end

  # A behavior may answer a greeting in two ways, each half of the time.
  # Sampling the engine's own function finds both without copying its rules.
  defp outcomes(type, traits) do
    behavior = MutationEngine.compile_behavior(traits)

    1..40
    |> Enum.map(fn _ -> behavior.({type, "visitor"}) end)
    |> Enum.uniq()
    |> Enum.map(fn {action, _} = response ->
      {receiver, sender} = Entity.resolve_interaction(type, response)
      %{action: action, receiver: receiver, sender: sender}
    end)
    |> Enum.sort_by(& &1.action)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.site_header current="/guide" />
    <main id="main-content" class="page prose">
      <header class="page-head">
        <h1>How it works</h1>
        <p>
          Evolving Minds is an artificial-life simulation. Up to {EvolvingMinds.EvolutionEngine.max_population()} small programs, the minds, share one world. Each follows a few rules set by two numbers it was born with. Everything else you see comes from those rules meeting each other.
        </p>
      </header>

      <section aria-labelledby="reading-heading">
        <h2 id="reading-heading">How to read a mind</h2>
        <div class="anatomy">
          <figure :for={{mind, title, text} <- examples()}>
            <.mind_figure mind={mind} />
            <figcaption><strong>{title}</strong> {text}</figcaption>
          </figure>
        </div>
      </section>

      <section aria-labelledby="life-heading">
        <h2 id="life-heading">A life</h2>
        <p>
          Every two to five seconds a mind acts: it picks somebody at random and greets or attacks them. Acting costs energy, {Environment.act_cost(
            :abundance
          )} in abundance, {Environment.act_cost(:normal)} in normal weather and {Environment.act_cost(
            :famine
          )} in famine. A mind with no energy left dies, so it has to earn some from others.
        </p>
        <p>
          Members of the same tribe always greet each other. Towards the other tribe, aggression is the chance of attacking. Now and then a mind changes a little by itself.
        </p>
        <p>
          While there is room, the strongest have children: the more energy, the better the odds. Both tribes get an equal share of the births. A child inherits its parent's two numbers with small random changes. If a tribe dies out, a few of its kind eventually wander back in.
        </p>
      </section>

      <section aria-labelledby="meeting-heading">
        <h2 id="meeting-heading">Try a meeting</h2>
        <p>
          Set up somebody and see what happens when a visitor arrives. The numbers come from the same code that runs the pond.
        </p>
        <form id="meeting" class="meeting" phx-change="meet">
          <.choice
            id="meeting-type"
            name="meeting[type]"
            label="The visitor"
            value={@type}
            options={[{"greet", "greets"}, {"attack", "attacks"}]}
          />
          <div class="field">
            <label for="meeting-aggression">Its aggression, {Observatory.percent(@traits.aggression)}%</label>
            <input
              id="meeting-aggression"
              name="meeting[aggression]"
              type="range"
              phx-debounce="80"
              min="0"
              max="100"
              value={Observatory.percent(@traits.aggression)}
            />
          </div>
          <div class="field">
            <label for="meeting-curiosity">Its curiosity, {Observatory.percent(@traits.curiosity)}%</label>
            <input
              id="meeting-curiosity"
              name="meeting[curiosity]"
              type="range"
              phx-debounce="80"
              min="0"
              max="100"
              value={Observatory.percent(@traits.curiosity)}
            />
          </div>
        </form>
        <div class="meeting-result" aria-live="polite">
          <.mind_figure mind={%{id: "guide", tribe: :solari, traits: @traits, energy: 80}} />
          <ul id="outcomes">
            <li :for={outcome <- @outcomes}>
              <strong>{if length(@outcomes) > 1, do: "Half of the time it", else: "It always"} {verb(
                outcome.action
              )}.</strong>
              It gets {signed(outcome.receiver)} energy, the visitor {signed(outcome.sender)}.
            </li>
          </ul>
        </div>
        <p>
          This is why no temper wins forever. Robbing somebody who runs away pays, so attackers do well among the gentle. But once everybody fights back, both sides lose and kindness pays again.
        </p>
      </section>

      <section aria-labelledby="you-heading">
        <h2 id="you-heading">What you can do</h2>
        <ul>
          <li>
            <strong>Follow</strong>
            up to twelve minds. You get a message when one of them has a child or dies.
          </li>
          <li>
            <strong>Predict</strong>
            how long a mind has left. The site tells you later whether you were right.
          </li>
          <li>
            <strong>Vote</strong>
            on the next weather. It changes about once a minute, and votes tilt the odds.
          </li>
          <li>
            <strong>Feed</strong>
            a mind 20 energy, or <strong>release</strong>
            a new one. Both are limited, so nobody can take over the world.
          </li>
          <li>
            <strong>Experiment</strong>
            in the <a href="/lab">lab</a>, a private world in your browser that also works offline.
          </li>
        </ul>
        <p>
          The minds you follow and your predictions are stored in your browser only. There are no accounts.
        </p>
      </section>

      <section aria-labelledby="data-heading">
        <h2 id="data-heading">Use the data</h2>
        <p>Everything is public and readable from other websites, up to 30 requests a minute.</p>
        <dl class="endpoints">
          <div>
            <dt><a href="/api/world"><code>/api/world</code></a></dt><dd>
              The living world: every mind, statistics and records.
            </dd>
          </div>
          <div>
            <dt><code>/api/minds/:id</code></dt><dd>One mind, alive or dead, with its ancestors.</dd>
          </div>
          <div>
            <dt><a href="/api/chronicle"><code>/api/chronicle</code></a></dt><dd>
              Three hours by the minute, seven days by the quarter hour, and the big moments.
            </dd>
          </div>
          <div>
            <dt><a href="/feed.xml"><code>/feed.xml</code></a></dt><dd>
              The big moments as an Atom feed.
            </dd>
          </div>
        </dl>
      </section>

      <section aria-labelledby="made-heading">
        <h2 id="made-heading">How it is made</h2>
        <p>
          Each mind is a separate Elixir process with its own state and timer. The pages are drawn by Phoenix LiveView, and the pond by a small canvas program in your browser. No language model takes part in the simulation.
        </p>
      </section>
    </main>
    <.site_footer />
    """
  end

  defp examples do
    look = fn id, tribe, aggression, curiosity, energy ->
      %{
        id: id,
        tribe: tribe,
        traits: %{aggression: aggression, curiosity: curiosity},
        energy: energy
      }
    end

    [
      {look.("sun", :solari, 0.2, 0.4, 100), "Body.", "Suns are Solari, bells are Umbra."},
      {look.("spike", :solari, 0.9, 0.4, 100), "Outline.",
       "Round minds run when attacked. Spiky ones fight back."},
      {look.("feel", :umbra, 0.2, 1.0, 100), "Feelers and eyes.",
       "More feelers and bigger eyes mean more curiosity."},
      {look.("low", :umbra, 0.2, 0.4, 20), "Colour level.",
       "The colour drains with energy. Heavy eyelids mean it is close to death."}
    ]
  end

  defp verb(:greet), do: "greets back"
  defp verb(:share_knowledge), do: "shares what it knows"
  defp verb(:attack), do: "attacks"
  defp verb(:flee), do: "runs away"
  defp verb(:ignore), do: "ignores the visitor"

  defp signed(0), do: "no"
  defp signed(number) when number > 0, do: "+#{number}"
  defp signed(number), do: "−#{abs(number)}"
end
