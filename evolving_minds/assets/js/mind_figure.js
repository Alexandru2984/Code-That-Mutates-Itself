import {creatureSvg} from './creature.mjs'

// <mind-figure>: a mind's portrait. The shadow root keeps LiveView patches
// and the drawing out of each other's way.
class MindFigure extends HTMLElement {
  static observedAttributes = ['seed', 'tribe', 'aggression', 'curiosity', 'energy', 'alive']
  connectedCallback() { this.attachShadowOnce(); this.draw() }
  attributeChangedCallback(_name, before, after) { if (this.shadowRoot && before !== after) this.schedule() }
  attachShadowOnce() { if (!this.shadowRoot) this.attachShadow({mode: 'open'}) }
  schedule() { if (!this.pending) { this.pending = true; queueMicrotask(() => { this.pending = false; this.draw() }) } }
  draw() {
    const read = name => this.getAttribute(name)
    this.shadowRoot.innerHTML = creatureSvg({seed: read('seed') ?? '', tribe: read('tribe'), aggression: read('aggression') ?? 0.5, curiosity: read('curiosity') ?? 0.5, energy: Number(read('energy') ?? 100), alive: read('alive') !== 'false'})
  }
}

// <local-time datetime="…">: server text is UTC; visitors see their own clock.
class LocalTime extends HTMLElement {
  static observedAttributes = ['datetime']
  connectedCallback() { if (!this.shadowRoot) this.attachShadow({mode: 'open'}); this.draw() }
  attributeChangedCallback() { if (this.shadowRoot) this.draw() }
  draw() {
    const date = new Date(this.getAttribute('datetime'))
    if (isNaN(date)) { this.shadowRoot.innerHTML = '<slot></slot>'; return }
    const today = date.toDateString() === new Date().toDateString()
    this.shadowRoot.textContent = date.toLocaleString([], {hour: '2-digit', minute: '2-digit', ...(this.hasAttribute('seconds') ? {second: '2-digit'} : {}), ...(today ? {} : {day: 'numeric', month: 'short'})})
    this.title = date.toLocaleString()
  }
}

if (!customElements.get('mind-figure')) customElements.define('mind-figure', MindFigure)
if (!customElements.get('local-time')) customElements.define('local-time', LocalTime)
