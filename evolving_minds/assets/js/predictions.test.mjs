import test from 'node:test'
import assert from 'node:assert/strict'
import {pending, predict, PREDICTIONS_KEY, readPredictions, resolve, right, score, writePredictions} from './predictions.mjs'

const storage = initial => { const data = {...initial}; return {getItem: key => data[key] ?? null, setItem: (key, value) => { data[key] = value }} }
const guess = (id, kind = 'short') => ({id, name: `Mind ${id}`, guess: kind})

test('a guess is stored once per living mind and survives a reload', () => {
  const store = storage()
  let entries = predict([], guess('A'), 1000.7)
  entries = predict(entries, guess('A', 'long'), 1100)
  assert.deepEqual(entries, [{id: 'A', name: 'Mind A', guess: 'short', at: 1000}])
  writePredictions(store, entries)
  assert.deepEqual(readPredictions(store), entries)
})

test('deaths decide guesses by the time that passed since the guess', () => {
  let entries = predict(predict(predict([], guess('A'), 1000), guess('B', 'medium'), 1000), guess('C', 'long'), 1000)
  entries = resolve(entries, {A: {died_at: 1299}, B: {died_at: 1299}, C: {alive: true}})
  assert.deepEqual(entries.map(entry => [entry.id, entry.lived]), [['C', undefined], ['B', 299], ['A', 299]])
  assert.deepEqual(entries.filter(entry => entry.lived !== undefined).map(right), [false, true])
  assert.deepEqual(score(entries), {right: 1, decided: 2, open: 1})
})

test('boundaries belong to exactly one answer', () => {
  for (const lived of [0, 299, 300, 899, 900, 5000]) assert.equal(['short', 'medium', 'long'].filter(kind => right({guess: kind, lived})).length, 1)
})

test('records that left the book are dropped, not scored', () => {
  assert.deepEqual(resolve(predict([], guess('A'), 1000), {A: {unknown: true}}), [])
})

test('damaged or hostile storage never breaks the page', () => {
  for (const raw of ['{', 'null', '{"a":1}', '[1,null,{"id":5}]', '[{"id":"A","name":"x","guess":"__proto__","at":1}]']) assert.deepEqual(readPredictions(storage({[PREDICTIONS_KEY]: raw})), [])
  assert.deepEqual(readPredictions({getItem() { throw Error('blocked') }}), [])
  assert.equal(writePredictions({setItem() { throw Error('blocked') }}, []), false)
})

test('open guesses are bounded', () => {
  let entries = []
  for (let i = 0; i < 60; i++) entries = predict(entries, guess(`M${i}`), 1000)
  assert.equal(pending(entries).length, 20)
})
