defmodule EvolvingMindsWeb.LabPage do
  @moduledoc """
  The private lab. Static markup without a session, so it can be cached for
  offline use; `assets/js/lab_hook.js` brings it to life through the `data-`
  attributes.
  """
  use EvolvingMindsWeb, :html

  attr :offline, :boolean, default: false

  def page(assigns) do
    ~H"""
    <.site_header current="/lab" />
    <main id="main-content" class="page lab">
      <header class="page-head">
        <h1>Evolution lab</h1>
        <p>
          Your own small world. Choose the conditions, press run, and see who is left. The same seed always tells the same story. Experiments do not change the shared live world.
        </p>
      </header>
      <aside :if={@offline} class="notice offline-context" aria-labelledby="offline-context-heading">
        <h2 id="offline-context-heading">This lab works without a connection</h2>
        <p data-offline-state>
          The shared pond needs a connection. Your experiments and saved library stay available on this device.
        </p>
      </aside>
      <noscript>
        <p class="notice">
          The lab runs inside your browser and needs JavaScript. You can still <a href="/">watch the shared world</a>.
        </p>
      </noscript>
      <p data-lab-startup hidden class="notice" role="status"></p>
      <div id="evolution-lab" inert aria-busy="true">
        <div class="lab-scenarios" role="group" aria-label="Ready-made experiments">
          <button type="button" data-scenario="balanced"><strong>A fair start</strong>
          Mixed tempers, normal weather</button>
          <button type="button" data-scenario="cooperation"><strong>Better together</strong>
          Gentle, curious minds in abundance</button>
          <button type="button" data-scenario="conflict"><strong>All against all</strong>
          Almost everybody is aggressive</button>
          <button type="button" data-scenario="survival"><strong>The long famine</strong>
          Little energy, fast mutation</button>
        </div>
        <div class="lab-layout">
          <section class="lab-stage" aria-labelledby="lab-map-heading">
            <div class="heading-row">
              <h2 id="lab-map-heading">Your population</h2>
              <p>Step <strong data-stat="tick">0</strong></p>
            </div>
            <div class="lab-canvas-wrap">
              <canvas role="img" aria-label="Private experiment trait map"></canvas>
            </div>
            <p data-extinct hidden class="notice">
              Everybody died. Change the conditions and build a new world.
            </p>
            <div class="button-row lab-playback">
              <button
                type="button"
                data-action="play"
                class="button button-primary"
                aria-pressed="false"
              >Run experiment</button>
              <button type="button" data-action="step" class="button">One step</button>
              <label class="speed">Speed <output>2×</output>
              <input name="speed" type="range" min="1" max="10" value="2" /></label>
            </div>
            <dl class="lab-metrics">
              <div>
                <dt>Alive</dt><dd data-stat="population">24</dd>
              </div>
              <div>
                <dt>Energy</dt><dd><span data-stat="energy">100</span>%</dd>
              </div>
              <div>
                <dt>Generation</dt><dd data-stat="generation">1</dd>
              </div>
              <div>
                <dt>Births</dt><dd data-stat="births">24</dd>
              </div>
              <div>
                <dt>Deaths</dt><dd data-stat="deaths">0</dd>
              </div>
            </dl>
            <div class="field lab-inspector">
              <label for="lab-inspect">Look at one mind</label>
              <select id="lab-inspect" data-inspect>
                <option value="">Choose a mind to inspect</option>
              </select>
              <p data-mind-detail class="quiet">Tap a creature in the picture or choose it here.</p>
            </div>
          </section>
          <section class="lab-controls" aria-labelledby="controls-heading">
            <h2 id="controls-heading">Conditions</h2>
            <form id="lab-config-form">
              <fieldset disabled>
                <label>Seed
                <input name="seed" type="text" value="first-light" maxlength="80" autocomplete="off" /></label>
                <label>Starting population <output>24</output>
                <input name="population" type="range" min="2" max="60" step="1" value="24" /></label>
                <label>Aggression <output>50%</output>
                <input name="aggression" type="range" min="0" max="1" step="0.05" value="0.5" /></label>
                <label>Curiosity <output>50%</output>
                <input name="curiosity" type="range" min="0" max="1" step="0.05" value="0.5" /></label>
                <label>Mutation <output>12%</output>
                <input name="mutation" type="range" min="0" max="0.3" step="0.01" value="0.12" /></label>
                <label>Weather
                <select name="epoch">
                  <option value="normal">Normal, 5 energy per step</option>
                  <option value="abundance">Abundance, 3 energy per step</option>
                  <option value="famine">Famine, 8 energy per step</option>
                </select></label>
                <button type="submit" class="button">Build new world</button>
              </fieldset>
            </form>
            <p class="fine">Conditions apply when you build a new world.</p>
          </section>
          <section class="lab-ensemble" aria-labelledby="ensemble-heading" data-ensemble>
            <h2 id="ensemble-heading">Luck or law?</h2>
            <p>
              One run can be a fluke. Repeat these conditions with 40 different seeds and see what usually happens.
            </p>
            <button type="button" class="button" data-ensemble-run>Repeat 40 times</button>
            <div data-ensemble-result hidden>
              <p data-ensemble-summary role="status"></p>
              <figure class="chart">
                <figcaption>
                  <span class="chart-title">Average aggression over 150 steps</span>
                  <span class="legend"><span class="key series-aggression">Middle run</span><span class="key key-band">Middle 80% of runs</span></span>
                </figcaption>
                <div class="plot">
                  <svg data-ensemble-chart viewBox="0 0 600 180" preserveAspectRatio="none" role="img"></svg>
                  <span class="tick tick-top">100%</span><span class="tick tick-middle">50%</span><span class="tick tick-bottom">0%</span>
                </div>
                <div class="time-axis"><span>Step 0</span><span>Step 150</span></div>
              </figure>
            </div>
          </section>
          <div class="lab-sidebar">
            <section aria-labelledby="history-heading">
              <h2 id="history-heading">History of this run</h2>
              <div class="field">
                <label for="history-metric">Measure</label>
                <select id="history-metric" data-history-metric>
                  <option value="population">Population</option>
                  <option value="energy">Mean energy</option>
                  <option value="aggression">Mean aggression</option>
                  <option value="curiosity">Mean curiosity</option>
                  <option value="solari">Solari population</option>
                  <option value="umbra">Umbra population</option>
                </select>
              </div>
              <p data-history-empty class="quiet">Take at least one step to draw a line.</p>
              <svg
                data-history-chart
                viewBox="0 0 100 100"
                preserveAspectRatio="none"
                class="lab-history-chart"
                role="img"
                aria-label="Experiment population history, from zero to sixty minds"
              >
                <polyline
                  data-lab-chart
                  points="0,60"
                  fill="none"
                  stroke-width="2"
                  vector-effect="non-scaling-stroke"
                />
                <line
                  data-history-marker
                  x1="0"
                  x2="0"
                  y1="0"
                  y2="100"
                  stroke-width="1"
                  vector-effect="non-scaling-stroke"
                />
              </svg>
              <p data-history-axis class="fine"></p>
              <div class="field">
                <label for="history-step">Look back at a step</label>
                <input
                  id="history-step"
                  data-history-step
                  type="range"
                  min="0"
                  max="0"
                  value="0"
                  step="1"
                />
              </div>
              <p class="history-selection">
                <span data-history-caption>Step 0: population</span>
                <strong data-history-value>24 minds</strong>
                <button type="button" data-history-follow aria-pressed="true" class="text-button">Following latest</button>
              </p>
              <dl class="lab-metrics">
                <div>
                  <dt>Population</dt><dd data-history-stat="population">24</dd>
                </div>
                <div>
                  <dt>Energy</dt><dd data-history-stat="energy">100%</dd>
                </div>
                <div>
                  <dt>Aggression</dt><dd data-history-stat="aggression">50%</dd>
                </div>
                <div>
                  <dt>Curiosity</dt><dd data-history-stat="curiosity">50%</dd>
                </div>
                <div>
                  <dt><.tribe tribe={:solari} /></dt><dd data-history-stat="solari">0</dd>
                </div>
                <div>
                  <dt><.tribe tribe={:umbra} /></dt><dd data-history-stat="umbra">0</dd>
                </div>
              </dl>
              <p class="fine">
                So far: <span data-stat="cooperations">0</span>
                acts of cooperation, <span data-stat="attacks">0</span>
                attacks, <span data-stat="mutations">0</span> mutations. The last 120 steps are kept.
              </p>
            </section>
            <section aria-labelledby="lab-journal-heading">
              <h2 id="lab-journal-heading">Journal</h2>
              <ol data-lab-events class="lab-events">
                <li>Build a world to begin.</li>
              </ol>
            </section>
          </div>
        </div>
        <details class="lab-missions" data-missions>
          <summary>Three missions to try</summary>
          <p>
            Each mission builds a world and gives you a goal. When you reach it, change the conditions and look for another way.
          </p>
          <div data-mission-list class="mission-list"></div>
          <section data-active-mission hidden class="active-mission" aria-labelledby="mission-title">
            <div class="heading-row">
              <h2 id="mission-title" data-mission-title></h2>
              <button type="button" data-mission-stop class="text-button">Close mission</button>
            </div>
            <div data-mission-targets class="mission-targets"></div>
            <p data-mission-hint class="quiet"></p>
            <p data-mission-result class="mission-result"></p>
            <button type="button" data-mission-choose class="text-button">Choose another mission</button>
          </section>
        </details>
        <section class="lab-library" aria-labelledby="save-heading">
          <h2 id="save-heading">Save and share</h2>
          <p data-lab-notice role="status">Save this world, or import one you exported earlier.</p>
          <div class="field">
            <label for="lab-save-name">Name</label>
            <input id="lab-save-name" data-save-name type="text" maxlength="60" autocomplete="off" />
          </div>
          <div class="button-row">
            <button type="button" data-action="save" class="button button-primary">Save in browser</button>
            <button type="button" data-action="load" class="button">Load latest save</button>
            <button type="button" data-share-conditions class="button">Share conditions</button>
            <label class="button file-button">Import JSON<input
              data-import
              type="file"
              accept="application/json,.json"
              aria-label="Import experiment JSON snapshot"
            /></label>
            <button type="button" data-action="export" class="button">Export JSON</button>
            <button type="button" data-action="export_csv" class="button">Export history CSV</button>
          </div>
          <div data-share-result hidden class="field">
            <label for="lab-share-link">Link to these starting conditions</label>
            <input id="lab-share-link" data-share-link type="url" readonly />
            <p class="fine">
              Whoever opens it starts at step zero. Export JSON to share the world as it is now.
            </p>
          </div>
          <p data-session-status role="status" class="fine">Preparing reload recovery…</p>
          <time data-session-time class="fine"></time>
          <div data-session-problem hidden class="notice">
            <p>
              Download the previous recovery data before resetting it. Your current experiment stays open.
            </p>
            <div class="button-row">
              <button type="button" data-session-action="backup" class="button">Download recovery data</button>
              <button type="button" data-session-action="reset" class="button button-danger">Reset unreadable recovery</button>
            </div>
          </div>
        </section>
        <section class="lab-saved" aria-labelledby="library-heading">
          <div class="heading-row">
            <h2 id="library-heading">Your library</h2>
            <span data-library-count>0/6</span>
          </div>
          <p data-library-empty>
            No saved experiments yet. You can keep six here and compare up to three.
          </p>
          <div data-library-problem hidden class="notice" role="alert">
            <h3>Your saved library cannot be read</h3>
            <p>
              Download the original data before resetting. You can still export the experiment that is open now.
            </p>
            <div class="button-row">
              <button type="button" data-entry-action="backup_raw" class="button">Download original data</button>
              <button type="button" data-entry-action="reset_library" class="button button-danger">Reset unreadable library</button>
            </div>
          </div>
          <button type="button" data-entry-action="undo" data-library-undo hidden class="text-button">Undo last removal</button>
          <div data-library-list class="saved-experiment-list"></div>
          <section
            data-saved-comparison
            hidden
            class="saved-comparison"
            aria-labelledby="saved-comparison-heading"
          >
            <div class="heading-row">
              <h3 id="saved-comparison-heading">Compare saved experiments</h3>
              <button type="button" data-entry-action="clear_compare" class="text-button">Clear selection</button>
            </div>
            <div data-comparison-cards class="saved-comparison-cards"></div>
            <svg
              data-comparison-chart
              class="lab-history-chart"
              viewBox="0 0 100 100"
              preserveAspectRatio="none"
              role="img"
              aria-label="Population history of selected saved experiments"
            ></svg>
            <p data-comparison-axis class="fine"></p>
            <button type="button" data-entry-action="export_compare" class="button">Export comparison CSV</button>
          </section>
          <div class="button-row">
            <button type="button" data-entry-action="export_library" class="button">Export library</button>
            <label class="button file-button">Import library<input
              data-import-library
              type="file"
              accept="application/json,.json"
              aria-label="Import experiment library archive"
            /></label>
          </div>
          <p class="fine">
            Archives up to 2 MB. Importing merges and never overwrites what you saved.
          </p>
        </section>
      </div>
      <section class="offline-tools" aria-labelledby="offline-heading">
        <div class="heading-row">
          <h2 id="offline-heading">Take the lab with you</h2>
          <span data-pwa-mode>Browser edition</span>
        </div>
        <p data-pwa-status role="status">
          Enable offline access while connected. Saved experiments stay in this browser; export a library to transfer them to another device.
        </p>
        <p data-pwa-update-note hidden>
          An update is ready. Save or export your current experiment before reloading.
        </p>
        <div class="button-row">
          <button type="button" data-enable-offline disabled class="button">Enable offline lab</button>
          <button type="button" data-install-app hidden class="button button-primary">Install app</button>
          <button type="button" data-apply-update hidden class="button button-primary">Reload to update</button>
          <a :if={!@offline} href="/offline" class="button">Open offline version</a>
          <button type="button" data-remove-offline hidden class="button">Remove offline files</button>
        </div>
        <p class="fine">
          Browsers may clear stored data. An exported library file is your lasting backup.
        </p>
      </section>
      <section class="lab-method" aria-labelledby="method-heading">
        <h2 id="method-heading">How this model works</h2>
        <p>
          Each step, minds meet and spend energy. Cooperation rewards curiosity, fights drain rivals. Every two steps the most energetic have children with slightly different traits. A world holds up to 60 minds.
        </p>
        <p>
          It is a simplified cousin of the shared pond, with a seeded random generator, so it is a tool for asking questions and not a forecast of the live world.
        </p>
      </section>
    </main>
    <.site_footer />
    """
  end
end
