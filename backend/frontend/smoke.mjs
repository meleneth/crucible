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
const source = 'item :ore do\n  display "Ore"\n  category :ore\n  tier 1\nend\n'
const first = session.preview({source, seeds: []})
assert.equal(first.ok, true)
assert.equal(first.projection.source, source)
assert.deepEqual(first.projection.charts.materials.nodes.map(node => node.id), [["item", "ore"]])
assert.equal(first.projection.snapshot.views.materials.surface.id, "workspace")
assert.equal(session.preview({source: "item :", seeds: []}).ok, false)
const changed = session.preview({source: source.replace('"Ore"', '"Rich ore"'), seeds: []})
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
const filteredMeta = designMeta.replace("query :material_catalog, from: :item do", "query :material_catalog, from: :item do\n      where :tier, :gte, 2")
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
