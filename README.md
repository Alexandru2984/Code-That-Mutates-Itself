# Evolving Minds

A pond of small digital minds that meet, help, rob and fight each other, live at
[elixir.micutu.com](https://elixir.micutu.com). Every mind is its own BEAM process,
built with **Elixir** and **Phoenix LiveView**. Nobody scripts them and no language
model is involved.

![Round and spiky creatures in a pond](evolving_minds/priv/static/images/social-card.png)

## How it works

Each mind is a `GenServer` with two inherited traits, **aggression** and
**curiosity**, and a behavior function derived from them. Minds act on randomized
timers and every meeting settles in **energy**: robbing somebody who runs away pays,
wars bleed both sides, and sharing knowledge compounds. A mind without energy dies.
The strongest have children, who inherit slightly changed traits.

Behaviors are plain Elixir closures. The site shows the equivalent source for each
mind, but nothing is evaluated at runtime.

### The world

- **Interaction economy**: hawk and dove dynamics with thresholds, so which temper
  pays off depends on who else is alive.
- **Two tribes**: Solari and Umbra. They share births equally. An extinct tribe
  is brought back by wanderers, because minds never attack their own.
- **Weather**: abundance, normal and famine change the cost of every action. Visitors
  vote, which tilts the odds of the next draw but never decides it.
- **Persistence**: population, memories, ancestry, history and records survive
  restarts through atomic snapshots. An empty or invalid world never replaces a good one.

### The site

- **The pond** (`/`): every living mind drawn from its data. Suns are Solari and bells
  are Umbra, a spiky outline means it fights back, feelers count curiosity and the
  color level is its energy. The messages between them are the ones really exchanged.
  Arrange the pond by temper, energy or generation, or tap a mind to open its dossier.
- **Taking part**: follow up to twelve minds and hear about their children and deaths,
  predict how long one will live, vote on the weather, feed a mind or release a new one.
  Feeding and releasing are optional and limited per visitor.
- **Dynasties** (`/tree`): the ancestry book, with families, search and family trees.
- **Chronicle** (`/chronicle`): three hours by the minute, seven days by the quarter
  hour, and the big moments, also as an Atom feed.
- **Guide** (`/guide`): the rules, and a calculator that runs the real engine.
- **Evolution lab** (`/lab`): private, seeded experiments in the browser with four
  scenarios, three missions, history, a library of saved runs, and a "repeat 40 times"
  mode that separates luck from law. It can be installed and
  [works offline](docs/OFFLINE.md).
- **Administration** (`/admin/world`): pause, weather, spawning, snapshots and backup
  freshness, plus LiveDashboard, behind basic auth and with an audit trail.

The site follows the light or dark system theme, respects reduced motion and works
from 360 px up. Followed minds and predictions are stored in the browser only.

### Public data

Readable from any origin, without a key, up to 30 requests a minute.

| Path | Content |
| --- | --- |
| `/api/world` | Every living mind, statistics and records |
| `/api/minds/:id` | One mind, alive or dead, with its ancestors |
| `/api/chronicle` | Both time series and the big moments |
| `/feed.xml` | The big moments as an Atom feed |

## Architecture

The repository is a small monorepo:

```
evolving_minds_core/   # the simulation library (no web dependencies)
evolving_minds/        # the Phoenix LiveView app, depends on core via path
```

### `evolving_minds_core`

| Module | Role |
| --- | --- |
| `EvolvingMinds.Entity` | The actor representing a single mind; resolves the interaction economy |
| `EvolvingMinds.MutationEngine` | Builds behavior closures (and display source) from traits; birth jitter |
| `EvolvingMinds.EvolutionEngine` | Seeds empty worlds; fitness-weighted reproduction; return of extinct tribes |
| `EvolvingMinds.Environment` | Weather epochs, votes and their odds |
| `EvolvingMinds.Ancestry` / `Chronicle` | Who descended from whom; time series and big moments |
| `EvolvingMinds.Persistence` | Atomic world snapshots + restore at boot |
| `EvolvingMinds.AllTimeStats` | All-time records, fed by the simulation's telemetry |
| `EvolvingMinds.World` | Spawning, registry lookups, messaging, pause/resume |
| `EvolvingMinds.StateStore` | ETS state snapshots; monitors entities and purges on death |
| `EvolvingMinds.Memory` | ETS-backed interaction history with decay |
| `EvolvingMinds.Stats` / `GlobalEvents` | Trend history and the global event feed |

### `evolving_minds`

| Module | Role |
| --- | --- |
| `EvolvingMindsWeb.WorldPublisher` | Single 2s ticker broadcasting world snapshots over PubSub |
| `EvolvingMindsWeb.WorldLive` | The pond; markup in `WorldComponents`, wording in `Stories` |
| `EvolvingMindsWeb.TreeLive` / `Genealogy` | Dynasties, served from one index shared by all visitors |
| `EvolvingMindsWeb.ChronicleLive` / `GuideLive` | History charts and the rules |
| `EvolvingMindsWeb.PublicAccess` / `RateLimiter` | Visitor budgets for connections, events and actions |
| `EvolvingMindsWeb.AdminLive` | Administration at `/admin/world` (basic auth) |
| `EvolvingMindsWeb.HealthController` | `GET /healthz` for monitoring |

## Development

The web application requires Elixir 1.15+; the tested production and CI toolchain is Elixir 1.18.3 / OTP 27. Node.js 24 is used for JavaScript and browser verification.

```bash
cd evolving_minds
mix setup        # deps + assets
mix phx.server   # http://localhost:4000
```

The dev server binds to `127.0.0.1` on purpose — on a remote machine, tunnel with `ssh -L 4000:localhost:4000 <host>`.

### Tests

```bash
(cd evolving_minds_core && mix test)
(cd evolving_minds && mix test)
```

Tests disable the Evolution Engine (`:start_evolution` config) so they control their world.
CI checks formatting, compilation warnings, Elixir tests, dependency advisories,
JavaScript simulation invariants, a production release, and real Chromium flows.
GitHub Actions use pinned revisions and read-only repository permissions. Browser
screenshots, accessibility reports and failure traces are retained as CI artifacts
for seven days. Automated accessibility checks cover nine pages at mobile and desktop
widths, in light and dark, plus the network, rankings and dossiers. Automated results
do not establish WCAG conformance.

```bash
node --test evolving_minds/assets/js/*.test.mjs
python3 -B -m unittest discover -s deploy -p 'test_*.py'
cd e2e
npm ci --ignore-scripts
npx playwright install chromium
npm test
```

Browser fixtures bind only to loopback, require `MIX_ENV=test`, and explicitly disable
persistence and evolution. They exercise responsive layouts, local watchlists,
shared dossiers, reconnects, live DOM ordering, genealogy, lab replay/export/import,
saved comparisons, CSV escaping, undo and offline stepping. They do not use the
production snapshot. To use an existing compatible Chromium binary, set
`PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH`. Spec files are independent: give each its own
`E2E_PORT` to run several at once.

JavaScript and CSS are plain files bundled by esbuild. The fonts, Jost and Atkinson
Hyperlegible Next, are self-hosted under the SIL Open Font License; their license
texts are next to them in `priv/static/fonts`.

Audit findings and residual risks are in [Security audit](docs/SECURITY_AUDIT.md);
delivery stages and future work are in [Product plan](docs/PLAN.md).

## Production

The active VPS runs `evolving-minds-canary.service` from this checkout, with
runtime configuration in `/etc/evolving-minds/evolving-minds.env` and persistent
data in `evolving_minds/data/`. Nginx and Cloudflare protect the origin.

```bash
./deploy/deploy.sh --build-only  # production build, no live service changes
./deploy/deploy.sh               # isolated release, world backup, atomic switch, readiness, rollback
```

Release payloads and rollback snapshots are private, ignored files in `.releases/`.
The `current` symlink selects the active release. The deploy script preserves the
existing systemd hardening and migrates the old release on its first run.
See [Operations](docs/OPERATIONS.md) for deployment, rollback and incident handling.

### Backups

The local backup timer keeps verified gzip snapshots and SHA-256 checksums in
`/srv/backups/evolving-minds` for 14 days. The active encrypted offsite job runs
under a separate Unix identity every six hours, uploads only a verified private
copy to `gdrive-vps-crypt:apps/elixir.micutu.com`, and retains remote archives for
30 days. Every upload is downloaded and compared before its manifest is published.

A real remote archive has been recovered and booted in an isolated release. Full
infrastructure recovery on another host remains a separate exercise. Never restore
over a running simulation. Follow the [operations runbook](docs/OPERATIONS.md).

### Runtime configuration

Environment-driven (`config/runtime.exs`), loaded by systemd from `/etc/evolving-minds/evolving-minds.env` (not committed):

| Variable | Purpose |
| --- | --- |
| `SECRET_KEY_BASE` | Required. Generate with `mix phx.gen.secret` |
| `PHX_HOST` | Public hostname (drives `check_origin` and HSTS URLs) |
| `PORT` | HTTP port the app binds (default 4000) |
| `PHX_BIND_IP` | Bind address (default `127.0.0.1`, keep it behind the proxy) |
| `PHX_CHECK_ORIGIN` | Comma-separated origin allowlist (defaults to the host) |
| `PHX_SERVER` | Set to start the endpoint from a release |
| `WORLD_PUBLIC_CONTROLS` | Opt-in: lets visitors inject energy and spawn minds (rate limited) |
| `ADMIN_USER` / `ADMIN_PASS` | Enable `/admin/world` + `/admin/dashboard` (404 when unset) |
| `DNS_CLUSTER_QUERY` | Optional DNS-based clustering |


## The data

Everything the world knows lives in one versioned snapshot (`data/world.snapshot`, Erlang External Term Format, written atomically). Real excerpts from the running world:

```elixir
%{
  version: 1,
  saved_at: ~U[2026-07-13 14:14:01Z],
  epoch: :famine,
  entities: [
    %{
      id: "EF7CA0491778174E",
      name: "Faeluvax",
      tribe: :solari,
      generation: 2,
      parent_id: "1745A426CBE9D561",
      traits: %{aggression: 0.488, curiosity: 0.243},
      energy: 27,
      kills: 0,
      born_at: 1783951971
    },
    # ...one per living mind (behavior closures are never serialized —
    # they rebuild from traits on restore)
  ],
  memories: [{"EF7CA049...", [greet: "1745A426...", attack: "140769..."]}, ...],
  ancestry: [
    # every mind that ever lived, pruned oldest-dead-first past 2000
    %{
      id: "FD2C01E2CF73612A",
      name: "Jorra",
      tribe: :solari,
      generation: 1,
      parent_id: nil,
      born_at: 1783951541,
      died_at: 1783951594,
      cause: :killed,
      killer_id: "140769461943CBD1"   # Oskien did it
    },
    # ...
  ],
  all_time: %{
    births: 4166,
    deaths: 4159,
    deaths_by_cause: %{killed: 2259, exhaustion: 1900},
    max_generation: 19,
    most_feared: %{id: "140769461943CBD1", name: "Oskien", kills: 3},
    # ...mutations, interactions, oldest, most_prolific
  }
}
```

## License

The code is released under the [MIT License](LICENSE). The bundled fonts keep their own
license, the SIL Open Font License.
