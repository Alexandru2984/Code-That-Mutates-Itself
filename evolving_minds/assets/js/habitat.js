// The pond: every living mind drawn on one canvas, with the messages they
// really exchange. Positions are only a way to look at the world; the engine
// has no space. The list of minds below the pond is the accessible twin.
import {compileCreature, drawCreature, randomFrom, readColors} from './creature.mjs'

const TICK = 2000
const FLIGHT = 700
const PLANT_HEIGHT = {famine: 0.3, normal: 0.7, abundance: 1.15}
const AXES = {
  temper: ['calm', 'fierce', 'curious', 'dull'],
  energy: ['exhausted', 'full of energy'],
  generation: ['oldest lines', 'newest generation']
}
const clamp = (value, low, high) => Math.max(low, Math.min(high, value))

export const Habitat = {
  mounted() {
    this.canvas = this.el.querySelector('canvas')
    this.context = this.canvas.getContext('2d')
    if (!this.context) return
    this.minds = new Map(); this.messages = []; this.mode = 'roam'; this.hovered = null
    this.epoch = 'normal'; this.growth = PLANT_HEIGHT.normal; this.last = performance.now(); this.onScreen = true
    this.still = matchMedia('(prefers-reduced-motion: reduce)')
    this.dark = matchMedia('(prefers-color-scheme: dark)')
    this.abort = new AbortController()
    const on = (target, type, handler) => target.addEventListener(type, handler, {signal: this.abort.signal})

    this.handleEvent('habitat', data => this.receive(data))
    on(this.dark, 'change', () => { this.colors = readColors(this.el); this.wake() })
    on(this.still, 'change', () => this.wake())
    on(document, 'visibilitychange', () => this.wake())
    on(this.canvas, 'pointermove', event => this.hover(this.nearest(event)))
    on(this.canvas, 'pointerleave', () => this.hover(null))
    on(this.canvas, 'click', event => {
      const mind = this.nearest(event)
      if (mind) this.pushEvent('select_entity', {id: mind.id})
    })
    for (const button of this.buttons()) on(button, 'click', () => this.arrange(button.dataset.arrange))

    this.resize = new ResizeObserver(() => { this.measure(); this.wake() })
    this.resize.observe(this.el.parentElement)
    this.seen = new IntersectionObserver(([entry]) => { this.onScreen = entry.isIntersecting; this.wake() })
    this.seen.observe(this.el)
    this.colors = readColors(this.el)
    this.measure(); this.wake()
  },

  buttons() { return this.el.parentElement.querySelectorAll('[data-arrange]') },

  destroyed() { this.abort?.abort(); this.resize?.disconnect(); this.seen?.disconnect(); cancelAnimationFrame(this.frame) },

  // `fresh` describes minds that are new or whose traits changed; `minds`
  // lists everybody alive with their current energy.
  receive({epoch, minds, fresh, encounters, followed}) {
    this.epoch = epoch
    this.followed = new Set(followed)
    const now = performance.now(), first = this.minds.size === 0
    for (const [id, name, tribe, aggression, curiosity, generation] of fresh) {
      const known = this.minds.get(id), traits = {seed: id, tribe, aggression, curiosity}
      if (known) Object.assign(known, {aggression, curiosity, creature: compileCreature(traits)})
      else this.minds.set(id, {...this.place(id), id, name, tribe, aggression, curiosity, generation, creature: compileCreature(traits), energy: 100, shown: 100, born: first ? -Infinity : now, spread: randomFrom(id)()})
    }
    const alive = new Map(minds)
    for (const mind of this.minds.values()) {
      if (alive.has(mind.id)) mind.energy = alive.get(mind.id)
      else mind.died ??= now
    }
    const spacing = TICK * 0.7 / Math.max(encounters.length, 1)
    encounters.forEach(([from, to, type, response], i) => this.messages.push({from, to, type, response, at: now + i * spacing}))
    this.messages = this.messages.slice(-80)
    this.aim(); this.canvas.setAttribute('aria-label', `Live drawing of ${minds.length} minds in the pond. The same minds are listed below.`)
    if (this.still.matches) this.wake()
  },

  measure() {
    const section = this.el.parentElement, box = section.getBoundingClientRect()
    const ratio = Math.min(devicePixelRatio || 1, 2)
    this.width = box.width; this.height = box.height
    this.canvas.width = Math.round(box.width * ratio); this.canvas.height = Math.round(box.height * ratio)
    this.context.setTransform(ratio, 0, 0, ratio, 0, 0)
    // Minds keep away from text and buttons. The first quiet element is the headline.
    this.quiet = [...section.querySelectorAll('[data-quiet]')].map(el => el.getBoundingClientRect()).map(rect => ({left: rect.left - box.left, right: rect.right - box.left, top: rect.top - box.top, bottom: rect.bottom - box.top}))
    const [headline, ...others] = this.quiet, wide = headline.right < box.width * 0.6
    this.area = wide
      ? {left: headline.right + 24, right: box.width, top: 70, bottom: box.height - 84}
      : {left: 0, right: box.width, top: headline.bottom, bottom: Math.min(...others.map(rect => rect.top)) - 8}
    this.size = clamp(Math.sqrt((this.area.right - this.area.left) * (this.area.bottom - this.area.top) / Math.max(this.minds?.size || 24, 12)) * 0.26, 15, 38)
    this.plants = this.plantBeds(); this.aim()
  },

  plantBeds() {
    const random = randomFrom('pond'), count = clamp(Math.round(this.width / 110), 4, 16)
    return Array.from({length: count}, (_, i) => ({x: (i + 0.2 + random() * 0.6) * this.width / count, height: 60 + random() * 90, sway: random() * 6, leaves: 3 + Math.floor(random() * 3), round: random() > 0.5}))
  },

  place(seed) {
    const random = randomFrom(`${seed}${this.minds.size}`), {x, y} = this.anywhere(random)
    return {x, y, vx: 0, vy: 0, goal: {x, y}, until: 0}
  },

  anywhere(random = Math.random) {
    const edge = this.size * 1.7
    for (let attempt = 0; attempt < 12; attempt++) {
      const x = edge + random() * (this.width - edge * 2), top = this.area.left ? 0 : this.area.top, y = top + edge + random() * Math.max(this.area.bottom - top - edge * 2, 1)
      if (!this.inQuiet(x, y)) return {x, y}
    }
    return {x: (this.area.left + this.area.right) / 2, y: (this.area.top + this.area.bottom) / 2}
  },

  inQuiet(x, y, margin = this.size * 1.4) {
    return this.quiet.find(rect => x > rect.left - margin && x < rect.right + margin && y > rect.top - margin && y < rect.bottom + margin)
  },

  arrange(mode) {
    this.mode = mode
    for (const button of this.buttons()) button.setAttribute('aria-pressed', String(button.dataset.arrange === mode))
    this.aim(); this.wake()
  },

  // Sorted views map a measurement to a position; roaming picks new goals as minds arrive.
  aim() {
    if (!this.minds || this.mode === 'roam') return
    const edge = this.size * 1.9, {left, right, top, bottom} = this.area
    const x = share => left + edge + share * (right - left - edge * 2), y = share => top + edge + share * (bottom - top - edge * 2 - 18)
    const generations = [...this.minds.values()].map(mind => mind.generation), low = Math.min(...generations), span = Math.max(Math.max(...generations) - low, 1)
    for (const mind of this.minds.values()) {
      if (this.mode === 'temper') mind.goal = {x: x(mind.aggression), y: y(1 - mind.curiosity)}
      if (this.mode === 'energy') mind.goal = {x: x(mind.energy / 100), y: y(0.1 + mind.spread * 0.8)}
      if (this.mode === 'generation') mind.goal = {x: x((mind.generation - low) / span), y: y(0.1 + mind.spread * 0.8)}
    }
  },

  nearest(event) {
    const box = this.canvas.getBoundingClientRect(), x = event.clientX - box.left, y = event.clientY - box.top
    let best = null, distance = Math.max(this.size * 1.3, 26)
    for (const mind of this.minds.values()) {
      const away = Math.hypot(mind.x - x, mind.y - y)
      if (away < distance && !mind.died) { best = mind; distance = away }
    }
    return best
  },

  hover(mind) { this.hovered = mind; this.canvas.style.cursor = mind ? 'pointer' : ''; if (this.still.matches) this.wake() },

  wake() {
    cancelAnimationFrame(this.frame)
    if (!this.onScreen || document.hidden) return
    if (this.still.matches) {
      for (const mind of this.minds.values()) { if (mind.died) this.minds.delete(mind.id); else if (this.mode !== 'roam') Object.assign(mind, mind.goal); mind.shown = mind.energy; mind.born = -Infinity }
      this.growth = PLANT_HEIGHT[this.epoch]; this.messages = []; this.draw(performance.now()); return
    }
    this.last = performance.now()
    const loop = time => { this.move(time); this.draw(time); this.frame = requestAnimationFrame(loop) }
    this.frame = requestAnimationFrame(loop)
  },

  move(time) {
    const step = Math.min((time - this.last) / 1000, 0.05), crowd = [...this.minds.values()]
    this.last = time
    this.growth += ((PLANT_HEIGHT[this.epoch] ?? 0.7) - this.growth) * step * 0.8
    for (const mind of crowd) {
      if (mind.died && time - mind.died > 1800) { this.minds.delete(mind.id); continue }
      if (mind.died) { mind.y -= step * 14; continue }
      mind.shown += (mind.energy - mind.shown) * Math.min(step * 4, 1)
      if (this.mode === 'roam' && (time > mind.until || Math.hypot(mind.goal.x - mind.x, mind.goal.y - mind.y) < 14)) {
        mind.goal = this.anywhere(); mind.until = time + 6000 + Math.random() * 9000
      }
      const dx = mind.goal.x - mind.x, dy = mind.goal.y - mind.y, away = Math.hypot(dx, dy) || 1
      // Tired minds drift, energetic ones swim.
      const pace = this.mode === 'roam' ? 10 + mind.energy * 0.22 : Math.min(away * 2.4, 320)
      let ax = dx / away * pace, ay = dy / away * pace
      for (const other of crowd) {
        if (other === mind || other.died) continue
        const ox = mind.x - other.x, oy = mind.y - other.y, gap = Math.hypot(ox, oy) || 0.01, room = this.size * 2.15
        if (gap < room) { const push = (room - gap) * 3.2; ax += ox / gap * push; ay += oy / gap * push }
      }
      if (mind.startled > time) { ax += mind.fleeX * 190; ay += mind.fleeY * 190 }
      const text = this.inQuiet(mind.x, mind.y, this.size * 0.9)
      if (text) {
        const sideways = this.area.left > 0 && text === this.quiet[0]
        if (sideways) ax += 90; else ay += mind.y > (text.top + text.bottom) / 2 ? 90 : -90
      }
      const ease = Math.min(step * 3.5, 1)
      mind.vx += (ax - mind.vx) * ease; mind.vy += (ay - mind.vy) * ease
      mind.x = clamp(mind.x + mind.vx * step, this.size * 1.2, this.width - this.size * 1.2)
      mind.y = clamp(mind.y + mind.vy * step, Math.max(this.area.left ? 0 : this.area.top, 0) + this.size * 1.5, this.area.bottom - this.size * 0.9)
    }
    this.messages = this.messages.filter(message => this.deliver(message, time))
  },

  // A message flies to its receiver, who answers the way the engine recorded.
  deliver(message, time) {
    const from = this.minds.get(message.from), to = this.minds.get(message.to)
    if (!from || !to || time > message.at + FLIGHT * 2) return false
    if (time > message.at + FLIGHT && !message.landed) {
      message.landed = true
      if (message.type === 'attack') to.shaken = time + 350
      if (message.response === 'attack') from.shaken = time + FLIGHT + 350
      if (message.response === 'flee') {
        const away = Math.hypot(to.x - from.x, to.y - from.y) || 1
        to.startled = time + 450; to.fleeX = (to.x - from.x) / away; to.fleeY = (to.y - from.y) / away
      }
    }
    return true
  },

  draw(time) {
    const {context, colors} = this
    context.clearRect(0, 0, this.width, this.height)
    this.drawPlants(time)
    if (this.mode !== 'roam') this.drawAxes()
    for (const mind of [...this.minds.values()].sort((a, b) => a.y - b.y)) this.drawMind(mind, time)
    for (const message of this.messages) this.drawMessage(message, time)
    const named = new Set([this.hovered, ...[...this.minds.values()].filter(mind => this.followed?.has(mind.id))])
    context.font = '600 15px Jost, sans-serif'; context.textAlign = 'center'; context.fillStyle = colors['pond-ink']
    for (const mind of named) if (mind && !mind.died) context.fillText(mind === this.hovered ? `${mind.name}, ${Math.round(mind.energy)}%` : mind.name, clamp(mind.x, 50, this.width - 50), mind.y + this.size * 1.25 + 14)
  },

  drawMind(mind, time) {
    const age = clamp((time - mind.born) / 500, 0, 1), scale = age === 1 ? 1 : 1.12 - Math.pow(1 - age, 2) * 1.12
    const shake = mind.shaken > time ? Math.sin(time / 18) * 3 : 0, bob = this.still.matches ? 0 : Math.sin(time / 620 + mind.spread * 9) * 2
    const looking = this.hovered && this.hovered !== mind ? [this.hovered.x - mind.x, this.hovered.y - mind.y] : [mind.vx, mind.vy]
    const length = Math.hypot(...looking) || 1
    this.context.globalAlpha = mind.died ? clamp(1 - (time - mind.died) / 1800, 0, 1) : 1
    drawCreature(this.context, mind.creature, {x: mind.x + shake, y: mind.y + bob, size: this.size * Math.max(scale, 0.01) * (mind === this.hovered ? 1.15 : 1), energy: mind.died ? 0 : mind.shown, colors: this.colors, look: [looking[0] / length, looking[1] / length], blink: mind.died || (!this.still.matches && (time / 1000 + mind.spread * 40) % 4.6 < 0.13), tilt: clamp(mind.vx / 420, -0.22, 0.22)})
    this.context.globalAlpha = 1
  },

  drawMessage(message, time) {
    const from = this.minds.get(message.from), to = this.minds.get(message.to), since = time - message.at
    if (!from || !to || since < 0) return
    const reply = since > FLIGHT, kind = reply ? message.response : message.type
    if (reply && !['greet', 'share_knowledge', 'attack'].includes(kind)) return
    const [a, b] = reply ? [to, from] : [from, to], part = clamp((since % FLIGHT) / FLIGHT, 0, 1), eased = part * part * (3 - 2 * part)
    const x = a.x + (b.x - a.x) * eased, y = a.y + (b.y - a.y) * eased - Math.sin(part * Math.PI) * 26
    messageGlyph(this.context, kind, x, y, this.colors)
  },

  drawPlants(time) {
    const {context} = this, floor = this.height
    context.fillStyle = context.strokeStyle = this.colors['pond-ink']; context.globalAlpha = 0.13; context.lineWidth = 5; context.lineCap = 'round'
    for (const plant of this.plants) {
      const height = plant.height * this.growth, lean = this.still.matches ? 0 : Math.sin(time / 1900 + plant.sway) * 7
      context.beginPath(); context.moveTo(plant.x, floor); context.quadraticCurveTo(plant.x, floor - height / 2, plant.x + lean, floor - height); context.stroke()
      for (let i = 1; i <= plant.leaves; i++) {
        const up = i / plant.leaves, x = plant.x + lean * up * up, y = floor - height * up, reach = 17 * (1.25 - up * 0.5) * Math.min(this.growth + 0.2, 1)
        for (const side of i === plant.leaves ? [0] : [-1, 1]) {
          context.beginPath(); context.ellipse(x + side * reach, y - (side ? 4 : reach * 0.7), plant.round ? reach * 0.8 : reach, plant.round ? reach * 0.8 : reach * 0.42, side ? side * -0.5 : Math.PI / 2, 0, Math.PI * 2); context.fill()
        }
      }
    }
    context.globalAlpha = 1
  },

  drawAxes() {
    const {context} = this, {left, right, top, bottom} = this.area, [low, high, up, down] = AXES[this.mode], edge = 18
    context.fillStyle = context.strokeStyle = this.colors['pond-ink']; context.lineWidth = 2; context.font = '600 15px Jost, sans-serif'
    context.beginPath(); context.moveTo(left + edge, bottom - 22); context.lineTo(right - edge, bottom - 22); context.stroke()
    context.textAlign = 'left'; context.fillText(low, left + edge, bottom - 3)
    context.textAlign = 'right'; context.fillText(high, right - edge, bottom - 3)
    if (up) { context.textAlign = 'left'; context.fillText(up, left + edge, top + 24); context.fillText(down, left + edge, bottom - 32) }
  }
}

export function messageGlyph(context, kind, x, y, colors) {
  context.save(); context.translate(x, y)
  context.lineWidth = 2; context.lineJoin = 'round'; context.strokeStyle = colors.outline
  context.beginPath()
  if (kind === 'attack') {
    for (let i = 0; i < 10; i++) { const angle = i * Math.PI / 5, radius = i % 2 ? 4 : 10; context.lineTo(Math.cos(angle) * radius, Math.sin(angle) * radius) }
    context.fillStyle = '#e5383b'
  } else if (kind === 'share_knowledge') {
    context.moveTo(0, -9); context.lineTo(8, 0); context.lineTo(0, 9); context.lineTo(-8, 0); context.fillStyle = '#ffd23f'
  } else { context.arc(0, 0, 5.5, 0, Math.PI * 2); context.fillStyle = '#fff' }
  context.closePath(); context.fill(); context.stroke(); context.restore()
}
