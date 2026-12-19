import test from "node:test"
import assert from "node:assert/strict"
import { WorkbenchView } from "../../app/javascript/workbench_view.js"

const iron = ["item", "iron"], tin = ["item", "tin"]
function fixture(source = "old source") {
  return {source, revision: "revision12345678", revision_id: "stored-id", revision_number: 1, seeds: [iron],
    chart: {nodes: [{id: iron, focused: true}, {id: tin, focused: true}], edges: []}}
}
function setup() {
  const status = {dataset: {workbenchTarget: "status"}, classList: {toggle() {}}, textContent: ""}
  const source = {dataset: {workbenchTarget: "source"}, value: ""}
  const root = {querySelectorAll(selector) {return selector === "[data-workbench-target]" ? [status, source] : []}, setAttribute() {}}
  const calls = []
  let failure = null
  const fetcher = async (url, request) => {
    const body = request.body && JSON.parse(request.body)
    calls.push({url, body})
    return {ok: !failure, json: async () => failure ? {error: failure} : fixture(body?.source)}
  }
  const view = new WorkbenchView(root, {initial: "/initial", preview: "/preview", edit: "/edit"}, fetcher)
  view.render = () => {}
  view.renderSeeds = () => {}
  return {view, status, source, calls, reject: (message = "Invalid source") => {failure = message}}
}
globalThis.document = {querySelector() {return null}}

test("selection is local and edits carry the source revision", async () => {
  const {view, calls} = setup()
  await view.reset()
  view.select(tin)
  assert.deepEqual(view.selected, tin)
  assert.equal(calls.length, 1)
  const operation = {kind: "attribute", edge: 0, attribute: "quantity", value: "4"}
  await view.edit(operation)
  assert.equal(calls[1].url, "/edit")
  assert.deepEqual(calls[1].body, {expected_revision_id: "stored-id", revision: "revision12345678", operation})
})

test("dirty source cannot be edited through stale graph and failed preview preserves draft", async () => {
  const {view, status, source, calls, reject} = setup()
  await view.reset()
  source.value = "invalid source"
  view.draftChanged()
  assert.match(status.textContent, /Unapplied draft/)
  await view.edit({kind: "attribute"})
  assert.equal(calls.length, 1)
  reject()
  await view.apply()
  assert.equal(status.textContent, "Invalid source")
  assert.equal(source.value, "invalid source")
  assert.equal(view.data.source, "old source")
  view.discard()
  assert.equal(source.value, "old source")
})

test("conflict preserves local draft and saved revision identity", async () => {
  const {view, source, status, calls, reject} = setup()
  await view.reset()
  source.value = "my draft"
  reject("Project changed elsewhere")
  await view.apply()
  assert.equal(calls[1].body.expected_revision_id, "stored-id")
  assert.equal(source.value, "my draft")
  assert.equal(status.textContent, "Project changed elsewhere")
  assert.equal(view.data.revision_id, "stored-id")
})

test("seed changes while dirty are staged until source preview", async () => {
  const {view, source, calls} = setup()
  await view.reset()
  source.value = "new source"
  view.changeSeeds([tin])
  assert.equal(calls.length, 1)
  await view.apply()
  assert.deepEqual(calls[1].body, {source: "new source", seeds: [tin], expected_revision_id: "stored-id"})
  assert.equal(view.dirty, false)
})

test("editor widgets clone component prototypes without mutating the original or sharing state", () => {
  const classes = ["font-head", "bg-primary", "cw-button"]
  const prototype = {
    cloneNode(deep) {
      assert.equal(deep, false)
      const ownClasses = new Set(classes)
      return {classList: {add(...names) { names.forEach(name => ownClasses.add(name)) }}, ownClasses}
    }
  }
  const root = {
    querySelectorAll() { return [] },
    querySelector(selector) {
      assert.equal(selector, '[data-workbench-widget="primary"]')
      return {content: {firstElementChild: prototype}}
    }
  }
  const view = new WorkbenchView(root, {}, async () => {})
  const first = view.widget("primary", "Create", "extra")
  const second = view.widget("primary", "Save")
  assert.notEqual(first, second)
  assert.equal(first.textContent, "Create")
  assert.equal(second.textContent, "Save")
  assert.deepEqual([...first.ownClasses], [...classes, "extra"])
  assert.deepEqual([...second.ownClasses], classes)
})
