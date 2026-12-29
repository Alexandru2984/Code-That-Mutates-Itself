import test from 'node:test'
import assert from 'node:assert/strict'
import {describe, runOnce, summarizeRuns} from './lab_ensemble.mjs'

const config = {seed: 'ensemble', population: 20, aggression: 0.5, curiosity: 0.5, mutation: 0.1, epoch: 'normal'}

test('repetitions are reproducible and differ from each other', () => {
  assert.deepEqual(runOnce(config, 0, 40), runOnce(config, 0, 40))
  assert.notDeepEqual(runOnce(config, 0, 40).aggression, runOnce(config, 1, 40).aggression)
})

test('long seeds still give every repetition its own world', () => {
  const long = {...config, seed: 'x'.repeat(80)}
  assert.notDeepEqual(runOnce(long, 0, 40).aggression, runOnce(long, 1, 40).aggression)
})

test('the summary orders its band and accounts for every run', () => {
  const summary = summarizeRuns(Array.from({length: 12}, (_, i) => runOnce({...config, epoch: 'famine'}, i, 60)))
  assert.equal(summary.survived, summary.solari + summary.umbra + summary.both)
  assert.equal(summary.middle.length, 61)
  summary.middle.forEach((value, i) => assert.ok(summary.low[i] <= value && value <= summary.high[i]))
})

test('the description matches the counts', () => {
  assert.match(describe({runs: 40, survived: 0, solari: 0, umbra: 0, both: 0}), /Nobody survived/)
  assert.equal(describe({runs: 40, survived: 30, solari: 10, umbra: 0, both: 20, fewest: 7, middle: [0.9, 0.8, 0.731]}), 'Life survived in 30 of 40 worlds: in 20 both tribes were still there, in 10 only Solari were left. The typical low point was 7 minds. Average aggression went from 90% to 73%.')
})

test('worlds that died out stop counting instead of pulling the average down', () => {
  const summary = summarizeRuns([
    {aggression: [0.5, 0.6, null], fewest: 0, outcome: 'extinct'},
    {aggression: [0.5, 0.8, 0.9], fewest: 5, outcome: 'both'}
  ])
  assert.equal(summary.low[2], 0.9)
  assert.equal(summarizeRuns([{aggression: [0.5, null], fewest: 0, outcome: 'extinct'}]).middle.length, 1)
})
