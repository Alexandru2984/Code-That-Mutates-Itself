import {describe, RUNS, runOnce, summarizeRuns} from './lab_ensemble.mjs'

const shape = (tag, attributes) => {
  const element = document.createElementNS('http://www.w3.org/2000/svg', tag)
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, value)
  return element
}

export function mountEnsemble(hook) {
  const panel = hook.el.querySelector('[data-ensemble]'), button = panel.querySelector('[data-ensemble-run]')
  const result = panel.querySelector('[data-ensemble-result]'), summaryText = panel.querySelector('[data-ensemble-summary]'), chart = panel.querySelector('[data-ensemble-chart]')
  let timer = null
  const show = summary => {
    const last = Math.max(summary.middle.length - 1, 1), x = i => (i / last * 600).toFixed(1), y = value => (174 - value * 168).toFixed(1)
    const line = values => values.map((value, i) => `${x(i)},${y(value)}`)
    chart.replaceChildren(
      ...[0, 0.5, 1].map(value => shape('line', {class: 'grid', x1: 0, x2: 600, y1: y(value), y2: y(value)})),
      shape('polygon', {class: 'band', points: [...line(summary.high), ...line(summary.low).reverse()].join(' ')}),
      shape('polyline', {class: 'line series-aggression', points: line(summary.middle).join(' ')}))
    summaryText.textContent = describe(summary)
    chart.setAttribute('aria-label', `Average aggression over ${last} steps. ${summaryText.textContent}`)
    result.hidden = false
  }
  // A few worlds per task keep the page responsive on phones.
  const run = () => {
    const config = {...hook.world.config}, runs = []
    button.disabled = true
    const batch = () => {
      const until = performance.now() + 24
      while (runs.length < RUNS && performance.now() < until) runs.push(runOnce(config, runs.length))
      button.textContent = `World ${runs.length} of ${RUNS}`
      if (runs.length < RUNS) { timer = setTimeout(batch); return }
      button.disabled = false; button.textContent = `Repeat ${RUNS} times`; show(summarizeRuns(runs))
    }
    batch()
  }
  button.addEventListener('click', run)
  return {destroy() { clearTimeout(timer); button.removeEventListener('click', run) }}
}
