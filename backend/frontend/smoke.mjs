// Exercise the actual packaged WASM in Node with the browser WASI shim.
// Used by the Docker build before publishing generated frontend assets.
import assert from "node:assert/strict"
import {readFile} from "node:fs/promises"
import {resolve} from "node:path"
import {pathToFileURL} from "node:url"

const directory = resolve(process.argv[2] || "")
const fileFetch = globalThis.fetch
globalThis.fetch = async (url, options) => {
  if (String(url).startsWith("file:")) {
    try { return new Response(await readFile(url)) } catch { return new Response(null, {status: 404}) }
  }
  return fileFetch(url, options)
}
const {createSession} = await import(pathToFileURL(resolve(directory, "vm.js")))
const session = await createSession()
const catalogSource = 'category :ore do\n  display "Ore"\nend\ncategory :bar do\n  display "Bar"\nend\ntier :basic do\n  display "Basic"\n  rank 1\nend\ntier :metalworking do\n  display "Metalworking"\n  rank 2\nend\n'
const source = catalogSource + 'item :ore do\n  display "Ore"\n  category :ore\n  tier :basic\nend\n'
const first = session.preview({source, seeds: []})
assert.equal(first.ok, true)
assert.equal(first.projection.source, source)
assert.deepEqual(first.projection.charts.materials.nodes.map(node => node.id), [["item", "ore"]])
assert.equal(first.projection.snapshot.views.materials.surface.id, "workspace")
assert.deepEqual(first.projection.catalogs.map(catalog => catalog.definition), ["category", "tier", "material", "habitat"])
assert.equal(first.projection.catalogs.find(catalog => catalog.definition === "tier").entries[0].fields.rank, 1)
assert.equal(first.projection.snapshot.views.materials.queries.family_coverage.matrix.unclassified, 1)
assert.ok(first.projection.snapshot.views.materials.queries.family_coverage.matrix.unresolved_rules.length > 0)
assert.equal(session.preview({source: source.replace("tier :basic\nend", "tier :unknown\nend"), seeds: []}).ok, false)

assert.equal(session.preview({source: "item :", seeds: []}).ok, false)
const changed = session.preview({source: source.replace('item :ore do\n  display "Ore"', 'item :ore do\n  display "Rich ore"'), seeds: []})
assert.equal(changed.ok, true)
assert.equal(changed.previous.revision, first.projection.revision)
assert.equal(changed.projection.charts.materials.nodes[0].label, "Rich ore")
const trivia = session.preview({source: changed.projection.source + "# comment\n", seeds: []})
assert.equal(trivia.ok, true)
assert.deepEqual(trivia.regions, [])
const designMeta = trivia.projection.meta_source.replace('display: "Production actions"', 'display: "Recipes"')
const design = session.preview({source: trivia.projection.source, meta_source: designMeta, seeds: []})
assert.equal(design.ok, true)
assert.equal(design.projection.snapshot.views.materials.surface.children[0].children[1].display, "Recipes")
assert.deepEqual(design.regions, ["project_surface"])
assert.equal(design.projection.snapshot.views.materials.queries.material_catalog.count, 1)
const filteredMeta = designMeta.replace("query :material_catalog, from: :item do", "query :material_catalog, from: :item do\n      where :tier_rank, :gte, 2")
const filtered = session.preview({source: trivia.projection.source, meta_source: filteredMeta, seeds: []})
assert.equal(filtered.ok, true)
assert.equal(filtered.projection.snapshot.views.materials.queries.material_catalog.count, 0)
assert.deepEqual(filtered.regions, ["project_surface"])
assert.equal(session.preview({source: 'system("echo never")', seeds: []}).ok, false)
assert.ok(session.regions.selection.includes("inspector"))
const editor = session.meta({source: "domain :incomplete do\nend\n"})
assert.equal(editor.ok, true)
const edited = session.meta({source: editor.editor.source, expected_revision: editor.editor.revision,
  operation: {kind: "insert", path: [0], token: "definition", arguments: [":item"]}})
assert.equal(edited.ok, true)
assert.ok(edited.editor.source.includes("definition :item do"))
assert.equal(session.meta({source: "system('no')"}).ok, false)
const economicsSource = catalogSource + `item :ore do
  display "Ore"
  category :ore
  tier :basic
  unit_value 2.0
  acquisition_seconds 3.0
end
item :iron do
  display "Iron"
  category :bar
  tier :metalworking
  unit_value 9.0
end
action :smelt do
  label "Smelt"
  duration_seconds 6.0
  parallel_batches 2
  consumes :ore, 2
  produces :iron, 1
end
`
const economics = session.preview({source: economicsSource, meta_source: first.projection.meta_source, seeds: []})
assert.equal(economics.ok, true, economics.error)
const recipe = economics.projection.snapshot.views.materials.queries.recipe_economics
assert.deepEqual(recipe.rows, [{id: ["action", "smelt"], values: [6, 4, 9, 5, 10]}])
assert.deepEqual(recipe.totals, [5, 1])
const plan = economics.projection.snapshot.views.materials.plans.iron_batch
assert.equal(plan.status, "expanded")
assert.equal(plan.production_seconds, 600)
assert.deepEqual(plan.external, [{id: ["item", "ore"], quantity: 200, unit_value: 2, value: 400}])
assert.equal(plan.external_value, 400)
assert.equal(plan.pacing.modeled_elapsed_seconds, 900)
assert.deepEqual(plan.pacing.stages.map(stage => [stage.batches, stage.capacity, stage.waves, stage.seconds]), [[100, 2, 50, 300]])
assert.equal(plan.pacing.bottlenecks[0].seconds, 600)
const largerPlanMeta = first.projection.meta_source.replace("quantity: 100 do", "quantity: 250 do")
const largerPlan = session.preview({source: economicsSource, meta_source: largerPlanMeta, seeds: []})
assert.equal(largerPlan.ok, true, largerPlan.error)
assert.equal(largerPlan.projection.snapshot.views.materials.plans.iron_batch.production_seconds, 1500)
assert.equal(largerPlan.projection.snapshot.views.materials.plans.iron_batch.pacing.modeled_elapsed_seconds, 2250)
assert.deepEqual(largerPlan.regions, ["project_surface"])
const balance = economics.projection.snapshot.views.materials.queries.production_balance
assert.deepEqual(balance.scenarios.map(row => row.totals), [[5, 10, 50], [5, 15, 75], [3, 10, 30], [3, 15, 45]])
const speedCurve = balance.sweeps[0]
assert.deepEqual(speedCurve.anchor_outputs, [1, 5, 10, 50])
assert.deepEqual(speedCurve.points.map(point => point.outputs[3]), [25, 50, 75, 100])
assert.deepEqual(speedCurve.points[3].delta, [0, 0, 10, 50])
assert.deepEqual(speedCurve.points[3].slope, [0, 0, 10, 50])
const changedSweepMeta = first.projection.meta_source.replace("values: [0.5, 1.0, 1.5, 2.0]", "values: [0.5, 1.0, 1.5, 3.0]")
const changedSweep = session.preview({source: economicsSource, meta_source: changedSweepMeta, seeds: []})
assert.equal(changedSweep.ok, true, changedSweep.error)
assert.deepEqual(changedSweep.projection.snapshot.views.materials.queries.production_balance.sweeps[0].points[3].outputs, [1, 5, 30, 150])
assert.deepEqual(changedSweep.regions, ["project_surface"])
const changedScenarioMeta = first.projection.meta_source.replace("scenario :faster_production, values: {speed: 1.5}", "scenario :faster_production, values: {speed: 2.0}")
const changedScenario = session.preview({source: economicsSource, meta_source: changedScenarioMeta, seeds: []})
assert.equal(changedScenario.ok, true, changedScenario.error)
assert.deepEqual(changedScenario.projection.snapshot.views.materials.queries.production_balance.scenarios[1].totals, [5, 20, 100])
assert.deepEqual(changedScenario.regions, ["project_surface"])
const slower = session.preview({source: economicsSource.replace("6.0", "12.0"), meta_source: first.projection.meta_source, seeds: []})
assert.equal(slower.ok, true, slower.error)
assert.equal(slower.projection.snapshot.views.materials.queries.recipe_economics.rows[0].values[4], 5)
console.log("WASM semantic smoke passed; Prism " + session.prism)

if (process.argv[3]) {
  const fixtures = JSON.parse(await readFile(process.argv[3], "utf8"))
  for (const {name, payload, expected} of fixtures) {
    const actual = session.preview(payload)
    assert.equal(actual.ok, expected.ok, name)
    if (expected.ok) assert.deepEqual(actual.projection, expected.projection, name)
    else assert.equal(actual.error, expected.error, name)
  }
  console.log("Native/WASM projection parity passed: " + fixtures.length + " cases")
}

// Verify a dependency can be activated from a project-only filesystem on the
// exact shipped VM, without repacking or replacing the WASM binary.
const expectedRuntime = JSON.parse(await readFile(resolve(directory, "versions.json"), "utf8"))
const guestWasm = await readFile(resolve(directory, "ruby.wasm"))
const base64 = source => Buffer.from(source).toString("base64")
const guestOverlay = {
  format: 1, ruby: expectedRuntime.ruby,
  manifest: [{name:"overlayfixture", url:"", ref:"", version:"1.0.0", require:"overlayfixture"}],
  resolved: [{name:"overlayfixture", version:"1.0.0", url:"https://rubygems.org/gems/overlayfixture/versions/1.0.0"}],
  files: {
    "gems/overlayfixture-1.0.0/lib/overlayfixture.rb": base64("module OverlayFixture; def self.value = 42; end"),
    "specifications/overlayfixture-1.0.0.gemspec": base64('Gem::Specification.new do |s|; s.name="overlayfixture"; s.version="1.0.0"; s.summary="Smoke"; s.authors=["Crucible"]; s.files=["lib/overlayfixture.rb"]; s.require_paths=["lib"]; end')
  }
}
const messages = []
globalThis.self = {postMessage: message => messages.push(message)}
try {
  await import(pathToFileURL(resolve(directory, "overlay_worker.bundle.js")))
  await self.onmessage({data:{type:"initialize", wasm: guestWasm, overlay:guestOverlay}})
  assert.equal(messages[0].type, "ready", messages[0].error)
  await self.onmessage({data:{type:"run", source:"puts OverlayFixture.value; OverlayFixture.value + 1"}})
  assert.deepEqual(messages[1], {type:"result", result:{ok:true, output:"42\n", result:"43"}})
  await self.onmessage({data:{type:"run", source:'%q{<svg xmlns="http://www.w3.org/2000/svg"></svg>}'}})
  assert.equal(messages[2].result.artifact.type, "image/svg+xml")
  assert.equal(messages[2].result.artifact.data, '<svg xmlns="http://www.w3.org/2000/svg"></svg>')
  assert.equal(session.preview({source:"require 'overlayfixture'", seeds:[]}).ok, false)
  console.log("Project-only WASM dependency overlay smoke passed")
} finally { delete globalThis.self }
