// The one place that decides what a mind looks like. The habitat, the lists,
// share cards and the lab all draw from it.
//
// Shapes carry data. Solari are suns, Umbra are bells. An outline turns from
// rounded to spiky at 0.5 aggression, the same threshold at which the engine
// makes a mind fight back instead of fleeing. Feelers count curiosity, and
// the body is filled up to the mind's energy.

const TAU = Math.PI * 2
const unit = value => Math.max(0, Math.min(1, Number(value) || 0))
const round = value => Math.round(value * 1000) / 1000

export function randomFrom(text) {
  let seed = 2166136261
  for (const char of String(text)) { seed ^= char.codePointAt(0); seed = Math.imul(seed, 16777619) }
  return () => {
    seed = (seed + 0x6d2b79f5) | 0
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

const point = ([x, y]) => `${round(x)} ${round(y)}`
const middle = ([ax, ay], [bx, by]) => [(ax + bx) / 2, (ay + by) / 2]

// Spiky outlines go through every vertex; soft ones only bend toward them.
function outline(vertices, spiky) {
  if (spiky) return `M${vertices.map(point).join('L')}Z`
  const last = vertices.length - 1
  const curves = vertices.map((vertex, i) => `Q${point(vertex)} ${point(middle(vertex, vertices[i === last ? 0 : i + 1]))}`)
  return `M${point(middle(vertices[last], vertices[0]))}${curves.join('')}Z`
}

function sun(random, aggression, spiky) {
  const rays = 8 + Math.floor(random() * 4), turn = random() * TAU, depth = spiky ? 0.12 + aggression * 0.3 : 0.16 + aggression * 0.3
  return outline(Array.from({length: rays * 2}, (_, i) => {
    const radius = i % 2 ? 0.98 - depth : (spiky ? 0.98 : 1.06), angle = turn + i * Math.PI / rays
    return [Math.cos(angle) * radius, Math.sin(angle) * radius]
  }), spiky)
}

function bell(random, aggression, spiky) {
  const folds = 3 + Math.floor(random() * 3), width = 0.8 + random() * 0.1, reach = 0.18 + aggression * 0.24
  const edge = 0.62, step = width * 2 / folds
  let path = `M${point([-width, edge])}C${point([-width * 1.08, -1.24])} ${point([width * 1.08, -1.24])} ${point([width, edge])}`
  for (let i = 0; i < folds; i++) {
    const from = width - i * step, low = [from - step / 2, edge + reach], end = [from - step, edge]
    path += spiky ? `L${point([from - step * 0.25, edge + reach])}L${point(end)}` : `Q${point([low[0], edge + reach * 2])} ${point(end)}`
  }
  return `${path}Z`
}

// All coordinates live in a box of roughly -1.5 to 1.2, centred on the body.
export function creatureShape({seed = '', tribe = 'solari', aggression = 0.5, curiosity = 0.5} = {}) {
  const random = randomFrom(seed), temper = unit(aggression), interest = unit(curiosity), spiky = temper > 0.5
  const body = tribe === 'umbra' ? bell(random, temper, spiky) : sun(random, temper, spiky)
  const count = Math.round(interest * 5), top = tribe === 'umbra' ? -0.68 : -0.72
  const feelers = Array.from({length: count}, (_, i) => {
    const lean = count === 1 ? (random() - 0.5) * 0.4 : (i / (count - 1) - 0.5) * 1.5
    const tip = [round(lean * 0.95), round(top - 0.62 + Math.abs(lean) * 0.42 - random() * 0.08)]
    return {path: `M${point([lean * 0.42, top])}Q${point([lean * 0.4, top - 0.4])} ${point(tip)}`, tip}
  })
  const gap = 0.24 + random() * 0.08, size = 0.17 + interest * 0.1, level = tribe === 'umbra' ? -0.18 : -0.08
  return {body, feelers, spiky, eyes: [[-gap, level, size], [gap, level, size * (0.86 + random() * 0.28)]].map(eye => eye.map(round))}
}

// Energy 0 to 100 becomes the y coordinate of the fill's surface.
export const fillLevel = energy => round(0.98 - unit(energy / 100) * 1.98)

export function creatureSvg({energy = 100, alive = true, ...traits}) {
  const shape = creatureShape(traits), tribe = traits.tribe === 'umbra' ? 'umbra' : 'solari', level = fillLevel(alive ? energy : 0)
  const line = 'stroke="var(--outline)" stroke-width=".085" stroke-linejoin="round" stroke-linecap="round"'
  const eyes = shape.eyes.map(([x, y, r]) => alive
    ? `<circle cx="${x}" cy="${y}" r="${r}" fill="#fff" ${line}/><circle cx="${round(x + r * 0.18)}" cy="${round(y + r * 0.15)}" r="${round(r * 0.5)}" fill="var(--outline)"/>${energy <= 25 ? `<path d="M${round(x - r)} ${y}A${r} ${r} 0 0 1 ${round(x + r)} ${y}Z" fill="var(--${tribe}-pale)" ${line}/>` : ''}`
    : `<path d="M${round(x - r / 2)} ${round(y - r / 2)}l${r} ${r}m0 ${-r}l${-r} ${r}" fill="none" ${line}/>`).join('')
  return `<svg viewBox="-1.25 -1.58 2.5 2.73" width="100%" height="100%" aria-hidden="true" focusable="false"><defs><clipPath id="b"><path d="${shape.body}"/></clipPath></defs>${shape.feelers.map(({path, tip: [x, y]}) => `<path d="${path}" fill="none" ${line}/><circle cx="${x}" cy="${y}" r=".1" fill="var(--outline)"/>`).join('')}<path d="${shape.body}" fill="var(--${tribe}-pale)"/><rect x="-1.2" y="${level}" width="2.4" height="2.6" fill="var(--${tribe})" clip-path="url(#b)"/><path d="${shape.body}" fill="none" ${line}/>${eyes}</svg>`
}

// Canvas drawing shares the shape but keeps compiled paths between frames.
export function compileCreature(traits) {
  const shape = creatureShape(traits)
  return {...shape, tribe: traits.tribe === 'umbra' ? 'umbra' : 'solari', bodyPath: new Path2D(shape.body), feelerPaths: shape.feelers.map(({path}) => new Path2D(path))}
}

export function drawCreature(context, creature, {x, y, size, energy, colors, look = [0, 0], blink = false, tilt = 0}) {
  context.save()
  context.translate(x, y); context.rotate(tilt); context.scale(size, size)
  context.lineWidth = 0.085; context.lineJoin = 'round'; context.lineCap = 'round'
  context.strokeStyle = colors.outline; context.fillStyle = colors.outline
  creature.feelerPaths.forEach((path, i) => {
    context.stroke(path)
    context.beginPath(); context.arc(...creature.feelers[i].tip, 0.1, 0, TAU); context.fill()
  })
  context.fillStyle = colors[`${creature.tribe}-pale`]; context.fill(creature.bodyPath)
  context.save()
  context.clip(creature.bodyPath)
  context.fillStyle = colors[creature.tribe]; context.fillRect(-1.2, fillLevel(energy), 2.4, 2.6)
  context.restore()
  context.stroke(creature.bodyPath)
  for (const [ex, ey, r] of creature.eyes) {
    context.beginPath(); context.arc(ex, ey, r, 0, TAU)
    context.fillStyle = blink ? colors[`${creature.tribe}-pale`] : '#fff'; context.fill(); context.stroke()
    if (blink) continue
    context.beginPath(); context.arc(ex + look[0] * r * 0.4, ey + look[1] * r * 0.4, r * 0.5, 0, TAU)
    context.fillStyle = colors.outline; context.fill()
    if (energy <= 25) {
      context.beginPath(); context.arc(ex, ey, r, Math.PI, TAU); context.closePath()
      context.fillStyle = colors[`${creature.tribe}-pale`]; context.fill(); context.stroke()
    }
  }
  context.restore()
}

export function readColors(element) {
  const styles = getComputedStyle(element)
  return Object.fromEntries(['solari', 'solari-pale', 'umbra', 'umbra-pale', 'outline', 'pond', 'pond-ink'].map(name => [name, styles.getPropertyValue(`--${name}`).trim()]))
}
