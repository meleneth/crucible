import test from "node:test"
import assert from "node:assert/strict"
import { WorkbenchView } from "../../app/javascript/workbench_view.js"

const iron = ["item", "iron"], tin = ["item", "tin"]
function fixture(source = "old source") {
  return {source, meta_source: "old meta", meta_revision: "meta123", revision: "revision12345678", revision_id: "stored-id", revision_number: 1, seeds: [iron],
    charts: {materials: {nodes: [{id: iron, focused: true}, {id: tin, focused: true}], edges: []}, gates: {nodes: [{id: tin, focused: true}], edges: []}},
    snapshot: {views: {materials: {panels: {}, shared_selection: true}, gates: {panels: {}, shared_selection: false}}}}
}
function setup() {
  const status = {dataset: {workbenchTarget: "status"}, classList: {toggle() {}}, textContent: ""}
  const source = Object.assign(new EventTarget(), {dataset: {workbenchTarget: "source"}, value: ""})
  const meta = Object.assign(new EventTarget(), {dataset: {workbenchTarget: "metaSource"}, value: ""})
  const root = {querySelectorAll(selector) {return selector === "[data-workbench-target]" ? [status, source, meta] : []}, setAttribute() {}}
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
  return {view, status, source, meta, calls, reject: (message = "Invalid source") => {failure = message}}
}
globalThis.document = {querySelector() {return null}}

test("selection is local and edits carry the source revision", async () => {
  const {view, calls} = setup()
  await view.reset()
  view.select(tin)
  assert.deepEqual(view.selected, tin)
  assert.equal(calls.length, 1)
  const operation = {kind: "attribute", view: "materials", edge: 0, attribute: "quantity", value: "4"}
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
  assert.deepEqual(calls[1].body, {source: "new source", meta_source: "old meta", seeds: [tin], expected_revision_id: "stored-id"})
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

test("live draft validation never writes saved revision or replaces typed text", async () => {
  const {view, source, status} = setup()
  await view.reset()
  view.urls.draft = "/draft"
  const calls = []
  view.fetcher = async (url, options) => {
    calls.push([url, JSON.parse(options.body)])
    return {ok: true, json: async () => ({...fixture(source.value), base_revision_id: "stored-id"})}
  }
  source.value = "new valid draft"
  view.draftChanged()
  clearTimeout(view.draftTimer)
  await view.previewDraft()
  assert.equal(calls[0][0], "/draft")
  assert.equal(view.projection.source, "new valid draft")
  assert.equal(view.data.source, "old source")
  assert.equal(source.value, "new valid draft")
  assert.match(status.textContent, /Valid unsaved draft/)
  view.discard()
  assert.equal(view.projection.source, "old source")
})

test("a superseded preview cannot overwrite a more recent draft", async () => {
  const {view, source} = setup()
  await view.reset()
  view.urls.draft = "/draft"
  let finish
  view.fetcher = () => new Promise(resolve => {finish = resolve})
  source.value = "earlier"
  view.draftChanged()
  clearTimeout(view.draftTimer)
  const pending = view.previewDraft()
  source.value = "later"
  view.draftChanged()
  clearTimeout(view.draftTimer)
  finish({ok: true, json: async () => ({...fixture("earlier"), base_revision_id: "stored-id"})})
  await pending
  assert.equal(view.projection.source, "old source")
  assert.equal(source.value, "later")
  view.dispose()
})

test("Carbn region invalidation routes only affected renderers", () => {
  const {view} = setup()
  const called = []
  delete view.render
  view.reactivity = {invalidate(signal) {
    assert.equal(signal, "selection")
    return ["graph", "inspector"]
  }}
  view.renderGraph = () => called.push("graph")
  view.renderInspector = () => called.push("inspector")
  view.render("selection")
  assert.deepEqual(called, ["graph", "inspector"])
})

test("local preview never uses an HTTP round trip and preserves saved source", async () => {
  const {view, source, calls, status} = setup()
  await view.reset()
  view.reactivity = {preview: async ({source, seeds}) => ({
    ok: true, projection: {...fixture(source), seeds}, regions: [],
    previous: {revision: view.data.revision, meta_revision: view.data.meta_revision, seeds: view.data.seeds}
  })}
  source.value = "locally edited"
  view.draftChanged()
  clearTimeout(view.draftTimer)
  await view.previewDraft()
  assert.equal(calls.length, 1)
  assert.equal(view.data.source, "old source")
  assert.equal(view.projection.source, source.value)
  assert.match(status.textContent, /Local preview/)
})

test("local invalid DSL is not sent to Rails", async () => {
  const {view, source, calls, status} = setup()
  await view.reset()
  view.urls.draft = "/draft"
  view.reactivity = {preview: async () => ({ok: false, error: "Invalid DSL"})}
  source.value = "invalid!"
  view.draftChanged()
  clearTimeout(view.draftTimer)
  await view.previewDraft()
  assert.equal(calls.length, 1)
  assert.equal(view.projection.source, "old source")
  assert.match(status.textContent, /Invalid DSL/)
})

test("region deltas are only applied against the projection that actually preceded them", async () => {
  const {view, source} = setup()
  await view.reset()
  view.reactivity = {preview: async () => ({
    ok: true, projection: fixture(source.value), regions: ["graph"],
    previous: {revision: "a skipped worker candidate", seeds: view.data.seeds}
  })}
  const renders = []
  view.render = (...args) => renders.push(args)
  source.value = "third draft"
  view.draftChanged()
  clearTimeout(view.draftTimer)
  await view.previewDraft()
  assert.deepEqual(renders[0], ["projection", undefined])
})

 test("contract draft and project draft save together, and discard together", async () => {
  const {view, source, meta, calls} = setup()
  await view.reset()
  meta.value = "new meta"
  source.value = "new source"
  assert.equal(view.dirty, true)
  await view.apply()
  assert.equal(calls[1].body.meta_source, "new meta")
  assert.equal(calls[1].body.source, "new source")
  meta.value = "discard me"
  view.discard()
  assert.equal(meta.value, view.data.meta_source)
  assert.equal(view.dirty, false)
})

test("switches compiled views and restores independent selections locally", async () => {
  const {view, calls} = setup()
  await view.reset()
  assert.equal(view.viewName, "materials")
  view.select(iron)
  view.selectView("gates")
  assert.equal(view.viewName, "gates")
  assert.deepEqual(view.selected, tin)
  assert.deepEqual(view.chart.nodes.map(n => n.id), [tin])
  view.selectView("materials")
  assert.deepEqual(view.selected, iron)
  view.selectView("unknown")
  assert.equal(view.viewName, "materials")
  assert.equal(calls.length, 1)
})

test("removed view in a valid draft falls back to another compiled view", async () => {
  const {view} = setup()
  await view.reset()
  view.selectView("gates")
  const draft = fixture("draft")
  delete draft.snapshot.views.gates
  delete draft.charts.gates
  view.draftProjection = draft
  view.reconcileView()
  assert.equal(view.viewName, "materials")
  assert.equal(view.chart.nodes.length, 2)
})


test("compiled panels determine the visible component card order", async () => {
  const {view} = setup()
  await view.reset()
  const appended = []
  const cards = ["dependency_graph", "audit_panel", "coverage_matrix"].map(kind => {
    const heading = {textContent: ""}
    return {kind, hidden: false, heading, querySelector: () => heading}
  })
  view.analysisCards = new Map(cards.map(card => [card.kind, card]))
  view.targets.analysisPanels = {append(card) {appended.push(card.kind)}}
  view.targets.analysisEmpty = {}
  view.targets.viewSelector = {replaceChildren() {}}
  view.widget = () => ({append() {}, setAttribute() {}, addEventListener() {}})
  globalThis.Option = class {}
  view.data.snapshot.views.materials.panels = {gates: {kind: "audit_panel"}, inputs: {kind: "dependency_graph"}}
  view.renderAnalysisLayout()
  assert.deepEqual(appended, ["audit_panel", "dependency_graph"])
  assert.equal(cards[2].hidden, true)
  assert.equal(cards[0].heading.textContent, "inputs")
  assert.equal(cards[1].heading.textContent, "gates")
  assert.equal(view.targets.analysisEmpty.hidden, true)
})

test("non-synchronized coverage selections do not change the record inspector", async () => {
  const {view} = setup()
  await view.reset()
  view.selectView("gates")
  const before = view.selected
  view.renderCoverage = () => {}
  view.selectPanel(iron, "coverage_matrix")
  assert.deepEqual(view.panelSelection("coverage_matrix"), iron)
  assert.deepEqual(view.selected, before)
})

test("requirement explanations honor the compiler's satisfaction flag and alternative policy", () => {
  const {view} = setup()
  const previous = globalThis.document
  const element = tag => ({tag, children: [], append(...children) { this.children.push(...children) }})
  globalThis.document = {createElement: element}
  try {
    view.widget = (variant, textContent) => ({variant, textContent})
    view.selectButton = id => ({id})
    const target = element("div")
    const forge = ["milestone", "forge"], furnace = ["milestone", "furnace"]
    view.renderRequirement(target, {field: "alternatives", match: "any", satisfied: true,
      targets: [forge, furnace], available: [forge], missing: [furnace]})
    const row = target.children[0]
    assert.equal(row.children[0].textContent, "alternatives · Any one")
    assert.deepEqual(row.children[1], {variant: "good", textContent: "Satisfied"})
    assert.equal(row.children[3].children[0].textContent, "Other alternatives:")
    assert.deepEqual(row.children[3].children[1].id, furnace)
    view.renderRequirement(target, {field: "alternatives", match: "any", satisfied: false,
      targets: [], available: [], missing: []})
    assert.equal(target.children[1].children[2].textContent, "Empty alternative group cannot be satisfied.")
  } finally {
    globalThis.document = previous
  }
})


test("structured meta edits update only the draft and use the local worker", async () => {
  const {view, meta, calls} = setup()
  await view.reset()
  view.metaEditor = {source: meta.value, revision: "meta123", tree: []}
  view.reactivity = {meta: async payload => {
    assert.equal(payload.expected_revision, "meta123")
    assert.equal(payload.operation.kind, "insert")
    return {ok: true, editor: {source: "new meta draft", revision: "meta456", tree: []}}
  }}
  await view.metaAction({kind: "insert", path: [], token: "domain"})
  assert.equal(meta.value, "new meta draft")
  assert.equal(view.data.meta_source, "old meta")
  assert.equal(view.dirty, true)
  assert.equal(calls.length, 1)
  view.dispose()
})

test("meta choices are revision-local, scoped, and preserve unsupported draft literals", () => {
  const {view} = setup()
  view.metaEditor = {choices: {global: {types: [":string", ":integer"]}, scoped: {"2.1": {fields: [":display"]}}}}
  assert.deepEqual(view.metaChoices({provider: "fields"}, [2,1]), [":display"])
  assert.deepEqual(view.metaChoices({provider: "fields"}, [2,0]), [])
  assert.deepEqual(view.metaChoices({provider: "types"}, [2,0]), [":string", ":integer"])
  assert.equal(view.metaChoices({}, []), undefined)
  const previousDocument = globalThis.document, previousOption = globalThis.Option
  const element = tag => ({tag, children: [], value: "", listeners: {},
    append(...children) {this.children.push(...children)},
    replaceChildren(...children) {this.children = children},
    setAttribute() {}, addEventListener(name, callback) {this.listeners[name] = callback}})
  globalThis.document = {createElement: element}
  globalThis.Option = class {constructor(label, value) {this.label = label; this.value = value}}
  view.widget = kind => element(kind)
  view.button = (label, click) => ({label, click})
  try {
    const control = view.metaLiteralInput({token: "type", format: "symbol", provider: "types", required: true}, ":unfinished", [])
    assert.equal(control.value, ":unfinished")
    const [select, custom] = control.children
    assert.equal(custom.hidden, false)
    select.value = ":string"; select.listeners.change()
    assert.equal(control.value, ":string")
    assert.equal(custom.disabled, true)
    const shape = {kind: "map", entries: [{key: ":amount", value: {kind: "list", items: [{kind: "literal", value: "1"}, {kind: "literal", value: "2"}]}}]}
    const structured = view.metaLiteralInput({token: "attributes", format: "hash"}, "{amount: [1, 2]}", [], shape)
    assert.equal(structured.value, "{:amount => [1, 2]}")
    const list = view.metaLiteralInput({token: "target", format: "literal", provider: "types"}, "[:integer]", [],
      {kind: "list", items: [{kind: "literal", value: ":integer"}]})
    assert.equal(list.value, "[:integer]")
    view.metaEditor.choices.global.expression_operators = [":sum", ":related", ":field"]
    const literal = value => ({kind: "literal", value})
    const expression = view.metaLiteralInput({token: "expression", format: "expression", provider: "expression_operators", required: true},
      "[:sum, [:related, :inputs, [:field, :unit_value]]]", [],
      {kind: "list", items: [literal(":sum"), {kind: "list", items: [literal(":related"), literal(":inputs"),
        {kind: "list", items: [literal(":field"), literal(":unit_value")]}]}]})
    assert.equal(expression.value, "[:sum, [:related, :inputs, [:field, :unit_value]]]")

  } finally {
    globalThis.document = previousDocument
    globalThis.Option = previousOption
  }
})

test("authored editor composition controls order, visibility and revision-local command bindings", () => {
  const {view, meta} = setup()
  const spec = {token: "domain", positional: [], keywords: [], child: "domain"}
  const node = {path: [0], token: "domain", context: "root", line: 1, arguments: [":demo"], children: []}
  view.metaEditor = {source: "meta", tree: [node],
    language: {contexts: {root: {declarations: {domain: spec}}, domain: {declarations: {definition: {token: "definition"}}}}}}
  view.metaPath = [0]
  const calls = []
  view.metaAction = op => calls.push(op)
  const previousDocument = globalThis.document
  const element = tag => ({tag, children: [], append(...children) {this.children.push(...children)}, setAttribute() {}})
  globalThis.document = {createElement: element}
  view.button = (label, click) => ({label, click})
  view.metaForm = (parent, spec, node, submit, label) => parent.append({label, submit})
  try {
    const root = {widget: "layout", visible: "always", binding: "stack", children: [
      {widget: "form", binding: "selection", command: "replace", visible: "selected", display: "Custom apply"},
      {widget: "action", binding: "draft", command: "inspect", visible: "stale", display: "Custom inspect"},
      {widget: "message", binding: "none", visible: "current", display: "Current draft"}
    ]}
    const parent = element("div")
    view.renderEditorComposition(parent, root, view.metaEditorEnvironment(true))
    const active = parent.children[0].children
    assert.equal(active.length, 2)
    assert.equal(active[0].label, "Custom apply")
    assert.equal(active[1].textContent, "Current draft")
    active[0].submit({arguments: [":renamed"], keywords: {}, path: [9], kind: "remove"})
    assert.deepEqual(calls[0], {kind: "replace", path: [0], arguments: [":renamed"], keywords: {}})
    const stale = element("div")
    view.renderEditorComposition(stale, root, view.metaEditorEnvironment(false))
    assert.deepEqual(stale.children[0].children.map(item => item.label), ["Custom inspect"])
    stale.children[0].children[0].click()
    assert.equal(calls[1], undefined)
    assert.deepEqual(view.metaEditorEnvironment(true).bindings.children.choices, [{token: "definition"}])
  } finally {globalThis.document = previousDocument}
})

test("the design lab renders its authored surface rather than the bootstrap surface", () => {
  const {view, meta} = setup()
  const canonical = {widget: "message", binding: "none", visible: "always", display: "Bootstrap"}
  const authored = {...canonical, display: "Authored lab surface"}
  meta.value = "draft"
  view.targets.metaEditor = {replaceChildren() {}}
  view.data = {...fixture(), meta_editor: {source: "draft", tree: [],
    language: {contexts: {root: {declarations: {}}}, surfaces: {meta_editor: canonical}}},
    editor_design: {meta_editor: authored}}
  const seen = []
  view.renderEditorComposition = (_, surface, environment) => seen.push([surface, environment.visibility.current])
  view.renderMetaEditor()
  assert.deepEqual(seen, [[authored, true]])
  view.data.editor_design = null
  meta.value = "new, uninspected draft"
  view.renderMetaEditor()
  assert.deepEqual(seen[1], [canonical, false])
})

test("project surface binds filtered lists and creation to the current view and selection", () => {
  const {view, source, meta} = setup()
  view.data = fixture()
  source.value = view.data.source; meta.value = view.data.meta_source
  view.viewName = "materials"
  view.selected = iron
  const itemData = {record: {id: iron}}
  const actionData = {record: {id: ["action", "smelt"]}}
  view.data.snapshot.views.materials.inspectors = [
    {id: iron, data: itemData}, {id: ["action", "smelt"], data: actionData}
  ]
  view.data.definitions = [{name: "item"}, {name: "action"}]
  const previousDocument = globalThis.document
  const element = tag => ({tag, dataset: {}, children: [], append(...children) {this.children.push(...children)}, replaceChildren(...children) {this.children = children}})
  globalThis.document = {createElement: element}
  view.widget = kind => element(kind)
  const rendered = []
  view.renderContent = (_, summary, entries, state, select) => rendered.push({entries, state, select})
  view.renderCreate = (_, definitions, state) => rendered.push({definitions, state})
  view.renderRecordProperties = (_, record) => rendered.push({record})
  view.select = id => {view.selected = id}
  const root = {widget: "layout", binding: "columns", visible: "always", children: [
    {id: "materials", widget: "record_list", binding: "records", command: "select", visible: "always", definition: "item"},
    {id: "new_action", widget: "record_create", binding: "definitions", command: "create", visible: "always", definition: "action"},
    {id: "properties", widget: "record_properties", binding: "record", command: "edit_properties", visible: "selected", definition: "item"}
  ]}
  try {
    const parent = element("div")
    view.renderEditorComposition(parent, root, view.projectEditorEnvironment())
    assert.deepEqual(rendered[0].entries.map(entry => entry.id), [iron])
    assert.deepEqual(rendered[1].definitions, [{name: "action"}])
    assert.equal(rendered[2].record, itemData)
    assert.notEqual(rendered[0].state, rendered[1].state)
    rendered[0].select(iron)
    assert.equal(view.selected, iron)
    view.selected = ["action", "smelt"]
    rendered.length = 0
    view.renderEditorComposition(element("div"), root, view.projectEditorEnvironment())
    assert.equal(rendered.length, 2) // selection does not match the property filter
    meta.value = "unvalidated meta source"
    assert.equal(view.projectEditorEnvironment().visibility.stale, true)
  } finally {globalThis.document = previousDocument}
})

test("query bindings consume Ruby-projected rows, counts and groups in their supplied order", () => {
  const {view, source, meta} = setup()
  view.data = fixture()
  source.value = view.data.source
  meta.value = view.data.meta_source
  view.viewName = "materials"
  const entries = [{id: iron, data: {record: {id: iron}}}, {id: tin, data: {record: {id: tin}}}]
  view.data.snapshot.views.materials.inspectors = entries
  view.data.snapshot.views.materials.queries = {
    priority: {definition: "item", count: 2, columns: [{label: "Tier", type: "integer"}],
      rows: [{id: tin, values: [3]}, {id: iron, values: [2]}], group_by: "category", groups: [{value: "ore", count: 2}]}
  }
  const captured = []
  const previousDocument = globalThis.document
  const element = tag => ({tag, dataset: {}, children: [], append(...children) {this.children.push(...children)}, replaceChildren(...children) {this.children = children}})
  globalThis.document = {createElement: element}
  view.widget = kind => element(kind)
  view.renderContent = (_, summary, records, state, select) => captured.push({records, select})
  view.renderQueryTable = (_, result, select) => captured.push({result, select})
  view.renderQueryGroups = (_, result) => captured.push({groups: result.groups})
  view.select = id => {view.selected = id}
  const root = {widget: "layout", binding: "stack", visible: "always", children: [
    {id: "list", widget: "record_list", binding: "query", query: "priority", command: "select", visible: "always"},
    {id: "table", widget: "query_table", binding: "query", query: "priority", command: "select", visible: "always"},
    {id: "groups", widget: "query_groups", binding: "query", query: "priority", visible: "always"},
    {id: "count", widget: "query_count", binding: "query", query: "priority", visible: "always"}
  ]}
  try {
    const parent = element("div")
    view.renderEditorComposition(parent, root, view.projectEditorEnvironment())
    assert.deepEqual(captured[0].records.map(record => record.id), [tin, iron])
    assert.deepEqual(captured[1].result.rows, [{id: tin, values: [3]}, {id: iron, values: [2]}])
    captured[1].select(tin)
    assert.deepEqual(view.selected, tin)
    assert.deepEqual(captured[2].groups, [{value: "ore", count: 2}])
    assert.equal(parent.children[0].children[3].children[1].children[0].textContent, "2")
    assert.equal(view.queryValue(false), "false")
    assert.equal(view.queryValue(0), "0")
    assert.equal(view.queryValue(null), "Not supplied")
  } finally {globalThis.document = previousDocument}
})

test("Carbn query-only invalidation renders the custom surface without rebuilding standard regions", () => {
  const {view} = setup()
  delete view.render
  const called = []
  view.reactivity = {invalidate: () => ["project_surface"]}
  view.renderProjectSurface = () => called.push("surface")
  view.renderGraph = () => called.push("graph")
  view.renderInspector = () => called.push("inspector")
  view.render("selection")
  assert.deepEqual(called, ["surface"])
})

test("query aggregate widgets render the authoritative totals and grouped values", () => {
  const {view} = setup()
  const element = (tag, text) => ({tag, text, children: [], append(...children) {this.children.push(...children)}})
  view.widget = kind => element(kind)
  view.tablePart = (tag, text) => element(tag, text)
  const result = {group_by: "category", aggregates: [{label: "Net"}, {label: "Known"}], totals: [null, 0],
    groups: [{value: "ore", count: 2, values: [null, 0]}]}
  const summary = element("div"), grouped = element("div")
  view.renderQuerySummary(summary, result)
  view.renderQueryGroups(grouped, result)
  assert.deepEqual(summary.children[0].children[0].children.map(row => row.children.map(cell => cell.text)),
    [["Net", "Not supplied"], ["Known", "0"]])
  assert.deepEqual(grouped.children[0].children[0].children[0].children.map(cell => cell.text),
    ["category", "Count", "Net", "Known"])
  assert.deepEqual(grouped.children[0].children[1].children[0].children.map(cell => cell.text),
    ["ore", "2", "Not supplied", "0"])
})

test("comparison tables retain independent scenario values, counts and unknown totals", () => {
  const {view} = setup()
  const element = (tag, text) => ({tag, text, children: [], append(...children) {this.children.push(...children)}})
  view.widget = kind => element(kind)
  view.tablePart = (tag, text) => element(tag, text)
  const result = {aggregates: [{label: "Mean net"}], scenarios: [
    {id: "baseline", parameters: {speed: 1, ingredient_cost: 1}, count: 1, totals: [2]},
    {id: "scarce_ingredients", parameters: {speed: 1, ingredient_cost: 1.5}, count: 0, totals: [null]}
  ]}
  const parent = element("div")
  view.renderQueryCompare(parent, result)
  const [head, body] = parent.children[0].children
  assert.deepEqual(head.children[0].children.map(cell => cell.text), ["Scenario", "speed", "ingredient cost", "Matching records", "Mean net"])
  assert.deepEqual(body.children.map(row => row.children.map(cell => cell.text)),
    [["baseline", "1", "1", "1", "2"], ["scarce ingredients", "1", "1.5", "0", "Not supplied"]])
})

test("production plan renders authoritative quantities, gate state and unresolved diagnostics", () => {
  const {view} = setup()
  const element = (tag, text) => ({tag, text, children: [], append(...children) {this.children.push(...children)}})
  const previousDocument = globalThis.document
  globalThis.document = {createElement: element}
  view.widget = kind => element(kind)
  view.tablePart = (tag, text) => element(tag, text)
  view.label = id => id.join("/")
  try {
    const result = {target: ["item", "iron"], quantity: 100, status: "unresolved", external: [{id: ["item", "ore"], quantity: 200, unit_value: 2, value: 400}],
      steps: [], surplus: [], production_seconds: null, total_batches: null, gates: [
        {process: ["action", "smelt"], field: "alternatives", match: "any", targets: [["milestone", "forge"], ["milestone", "furnace"]], reachable: false}
      ], diagnostics: [{kind: "ambiguous_recipe", id: ["item", "coal"], candidates: [["action", "mine"], ["action", "buy"]]}]}
    const parent = element("div")
    view.renderProductionPlan(parent, result)
    assert.match(parent.children[1].textContent, /partial/)
    assert.deepEqual(parent.children[2].children[1].children[0].children.map(cell => cell.text), ["item/ore", "200", "2", "400"])
    assert.deepEqual(parent.children[4].children[1].children[0].children.map(cell => cell.text), ["Not supplied", "Not supplied", "Not supplied"])
    assert.deepEqual(parent.children[5].children[1].children[0].children.map(cell => cell.text),
      ["action/smelt", "alternatives", "milestone/forge OR milestone/furnace", "Blocked"])
    assert.match(parent.children[6].textContent, /ambiguous recipe.*action\/mine, action\/buy/)
  } finally {globalThis.document = previousDocument}
})

test("pacing widget reports model totals, gate status and backend-ranked bottlenecks", () => {
  const {view} = setup()
  const element = (tag, text) => ({tag, text, children: [], append(...children) {this.children.push(...children)}})
  const previousDocument = globalThis.document
  globalThis.document = {createElement: element}
  view.widget = kind => element(kind)
  view.tablePart = (tag, text) => element(tag, text)
  view.label = id => id.join("/")
  try {
    const pacing = {status: "estimated", gate_status: "blocked", acquisition_seconds: 600, production_elapsed_seconds: 300,
      modeled_elapsed_seconds: 900, units_per_hour: 400,
      acquisitions: [{id: ["item", "ore"], quantity: 200, seconds_per_unit: 3, seconds: 600}],
      stages: [{process: ["action", "smelt"], batches: 100, capacity: 2, waves: 50, seconds_per_batch: 6, seconds: 300}],
      bottlenecks: [{id: ["item", "ore"], kind: "acquisition", seconds: 600, share: 2/3}]}
    const parent = element("div")
    view.renderProductionPacing(parent, pacing)
    assert.match(parent.children[0].textContent, /estimated.*blocked/)
    assert.deepEqual(parent.children[2].children[1].children[0].children.map(cell => cell.text), ["600", "300", "900", "400"])
    assert.deepEqual(parent.children[4].children[1].children[0].children.map(cell => cell.text), ["action/smelt", "100", "2", "50", "6", "300"])
    assert.deepEqual(parent.children[5].children[1].children[0].children.map(cell => cell.text), ["item/ore", "acquisition", "600", "66.7%"])
  } finally {globalThis.document = previousDocument}
})

test("sensitivity widget switches metrics using authoritative deltas and slopes", () => {
  const {view} = setup()
  const element = (tag, text) => ({tag, text, children: [], listeners: {}, append(...children) {this.children.push(...children)},
    replaceChildren(...children) {this.children = children}, addEventListener(name, callback) {this.listeners[name] = callback}})
  const previousDocument = globalThis.document
  globalThis.document = {createElement: element}
  view.widget = (kind, text) => element(kind, text)
  view.tablePart = (tag, text) => element(tag, text)
  view.valueInput = (_, value) => Object.assign(element("select"), {value})
  try {
    const result = {sweeps: [{id: "speed", parameter: "speed", based_on: "baseline", anchor_parameters: {speed: 1},
      anchor_outputs: [1, 20], metrics: [{kind: "count", name: "count", label: "Matching records"}, {kind: "aggregate", name: "net", label: "Net value"}],
      points: [{value: 1, outputs: [1, 20], delta: [0, 0], slope: [null, null]},
        {value: 2, outputs: [0, null], delta: [-1, null], slope: [-1, null]}]}]}
    const parent = element("div"), state = {}
    view.renderQuerySweep(parent, result, state)
    const rows = table => table.children[1].children.map(row => row.children.map(cell => cell.text))
    assert.deepEqual(rows(parent.children[2]), [["Anchor", "1", "20"], ["1", "1", "20"], ["2", "0", "Not supplied"]])
    const select = parent.children[4], detail = parent.children[5]
    assert.equal(select.value, "1")
    assert.deepEqual(rows(detail.children[0]), [["1", "20", "0", "Not supplied"], ["2", "Not supplied", "Not supplied", "Not supplied"]])
    select.value = "0"; select.listeners.change()
    assert.deepEqual(rows(detail.children[0]), [["1", "1", "0", "Not supplied"], ["2", "0", "-1", "-1"]])
    const rerender = element("div")
    view.renderQuerySweep(rerender, result, state)
    assert.equal(rerender.children[4].value, "0")
  } finally {globalThis.document = previousDocument}
})

test("classification matrix displays authoritative coverage distinctions", () => {
  const {view} = setup()
  const element = (tag, text) => ({tag, text, dataset: {}, children: [], append(...children) {this.children.push(...children)}})
  const previousDocument = globalThis.document
  globalThis.document = {createElement: element}
  view.widget = kind => element(kind)
  view.tablePart = (tag, text) => element(tag, text)
  try {
    const parent = element("div")
    view.renderClassificationMatrix(parent, {status: "ready", missing_rows: [], missing_columns: [], unresolved_rules: [],
      rows: [{id: "tin", label: "Tin"}], columns: [{id: "ore", label: "Ore"}, {id: "bar", label: "Bar"}, {id: "weapon", label: "Weapon"}],
      cells: [[{status: "missing", count: 0}, {status: "present", count: 2}, {status: "not_applicable", count: 0}]],
      unclassified: 1, outside_axes: 0})
    const cells = parent.children[0].children[0].children[1].children[0].children
    assert.deepEqual(cells.map(cell => cell.text), ["Tin", "Missing", "Present · 2", "N/A"])
    assert.deepEqual(cells.slice(1).map(cell => cell.dataset.coverage), ["missing", "present", "not_applicable"])
    assert.match(parent.children[1].textContent, /1 incompletely classified/)
  } finally {globalThis.document = previousDocument}
})

function interactiveElement(tag, text) {
  return {tag, textContent: text, children: [], attributes: {}, listeners: {}, dataset: {}, style: {}, value: "",
    append(...children) {this.children.push(...children)},
    replaceChildren(...children) {this.children = children},
    setAttribute(name, value) {this.attributes[name] = value},
    addEventListener(name, listener) {this.listeners[name] = listener},
    classList: {add() {}}, focus() {},
    querySelector(selector) {return descendants(this).find(node => node.tag === selector)}
  }
}
function descendants(node) {
  return [node, ...node.children.flatMap(descendants)]
}
function interactiveView(view) {
  view.widget = (kind, text) => interactiveElement(["link", "primary", "button", "danger"].includes(kind) ? "button" : kind, text)
  view.tablePart = interactiveElement
  return node => descendants(node)
}
test("catalog editor mounts just one schema-derived form, supports navigation, filtering, and edits", () => {
  const {view} = setup()
  const previousDocument = globalThis.document
  const previousWindow = globalThis.window
  globalThis.document = {createElement: interactiveElement}
  globalThis.window = {confirm: () => true}
  const all = interactiveView(view), parent = interactiveElement("div"), state = {}
  const catalog = {definition: "metal", properties: [{name: "display", base: "string", required: true}, {name: "rank", base: "integer", minimum: 1, required: true}],
    entries: [{id: "iron", display: "Iron", count: 2, fields: {display: "Iron", rank: 2}}, {id: "copper", display: "Copper", count: 0, fields: {display: "Copper", rank: 1}}]}
  const habitat = {definition: "habitat", properties: [{name: "display", base: "string", required: true}],
    entries: [{id: "lake", display: "Lake", count: 1, fields: {display: "Lake"}}]}
  const calls = []
  view.edit = (operation, after) => {calls.push(operation); after?.()}
  const button = text => all(parent).find(n => n.tag === "button" && n.textContent === text)
  const input = label => all(parent).find(n => n.attributes["aria-label"] === label)
  const enter = (node, value) => {node.value = value; node.listeners.input()}
  const submit = () => all(parent).find(n => n.tag === "form").listeners.submit({preventDefault() {}})
  try {
    view.renderCategories(parent, state, [catalog, habitat])
    assert.equal(all(parent).filter(n => n.tag === "form").length, 1)
    assert.equal(input("rank").type, "number")
    enter(input("rank"), "3")
    submit()
    assert.deepEqual(calls.pop(), {kind: "catalog", action: "define", catalog: "metal", value: "iron", fields: {display: "Iron", rank: "3"}})
    button("habitat (1)").listeners.click()
    assert.equal(input("rank"), undefined)
    assert.equal(input("Display name").value, "Lake")
    button("metal (2)").listeners.click()
    assert.equal(input("Display name").value, "Iron")
    enter(input("Search metal"), "copp")
    assert.ok(button("Copper"))
    assert.equal(button("Iron"), undefined)
    button("Copper").listeners.click()
    assert.equal(input("Display name").value, "Copper")
    button("New entry").listeners.click()
    enter(input("Display name"), "Cold Iron")
    assert.equal(input("Catalog identity").value, "cold_iron")
    enter(input("rank"), "5")
    enter(input("Catalog identity"), "iron")
    submit()
    assert.equal(calls.length, 0, "duplicate create must not overwrite an existing entry")
    enter(input("Catalog identity"), "cold_iron")
    submit()
    assert.deepEqual(calls.pop(), {kind: "catalog", action: "define", catalog: "metal", value: "cold_iron", fields: {display: "Cold Iron", rank: "5"}})
    view.renderCategories(parent, state, [catalog, habitat])
    button("Copper").listeners.click()
    button("Rename identity").listeners.click()
    enter(input("Catalog identity"), "bronze")
    submit()
    assert.deepEqual(calls.pop(), {kind: "catalog", action: "rename", catalog: "metal", value: "copper", new_value: "bronze"})
  } finally {globalThis.document = previousDocument; globalThis.window = previousWindow}
})

test("authored tab layouts mount only the active child and remember nested choices across projections", () => {
  const {view} = setup()
  const previousDocument = globalThis.document
  globalThis.document = {createElement: interactiveElement}
  const all = interactiveView(view)
  const message = (id, display, visible = "always") => ({id, widget: "message", binding: "none", visible, display})
  const nested = {id: "nested", widget: "layout", binding: "tabs", visible: "always", display: "Nested",
    children: [message("one", "One"), message("two", "Two"), message("hidden", "Hidden", "selected")]}
  const root = {id: "root", widget: "layout", binding: "tabs", visible: "always", children: [message("first", "First"), nested]}
  const environment = {visibility: {always: true, selected: false}, bindings: {}, commands: {}}
  const parent = interactiveElement("div")
  const click = text => all(parent).find(n => n.tag === "button" && n.textContent === text).listeners.click()
  const paragraphs = () => all(parent).filter(n => n.tag === "p").map(n => n.textContent)
  try {
    view.renderEditorComposition(parent, root, environment)
    assert.deepEqual(paragraphs(), ["First"])
    click("Nested"); assert.deepEqual(paragraphs(), ["One"])
    click("Two"); assert.deepEqual(paragraphs(), ["Two"])
    assert.ok(!all(parent).some(n => n.textContent === "Hidden"))
    click("First"); assert.deepEqual(paragraphs(), ["First"])
    click("Nested"); assert.deepEqual(paragraphs(), ["Two"])
    parent.replaceChildren(); view.renderEditorComposition(parent, root, environment)
    assert.deepEqual(paragraphs(), ["Two"])
  } finally {globalThis.document = previousDocument}
})


test("native property navigation mounts only a clicked field and preserves the edit target", () => {
  const {view} = setup()
  const id = ["friendly", "Missile"]
  view.data = fixture()
  view.data.native_import = {partial: true, opaque_fields: [{id, field: "damage", line: 14}]}
  view.data.definitions = [{name: "friendly", properties: [
    {name: "speed", base: "decimal"}, {name: "range", base: "decimal"}, {name: "damage", base: "decimal"}
  ]}]
  const previousDocument = globalThis.document
  globalThis.document = {createElement: interactiveElement}
  const all = interactiveView(view)
  const edits = []
  view.edit = op => edits.push(op)
  const data = {record: {id, fields: {speed: 19, range: 22}},
    property_modes: {speed: {writable: true, removable: false}, range: {writable: true}, damage: {writable: false}}}
  const root = interactiveElement("div")
  const click = label => all(root).find(node => node.tag === "button" && node.textContent === label).listeners.click()
  const forms = () => all(root).filter(node => node.tag === "form")
  try {
    view.renderRecordProperties(root, data)
    assert.equal(forms().length, 0)
    assert.ok(all(root).some(node => node.textContent === "19"))
    click("speed")
    assert.equal(forms().length, 1)
    forms()[0].children[1].value = "20"
    forms()[0].listeners.submit({preventDefault() {}})
    assert.deepEqual(edits, [{kind: "property", id, field: "speed", value: "20"}])
    click("Back to list"); assert.equal(forms().length, 0)
    click("range")
    assert.equal(forms().length, 1)
    assert.equal(forms()[0].children[1].value, "22")
    root.replaceChildren(); view.renderRecordProperties(root, data)
    assert.equal(forms()[0].children[1].value, "22")
    click("Back to list"); click("damage")
    assert.equal(forms().length, 0)
    assert.ok(all(root).some(node => /Computed or unsupported/.test(node.textContent || "")))
    const create = interactiveElement("div")
    view.renderCreate(create)
    assert.match(create.children[0].textContent, /existing literals only/)
  } finally {globalThis.document = previousDocument}
})

test("authored navigation opens one labeled section and follows typed record links", () => {
  const {view} = setup()
  const previousDocument = globalThis.document
  globalThis.document = {createElement: interactiveElement}
  const all = interactiveView(view), root = interactiveElement("div")
  const surface = {id: "root", widget: "layout", binding: "navigation", visible: "always", children: [
    {id: "monsters", widget: "layout", binding: "stack", display: "Monsters", visible: "always", children: [
      {id: "list", widget: "record_list", binding: "records", definition: "monster", visible: "always"}]},
    {id: "story", widget: "message", display: "Story", visible: "always"},
    {id: "hidden", widget: "message", display: "Hidden", visible: "selected"}]}
  const environment = {visibility: {always: true, selected: false}, bindings: {}, commands: {},
    renderers: {record_list: el => el.append(interactiveElement("form"))}}
  const render = () => {root.replaceChildren(); view.renderEditorComposition(root, surface, environment)}
  const click = label => all(root).find(node => node.tag === "button" && node.textContent === label).listeners.click()
  const forms = () => all(root).filter(node => node.tag === "form")
  try {
    render()
    assert.equal(forms().length, 0)
    assert.ok(!all(root).some(node => node.textContent === "Hidden"))
    click("Monsters"); assert.equal(forms().length, 1)
    click("Story"); assert.equal(forms().length, 0)
    view.openRecordSection(surface, ["monster", "mouse"]); render()
    assert.equal(forms().length, 1)
    click("Monsters"); assert.equal(forms().length, 0)
  } finally {globalThis.document = previousDocument}
})

test("native structured and formula edits submit revision-local source paths", () => {
  const {view} = setup()
  const oldDocument = globalThis.document
  const element = interactiveElement
  globalThis.document = {createElement: element, createElementNS: (_, tag) => element(tag)}
  interactiveView(view)
  view.valueInput = (_, value) => ({value: String(value)})
  view.renderProjectionTable = () => {}
  const edits = []
  view.edit = operation => edits.push(operation)
  const descendants = node => [node, ...(node.children || []).flatMap(descendants)]
  try {
    const root = element("div")
    view.renderNativeField(root, {id: ["recipe", "potion"], field: "inputs", view: "tree",
      tree: {kind: "map", entries: [{key: "herb", child: {kind: "leaf", type: "integer", value: 2, path: [0]}}]}})
    assert.equal(descendants(root).filter(node => node.tag === "form").length, 0)
    descendants(root).find(node => node.tag === "button" && node.textContent === "herb").listeners.click()
    const leafForm = descendants(root).find(node => node.tag === "form")
    leafForm.children[1].value = "3"
    leafForm.listeners.submit({preventDefault() {}})
    assert.deepEqual(edits[0], {kind: "native_field", id: ["recipe", "potion"], field: "inputs", path: [0], value: "3"})
    view.renderNativeField(root, {id: ["friendly", "Missile"], field: "damage", view: "formula",
      source: "->(rank) { rank * 2 }", points: [{inputs: {rank: 1}, value: 2}, {inputs: {rank: 2}, value: 4}]})
    const formulaForm = descendants(root).filter(node => node.tag === "form")[1]
    formulaForm.children[1].value = "->(rank) { rank * 3 }"
    formulaForm.listeners.submit({preventDefault() {}})
    assert.deepEqual(edits[1], {kind: "native_field", id: ["friendly", "Missile"], field: "damage", path: [], value: "->(rank) { rank * 3 }"})
    assert.ok(descendants(root).some(node => node.tag === "polyline"))
  } finally {globalThis.document = oldDocument}
})

test("loading and discarding repaint both Ruby editors without creating drafts", async () => {
  const {view, source, meta} = setup()
  const paints = []
  for (const input of [source, meta]) {
    input.addEventListener("source:replace", () => paints.push(input.value))
  }
  await view.reset()
  source.value = "item :tin"
  meta.value = "domain :craft"
  view.discard()
  assert.deepEqual(paints, ["old source", "old meta", "old source", "old meta"])
  assert.equal(view.dirty, false)
})
