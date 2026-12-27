const NS = "http://www.w3.org/2000/svg"
const key = id => JSON.stringify(id)
const same = (a, b) => key(a) === key(b)
const title = value => String(value ?? "").replaceAll("_", " ")
const html = (tag, text, cls) => {
  const node = document.createElement(tag)
  if (text !== undefined) node.textContent = text
  if (cls) node.className = cls
  return node
}
const svg = (tag, attrs = {}, text) => {
  const node = document.createElementNS(NS, tag)
  Object.entries(attrs).forEach(([name, value]) => node.setAttribute(name, String(value)))
  if (text !== undefined) node.textContent = text
  return node
}

// Programmatic changes need a repaint without marking a new draft.
function setSource(input, value) {
  input.value = value
  input.dispatchEvent(new Event("source:replace", { bubbles: true }))
}

// Layout only: semantics, audits, and reachability are provided by Ruby.
// Kahn ranks the acyclic portion; remaining components are displayed in
// their own column rather than falsely interpreting a cycle as a tree.
export function layoutGraph(nodes, edges) {
  const ids = nodes.map(node => key(node.id))
  const index = new Map(ids.map((id, i) => [id, i]))
  const incoming = ids.map(() => 0), outgoing = ids.map(() => [])
  edges.forEach(edge => {
    const a = index.get(key(edge.source)), b = index.get(key(edge.target))
    if (a === undefined || b === undefined) return
    incoming[b]++
    outgoing[a].push(b)
  })
  const degree = incoming.map((n, i) => n + outgoing[i].length)
  const queue = ids.map((_, i) => i).filter(i => incoming[i] === 0 && degree[i] > 0)
  const ranks = ids.map(() => 0), seen = new Set()
  for (let cursor = 0; cursor < queue.length; cursor++) {
    const i = queue[cursor]
    seen.add(i)
    for (const next of outgoing[i]) {
      ranks[next] = Math.max(ranks[next], ranks[i] + 1)
      if (--incoming[next] === 0) queue.push(next)
    }
  }
  const max = Math.max(-1, ...[...seen].map(i => ranks[i]))
  const cyclic = ids.map((_, i) => i).filter(i => degree[i] && !seen.has(i))
  const isolated = ids.map((_, i) => i).filter(i => !degree[i])
  cyclic.forEach(i => { ranks[i] = max + 1 })
  isolated.forEach(i => { ranks[i] = max + (cyclic.length ? 2 : 1) })
  const columns = new Map()
  nodes.forEach((node, i) => {
    const col = ranks[i]
    if (!columns.has(col)) columns.set(col, [])
    columns.get(col).push(node)
  })
  const positions = new Map(), width = 150, height = 48
  for (const [rank, column] of columns) {
    column.forEach((node, i) => positions.set(key(node.id), {
      x: 22 + rank * 202, y: 22 + i * 72, width, height
    }))
  }
  return {
    positions,
    width: Math.max(340, 64 + Math.max(0, ...columns.keys()) * 202 + width),
    height: Math.max(260, 40 + Math.max(0, ...[...columns.values()].map(col => col.length)) * 72)
  }
}

export class WorkbenchView {
  constructor(root, urls, fetcher = globalThis.fetch.bind(globalThis)) {
    this.root = root
    this.urls = urls
    this.fetcher = fetcher
    this.targets = Object.fromEntries([...root.querySelectorAll("[data-workbench-target]")]
      .map(el => [el.dataset.workbenchTarget, el]))
    this.selected = null
    this.viewName = null
    this.viewSelections = new Map()
    this.panelSelections = new Map()
    this.layoutKey = null
    this.analysisCards = new Map([...root.querySelectorAll("[data-workbench-panel]")].map(el => [el.dataset.workbenchPanel, el]))
    this.data = null
    this.pendingSeeds = null
    this.createType = null
    this.contentFilter = ""
    this.busy = false
    this.disposed = false
    this.draftEpoch = 0
    this.draftProjection = null
    this.metaEditor = null
    this.metaPath = []
    this.surfaceStates = new Map()
    this.catalogState = {}
  }

  widget(name, text, cls) {
    const template = this.root.querySelector('[data-workbench-widget="' + name + '"]')
    const node = template?.content.firstElementChild?.cloneNode(false)
    if (!node) throw new Error("Missing RetroUI widget: " + name)
    if (text !== undefined) node.textContent = text
    if (cls) node.classList.add(...cls.split(" "))
    return node
  }
  tablePart(tag, text) {
    const template = this.root.querySelector('[data-workbench-widget="table"]')
    const prototype = template?.content.querySelector(tag)
    if (!prototype) throw new Error("Missing RetroUI table part: " + tag)
    const node = prototype.cloneNode(false)
    if (text !== undefined) node.textContent = text
    return node
  }
  button(text, action, cls = "cw-link") {
    const name = {"cw-link": "link", "cw-button": "button", "cw-button cw-primary": "primary", "cw-button cw-danger": "danger"}[cls]
    const node = this.widget(name, text)
    node.addEventListener("click", action)
    return node
  }

  dispose() { this.disposed = true; this.abort?.abort(); this.cancelDraft(); this.reactivity?.close?.() }
  status(message, error = false) {
    this.targets.status.textContent = message
    this.targets.status.classList.toggle("cw-error", error)
  }
  get dirty() {
    return !!this.data && (this.targets.source.value !== this.data.source || this.targets.metaSource.value !== this.data.meta_source || this.pendingSeeds !== null)
  }
  setBusy(busy) {
    this.busy = busy
    this.root.setAttribute("aria-busy", String(busy))
    this.root.querySelectorAll("button, input, select, textarea").forEach(el => { el.disabled = busy })
  }
  async request(url, body, after) {
    if (this.busy || this.disposed) return
    this.cancelDraft()
    this.abort = new AbortController()
    this.setBusy(true)
    this.status("Updating projection…")
    try {
      const headers = { Accept: "application/json" }
      if (body !== undefined) {
        headers["Content-Type"] = "application/json"
        const token = document.querySelector('meta[name="csrf-token"]')?.content
        if (token) headers["X-CSRF-Token"] = token
      }
      const response = await this.fetcher(url, {
        method: body === undefined ? "GET" : "POST", headers,
        body: body === undefined ? undefined : JSON.stringify(body),
        signal: this.abort.signal, credentials: "same-origin"
      })
      const result = await response.json()
      if (!response.ok) throw new Error(result.error || "Request failed")
      if (this.disposed) return
      this.data = result
      this.draftProjection = null
      this.pendingSeeds = null
      setSource(this.targets.source, result.source)
      setSource(this.targets.metaSource, result.meta_source)
      this.metaEditor = result.meta_editor
      this.metaPath = []
      if (after) after(result)
      this.reconcileView()
      this.render()
      this.status("Saved revision " + result.revision_number + " · " + result.revision.slice(0, 10))
    } catch (error) {
      if (!this.disposed && error.name !== "AbortError") this.status(error.message || "Unable to update projection", true)
    } finally {
      if (!this.disposed) this.setBusy(false)
    }
  }
  reset() { return this.request(this.urls.initial, undefined, () => { this.selected = null; this.viewSelections.clear(); this.panelSelections.clear(); this.surfaceStates.clear(); this.catalogState = {} }) }
  apply() {
    if (!this.data) return
    return this.request(this.urls.preview, { source: this.targets.source.value, meta_source: this.targets.metaSource.value, seeds: this.pendingSeeds ?? this.data.seeds, expected_revision_id: this.data.revision_id })
  }
  discard() {
    if (!this.data || this.busy) return
    this.cancelDraft()
    this.draftProjection = null
    setSource(this.targets.source, this.data.source)
    setSource(this.targets.metaSource, this.data.meta_source)
    this.metaEditor = this.data.meta_editor
    this.metaPath = []
    this.pendingSeeds = null
    this.render()
    this.status("Saved revision " + this.data.revision_number + " · Draft discarded")
  }
  cancelDraft() {
    clearTimeout(this.draftTimer)
    this.draftAbort?.abort()
    this.draftEpoch++
  }
  draftChanged() {
    if (!this.data || this.busy || this.disposed) return
    this.cancelDraft()
    if (this.targets.metaEditor && this.metaEditor?.source !== this.targets.metaSource.value) this.renderMetaEditor()
    if (this.targets.projectSurface && this.surfaceCurrent !== this.projectSurfaceCurrent()) this.renderProjectSurface()
    if (!this.dirty) {
      if (this.draftProjection) { this.draftProjection = null; this.render() }
      this.status("Saved revision " + this.data.revision_number + " · " + this.data.revision.slice(0, 10))
      return
    }
    this.status("Unapplied draft · validating…")
    if (this.urls.draft || this.reactivity?.preview) {
      const epoch = this.draftEpoch
      this.draftTimer = setTimeout(() => this.previewDraft(epoch), this.reactivity?.preview ? 0 : 150)
    }
  }
  async previewDraft(epoch = this.draftEpoch) {
    if (!this.data || this.busy || this.disposed || epoch !== this.draftEpoch) return
    const abort = new AbortController()
    this.draftAbort = abort
    const source = this.targets.source.value
    const meta_source = this.targets.metaSource.value
    const seeds = this.pendingSeeds ?? this.data.seeds
    const base = this.data.revision_id
    const stale = () => this.disposed || epoch !== this.draftEpoch || source !== this.targets.source.value || meta_source !== this.targets.metaSource.value || base !== this.data.revision_id
    // The worker is a pure projection engine. It cannot write to the API.
    if (this.reactivity?.preview) {
      try {
        const result = await this.reactivity.preview({source, meta_source, seeds}, abort.signal)
        if (stale()) return
        if (!result.ok) {
          this.status("Unsaved draft: " + result.error + " · Showing last valid projection", true)
          return
        }
        const previous = this.projection
        const deltaMatches = result.previous?.revision === previous.revision &&
          result.previous?.meta_revision === previous.meta_revision && same(result.previous?.seeds, previous.seeds)
        this.draftProjection = result.projection
        this.render("projection", deltaMatches ? result.regions : undefined)
        this.status("Valid unsaved draft · Local preview; save to create a revision")
        return
      } catch (error) {
        if (stale() || error.name === "AbortError") return
        this.reactivity?.close?.()
        this.reactivity = null
        if (this.root.dataset) this.root.dataset.reactivity = "fallback"
        console.warn("Local projection failed; using Rails preview", error)
      }
    }
    if (!this.urls.draft || stale()) return
    const headers = { Accept: "application/json", "Content-Type": "application/json" }
    const token = document.querySelector('meta[name="csrf-token"]')?.content
    if (token) headers["X-CSRF-Token"] = token
    try {
      const response = await this.fetcher(this.urls.draft, {
        method: "POST", headers, credentials: "same-origin", signal: abort.signal,
        body: JSON.stringify({source, meta_source, seeds, expected_revision_id: base})
      })
      const result = await response.json()
      if (stale()) return
      if (!response.ok) throw new Error(result.error || "Draft validation failed")
      if (result.base_revision_id !== base) return
      this.draftProjection = result
      this.render()
      this.status("Valid unsaved draft · Server preview; save to create a revision")
    } catch (error) {
      if (!stale() && error.name !== "AbortError") {
        this.status("Unsaved draft: " + error.message + " · Showing last valid projection", true)
      }
    }
  }

  changeSeeds(seeds) {
    if (!this.data || this.busy) return
    if (this.dirty) {
      this.pendingSeeds = seeds
      this.renderSeeds()
      this.draftChanged()
      return
    }
    return this.request(this.urls.preview, { source: this.data.source, meta_source: this.data.meta_source, seeds, expected_revision_id: this.data.revision_id })
  }
  edit(operation, after) {
    if (this.dirty) { this.status("Apply or discard the draft before editing the current projection.", true); return }
    return this.request(this.urls.edit, { expected_revision_id: this.data.revision_id, revision: this.data.revision, operation }, after)
  }
  select(id, focusGraph = false) {
    if (!this.data || this.busy) return
    this.selected = id
    this.viewSelections.set(this.viewName, id)
    this.openRecordSection(this.view.surface, id)
    this.render("selection")
    if (focusGraph) [...this.targets.graph.querySelectorAll("[data-node-key]")]
      .find(el => el.dataset.nodeKey === key(id))?.focus()
  }
  // A link in a query table can lead directly to the authored record browser
  // instead of selecting a record invisibly behind another section.
  openRecordSection(surface, id) {
    const contains = component => component.widget === "record_list" && component.definition === id?.[0] ||
      (component.children || []).some(contains)
    if (!surface || !contains(surface)) return
    if (surface.binding === "navigation") {
      const state = this.surfaceState(surface)
      const matches = surface.children.filter(contains)
      const selected = matches.find(child => child.id === state.activeChoice) || (matches.length === 1 ? matches[0] : null)
      if (selected) {
        state.activeChoice = selected.id
        this.openRecordSection(selected, id)
      }
    } else if (surface.binding !== "tabs") {
      for (const child of surface.children || []) this.openRecordSection(child, id)
    }
  }
  panelSelection(kind) {
    return this.view.shared_selection ? this.selected : this.panelSelections.get(key([this.viewName, kind]))
  }
  selectPanel(id, kind, focusGraph = true) {
    if (!this.data || this.busy) return
    if (this.view.shared_selection) return this.select(id, focusGraph && kind === "dependency_graph")
    this.panelSelections.set(key([this.viewName, kind]), id)
    if (kind === "dependency_graph") {
      this.renderGraph()
      const node = [...this.targets.graph.querySelectorAll("[data-node-key]")].find(el => el.dataset.nodeKey === key(id))
      if (focusGraph) node?.focus()
    } else if (kind === "coverage_matrix") this.renderCoverage()
    this.renderProjectSurface()
  }
  get projection() { return this.draftProjection || this.data }
  get views() { return this.projection?.snapshot?.views || {} }
  get view() { return this.views[this.viewName] || {} }
  get chart() { return this.projection?.charts?.[this.viewName] || {nodes: [], edges: []} }
  panel(kind) { return Object.values(this.view.panels || {}).find(panel => panel.kind === kind)?.data }
  node(id) { return this.chart.nodes.find(node => same(node.id, id)) }
  reconcileView() {
    const names = Object.keys(this.views)
    if (!names.includes(this.viewName)) {
      this.viewName = names[0] ?? null
      this.selected = this.viewSelections.get(this.viewName) ?? null
    }
    const known = id => (this.view.inspectors || []).some(entry => same(entry.id, id)) || this.chart.nodes.some(node => same(node.id, id))
    if (!known(this.selected)) {
      this.selected = this.chart.nodes.find(node => node.focused && this.chart.edges.some(edge => same(edge.target, node.id)))?.id
        || this.chart.nodes[0]?.id || this.view.inspectors?.find(entry => !this.isCatalog(entry.id[0]))?.id || null
    }
    this.viewSelections.set(this.viewName, this.selected)
  }
  selectView(name) {
    if (!Object.hasOwn(this.views, name) || this.busy || name === this.viewName) return
    this.viewSelections.set(this.viewName, this.selected)
    this.viewName = name
    this.selected = this.viewSelections.get(name) ?? null
    this.reconcileView()
    this.render("projection", ["content", "categories", "create", "graph", "inspector", "coverage", "audit", "seeds", "project_surface"])
  }
  renderAnalysisLayout() {
    const selector = this.targets.viewSelector
    const container = this.targets.analysisPanels
    if (!selector || !container) return
    const names = Object.keys(this.views)
    const input = this.widget("select")
    input.setAttribute("aria-label", "Workbench analysis view")
    names.forEach(name => input.append(new Option(title(name), name)))
    input.value = this.viewName
    input.disabled = this.busy
    input.addEventListener("change", () => this.selectView(input.value))
    selector.replaceChildren(this.widget("label", "Analysis view"), input)
    // Reuse trusted ViewComponent cards; only the compiled panel kinds
    // determine their visibility, order and labels, never authored HTML.
    for (const card of this.analysisCards.values()) card.hidden = true
    for (const [name, panel] of Object.entries(this.view.panels || {})) {
      const card = this.analysisCards.get(panel.kind)
      if (!card) continue
      card.hidden = false
      const heading = card.querySelector("h2")
      if (heading) heading.textContent = title(name)
      container.append(card)
    }
    const empty = this.targets.analysisEmpty
    if (empty) empty.hidden = [...this.analysisCards.values()].some(card => !card.hidden)
  }
  label(id) {
    const entry = this.view.inspectors?.find(candidate => same(candidate.id, id))
    return this.node(id)?.label || entry?.data?.record?.fields?.display || id?.join(" / ") || "Unknown"
  }
  selectButton(id) { return this.button(this.label(id), () => this.select(id)) }
  render(signal = "projection", changedRegions) {
    let regions = changedRegions
    try {
      regions ??= this.reactivity?.invalidate(signal)
    } catch (error) {
      this.reactivity = null
      if (this.root.dataset) this.root.dataset.reactivity = "fallback"
      console.warn("Carbn invalidation failed; using direct renderer", error)
    }
    regions ??= ["content", "categories", "create", "graph", "inspector", "coverage", "audit", "seeds", "project_surface"]
    if (signal === "projection") {
      const previousView = this.viewName
      this.reconcileView()
      const nextLayout = key([this.viewName, this.view.panels && Object.entries(this.view.panels).map(([name, panel]) => [name, panel.kind]), this.view.shared_selection])
      if (previousView !== this.viewName || this.layoutKey !== nextLayout) regions = ["content", "categories", "create", "graph", "inspector", "coverage", "audit", "seeds", "project_surface"]
      this.layoutKey = nextLayout
      this.renderMetaSummary()
      this.renderMetaEditor()
      this.renderAnalysisLayout()
    }
    for (const region of regions) {
      if (region === "project_surface") this.renderProjectSurface()
      else this["render" + region[0].toUpperCase() + region.slice(1)]()
    }
    if (this.targets.projectSurface && this.surfaceCurrent !== this.projectSurfaceCurrent()) this.renderProjectSurface()
  }
  async metaAction(operation) {
    if (!this.data || this.busy || this.disposed) return
    const source = this.targets.metaSource.value
    if (operation && this.metaEditor?.source !== source) return
    const payload = {source, operation, expected_revision: this.metaEditor?.revision}
    this.cancelDraft()
    const abort = new AbortController()
    this.abort = abort
    this.setBusy(true)
    let result
    try {
      if (this.reactivity?.meta) {
        try { result = await this.reactivity.meta(payload, abort.signal) }
        catch (error) {
          if (error.name === "AbortError" || this.disposed) return
          console.warn("Local meta editor failed; using Rails", error)
        }
      }
      if (!result) {
        const headers = {Accept: "application/json", "Content-Type": "application/json"}
        const token = document.querySelector('meta[name="csrf-token"]')?.content
        if (token) headers["X-CSRF-Token"] = token
        const response = await this.fetcher(this.urls.meta, {method: "POST", headers,
          credentials: "same-origin", signal: abort.signal, body: JSON.stringify(payload)})
        result = await response.json()
        if (!response.ok && result.ok !== false) throw new Error(result.error || "Meta editor failed")
      }
      if (this.disposed || source !== this.targets.metaSource.value) return
      if (!result.ok) { this.status(result.error, true); return }
      this.metaEditor = result.editor
      if (operation?.kind === "remove") this.metaPath = operation.path.slice(0, -1)
      if (operation?.kind === "insert") this.metaPath = operation.path
      setSource(this.targets.metaSource, result.editor.source)
      this.renderMetaEditor()
    } catch (error) {
      if (!this.disposed && error.name !== "AbortError") this.status(error.message || "Meta editor failed", true)
    } finally {
      if (!this.disposed) {
        this.setBusy(false)
        if (result?.ok) this.draftChanged()
      }
    }
  }
  metaNode(path) {
    let children = this.metaEditor?.tree || [], node = null
    for (const index of path) {
      node = children[index]
      if (!node) return null
      children = node.children
    }
    return node
  }
  metaChoices(descriptor, path) {
    const choices = this.metaEditor?.choices
    if (!descriptor.provider || !choices) return undefined
    return choices.scoped?.[path.join(".")]?.[descriptor.provider] ??
      choices.global?.[descriptor.provider] ?? []
  }
  metaLeafInput(descriptor, value, path) {
    const label = title(descriptor.token)
    const choices = this.metaChoices(descriptor, path)
    if (choices !== undefined) {
      const custom = "__custom_literal__"
      const options = choices.map(value => ({value, label: value}))
      options.push({value: custom, label: "Custom literal…"})
      const select = this.valueInput({choices: options, required: descriptor.required}, "", label)
      const input = this.valueInput({base: "string"}, "", label + " custom literal")
      const group = html("div", undefined, "cw-inline-form")
      select.value = value && !choices.includes(value) ? custom : value
      input.value = select.value === custom ? value : ""
      const sync = () => {
        input.hidden = select.value !== custom
        input.disabled = input.hidden
        input.required = !input.hidden
      }
      select.addEventListener("change", sync); sync()
      group.append(select, input)
      Object.defineProperty(group, "value", {get: () => select.value === custom ? input.value : select.value})
      return group
    }
    const input = this.valueInput({base: descriptor.format === "boolean" ? "boolean" : "string",
      required: descriptor.required}, value, label)
    if (descriptor.format !== "boolean") input.placeholder = {symbol: ":name", number: "1", literal: "Ruby literal"}[descriptor.format] || "Ruby literal"
    if (descriptor.format === "boolean" && value && !["true", "false"].includes(value)) {
      input.append(new Option(value + " (draft)", value)); input.value = value
    }
    return input
  }
  // The Ruby AST supplies every existing shape. No Ruby parser or evaluator
  // lives in this view; the edit command still goes through Prism.
  metaLiteralInput(descriptor, value = "", path = [], shape = undefined) {
    if (!["hash", "literal", "expression"].includes(descriptor.format) && !["list", "map"].includes(shape?.kind)) {
      return this.metaLeafInput(descriptor, value, path)
    }
    const expression = descriptor.format === "expression"
    const group = html("div", undefined, "cw-create-form")
    const mode = this.valueInput({choices: [
      {value: "literal", label: "Literal"}, {value: "list", label: "List"}, {value: "map", label: "Map"}
    ], required: descriptor.required, placeholder: "Not supplied"}, shape?.kind || (value ? "literal" : descriptor.required ? (descriptor.format === "hash" ? "map" : expression ? "list" : "literal") : ""), title(descriptor.token) + " shape")
    const content = html("div", undefined, "cw-create-form")
    group.append(mode, content)
    let read = () => ""
    const render = (initial) => {
      content.replaceChildren()
      if (!mode.value) { read = () => ""; return }
      if (mode.value === "literal") {
        const input = this.metaLeafInput({...descriptor, format: "literal", provider: expression ? undefined : descriptor.provider, required: true}, initial?.value || "", path)
        content.append(input); read = () => input.value
        return
      }
      const isMap = mode.value === "map", rows = []
      const list = html("div", undefined, "cw-create-form")
      const add = entry => {
        const row = html("div", undefined, "cw-member-editor")
        const keyInput = isMap ? this.valueInput({base: "string", required: true}, entry?.key || "", "Map key (symbol)") : null
        if (keyInput) {keyInput.placeholder = ":key"; row.append(keyInput)}
        const item = isMap ? entry?.value : entry
        const operator = expression && !isMap && rows.length === 0
        const input = this.metaLiteralInput({token: operator ? "operator" : isMap ? "value" : "member",
          format: operator ? "symbol" : expression && !isMap ? "expression" : "literal", required: true,
          provider: isMap ? undefined : descriptor.provider}, item?.value || "", path, item || (expression && !operator ? {kind: "literal", value: ""} : undefined))
        row.append(input)
        const readRow = () => isMap ? keyInput.value + " => " + input.value : input.value
        rows.push(readRow)
        const remove = this.button("Remove " + (isMap ? "entry" : "member"), () => {
          rows.splice(rows.indexOf(readRow), 1); row.remove()
        }, "cw-button"); remove.type = "button"
        if (!operator) row.append(remove)
        list.append(row)
      }
      const more = this.button(isMap ? "Add entry" : "Add member", () => add(), "cw-button"); more.type = "button"
      content.append(list, more)
      if (initial?.kind === mode.value) (isMap ? initial.entries : initial.items).forEach(add)
      if (expression && !isMap && !rows.length) add()
      read = () => (isMap ? "{" : "[") + rows.map(row => row()).join(", ") + (isMap ? "}" : "]")
    }
    mode.addEventListener("change", () => render())
    render(shape || (value ? {kind: "literal", value} : undefined))
    Object.defineProperty(group, "value", {get: () => read()})
    return group
  }
  metaForm(container, spec, node, onSubmit, label, path = node?.path || []) {
    const form = html("form", undefined, "cw-create-form")
    const positionals = [], existing = node?.arguments || []
    let offset = 0
    const addInput = (descriptor, value, parent = form, shape) => {
      const input = this.metaLiteralInput(descriptor, value, path, shape)
      parent.append(this.widget("label", title(descriptor.token)), input)
      positionals.push(input)
      return input
    }
    for (const descriptor of spec.positional) {
      if (!descriptor.variadic) {
        addInput(descriptor, existing[offset] || "", form, node?.argument_shapes?.[offset])
        offset++
        continue
      }
      const group = html("div", undefined, "cw-create-form")
      form.append(group)
      const add = (value, shape) => {
        const row = html("div", undefined, "cw-inline-form")
        const input = addInput({...descriptor, required: true}, value, row, shape)
        const remove = this.button("Remove", () => {
          positionals.splice(positionals.indexOf(input), 1); row.remove()
        }, "cw-button")
        remove.type = "button"; row.append(remove); group.append(row)
      }
      const rest = existing.slice(offset)
      if (rest.length) rest.forEach((value, i) => add(value, node?.argument_shapes?.[offset + i]))
      else if (descriptor.required) add("")
      offset = existing.length
      const more = this.button("Add " + title(descriptor.token), () => add(""), "cw-button")
      more.type = "button"; form.append(more)
    }
    existing.slice(offset).forEach((value, i) => addInput({token: "argument_" + (offset + i + 1), format: "literal"}, value, form, node?.argument_shapes?.[offset + i]))
    const keywords = new Map()
    const descriptors = [...spec.keywords]
    for (const name of Object.keys(node?.keywords || {})) {
      if (!descriptors.some(item => item.token === name)) descriptors.push({token: name, format: "literal"})
    }
    for (const descriptor of descriptors) {
      const input = this.metaLiteralInput(descriptor, node?.keywords?.[descriptor.token] || "", path, node?.keyword_shapes?.[descriptor.token])
      keywords.set(descriptor.token, input)
      form.append(this.widget("label", title(descriptor.token) + ":"), input)
    }
    const submit = this.widget("primary", label); submit.type = "submit"; form.append(submit)
    form.addEventListener("submit", event => {
      event.preventDefault()
      onSubmit({arguments: positionals.map(input => input.value).filter(value => value !== ""),
        keywords: Object.fromEntries([...keywords].filter(([, input]) => input.value !== "").map(([name, input]) => [name, input.value]))})
    })
    container.append(form)
  }
  // A component plan contains only the validated editor primitive ABI.
  // Bindings resolve against this revision-local environment, never arbitrary
  // objects, DOM selectors or executable callbacks supplied by authored data.
  metaEditorEnvironment(current) {
    const node = current ? this.metaNode(this.metaPath) : null
    if (current && this.metaPath.length && !node) this.metaPath = []
    const language = current ? this.metaEditor.language.contexts : {}
    const spec = node ? language[node.context].declarations[node.token] : null
    const childContext = current ? (node ? spec.child : "root") : null
    const path = [...this.metaPath]
    return {
      visibility: {always: true, current, stale: !current, selected: !!node, can_insert: !!childContext},
      bindings: {
        draft: {},
        tree: current ? {nodes: this.metaEditor.tree, path} : null,
        selection: node ? {node, spec, path} : null,
        children: childContext ? {choices: Object.values(language[childContext].declarations), path} : null
      },
      commands: {
        inspect: () => this.metaAction(),
        select: (_, selected) => { this.metaPath = selected; this.renderMetaEditor() },
        replace: (binding, values) => this.metaAction({arguments: values.arguments, keywords: values.keywords, kind: "replace", path: binding.path}),
        remove: binding => this.metaAction({kind: "remove", path: binding.path}),
        insert: (binding, values) => this.metaAction({arguments: values.arguments, keywords: values.keywords, token: values.token, kind: "insert", path: binding.path})
      }
    }
  }
  renderEditorComposition(container, component, environment) {
    if (environment.visibility[component.visible] !== true) return
    const data = component.binding === "query" ? environment.queries?.[component.query] : component.binding === "plan" ? environment.plans?.[component.plan] : environment.bindings[component.binding]
    const invoke = values => environment.commands[component.command]?.(data, values)
    switch (component.widget) {
      case "layout": {
        if (component.binding === "tabs") { this.renderEditorTabs(container, component, environment); break }
        if (component.binding === "navigation") {
          const items = component.children.filter(child => environment.visibility[child.visible] === true).map(child => ({
            id: child.id, label: child.display || title(child.id),
            render: panel => this.renderEditorComposition(panel, child.widget === "layout" ? {...child, display: undefined} : child, environment)
          }))
          this.renderChoiceNavigation(container, items, this.surfaceState(component), component.display || title(component.id), "Choose a section to browse.", "sections")
          break
        }
        const group = html("div", undefined, component.binding === "detail" ? "cw-meta-detail" : component.binding === "columns" ? "cw-editor-columns" : "cw-editor-stack")
        if (component.display) group.append(html("h3", component.display))
        for (const child of component.children) this.renderEditorComposition(group, child, environment)
        container.append(group)
        break
      }
      case "message":
        container.append(html("p", component.display, "cw-muted"))
        break
      case "action":
        if (data) container.append(this.button(component.display, () => {
          if (!component.confirmation || window.confirm(component.confirmation)) invoke()
        }, component.command === "remove" ? "cw-button cw-danger" : "cw-button"))
        break
      case "tree":
        if (data) this.renderEditorTree(container, component, data, invoke)
        break
      case "summary":
        if (data) container.append(html("h3", component.display || title(data.node.token)),
          html("p", "Line " + data.node.line, "cw-muted"))
        break
      case "form":
        if (data) this.metaForm(container, data.spec, data.node, invoke, component.display, data.path)
        break
      case "picker":
        if (data) this.renderEditorPicker(container, component, data, invoke)
        break
      default:
        environment.renderers?.[component.widget]?.(container, component, data, invoke)
    }
  }
  // One reusable drill-down primitive. The authored component tree supplies
  // labels, order and visibility; only the chosen child mounts its controls.
  renderChoiceNavigation(container, items, state, label, prompt, variant = "fields") {
    if (!items.some(item => item.id === state.activeChoice)) state.activeChoice = null
    const group = html("section", undefined, "cw-choice-nav cw-choice-" + variant)
    const nav = html("div", undefined, "cw-choice-links")
    nav.setAttribute("role", "group")
    nav.setAttribute("aria-label", label)
    const panel = html("div", undefined, "cw-choice-panel")
    group.append(nav, panel); container.append(group)
    const activate = () => {
      panel.replaceChildren()
      for (const [item, button] of controls) button.setAttribute("aria-pressed", String(item.id === state.activeChoice))
      const selected = items.find(item => item.id === state.activeChoice)
      const drillDown = variant !== "sections"
      nav.hidden = drillDown && !!selected
      panel.hidden = drillDown && !selected && items.length > 0
      if (selected) {
        if (drillDown) panel.append(this.button("Back to list", () => {
          state.activeChoice = null
          activate()
          controls.find(([item]) => item.id === selected.id)?.[1].focus()
        }))
        panel.append(html("h4", selected.label, "cw-choice-heading"))
        selected.render(panel)
      } else if (items.length) panel.append(html("p", prompt, "cw-muted"))
      else panel.append(html("p", "No entries.", "cw-muted"))
    }
    const controls = items.map(item => {
      const button = this.button(item.label, () => {
        state.activeChoice = state.activeChoice === item.id ? null : item.id
        activate()
        if (variant !== "sections" && state.activeChoice) {
          panel.setAttribute("tabindex", "-1")
          panel.focus()
        }
      })
      button.classList.add("cw-choice-link")
      if (item.hint !== undefined) button.append(html("span", String(item.hint), "cw-choice-hint"))
      nav.append(button)
      return [item, button]
    })
    activate()
  }
  renderEditorTabs(container, component, environment) {
    const children = component.children.filter(child => environment.visibility[child.visible] === true)
    if (!children.length) return
    const state = this.surfaceState(component)
    if (!children.some(child => child.id === state.activeTab)) state.activeTab = children[0].id
    const group = html("section", undefined, "cw-editor-tabs")
    const nav = html("div", undefined, "cw-editor-tab-nav")
    nav.setAttribute("role", "group")
    nav.setAttribute("aria-label", component.display || title(component.id))
    const panel = html("div", undefined, "cw-editor-tab-panel")
    group.append(nav, panel); container.append(group)
    const activate = () => {
      panel.replaceChildren()
      const selected = children.find(child => child.id === state.activeTab)
      controls.forEach(([child, button]) => button.setAttribute("aria-pressed", String(child.id === state.activeTab)))
      this.renderEditorComposition(panel, selected.widget === "layout" ? {...selected, display: undefined} : selected, environment)
    }
    const controls = children.map(child => {
      const button = this.button(child.display || title(child.id), () => {state.activeTab = child.id; activate()}, "cw-button")
      nav.append(button); return [child, button]
    })
    activate()
  }
  renderEditorTree(container, component, data, choose) {
    const tree = html("div", undefined, "cw-meta-tree")
    const root = this.button(component.display, () => choose([]), "cw-link")
    root.setAttribute("aria-pressed", String(!data.path.length))
    tree.append(root)
    const visit = (nodes, parent) => {
      for (const node of nodes) {
        const group = html("div", undefined, "cw-meta-node")
        const caption = node.token + (node.arguments.length ? " " + node.arguments.join(", ") : "")
        const button = this.button(caption, () => choose(node.path), "cw-link")
        button.setAttribute("aria-pressed", String(same(node.path, data.path)))
        group.append(button)
        if (node.children.length && node.path.every((part, i) => data.path[i] === part)) visit(node.children, group)
        parent.append(group)
      }
    }
    visit(data.nodes, tree); container.append(tree)
  }
  renderEditorPicker(container, component, data, submit) {
    const items = data.choices.map(spec => ({id: spec.token, label: title(spec.token),
      render: panel => this.metaForm(panel, spec, null, values => submit({token: spec.token, ...values}), component.submit, data.path)}))
    const state = this.surfaceState({id: [component.id, data.path], widget: "meta_insert_navigation"})
    const wrapper = html("details")
    wrapper.append(html("summary", component.display))
    wrapper.open = state.open === true
    let mounted = false
    const mount = () => {
      if (wrapper.open && !mounted) {
        this.renderChoiceNavigation(wrapper, items, state, component.display, "Choose a declaration type to add.")
        mounted = true
      }
    }
    wrapper.addEventListener("toggle", () => {state.open = wrapper.open; mount()})
    mount()
    container.append(wrapper)
  }
  renderMetaEditor() {
    const el = this.targets.metaEditor
    if (!el) return
    const projected = this.projection?.meta_editor
    if (projected?.source === this.targets.metaSource.value) this.metaEditor = projected
    const current = !!this.metaEditor && this.metaEditor.source === this.targets.metaSource.value
    const surface = this.projection?.editor_design?.meta_editor ??
      this.metaEditor?.language.surfaces.meta_editor ?? projected?.language.surfaces.meta_editor
    el.replaceChildren()
    if (surface) this.renderEditorComposition(el, surface, this.metaEditorEnvironment(current))
  }
  surfaceState(component) {
    const identity = key([this.viewName, component.id, component.widget, component.definition])
    if (!this.surfaceStates.has(identity)) this.surfaceStates.set(identity, {contentFilter: "", createType: null})
    return this.surfaceStates.get(identity)
  }
  projectSurfaceCurrent() {
    return !this.dirty || (this.draftProjection?.source === this.targets.source.value &&
      this.draftProjection?.meta_source === this.targets.metaSource.value &&
      same(this.draftProjection?.seeds, this.pendingSeeds ?? this.data.seeds))
  }
  projectEditorEnvironment() {
    const inspectors = this.view.inspectors || []
    const byId = new Map(inspectors.map(entry => [key(entry.id), entry]))
    const record = byId.get(key(this.selected))?.data
    const current = this.projectSurfaceCurrent()
    const card = (container, component, render) => {
      const shell = this.widget("card")
      shell.dataset.componentId = component.id
      shell.append(html("h2", component.display || title(component.widget), "cw-surface-heading"))
      const body = html("div", undefined, "cw-surface-body")
      shell.append(body); container.append(shell)
      render(body)
    }
    const match = (component, entry) => !component.definition || entry?.record?.id[0] === component.definition
    const recordCard = (container, component, data, render) => card(container, component, el => {
      if (!data?.record || !match(component, data)) {
        el.append(html("p", component.definition ? "Select a " + title(component.definition) + " record." : "Select a record.", "cw-muted"))
      } else render(el, data)
    })
    return {
      visibility: {always: true, selected: !!record, current, stale: !current},
      bindings: {records: this.view.inspectors || [], definitions: this.projection.definitions || [], record,
        graph: this.chart, coverage: this.panel("coverage_matrix"), audit: this.panel("audit_panel"), seeds: this.pendingSeeds ?? this.data.seeds, catalogs: this.projection.catalogs || []},
      queries: this.view.queries || {},
      plans: this.view.plans || {},
      commands: {select: (_, id) => this.select(id)},
      renderers: {
        record_list: (container, component, data, select) => card(container, component, el => {
          const entries = component.binding === "query"
            ? (data?.rows || []).map(row => byId.get(key(row.id))).filter(Boolean)
            : data || []
          this.renderContent(el, null, entries.filter(entry => !component.definition || entry.id[0] === component.definition), this.surfaceState(component), select, component.binding === "query")
        }),
        query_table: (container, component, result, select) => card(container, component, el => this.renderQueryTable(el, result, select)),
        query_count: (container, component, result) => card(container, component, el =>
          el.append(html("p", result ? String(result.count) : "—", "cw-query-count"))),
        query_groups: (container, component, result) => card(container, component, el => this.renderQueryGroups(el, result)),
        query_summary: (container, component, result) => card(container, component, el => this.renderQuerySummary(el, result)),
        query_compare: (container, component, result) => card(container, component, el => this.renderQueryCompare(el, result)),
        query_sweep: (container, component, result) => card(container, component, el => this.renderQuerySweep(el, result, this.surfaceState(component))),
        classification_matrix: (container, component, result) => card(container, component, el => this.renderClassificationMatrix(el, result?.matrix)),
        production_plan: (container, component, result) => card(container, component, el => this.renderProductionPlan(el, result)),
        production_pacing: (container, component, result) => card(container, component, el => this.renderProductionPacing(el, result?.pacing)),
        record_create: (container, component, definitions) => card(container, component, el =>
          this.renderCreate(el, definitions.filter(def => !component.definition || def.name === component.definition), this.surfaceState(component))),
        record_inspector: (container, component, data) => recordCard(container, component, data, (el, record) => this.renderInspector(el, record)),
        record_properties: (container, component, data) => recordCard(container, component, data, (el, record) => this.renderRecordProperties(el, record)),
        record_relationships: (container, component, data) => recordCard(container, component, data, (el, record) => this.renderRecordRelationships(el, record)),
        record_progression: (container, component, data) => recordCard(container, component, data, (el, record) => {
          if (record.progression) this.renderProgression(el, record.progression)
          else el.append(html("p", "No progression data for this record.", "cw-muted"))
        }),
        dependency_graph: (container, component) => card(container, component, el => {
          el.classList.add("cw-graph-scroll")
          this.renderGraph(el, null, "cw-surface-arrow-" + component.id, false)
        }),
        coverage_matrix: (container, component) => card(container, component, el => {
          el.classList.add("cw-table-scroll"); this.renderCoverage(el, false)
        }),
        audit_panel: (container, component) => card(container, component, el => this.renderAudit(el)),
        starting_resources: (container, component) => card(container, component, el => this.renderSeeds(el)),
        catalog_editor: (container, component, catalogs) => card(container, component, el => {
          const state = this.surfaceState(component)
          this.renderCategories(el, state.catalogState ??= {}, catalogs)
        })
      }
    }
  }
  queryValue(value) {
    return value === null || value === undefined ? "Not supplied" : String(value)
  }
  renderQueryTable(el, result, select) {
    if (!result) { el.append(html("p", "Query result unavailable.", "cw-muted")); return }
    el.classList.add("cw-table-scroll")
    const table = this.widget("table"), head = this.tablePart("thead"), tr = this.tablePart("tr")
    for (const label of ["Record", ...result.columns.map(column => column.label)]) tr.append(this.tablePart("th", label))
    head.append(tr); table.append(head)
    const body = this.tablePart("tbody")
    for (const row of result.rows) {
      const tr = this.tablePart("tr")
      if (same(row.id, this.selected)) tr.classList.add("cw-selected-row")
      const label = this.tablePart("td")
      label.append(this.button(this.label(row.id), () => select(row.id))); tr.append(label)
      for (const value of row.values) tr.append(this.tablePart("td", this.queryValue(value)))
      body.append(tr)
    }
    table.append(body)
    el.append(html("p", result.count + " records", "cw-muted"), table)
    if (!result.rows.length) el.append(html("p", "No matching records.", "cw-muted"))
  }
  renderQueryGroups(el, result) {
    if (!result) { el.append(html("p", "Query result unavailable.", "cw-muted")); return }
    const table = this.widget("table"), head = this.tablePart("thead"), tr = this.tablePart("tr")
    tr.append(this.tablePart("th", title(result.group_by)), this.tablePart("th", "Count"))
    for (const aggregate of result.aggregates || []) tr.append(this.tablePart("th", aggregate.label))
    head.append(tr); table.append(head)
    const body = this.tablePart("tbody")
    for (const group of result.groups || []) {
      const row = this.tablePart("tr")
      row.append(this.tablePart("td", this.queryValue(group.value)), this.tablePart("td", String(group.count)))
      for (const value of group.values || []) row.append(this.tablePart("td", this.queryValue(value)))
      body.append(row)
    }
    table.append(body); el.append(table)
    if (!result.groups?.length) el.append(html("p", "No matching records.", "cw-muted"))
  }
  renderQuerySummary(el, result) {
    if (!result) { el.append(html("p", "Query result unavailable.", "cw-muted")); return }
    const table = this.widget("table"), body = this.tablePart("tbody")
    for (const [index, aggregate] of (result.aggregates || []).entries()) {
      const row = this.tablePart("tr")
      row.append(this.tablePart("td", aggregate.label), this.tablePart("td", this.queryValue(result.totals[index])))
      body.append(row)
    }
    table.append(body); el.append(table)
  }
  renderQueryCompare(el, result) {
    if (!result?.scenarios?.length) { el.append(html("p", "Scenario comparison unavailable.", "cw-muted")); return }
    const table = this.widget("table"), head = this.tablePart("thead"), tr = this.tablePart("tr")
    const parameters = Object.keys(result.scenarios[0].parameters)
    for (const label of ["Scenario", ...parameters.map(title), "Matching records", ...(result.aggregates || []).map(item => item.label)]) {
      tr.append(this.tablePart("th", label))
    }
    head.append(tr); table.append(head)
    const body = this.tablePart("tbody")
    for (const scenario of result.scenarios) {
      const row = this.tablePart("tr")
      for (const value of [title(scenario.id), ...parameters.map(name => scenario.parameters[name]), scenario.count, ...scenario.totals]) {
        row.append(this.tablePart("td", this.queryValue(value)))
      }
      body.append(row)
    }
    table.append(body); el.append(table)
  }
  renderQuerySweep(el, result, state) {
    if (!result?.sweeps?.length) { el.append(html("p", "Sensitivity results unavailable.", "cw-muted")); return }
    state.sweepMetrics ||= Object.create(null)
    const number = value => value == null ? null : Number.isInteger(value) ? value : Number(value.toPrecision(8))
    for (const sweep of result.sweeps) {
      const table = (headers, rows) => this.renderProjectionTable(el, headers, rows)
      const parameter = title(sweep.parameter)
      el.append(html("h3", title(sweep.id)))
      el.append(html("p", "Anchor: " + title(sweep.based_on) + " · " +
        Object.entries(sweep.anchor_parameters).map(([name, value]) => title(name) + " = " + value).join(", "), "cw-muted"))
      table([parameter, ...sweep.metrics.map(metric => metric.label)], [
        ["Anchor", ...sweep.anchor_outputs.map(number)],
        ...sweep.points.map(point => [point.value, ...point.outputs.map(number)])
      ])
      const choices = sweep.metrics.map((metric, index) => ({label: metric.label, value: String(index)}))
      const metricIdentity = metric => key([metric.kind, metric.name])
      let initial = sweep.metrics.findIndex(metric => metricIdentity(metric) === state.sweepMetrics[sweep.id])
      if (initial < 0) initial = Math.min(1, choices.length - 1)
      const select = this.valueInput({choices, required: true}, String(initial), "Sensitivity metric for " + title(sweep.id))
      const detail = html("div")
      const render = () => {
        const index = Number(select.value)
        if (!select.value || !sweep.metrics[index]) return
        state.sweepMetrics[sweep.id] = metricIdentity(sweep.metrics[index])
        detail.replaceChildren()
        this.renderProjectionTable(detail, [parameter, sweep.metrics[index].label, "Δ from anchor", "Δ per parameter unit"], sweep.points.map(point =>
          [point.value, number(point.outputs[index]), number(point.delta[index]), number(point.slope[index])]))
      }
      el.append(this.widget("label", "Sensitivity metric"), select, detail)
      select.addEventListener("change", render)
      render()
    }
  }
  renderClassificationMatrix(el, matrix) {
    if (!matrix) { el.append(html("p", "Classification matrix unavailable.", "cw-muted")); return }
    if (matrix.status === "too_large") { el.append(html("p", "Narrow the matrix axes to at most 64 values each.", "cw-muted")); return }
    if (matrix.missing_rows.length || matrix.missing_columns.length || matrix.unresolved_rules.length) {
      el.append(html("p", "Some selected values or expectations reference unavailable catalog entries.", "cw-muted"))
    }
    const labels = {present: "Present", missing: "Missing", not_applicable: "N/A", unexpected: "Unexpected", unspecified: "Unspecified", unplanned: "Unplanned"}
    const table = this.widget("table"), head = this.tablePart("thead"), tr = this.tablePart("tr")
    for (const label of ["Classification", ...matrix.columns.map(column => column.label)]) tr.append(this.tablePart("th", label))
    head.append(tr); table.append(head)
    const body = this.tablePart("tbody")
    for (const [i, row] of matrix.rows.entries()) {
      const line = this.tablePart("tr"); line.append(this.tablePart("th", row.label))
      for (const cell of matrix.cells[i]) {
        const label = labels[cell.status] + (cell.count ? " · " + cell.count : "")
        const td = this.tablePart("td", label)
        td.dataset.coverage = cell.status
        line.append(td)
      }
      body.append(line)
    }
    table.append(body)
    const wrap = html("div", undefined, "cw-table-scroll"); wrap.append(table); el.append(wrap)
    el.append(html("p", matrix.unclassified + " incompletely classified · " + matrix.outside_axes + " outside selected axes", "cw-muted"))
  }
  renderProjectionTable(el, headers, rows) {
    const widget = this.widget("table"), head = this.tablePart("thead"), tr = this.tablePart("tr")
    for (const label of headers) tr.append(this.tablePart("th", label))
    head.append(tr); widget.append(head)
    const body = this.tablePart("tbody")
    for (const values of rows) {
      const row = this.tablePart("tr")
      for (const value of values) row.append(this.tablePart("td", this.queryValue(value)))
      body.append(row)
    }
    widget.append(body); el.append(widget)
  }
  renderProductionPlan(el, result) {
    if (!result) { el.append(html("p", "Production plan unavailable.", "cw-muted")); return }
    const fmt = id => this.label(id)
    const quantities = rows => rows.map(row => fmt(row.id) + " × " + row.quantity).join(", ") || "None"
    const table = (headers, rows) => this.renderProjectionTable(el, headers, rows)
    el.append(html("p", fmt(result.target) + " × " + result.quantity + " — " + title(result.status)))
    if (result.status !== "expanded") el.append(html("p", "Incomplete expansion; any listed requirements are partial.", "cw-muted"))
    table(["External supply", "Quantity", "Unit value", "Extended value"], result.external.map(row => [fmt(row.id), row.quantity, row.unit_value, row.value]))
    table(["Production step", "Batches", "Inputs", "Outputs", "Seconds"], result.steps.map(step =>
      [fmt(step.process), step.batches, quantities(step.inputs), quantities(step.outputs), step.seconds]))
    table(["Total production batches", "Sequential production seconds", "External supply value"], [[result.total_batches, result.production_seconds, result.external_value]])
    if (result.surplus.length) table(["Surplus", "Quantity"], result.surplus.map(row => [fmt(row.id), row.quantity]))
    if (result.gates.length) table(["Process", "Gate", "Requirements", "Current structural reachability"], result.gates.map(gate =>
      [fmt(gate.process), title(gate.field), gate.targets.map(fmt).join(gate.match === "any" ? " OR " : " AND "), gate.reachable ? "Reachable" : "Blocked"]))
    for (const diagnostic of result.diagnostics) {
      const context = diagnostic.id ? fmt(diagnostic.id) : diagnostic.process ? fmt(diagnostic.process) : diagnostic.address ? JSON.stringify(diagnostic.address) : ""
      const candidates = diagnostic.candidates?.map(fmt).join(", ")
      const path = diagnostic.path?.map(fmt).join(" → ")
      el.append(html("p", [title(diagnostic.kind), context, candidates, path].filter(Boolean).join(" — "), "cw-muted"))
    }
  }
  renderProductionPacing(el, pacing) {
    if (!pacing) { el.append(html("p", "Production pacing unavailable.", "cw-muted")); return }
    const fmt = id => this.label(id)
    const seconds = value => value == null ? null : Number(value.toFixed(3))
    const table = (headers, rows) => this.renderProjectionTable(el, headers, rows)
    el.append(html("p", "Timing: " + title(pacing.status) + " · Gates: " + title(pacing.gate_status), "cw-muted"))
    el.append(html("p", "Sequential procurement and production stages; parallel batches within each stage. Gate unlocking time excluded.", "cw-muted"))
    table(["Procurement seconds", "Production elapsed seconds", "Modeled total seconds", "Units/hour"], [
      [seconds(pacing.acquisition_seconds), seconds(pacing.production_elapsed_seconds), seconds(pacing.modeled_elapsed_seconds), seconds(pacing.units_per_hour)]
    ])
    table(["External resource", "Quantity", "Seconds/unit", "Seconds"], pacing.acquisitions.map(row =>
      [fmt(row.id), row.quantity, seconds(row.seconds_per_unit), seconds(row.seconds)]))
    table(["Production stage", "Batches", "Parallel lanes", "Waves", "Seconds/batch", "Elapsed seconds"], pacing.stages.map(row =>
      [fmt(row.process), row.batches, row.capacity, row.waves, seconds(row.seconds_per_batch), seconds(row.seconds)]))
    table(["Bottleneck", "Kind", "Modeled seconds", "Share of total"], pacing.bottlenecks.map(row =>
      [fmt(row.id), title(row.kind), seconds(row.seconds), row.share == null ? null : (row.share * 100).toFixed(1) + "%"]))
  }
  renderProjectSurface() {
    const el = this.targets.projectSurface
    if (!el || !this.projection) return
    this.surfaceCurrent = this.projectSurfaceCurrent()
    el.replaceChildren()
    if (!this.view.surface) {
      el.append(html("p", "Declare a surface in this view's Meta-DSL to compose a project-specific design tool.", "cw-muted"))
      return
    }
    for (const analysis of this.projection.native_import?.analyses || []) {
      if (analysis.kind === "timeline") this.renderNativeTimeline(el, analysis)
    }
    this.renderEditorComposition(el, this.view.surface, this.projectEditorEnvironment())
  }
  renderMetaSummary() {
    const el = this.targets.metaSummary
    const contract = this.projection?.contract
    if (!el || !contract) return
    const domain = contract.domain
    if (this.targets.contractName) this.targets.contractName.textContent = title(domain.name)
    el.replaceChildren()
    for (const [label, entries] of [
      ["Relationship vocabulary", domain.relationship_semantics],
      ["Semantic types", domain.types],
      ["Definitions", domain.definitions],
      ["Grammar declarations", contract.grammar],
      ["Projections", domain.dependency_views],
      ["Workbench views", contract.workbench.views]
    ]) {
      const names = Object.keys(entries || {})
      this.section(el, label, names.length)
      for (const name of names) el.append(html("p", title(name)))
    }
  }
  renderContent(el = this.targets.content, summary = this.targets.contentSummary, entries = this.view.inspectors || [], state = this, select = id => this.select(id), includeCatalog = false) {
    if (!includeCatalog) entries = entries.filter(entry => !this.isCatalog(entry.id[0]))
    const search = this.widget("input", undefined, "cw-content-search")
    search.type = "search"; search.placeholder = "Filter records"; search.value = state.contentFilter
    search.setAttribute("aria-label", "Filter content")
    const list = html("div", undefined, "cw-content-list")
    const renderList = () => {
      list.replaceChildren()
      const query = state.contentFilter.toLowerCase()
      const filtered = entries.filter(entry => (this.label(entry.id) + " " + entry.id.join(" ")).toLowerCase().includes(query))
      if (summary) summary.textContent = filtered.length + " / " + entries.length
      for (const entry of filtered) {
        const row = html("div", undefined, "cw-content-row" + (same(entry.id, this.selected) ? " cw-selected-row" : ""))
        const link = this.button(this.label(entry.id), () => select(entry.id))
        link.setAttribute("aria-pressed", String(same(entry.id, this.selected)))
        row.append(link)
        if (this.label(entry.id) !== entry.id[1]) row.append(html("span", entry.id[1], "cw-muted"))
        if (!this.projection.native_import && !entry.data.in_projection) row.append(this.widget("warning", "Outside graph"))
        list.append(row)
      }
      if (!filtered.length) list.append(html("p", "No matching records.", "cw-muted"))
    }
    search.addEventListener("input", () => { state.contentFilter = search.value; renderList() })
    el.replaceChildren(search, list); renderList()
  }
  // Render primitive input controls from the compiled descriptor. Values
  // remain strings at the transport boundary; Ruby validates/coerces them.
  valueInput(descriptor, value, label) {
    const input = this.widget(descriptor.choices || descriptor.base === "boolean" ? "select" : "input")
    input.setAttribute("aria-label", label)
    if (descriptor.choices) {
      input.append(new Option(descriptor.placeholder || "Choose…", ""))
      descriptor.choices.forEach(choice => input.append(new Option(choice.label, choice.value)))
    } else if (descriptor.base === "boolean") {
      input.append(new Option("Choose…", ""), new Option("True", "true"), new Option("False", "false"))
    } else if (descriptor.base === "integer" || descriptor.base === "decimal") {
      input.type = "number"; input.step = descriptor.base === "integer" ? "1" : "any"
      if (descriptor.minimum !== undefined) input.min = descriptor.minimum
      if (descriptor.maximum !== undefined) input.max = descriptor.maximum
    } else {
      input.type = "text"
      if (descriptor.base === "symbol") input.pattern = "[a-z_][a-zA-Z0-9_]{0,63}"
    }
    input.required = descriptor.required === true
    if (value !== undefined && value !== null) input.value = String(value)
    return input
  }
  isCatalog(definition) {
    return (this.projection.catalogs || []).some(catalog => catalog.definition === definition)
  }
  renderCategories(el = this.targets.categories, state = this.catalogState, catalogs = this.projection.catalogs || []) {
    if (!el) return
    el.replaceChildren()
    el.classList.add("cw-catalog-shell")
    if (!catalogs.length) { el.append(html("p", "No classification catalogs declared in the Meta-DSL.", "cw-muted")); return }

    // Only one catalog and one entry editor are mounted. The compiled schema
    // supplies the columns and typed fields; this state is navigation, not data.
    state.catalog = catalogs.some(catalog => catalog.definition === state.catalog) ? state.catalog : catalogs[0].definition
    state.catalogs ??= new Map()
    const nav = html("div", undefined, "cw-catalog-nav")
    nav.setAttribute("role", "group"); nav.setAttribute("aria-label", "Classification catalogs")
    const workspace = html("div", undefined, "cw-catalog-workspace")
    el.append(nav, workspace)
    const renderCurrent = () => {
      const catalog = catalogs.find(candidate => candidate.definition === state.catalog)
      const local = state.catalogs.get(catalog.definition) || {filter: "", selected: null, mode: "browse", sort: "display", descending: false}
      state.catalogs.set(catalog.definition, local)
      // Reconcile a deleted entry or changed schema with the new projection.
      if (local.selected && !catalog.entries.some(entry => entry.id === local.selected)) {
        local.selected = null; local.mode = "browse"; local.draft = null
      }
      if (local.mode === "browse" && !local.selected) local.selected = catalog.entries[0]?.id ?? null
      const mayLeave = () => !local.draft?.dirty || window.confirm("Discard unsaved changes to this entry?")
      const properties = catalog.properties.filter(property => property.name !== "display")
      if (!["display", "count", ...properties.map(property => property.name)].includes(local.sort)) local.sort = "display"
      workspace.replaceChildren()
      const browser = html("section", undefined, "cw-catalog-browser")
      const editor = html("section", undefined, "cw-catalog-detail")
      const toolbar = html("div", undefined, "cw-catalog-toolbar")
      const search = this.widget("input")
      search.type = "search"; search.placeholder = "Search " + title(catalog.definition); search.value = local.filter
      search.setAttribute("aria-label", "Search " + title(catalog.definition))
      const summary = html("span", undefined, "cw-muted")
      summary.setAttribute("aria-live", "polite")
      const add = this.button("New entry", () => {
        if (!mayLeave()) return
        local.mode = "create"; local.selected = null; local.draft = null
        renderTable(); renderDetail(); editor.querySelector("input")?.focus()
      }, "cw-button cw-primary")
      toolbar.append(search, summary, add)
      const tableBox = html("div", undefined, "cw-table-scroll cw-catalog-table")
      browser.append(toolbar, tableBox); workspace.append(browser, editor)

      const renderTable = (focusId = null) => {
        const query = local.filter.trim().toLowerCase()
        const rows = catalog.entries.filter(entry => [entry.id, entry.display, ...properties.map(property => entry.fields[property.name])]
          .some(value => String(value ?? "").toLowerCase().includes(query)))
        const value = entry => local.sort === "display" ? entry.display : local.sort === "count" ? entry.count : entry.fields[local.sort]
        rows.sort((a, b) => {
          const x = value(a), y = value(b)
          if (x == null || y == null) return (x == null ? 1 : 0) - (y == null ? 1 : 0) || a.id.localeCompare(b.id)
          const order = typeof x === "number" && typeof y === "number" ? x - y : String(x).localeCompare(String(y), undefined, {numeric: true})
          return (local.descending ? -order : order) || a.id.localeCompare(b.id)
        })
        summary.textContent = rows.length + " / " + catalog.entries.length + " entries"
        tableBox.replaceChildren()
        const table = this.widget("table"), head = this.tablePart("thead"), headers = this.tablePart("tr"), body = this.tablePart("tbody")
        for (const [field, label] of [["display", "Entry"], ...properties.map(property => [property.name, title(property.name)]), ["count", "References"]]) {
          const th = this.tablePart("th")
          th.setAttribute("aria-sort", local.sort === field ? (local.descending ? "descending" : "ascending") : "none")
          th.append(this.button(label + (local.sort === field ? (local.descending ? " ↓" : " ↑") : ""), () => {
            local.descending = local.sort === field ? !local.descending : false
            local.sort = field; renderTable()
          }))
          headers.append(th)
        }
        head.append(headers); table.append(head, body)
        let focus
        for (const entry of rows) {
          const row = this.tablePart("tr")
          const selected = local.mode !== "create" && entry.id === local.selected
          if (selected) row.classList.add("cw-selected-row")
          const cell = this.tablePart("td")
          const choose = this.button(entry.display, () => {
            if ((local.selected === entry.id && local.mode === "browse") || !mayLeave()) return
            local.selected = entry.id; local.mode = "browse"; local.draft = null
            renderTable(entry.id); renderDetail()
          })
          choose.setAttribute("aria-pressed", String(selected))
          cell.append(choose, html("span", entry.id, "cw-catalog-id")); row.append(cell)
          for (const property of properties) row.append(this.tablePart("td", this.queryValue(entry.fields[property.name])))
          row.append(this.tablePart("td", String(entry.count))); body.append(row)
          if (focusId === entry.id) focus = choose
        }
        tableBox.append(table)
        if (!rows.length) tableBox.append(html("p", query ? "No matching entries." : "No entries yet.", "cw-catalog-empty cw-muted"))
        focus?.focus()
      }
      const renderDetail = () => {
        editor.replaceChildren()
        const entry = catalog.entries.find(candidate => candidate.id === local.selected)
        const creating = local.mode === "create", renaming = local.mode === "rename"
        if (!entry && !creating) {
          editor.append(html("h3", "Entry details"), html("p", "Select an entry or create one.", "cw-muted")); return
        }
        const signature = key([catalog.definition, catalog.properties, entry?.id, entry?.fields, local.mode])
        if (local.draft?.signature !== signature) {
          local.draft = {signature, id: entry?.id ?? "", manualId: false, fields: Object.fromEntries(
            catalog.properties.map(property => [property.name, String(entry?.fields?.[property.name] ?? "")]))}
        }
        const draft = local.draft
        const heading = html("h3", creating ? "New " + title(catalog.definition) : renaming ? "Rename identity" : entry.display)
        editor.append(heading)
        if (entry) editor.append(html("p", entry.id + " · " + entry.count + " classification references", "cw-muted"))
        const form = html("form", undefined, "cw-catalog-form")
        const feedback = html("p", undefined, "cw-muted cw-catalog-feedback")
        feedback.setAttribute("aria-live", "polite")
        const field = (label, input) => {
          const wrapper = this.widget("label", undefined, "cw-catalog-field")
          wrapper.append(html("span", label), input); form.append(wrapper)
        }
        let idInput
        const identityField = () => {
          idInput = this.valueInput({base: "symbol", required: true}, draft.id, "Catalog identity")
          field("Identity", idInput)
          idInput.addEventListener("input", () => {draft.id = idInput.value; draft.manualId = true; draft.dirty = true; feedback.textContent = ""})
        }
        if (renaming) identityField()
        else {
          for (const property of catalog.properties) {
            const label = property.name === "display" ? "Display name" : title(property.name)
            const input = this.valueInput(property, draft.fields[property.name], label)
            field(label + (property.required ? "" : " (optional)"), input)
            input.addEventListener("input", () => {
              draft.fields[property.name] = input.value; draft.dirty = true; feedback.textContent = ""
              if (creating && property.name === "display" && !draft.manualId) {
                draft.id = input.value.toLowerCase().replace(/[^a-z0-9_]+/g, "_").replace(/^_+|_+$/g, "").replace(/^[0-9]/, digit => "_" + digit).slice(0, 64)
                idInput.value = draft.id
              }
            })
            if (creating && property.name === "display") identityField()
          }
        }
        const actions = html("div", undefined, "cw-catalog-actions")
        const save = this.widget("primary", creating ? "Create entry" : renaming ? "Rename" : "Save changes")
        save.type = "submit"
        const cancel = this.button("Cancel", () => {
          local.mode = "browse"; local.draft = null; local.selected = entry?.id ?? catalog.entries[0]?.id ?? null
          renderTable(); renderDetail()
        }, "cw-button")
        cancel.type = "button"; actions.append(save, cancel)
        form.append(feedback, actions)
        form.addEventListener("submit", event => {
          event.preventDefault()
          const id = creating || renaming ? draft.id : entry.id
          if ((creating || renaming) && catalog.entries.some(candidate => candidate.id === id && (creating || candidate.id !== entry.id))) {
            feedback.textContent = "That identity is already in use in this catalog."; return
          }
          const operation = renaming
            ? {kind: "catalog", action: "rename", catalog: catalog.definition, value: entry.id, new_value: id}
            : {kind: "catalog", action: "define", catalog: catalog.definition, value: id,
              fields: Object.fromEntries(catalog.properties.filter(property => property.required || draft.fields[property.name] !== "")
                .map(property => [property.name, draft.fields[property.name]]))}
          this.edit(operation, () => {
            local.mode = "browse"; local.selected = id; local.draft = null; local.filter = ""
          })
        })
        editor.append(form)
        if (entry && !renaming) {
          const management = html("div", undefined, "cw-catalog-management")
          management.append(this.button("Rename identity", () => {if (mayLeave()) {local.mode = "rename"; local.draft = null; renderDetail()}}, "cw-button"))
          if (entry.count === 0) management.append(this.button("Delete entry", () => {
            if (mayLeave() && window.confirm("Delete unused entry " + entry.id + "?")) this.edit({kind: "catalog", action: "delete", catalog: catalog.definition, value: entry.id}, () => {
              local.selected = null; local.draft = null; local.mode = "browse"
            })
          }, "cw-button cw-danger"))
          editor.append(management)
        }
      }
      search.addEventListener("input", () => {local.filter = search.value; renderTable()})
      renderTable(); renderDetail()
    }
    const buttons = catalogs.map(catalog => {
      const button = this.button(title(catalog.definition) + " (" + catalog.entries.length + ")", () => {
        state.catalog = catalog.definition
        buttons.forEach(([definition, control]) => control.setAttribute("aria-pressed", String(definition === state.catalog)))
        renderCurrent()
      }, "cw-button")
      button.setAttribute("aria-pressed", String(catalog.definition === state.catalog))
      nav.append(button); return [catalog.definition, button]
    })
    renderCurrent()
  }
  renderCreate(el = this.targets.create, definitions = this.projection.definitions || [], state = this) {
    if (this.projection.native_import) {
      el.replaceChildren(html("p", "Native import: add or remove declarations in DSL source. Forms edit existing literals only.", "cw-muted"))
      return
    }
    if (!definitions.length) { el.replaceChildren(html("p", "No authorable definitions.", "cw-muted")); return }
    if (!definitions.some(definition => definition.name === state.createType)) state.createType = definitions[0].name
    const type = this.widget("select")
    type.setAttribute("aria-label", "Record definition")
    definitions.forEach(definition => type.append(new Option(title(definition.name), definition.name)))
    type.value = state.createType
    const form = html("form", undefined, "cw-create-form")
    form.append(this.widget("label", "Definition"), type)
    const definition = definitions.find(candidate => candidate.name === state.createType)
    type.addEventListener("change", () => { state.createType = type.value; this.renderCreate(el, definitions, state) })
    if (definition.properties.some(property => property.required && property.choices?.length === 0)) {
      form.append(html("p", "Create the required classification entries in the Classifications tab first.", "cw-muted"))
      el.replaceChildren(form); return
    }
    const id = this.valueInput({base: "symbol", required: true}, "", "New record identity")
    form.append(this.widget("label", "Identity"), id)
    const inputs = new Map()
    for (const property of definition.properties) {
      const input = this.valueInput(property, undefined, "New " + title(property.name))
      inputs.set(property.name, input); form.append(this.widget("label", title(property.name)), input)
    }
    const relationships = new Map()
    for (const descriptor of definition.relationships || []) {
      relationships.set(descriptor.field, this.createRelationshipInput(form, descriptor))
    }
    const save = this.widget("primary", "Create record"); save.type = "submit"; form.append(save)
    form.addEventListener("submit", event => {
      event.preventDefault()
      const fields = Object.fromEntries([...inputs].filter(([, input]) => input.value !== "").map(([name, input]) => [name, input.value]))
      const identity = [definition.name, id.value]
      const refs = Object.fromEntries([...relationships].map(([name, read]) => [name, read()]).filter(([, value]) => value !== undefined))
      this.edit({kind: "create", definition: definition.name, value: id.value, fields, relationships: refs}, () => {this.selected = identity})
    })
    el.replaceChildren(form)
  }
  referenceInput(container, descriptor, member, required = true) {
    const target = this.widget("select")
    target.required = required
    target.setAttribute("aria-label", title(descriptor.field) + " target")
    target.append(new Option("Select target…", ""))
    descriptor.candidates.forEach(candidate => target.append(new Option(candidate.label + " · " + candidate.id.join(" / "), key(candidate.id))))
    if (member) target.value = key(member.target)
    container.append(this.widget("label", "Target"), target)
    const attrs = html("div", undefined, "cw-create-form")
    const inputs = new Map()
    for (const [name, property] of Object.entries(descriptor.attributes || {})) {
      const input = this.valueInput(property, member?.attributes?.[name], title(descriptor.field) + " " + title(name))
      attrs.append(this.widget("label", title(name)), input)
      inputs.set(name, [input, property.required])
    }
    const sync = () => {
      attrs.hidden = target.value === ""
      for (const [input, mandatory] of inputs.values()) input.required = !!target.value && mandatory
    }
    target.addEventListener("change", sync); sync()
    container.append(attrs)
    return () => target.value ? {target: JSON.parse(target.value), attributes: Object.fromEntries(
      [...inputs].filter(([, [input]]) => input.value !== "").map(([name, [input]]) => [name, input.value]))} : undefined
  }
  createRelationshipInput(container, descriptor) {
    const field = html("section", undefined, "cw-member-editor")
    field.append(html("h4", title(descriptor.field) + (descriptor.required ? " (required)" : "")))
    container.append(field)
    if (!descriptor.many) return this.referenceInput(field, descriptor, undefined, descriptor.required)
    const list = html("div", undefined, "cw-create-form")
    const rows = new Map()
    const add = this.button("Add member", () => {
      const row = html("div", undefined, "cw-member-editor")
      const read = this.referenceInput(row, descriptor)
      rows.set(row, read)
      const remove = this.button("Remove member", () => {rows.delete(row); row.remove()}, "cw-button"); remove.type = "button"
      row.append(remove)
      list.append(row)
    }, "cw-button")
    add.type = "button"
    field.append(list)
    if (descriptor.candidates.length) field.append(add)
    else field.append(html("p", "No compatible target records.", "cw-muted"))
    return () => {
      const members = [...rows.values()].map(read => read()).filter(Boolean)
      return descriptor.required || members.length ? members : undefined
    }
  }
  singleEditor(container, record, editor) {
    const field = html("section", undefined, "cw-member-editor")
    this.section(field, title(editor.field), editor.member ? 1 : 0)
    if (editor.member) field.append(this.selectButton(editor.member.target))
    if (editor.writable) {
      const form = html("form", undefined, "cw-create-form")
      const read = this.referenceInput(form, editor, editor.member)
      const set = this.widget("primary", "Set relationship"); set.type = "submit"
      form.append(set)
      form.addEventListener("submit", event => {
        event.preventDefault()
        const value = read()
        if (value) this.edit({kind: "relationship", id: record.id, field: editor.field, value})
      })
      field.append(form)
    } else field.append(html("p", "Edit this field in source.", "cw-muted"))
    if (!editor.required && editor.removable) field.append(this.button("Clear relationship", () =>
      this.edit({kind: "unset", id: record.id, field: editor.field}), "cw-button"))
    container.append(field)
  }
  memberEditor(container, record, editor) {
    const field = html("section", undefined, "cw-member-editor")
    this.section(field, title(editor.field), editor.members.length)
    if (editor.mode === "unavailable") {
      field.append(html("p", editor.reason || "Edit this relationship in source.", "cw-muted"))
      container.append(field); return
    }
    if (editor.mode === "literal") field.append(html("p", "Structural edits replace this collection literal.", "cw-muted"))
    const order = editor.members.map((_, index) => index)
    const submit = members => this.edit({kind: "members", id: record.id, field: editor.field, members})
    editor.members.forEach((member, index) => {
      const row = html("div", undefined, "cw-member-row")
      const detail = html("div")
      detail.append(this.selectButton(member.target))
      const attrs = Object.entries(member.attributes || {}).map(([name, value]) => title(name) + ": " + value).join(" · ")
      if (attrs) detail.append(html("div", attrs, "cw-muted"))
      row.append(detail)
      const actions = html("div", undefined, "cw-actions")
      if (index > 0) actions.append(this.button("↑", () => {
        const moved = [...order]; [moved[index - 1], moved[index]] = [moved[index], moved[index - 1]]; submit(moved)
      }, "cw-button"))
      if (index < order.length - 1) actions.append(this.button("↓", () => {
        const moved = [...order]; [moved[index], moved[index + 1]] = [moved[index + 1], moved[index]]; submit(moved)
      }, "cw-button"))
      actions.append(this.button("Remove", () => submit(order.filter(i => i !== index)), "cw-button"))
      row.append(actions); field.append(row)
    })
    if (!editor.candidates.length) {
      field.append(html("p", "No compatible records. Create a target record first.", "cw-muted"))
      container.append(field); return
    }
    const form = html("form", undefined, "cw-create-form cw-member-form")
    const target = this.widget("select")
    target.required = true; target.setAttribute("aria-label", "New " + title(editor.field) + " target")
    target.append(new Option("Select target…", ""))
    editor.candidates.forEach(candidate => target.append(new Option(candidate.label + " · " + candidate.id.join(" / "), key(candidate.id))))
    form.append(this.widget("label", "Target"), target)
    const token = this.widget("select")
    if (editor.mode === "compact" && editor.tokens.length > 1) {
      token.setAttribute("aria-label", "Compact call token")
      editor.tokens.forEach(item => token.append(new Option(item.name, item.name)))
      form.append(this.widget("label", "Call"), token)
    }
    const attrBox = html("div", undefined, "cw-create-form")
    let inputs
    const setupAttributes = () => {
      inputs = new Map()
      attrBox.replaceChildren()
      const chosen = editor.tokens.find(item => item.name === token.value) || editor.tokens[0]
      for (const [name, descriptor] of Object.entries(editor.attributes || {})) {
        if (editor.mode === "compact" && !chosen?.attributes.includes(name)) continue
        const input = this.valueInput({...descriptor, required: editor.mode === "compact" || descriptor.required}, undefined,
          "New " + title(editor.field) + " " + title(name))
        inputs.set(name, input); attrBox.append(this.widget("label", title(name)), input)
      }
    }
    token.addEventListener("change", setupAttributes); setupAttributes(); form.append(attrBox)
    const add = this.widget("primary", "Add member"); add.type = "submit"; form.append(add)
    form.addEventListener("submit", event => {
      event.preventDefault()
      const attributes = Object.fromEntries([...inputs].filter(([, input]) => input.value !== "").map(([name, input]) => [name, input.value]))
      const insertion = {insert: {target: JSON.parse(target.value), attributes}}
      if (editor.mode === "compact" && editor.tokens.length > 1) insertion.token = token.value
      submit([...order, insertion])
    })
    field.append(form); container.append(field)
  }
  renderGraph(el = this.targets.graph, summary = this.targets.summary, markerId = "cw-arrow", focusGraph = true) {
    if (!this.panel("dependency_graph")) return
    const selected = this.panelSelection("dependency_graph")
    const { nodes, edges } = this.chart
    const layout = layoutGraph(nodes, edges)
    const drawing = svg("svg", { viewBox: "0 0 " + layout.width + " " + layout.height,
      width: layout.width, height: layout.height, "aria-label": "Directed dependency graph" })
    const defs = svg("defs")
    const marker = svg("marker", {id: markerId, markerWidth: 7, markerHeight: 7, refX: 6, refY: 3, orient: "auto"})
    marker.append(svg("path", {d: "M0 0 L6 3 L0 6 Z", class: "cw-arrow"}))
    defs.append(marker)
    drawing.append(defs)
    const audit = this.view.analysis || {unconnected: [], reachable: []}
    const unconnected = new Set(audit.unconnected.map(key))
    const reachable = new Set(audit.reachable.map(key))
    for (const edge of edges) {
      const a = layout.positions.get(key(edge.source)), b = layout.positions.get(key(edge.target))
      if (!a || !b) continue
      const forward = b.x > a.x
      const x1 = a.x + a.width, y1 = a.y + a.height / 2, x2 = forward ? b.x : b.x + b.width, y2 = b.y + b.height / 2
      const bend = forward ? (x1 + x2) / 2 : Math.max(x1, x2) + 28
      const path = svg("path", {d: same(edge.source, edge.target)
        ? "M" + x1 + " " + y1 + " c40 -36 40 36 0 8"
        : "M" + x1 + " " + y1 + " C" + bend + " " + y1 + " " + bend + " " + y2 + " " + x2 + " " + y2,
        class: "cw-edge" + (same(edge.source, selected) || same(edge.target, selected) ? " cw-edge-active" : ""),
        "marker-end": "url(#" + markerId + ")"})
      path.append(svg("title", {}, title(edge.role)))
      drawing.append(path)
    }
    for (const node of nodes) {
      const p = layout.positions.get(key(node.id)), id = key(node.id)
      const g = svg("g", {transform: "translate(" + p.x + " " + p.y + ")", tabindex: 0, role: "button",
        "aria-label": node.label, "aria-pressed": same(node.id, selected),
        "data-node-key": id, class: "cw-node " + (node.kind === "process" ? "cw-node-process" : "cw-node-entity")
          + (unconnected.has(id) ? " cw-node-isolated" : "") + (same(node.id, selected) ? " cw-node-selected" : "")})
      g.append(svg("rect", {width: p.width, height: p.height, rx: 7}))
      g.append(svg("title", {}, node.label + " · " + node.id.join(" / ")))
      const abbreviated = node.label.length > 21 ? node.label.slice(0, 20) + "…" : node.label
      g.append(svg("text", {x: 10, y: 20, class: "cw-node-label"}, abbreviated))
      g.append(svg("text", {x: 10, y: 36, class: "cw-node-type"}, title(node.id[0]) + (reachable.has(id) ? " · reachable" : "")))
      g.addEventListener("click", () => this.selectPanel(node.id, "dependency_graph", focusGraph))
      g.addEventListener("keydown", event => {
        if (event.key === "Enter" || event.key === " ") { event.preventDefault(); this.selectPanel(node.id, "dependency_graph", focusGraph) }
      })
      drawing.append(g)
    }
    el.replaceChildren(drawing)
    if (!nodes.length) el.append(html("p", "No dependency nodes in this source."))
    if (summary) summary.textContent = nodes.length + " nodes · " + edges.length + " edges"
  }
  renderInspector(el = this.targets.inspector, data = this.view.inspectors?.find(entry => same(entry.id, this.selected))?.data) {
    el.replaceChildren()
    if (!data?.record) { el.append(html("p", "Select a node.", "cw-muted")); return }
    const record = data.record, node = this.node(record.id)
    el.append(html("h3", this.label(record.id)), html("p", record.id.join(" / "), "cw-muted"))
    const nativeImport = this.projection.native_import
    if (!nativeImport) el.append(this.widget(data.reachable ? "good" : "warning", !data.in_projection ? "Outside graph" : data.reachable ? "Reachable" : "Not reached"))
    if (nativeImport) el.append(html("p", "Partial native source projection. Computed Ruby remains in source and is not evaluated.", "cw-muted"))
    if (!nativeImport) {
      const rename = html("form", undefined, "cw-inline-form")
      const idInput = this.widget("input"); idInput.value = record.id[1]; idInput.setAttribute("aria-label", "Record identity")
      const renameButton = this.widget("button", "Rename"); renameButton.type = "submit"
      rename.append(idInput, renameButton)
      rename.addEventListener("submit", event => {
        event.preventDefault()
        const changed = [record.id[0], idInput.value]
        this.edit({kind: "rename", id: record.id, value: idInput.value}, () => { this.selected = changed })
      })
      el.append(rename)
    }
    if (!nativeImport && node && node.kind !== "process") {
      const seeds = this.pendingSeeds ?? this.data.seeds
      const seeded = seeds.some(id => same(id, record.id))
      el.append(this.button(seeded ? "Remove starting resource" : "Add starting resource", () =>
        this.changeSeeds(seeded ? seeds.filter(id => !same(id, record.id)) : [...seeds, record.id]), "cw-button"))
    }
    this.renderRecordProperties(el, data)
    this.renderRecordRelationships(el, data)
    if (!nativeImport) el.append(this.button("Delete record", () => {
      if (window.confirm("Delete " + this.label(record.id) + " from the current dataset? Earlier revisions retain it.")) {
        this.edit({kind: "delete", id: record.id})
      }
    }, "cw-button cw-danger"))
    if (!this.panel("content_inspector")) return
    if (data.progression) this.renderProgression(el, data.progression)
    const links = [...data.incoming.map(edge => ({edge, peer: edge.source})),
      ...data.outgoing.map(edge => ({edge, peer: edge.target}))]
    this.section(el, "Direct relationships", links.length)
    for (const {edge, peer} of links) {
      const row = html("div", undefined, "cw-edge-row")
      row.append(this.selectButton(peer), html("span", title(edge.role), "cw-muted"))
      for (const [attribute, value] of Object.entries(edge.attributes || {})) {
        if (typeof value !== "number") { row.append(html("span", title(attribute) + ": " + String(value))); continue }
        const index = this.chart.edges.findIndex(candidate => same(candidate.address, edge.address))
        if (index < 0) continue
        const form = html("form", undefined, "cw-inline-form")
        const input = this.widget("input"); input.type = "number"; input.step = "any"; input.value = value
        input.setAttribute("aria-label", title(attribute) + " for " + this.label(peer))
        const save = this.widget("button", "Set"); save.type = "submit"
        form.append(this.widget("label", title(attribute)), input, save)
        form.addEventListener("submit", event => {
          event.preventDefault()
          this.edit({kind: "attribute", view: this.viewName, edge: index, attribute, value: input.value})
        })
        row.append(form)
      }
      el.append(row)
    }
    this.renderRecordLinks(el, "Upstream dependencies (structural)", data.upstream)
    this.renderRecordLinks(el, "Downstream uses (structural)", data.downstream)
    this.renderRecordLinks(el, "Unconnected peers", data.unconnected_peers)
    this.renderRecordLinks(el, "Adjacent peers (all)", data.peers)
  }
  renderRecordProperties(el, data) {
    const record = data.record
    const definition = (this.projection.definitions || []).find(def => def.name === record.id[0])
    const nativeImport = this.projection.native_import
    const nativeFields = (nativeImport?.fields || []).filter(field => same(field.id, record.id))
    const items = []
    el.append(html("h3", this.label(record.id), "cw-record-title"))
    if (nativeImport) {
      el.append(html("p", "Only source-backed values are editable.", "cw-muted"))
      const opaque = nativeImport.opaque_fields.filter(field => same(field.id, record.id))
      for (const field of opaque) items.push({
        id: "opaque:" + field.field, label: title(field.field), hint: "Source only",
        render: panel => panel.append(html("p", "Computed or unsupported source (line " + field.line + ")", "cw-muted"))
      })
    }
    for (const property of definition?.properties || []) {
      const modes = data.property_modes?.[property.name]
      if (!modes?.writable || nativeFields.some(field => field.field === property.name)) continue
      items.push({id: "property:" + property.name, label: title(property.name),
        hint: this.queryValue(record.fields[property.name]), render: panel => {
          const form = html("form", undefined, "cw-inline-form cw-property-form")
          const input = this.valueInput(property, record.fields[property.name], "Edit " + title(property.name))
          const save = this.widget("button", "Set"); save.type = "submit"
          form.append(this.widget("label", title(property.name)), input, save)
          form.addEventListener("submit", event => {
            event.preventDefault()
            this.edit({kind: "property", id: record.id, field: property.name, value: input.value})
          })
          panel.append(form)
          if (!property.required && modes.removable) panel.append(this.button("Clear " + title(property.name), () =>
            this.edit({kind: "unset", id: record.id, field: property.name}), "cw-button"))
        }})
    }
    for (const field of nativeFields) items.push({id: "native:" + field.field, label: title(field.field),
      hint: field.view === "formula" ? "Formula" : field.visual?.kind || this.nativeNodeHint(field.tree),
      render: panel => this.renderNativeField(panel, field)})
    for (const analysis of nativeImport?.analyses || []) {
      if (analysis.kind === "curve" && same(analysis.id, record.id)) items.push({
        id: "analysis:" + analysis.name, label: title(analysis.name), hint: "Curve",
        render: panel => this.renderNativeLine(panel, analysis.points.map(point => [point.x, point.y]), analysis.unit)
      })
    }
    this.renderChoiceNavigation(el, items, this.surfaceState({id: record.id, widget: "property_navigation"}),
      "Fields for " + this.label(record.id), "Choose a field to edit.")
  }
  nativeNodeHint(node) {
    if (!node) return ""
    if (node.kind === "leaf") return this.queryValue(node.value)
    if (node.kind === "opaque" || node.kind === "nil") return "Source only"
    if (node.kind === "range") return "Range"
    return (node.children || node.entries || []).length + " entries"
  }
  renderNativeEdit(el, field, path, input, label, action = "Set") {
    const form = html("form", undefined, "cw-inline-form cw-property-form")
    const save = this.widget("button", action); save.type = "submit"
    form.append(this.widget("label", label), input, save)
    form.addEventListener("submit", event => {
      event.preventDefault()
      this.edit({kind: "native_field", id: field.id, field: field.field, path, value: input.value})
    })
    el.append(form)
  }
  renderNativeTree(el, field, node, label = "Value", trail = []) {
    if (!node) return
    if (node.kind === "leaf") {
      const input = this.valueInput({base: node.type === "symbol" ? "string" : node.type, required: true}, node.value, "Edit " + label)
      this.renderNativeEdit(el, field, node.path, input, label)
      return
    }
    if (node.kind === "opaque" || node.kind === "nil") {
      el.append(html("p", label + ": " + (node.source || "nil") + " (read-only)", "cw-muted"))
      return
    }
    const items = []
    const childItem = (child, name, i) => items.push({
      id: "child:" + i, label: name, hint: this.nativeNodeHint(child),
      render: panel => this.renderNativeTree(panel, field, child, name, [...trail, i])
    })
    if (node.kind === "range") (node.children || []).forEach((child, i) => childItem(child, i === 0 ? "From" : "To", i))
    if (node.kind === "list" || node.kind === "call") (node.children || []).forEach((child, i) => childItem(child, child.kind === "leaf" ? String(child.value) : "#" + (i + 1), i))
    if (node.kind === "map") (node.entries || []).forEach((entry, i) => childItem(entry.child, entry.key, i))
    if (node.collection) items.push({id: "collection", label: "Edit collection", hint: "Add, remove or reorder", render: panel => {
      const input = html("textarea"); input.rows = 4; input.value = node.collection.source
      input.style.width = "100%"
      this.renderNativeEdit(panel, field, node.collection.path, input, "Ruby literal collection", "Apply")
    }})
    this.renderChoiceNavigation(el, items,
      this.surfaceState({id: [field.id, field.field, trail], widget: "native_tree_navigation"}),
      label, "Choose an entry to edit.")
  }
  renderNativeField(el, field) {
    const panel = html("div"); panel.style.marginTop = "16px"
    if (field.view === "formula") {
      const input = html("textarea"); input.rows = 2; input.value = field.source; input.style.width = "100%"
      this.renderNativeEdit(panel, field, [], input, "Numeric formula", "Apply formula")
      const keys = Object.keys(field.points?.[0]?.inputs || {})
      const x = keys[0]
      this.renderNativeLine(panel, field.points.map(point => [point.inputs[x], point.value]), x || "Sample")
      this.renderProjectionTable(panel, [...keys.map(title), "Value"], field.points.map(point => [...keys.map(name => point.inputs[name]), point.value]))
    } else {
      if (field.visual) this.renderNativeVisual(panel, field.visual)
      this.renderNativeTree(panel, field, field.tree, title(field.field))
    }
    el.append(panel)
  }
  renderNativeLine(el, points, unit) {
    const valid = points.filter(point => point.length === 2 && point.every(Number.isFinite))
    if (!valid.length) return
    const width = 540, height = 230, left = 56, top = 16, right = 20, bottom = 40
    const xs = valid.map(point => point[0]), ys = valid.map(point => point[1])
    const xMin = Math.min(...xs), xMax = Math.max(...xs), yMin = Math.min(0, ...ys), yMax = Math.max(0, ...ys)
    const x = value => left + (value - xMin) / (xMax - xMin || 1) * (width - left - right)
    const y = value => height - bottom - (value - yMin) / (yMax - yMin || 1) * (height - top - bottom)
    const graph = svg("svg", {viewBox: "0 0 " + width + " " + height, width: "100%", role: "img", "aria-label": "Sampled curve"})
    for (let i = 0; i <= 4; i++) {
      const value = yMin + (yMax - yMin) * i / 4
      graph.append(svg("line", {x1: left, x2: width - right, y1: y(value), y2: y(value), stroke: "currentColor", opacity: .14}))
      graph.append(svg("text", {x: left - 7, y: y(value) + 4, "text-anchor": "end", "font-size": 11, fill: "currentColor"}, Number(value.toPrecision(4)).toString()))
    }
    graph.append(svg("polyline", {points: valid.map(point => x(point[0]) + "," + y(point[1])).join(" "), fill: "none", stroke: "currentColor", "stroke-width": 2}))
    for (const point of valid) {
      const dot = svg("circle", {cx: x(point[0]), cy: y(point[1]), r: 3, fill: "currentColor"})
      dot.append(svg("title", {}, point.join(": "))); graph.append(dot)
    }
    for (const value of [...new Set([xMin, xMax])]) graph.append(svg("text", {x: x(value), y: height - bottom + 18, "text-anchor": "middle", "font-size": 11, fill: "currentColor"}, String(value)))
    graph.append(svg("text", {x: width / 2, y: height - 4, "text-anchor": "middle", "font-size": 12, fill: "currentColor"}, unit || "Input"))
    el.append(graph)
  }
  renderNativeTimeline(el, analysis) {
    if (!analysis.rows.length) return
    const panel = html("div"); panel.style.marginBottom = "12px"
    panel.append(html("h3", title(analysis.name)), html("p", "Literal declarations only · " + analysis.unit, "cw-muted"))
    const min = Math.min(...analysis.rows.map(row => row.start)), max = Math.max(...analysis.rows.map(row => row.finish))
    const width = 650, height = 38 + analysis.rows.length * 25
    const x = value => 175 + (value - min) / (max - min || 1) * 430
    const graph = svg("svg", {viewBox: "0 0 " + width + " " + height, width: "100%", role: "img", "aria-label": title(analysis.name)})
    for (const [i, row] of analysis.rows.entries()) {
      const y = 20 + i * 25
      graph.append(svg("text", {x: 5, y: y + 4, fill: "currentColor", "font-size": 11}, String(row.label)))
      graph.append(svg("line", {x1: 175, x2: 605, y1: y, y2: y, stroke: "currentColor", opacity: .12}))
      if (row.start === row.finish) graph.append(svg("circle", {cx: x(row.start), cy: y, r: 4, fill: "currentColor"}))
      else graph.append(svg("rect", {x: x(row.start), y: y - 5, width: Math.max(2, x(row.finish) - x(row.start)), height: 10, rx: 2, fill: "currentColor"}))
      graph.append(svg("text", {x: x(row.start), y: y + 12, "font-size": 9, fill: "currentColor"}, String(row.start)))
    }
    graph.append(svg("text", {x: 605, y: height - 3, "text-anchor": "end", fill: "currentColor", "font-size": 10}, String(max)))
    panel.append(graph)
    el.append(panel)
  }
  renderNativeVisual(el, visual) {
    if (visual.kind === "weights") {
      const headers = ["Choice", "Weight", "Normalized share"]
      this.renderProjectionTable(el, headers, visual.rows.map(row => [row.label, row.weight, (row.fraction * 100).toFixed(1) + "%"]))
      for (const row of visual.rows) {
        const bar = html("div"); bar.style.height = "7px"; bar.style.background = "currentColor"; bar.style.opacity = ".65"
        bar.style.width = (row.fraction * 100) + "%"
        el.append(html("p", row.label), bar)
      }
    } else if (visual.kind === "path") {
      const points = visual.segments.flatMap(segment => segment.controls)
      const xs = points.map(point => point[0]), ys = points.map(point => point[1])
      const minX = Math.min(...xs), maxX = Math.max(...xs), minY = Math.min(...ys), maxY = Math.max(...ys)
      const width = 540, height = 240, scale = Math.min(480 / (maxX - minX || 1), 180 / (maxY - minY || 1))
      const x = value => 30 + (value - minX) * scale
      const y = value => 210 - (value - minY) * scale
      const coords = list => list.map(point => x(point[0]) + "," + y(point[1])).join(" ")
      const graph = svg("svg", {viewBox: "0 0 " + width + " " + height, width: "100%", role: "img", "aria-label": "Relative cubic flight path"})
      for (const segment of visual.segments) {
        graph.append(svg("polyline", {points: coords(segment.controls), fill: "none", stroke: "currentColor", "stroke-dasharray": "4 4", opacity: .4}))
        graph.append(svg("polyline", {points: coords(segment.points), fill: "none", stroke: "currentColor", "stroke-width": 2.5}))
        for (const point of segment.controls) graph.append(svg("circle", {cx: x(point[0]), cy: y(point[1]), r: 3, fill: "currentColor"}))
      }
      el.append(html("p", "Relative cubic segments · " + visual.seconds + " seconds", "cw-muted"), graph)
    } else if (visual.kind === "dialogue") {
      const nodes = visual.nodes.map(node => ({id: node.id}))
      for (const edge of visual.edges) if (!nodes.some(node => node.id === edge.target)) nodes.push({id: edge.target})
      const layout = layoutGraph(nodes, visual.edges)
      const graph = svg("svg", {viewBox: "0 0 " + layout.width + " " + layout.height, width: "100%", role: "img", "aria-label": "Dialogue choices"})
      for (const edge of visual.edges) {
        const a = layout.positions.get(key(edge.source)), b = layout.positions.get(key(edge.target))
        if (!a || !b) continue
        const ax = a.x + a.width / 2, ay = a.y + a.height / 2
        const bx = b.x + b.width / 2, by = b.y + b.height / 2
        const dx = bx - ax, dy = by - ay
        if (dx === 0 && dy === 0) continue // The edge table retains self-loops.
        const length = Math.hypot(dx, dy), ux = dx / length, uy = dy / length
        const clip = p => Math.min(p.width / 2 / Math.abs(ux), p.height / 2 / Math.abs(uy))
        const x1 = ax + ux * clip(a), y1 = ay + uy * clip(a)
        const x2 = bx - ux * clip(b), y2 = by - uy * clip(b)
        const line = svg("line", {x1, y1, x2, y2, stroke: "currentColor", opacity: .55})
        line.append(svg("title", {}, edge.label || edge.target)); graph.append(line)
        graph.append(svg("polygon", {points: [[x2, y2], [x2 - ux * 9 + uy * 4, y2 - uy * 9 - ux * 4],
          [x2 - ux * 9 - uy * 4, y2 - uy * 9 + ux * 4]].map(point => point.join(",")).join(" "), fill: "currentColor"}))
      }
      for (const node of nodes) {
        const p = layout.positions.get(key(node.id))
        const g = svg("g", {class: "cw-node cw-node-entity", transform: "translate(" + p.x + " " + p.y + ")"})
        g.append(svg("rect", {width: p.width, height: p.height, rx: 6}), svg("text", {x: 10, y: 25, class: "cw-node-label"}, node.id))
        graph.append(g)
      }
      el.append(graph)
      this.renderProjectionTable(el, ["From", "Choice", "To", "Event"], visual.edges.map(edge => [edge.source, edge.label, edge.target + (edge.external ? " (external)" : ""), edge.event]))
    }
  }
  renderRecordRelationships(el, data) {
    const record = data.record
    for (const editor of data.single_editors || []) this.singleEditor(el, record, editor)
    for (const editor of data.member_editors || []) this.memberEditor(el, record, editor)
  }
  renderRecordLinks(el, name, ids) {
    this.section(el, name, ids.length)
    if (!ids.length) return
    const list = html("div", undefined, "cw-progression-links")
    ids.forEach(id => list.append(this.selectButton(id)))
    el.append(list)
  }
  renderRequirement(el, group) {
    const row = html("div", undefined, "cw-progression-group")
    const policy = group.match === "any" ? "Any one" : "All"
    row.append(html("strong", title(group.field) + " · " + policy),
      this.widget(group.satisfied ? "good" : "warning", group.satisfied ? "Satisfied" : "Blocked"))
    if (!group.targets.length) {
      row.append(html("p", group.satisfied ? "Empty group imposes no requirement." : "Empty alternative group cannot be satisfied.", "cw-muted"))
    } else {
      for (const [label, targets] of [["Available", group.available], [group.satisfied ? "Other alternatives" : "Not available", group.missing]]) {
        if (!targets.length) continue
        const links = html("div", undefined, "cw-progression-links")
        links.append(html("span", label + ":", "cw-muted"))
        targets.forEach(id => links.append(this.selectButton(id)))
        row.append(links)
      }
    }
    el.append(row)
  }
  renderProgression(el, progression) {
    if (progression.kind === "process") {
      this.section(el, "Requirement groups (all groups must pass)", progression.requirements.length)
      if (!progression.requirements.length) el.append(html("p", "No structural prerequisites.", "cw-muted"))
      progression.requirements.forEach(group => this.renderRequirement(el, group))
      return
    }
    const descriptions = {
      seeded: "Available as a starting resource.",
      reachable: "Available through at least one producer.",
      blocked: "No producer is currently reachable.",
      unconnected: "No dependency edges in this view.",
      external_gate: "No producer in this view; may be an intended external gate."
    }
    this.section(el, "Acquisition", progression.producers.length)
    el.append(html("p", descriptions[progression.state], "cw-muted"))
    for (const producer of progression.producers) {
      const row = html("div", undefined, "cw-progression-links")
      row.append(this.selectButton(producer.id), this.widget(producer.reachable ? "good" : "warning", producer.reachable ? "Reachable" : "Blocked"))
      el.append(row)
    }
  }
  section(el, name, count) {
    const head = html("h4", name)
    head.append(html("span", String(count), "cw-count"))
    el.append(head)
  }
  renderCoverage(el = this.targets.coverage, focusGraph = true) {
    if (!this.panel("coverage_matrix")) return
    const table = this.widget("table"), head = this.tablePart("thead"), tr = this.tablePart("tr")
    for (const name of ["Record", "Inputs", "Uses", "Upstream", "Downstream", "Unconnected peers"]) tr.append(this.tablePart("th", name))
    head.append(tr); table.append(head)
    const body = this.tablePart("tbody")
    for (const row of this.panel("coverage_matrix").rows) {
      const tr = this.tablePart("tr")
      if (same(row.id, this.panelSelection("coverage_matrix"))) tr.classList.add("cw-selected-row")
      const label = this.tablePart("td"); label.append(this.button(this.label(row.id), () => this.selectPanel(row.id, "coverage_matrix", focusGraph))); tr.append(label)
      for (const number of [row.incoming, row.outgoing, row.upstream, row.downstream, row.unconnected_peers.length]) tr.append(this.tablePart("td", String(number)))
      body.append(tr)
    }
    table.append(body); el.replaceChildren(table)
  }
  renderAudit(el = this.targets.audit) {
    if (!this.panel("audit_panel")) return
    const audit = this.panel("audit_panel")
    el.replaceChildren(html("p", audit.reachable.length + " reachable · " + audit.unreachable.length + " not reached", "cw-muted"))
    const blocked = (audit.progression || []).filter(entry => entry.kind === "process" && entry.state === "blocked")
    this.section(el, "Blocked processes", blocked.length)
    for (const process of blocked) {
      const details = html("details", undefined, "cw-progression-detail")
      const missing = process.requirements.filter(group => !group.satisfied)
      details.append(html("summary", this.label(process.id) + " · " + missing.length + " blocked " + (missing.length === 1 ? "group" : "groups")))
      details.append(this.selectButton(process.id))
      missing.forEach(group => this.renderRequirement(details, group))
      el.append(details)
    }
    for (const [field, label] of [["unconnected", "Unconnected content"], ["missing_producers", "Missing producers / external gates"],
      ["unused_products", "Unused products"], ["ignored_seeds", "Starting resources ignored in this view"], ["blocked_cycles", "Blocked cycles"]]) {
      const items = audit[field] || []
      this.section(el, label, items.length)
      for (const item of items) {
        if (field === "blocked_cycles") {
          const group = html("div", undefined, "cw-cycle")
          item.forEach(id => group.append(this.selectButton(id)))
          el.append(group)
        } else el.append(this.selectButton(item))
      }
    }
  }
  renderSeeds(el = this.targets.seeds) {
    const seeds = this.pendingSeeds ?? this.data.seeds
    el.replaceChildren()
    if (!seeds.length) el.append(html("p", "No starting resources. Select an entity to add one.", "cw-muted"))
    for (const seed of seeds) {
      const row = html("div", undefined, "cw-seed-row")
      row.append(this.selectButton(seed), this.button("Remove", () => this.changeSeeds(seeds.filter(id => !same(id, seed))), "cw-button"))
      el.append(row)
    }
  }
}
