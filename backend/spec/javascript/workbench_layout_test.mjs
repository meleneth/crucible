import test from "node:test"
import assert from "node:assert/strict"
import { layoutGraph } from "../../app/javascript/workbench_view.js"

const node = id => ({id: ["item", id]})
const edge = (a, b) => ({source: ["item", a], target: ["item", b]})
const at = (layout, id) => layout.positions.get(JSON.stringify(["item", id]))

test("places directed acyclic dependencies from left to right", () => {
  const layout = layoutGraph([node("a"), node("b"), node("c"), node("isolated")], [edge("a", "b"), edge("b", "c")])
  assert.ok(at(layout, "a").x < at(layout, "b").x)
  assert.ok(at(layout, "b").x < at(layout, "c").x)
  assert.ok(at(layout, "isolated").x > at(layout, "c").x)
})

test("terminates on cycles, preserving all nodes and deterministic positions", () => {
  const nodes = ["a", "b", "c", "d"].map(node)
  const edges = [edge("a", "b"), edge("b", "a"), edge("b", "c"), edge("c", "c")]
  const first = layoutGraph(nodes, edges)
  const second = layoutGraph(nodes, edges)
  assert.deepEqual(first, second)
  assert.equal(first.positions.size, 4)
  assert.ok(at(first, "a").x < at(first, "d").x)
  assert.equal(new Set([...first.positions.values()].map(p => p.x + "," + p.y)).size, 4)
})

test("handles empty graphs", () => {
  const layout = layoutGraph([], [])
  assert.equal(layout.positions.size, 0)
  assert.ok(layout.width > 0 && layout.height > 0)
})
