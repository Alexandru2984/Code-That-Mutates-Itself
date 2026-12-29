// Guesses about how long a mind will live, kept in this browser only.
export const PREDICTIONS_KEY = 'evolving-minds:predictions:v1'
// Measured on the live world: half of all minds die within 100 seconds and
// a quarter live longer than three minutes, so every answer has a real chance.
export const GUESSES = {
  short: {label: 'under a minute', from: 0, to: 60},
  medium: {label: '1 to 3 minutes', from: 60, to: 180},
  long: {label: 'more than 3 minutes', from: 180, to: Infinity}
}
const KEPT = 30, PENDING = 20

const valid = entry => entry && typeof entry.id === 'string' && entry.id.length <= 128 && typeof entry.name === 'string' &&
  Object.hasOwn(GUESSES, entry.guess) && Number.isFinite(entry.at) && (entry.lived === undefined || Number.isFinite(entry.lived))

export function readPredictions(storage) {
  try {
    const entries = JSON.parse(storage.getItem(PREDICTIONS_KEY) || '[]')
    return Array.isArray(entries) ? entries.filter(valid).slice(0, KEPT) : []
  } catch (_) { return [] }
}

export function writePredictions(storage, entries) {
  try { storage.setItem(PREDICTIONS_KEY, JSON.stringify(entries.slice(0, KEPT))); return true } catch (_) { return false }
}

export const pending = entries => entries.filter(entry => entry.lived === undefined)

// `at` and `lived` are seconds. One open guess per mind.
export function predict(entries, {id, name, guess}, now) {
  if (!Object.hasOwn(GUESSES, guess) || pending(entries).some(entry => entry.id === id) || pending(entries).length >= PENDING) return entries
  return [{id, name: String(name).slice(0, 80), guess, at: Math.floor(now)}, ...entries].slice(0, KEPT)
}

export function resolve(entries, fates) {
  return entries.flatMap(entry => {
    const fate = entry.lived === undefined && Object.hasOwn(fates, entry.id) ? fates[entry.id] : null
    if (!fate || fate.alive) return [entry]
    // A record that left the ancestry book can never be decided.
    return Number.isFinite(fate.died_at) ? [{...entry, lived: Math.max(0, fate.died_at - entry.at)}] : []
  })
}

export const right = entry => entry.lived >= GUESSES[entry.guess].from && entry.lived < GUESSES[entry.guess].to

export function score(entries) {
  const decided = entries.filter(entry => entry.lived !== undefined)
  return {right: decided.filter(right).length, decided: decided.length, open: entries.length - decided.length}
}
