import {createWorld, stepWorld, summarize} from './lab_engine.mjs'

export const RUNS = 40
export const STEPS = 150

// One repetition: the same conditions under another seed.
export function runOnce(config, index, steps = STEPS) {
  const world = createWorld({...config, seed: `${String(config.seed).slice(0, 70)}#${index + 1}`})
  const aggression = [summarize(world).aggression]
  let fewest = world.entities.length
  for (let step = 0; step < steps; step++) {
    stepWorld(world); fewest = Math.min(fewest, world.entities.length)
    aggression.push(world.entities.length ? summarize(world).aggression : null)
  }
  const {population, solari, umbra} = summarize(world)
  return {aggression, fewest, outcome: !population ? 'extinct' : !umbra ? 'solari' : !solari ? 'umbra' : 'both'}
}

const quantile = (values, share) => { const sorted = values.filter(value => value !== null).sort((a, b) => a - b); return sorted.length ? sorted[Math.min(sorted.length - 1, Math.floor(share * sorted.length))] : null }

export function summarizeRuns(runs) {
  const count = outcome => runs.filter(run => run.outcome === outcome).length
  const steps = runs[0].aggression.map((_, step) => runs.map(run => run.aggression[step])).filter(values => values.some(value => value !== null))
  return {
    runs: runs.length, survived: runs.length - count('extinct'), solari: count('solari'), umbra: count('umbra'), both: count('both'),
    fewest: quantile(runs.map(run => run.fewest), 0.5),
    low: steps.map(values => quantile(values, 0.1)), middle: steps.map(values => quantile(values, 0.5)), high: steps.map(values => quantile(values, 0.9))
  }
}

export function describe({runs, survived, solari, umbra, both, fewest, middle}) {
  if (!survived) return `Nobody survived in any of the ${runs} worlds.`
  const parts = [[both, 'both tribes were still there'], [solari, 'only Solari were left'], [umbra, 'only Umbra were left']]
    .filter(([count]) => count).map(([count, text]) => `in ${count} ${text}`)
  const [before, after] = [middle[0], middle.at(-1)].map(value => Math.round(value * 100))
  return `Life survived in ${survived} of ${runs} worlds: ${parts.join(', ')}. The typical low point was ${fewest} minds. Average aggression went from ${before}% to ${after}%.`
}
