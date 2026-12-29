import test from 'node:test'
import assert from 'node:assert/strict'
import {creatureShape, creatureSvg, fillLevel} from './creature.mjs'

const mind = {seed: 'EF7CA0491778174E', tribe: 'solari', aggression: 0.3, curiosity: 0.6}

test('a mind always looks the same, and different minds differ', () => {
  assert.deepEqual(creatureShape(mind), creatureShape({...mind}))
  assert.notEqual(creatureShape(mind).body, creatureShape({...mind, seed: 'other'}).body)
  assert.notEqual(creatureShape(mind).body, creatureShape({...mind, tribe: 'umbra'}).body)
})

test('outlines turn spiky exactly where the engine makes minds fight back', () => {
  for (const tribe of ['solari', 'umbra']) {
    assert.equal(creatureShape({...mind, tribe, aggression: 0.5}).spiky, false)
    assert.equal(creatureShape({...mind, tribe, aggression: 0.51}).spiky, true)
  }
})

test('feelers count curiosity and the fill follows energy', () => {
  assert.deepEqual([0, 0.2, 0.5, 1].map(curiosity => creatureShape({...mind, curiosity}).feelers.length), [0, 1, 3, 5])
  assert.ok(fillLevel(100) < fillLevel(50) && fillLevel(50) < fillLevel(1))
})

test('shapes stay inside their box for every trait combination', () => {
  for (let i = 0; i < 400; i++) {
    const shape = creatureShape({seed: `m${i}`, tribe: i % 2 ? 'solari' : 'umbra', aggression: (i % 11) / 10, curiosity: (i % 7) / 6})
    const numbers = [shape.body, ...shape.feelers.map(f => f.path)].join(' ').match(/-?\d+(\.\d+)?/g).map(Number)
    assert.ok(numbers.every(n => Number.isFinite(n) && Math.abs(n) <= 1.5), `m${i}`)
  }
})

test('hostile attribute values never become markup', () => {
  const evil = '"><script>alert(1)</script>'
  const svg = creatureSvg({seed: evil, tribe: evil, aggression: evil, curiosity: evil, energy: evil})
  assert.doesNotMatch(svg, /script|alert/)
  assert.doesNotMatch(svg, /NaN|undefined/)
})
