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
const button = (text, action, cls = "cw-link") => {
  const node = html("button", text, cls)
  node.type = "button"
  node.addEventListener("click", action)
  return node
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
    this.data = null
    this.pendingSeeds = null
    this.busy = false
    this.disposed = false
  }

  dispose() { this.disposed = true; this.abort?.abort() }
  status(message, error = false) {
    this.targets.status.textContent = message
    this.targets.status.classList.toggle("cw-error", error)
  }
  get dirty() {
    return !!this.data && (this.targets.source.value !== this.data.source || this.pendingSeeds !== null)
  }
  setBusy(busy) {
    this.busy = busy
    this.root.setAttribute("aria-busy", String(busy))
    this.root.querySelectorAll("button, input, textarea").forEach(el => { el.disabled = busy })
  }
  async request(url, body, after) {
    if (this.busy || this.disposed) return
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
      this.pendingSeeds = null
      this.targets.source.value = result.source
      if (after) after(result)
      if (!result.chart.nodes.some(node => same(node.id, this.selected))) {
        this.selected = result.chart.nodes.find(node => node.focused &&
          result.chart.edges.some(edge => same(edge.target, node.id)))?.id || result.chart.nodes[0]?.id || null
      }
      this.render()
      this.status("Saved revision " + result.revision_number + " · " + result.revision.slice(0, 10))
    } catch (error) {
      if (!this.disposed && error.name !== "AbortError") this.status(error.message || "Unable to update projection", true)
    } finally {
      if (!this.disposed) this.setBusy(false)
    }
  }
  reset() { return this.request(this.urls.initial, undefined, () => { this.selected = null }) }
  apply() {
    if (!this.data) return
    return this.request(this.urls.preview, { source: this.targets.source.value, seeds: this.pendingSeeds ?? this.data.seeds, expected_revision_id: this.data.revision_id })
  }
  discard() {
    if (!this.data || this.busy) return
    this.targets.source.value = this.data.source
    this.pendingSeeds = null
    this.renderSeeds()
    this.status("Saved revision " + this.data.revision_number + " · Draft discarded")
  }
  draftChanged() {
    if (this.dirty) this.status("Unapplied draft · Graph shows the last valid revision")
    else if (this.data) this.status("Saved revision " + this.data.revision_number + " · " + this.data.revision.slice(0, 10))
  }
  changeSeeds(seeds) {
    if (!this.data || this.busy) return
    if (this.dirty) {
      this.pendingSeeds = seeds
      this.renderSeeds()
      this.draftChanged()
      return
    }
    return this.request(this.urls.preview, { source: this.data.source, seeds, expected_revision_id: this.data.revision_id })
  }
  edit(operation, after) {
    if (this.dirty) { this.status("Apply or discard the draft before editing the current projection.", true); return }
    return this.request(this.urls.edit, { expected_revision_id: this.data.revision_id, revision: this.data.revision, operation }, after)
  }
  select(id, focusGraph = false) {
    if (!this.data || this.busy) return
    this.selected = id
    this.render()
    if (focusGraph) [...this.targets.graph.querySelectorAll("[data-node-key]")]
      .find(el => el.dataset.nodeKey === key(id))?.focus()
  }
  get view() { return Object.values(this.data.snapshot.views)[0] }
  panel(kind) { return Object.values(this.view.panels).find(panel => panel.kind === kind)?.data }
  node(id) { return this.data.chart.nodes.find(node => same(node.id, id)) }
  label(id) { return this.node(id)?.label || id?.join(" / ") || "Unknown" }
  selectButton(id) { return button(this.label(id), () => this.select(id)) }
  render() {
    this.renderGraph()
    this.renderInspector()
    this.renderCoverage()
    this.renderAudit()
    this.renderSeeds()
  }
  renderGraph() {
    const { nodes, edges } = this.data.chart
    const layout = layoutGraph(nodes, edges)
    const drawing = svg("svg", { viewBox: "0 0 " + layout.width + " " + layout.height,
      width: layout.width, height: layout.height, "aria-label": "Directed dependency graph" })
    const defs = svg("defs")
    const marker = svg("marker", {id: "cw-arrow", markerWidth: 7, markerHeight: 7, refX: 6, refY: 3, orient: "auto"})
    marker.append(svg("path", {d: "M0 0 L6 3 L0 6 Z", class: "cw-arrow"}))
    defs.append(marker)
    drawing.append(defs)
    const audit = this.panel("audit_panel")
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
        class: "cw-edge" + (same(edge.source, this.selected) || same(edge.target, this.selected) ? " cw-edge-active" : ""),
        "marker-end": "url(#cw-arrow)"})
      path.append(svg("title", {}, title(edge.role)))
      drawing.append(path)
    }
    for (const node of nodes) {
      const p = layout.positions.get(key(node.id)), id = key(node.id)
      const g = svg("g", {transform: "translate(" + p.x + " " + p.y + ")", tabindex: 0, role: "button",
        "aria-label": node.label, "aria-pressed": same(node.id, this.selected),
        "data-node-key": id, class: "cw-node " + (node.kind === "process" ? "cw-node-process" : "cw-node-entity")
          + (unconnected.has(id) ? " cw-node-isolated" : "") + (same(node.id, this.selected) ? " cw-node-selected" : "")})
      g.append(svg("rect", {width: p.width, height: p.height, rx: 7}))
      g.append(svg("title", {}, node.label + " · " + node.id.join(" / ")))
      const abbreviated = node.label.length > 21 ? node.label.slice(0, 20) + "…" : node.label
      g.append(svg("text", {x: 10, y: 20, class: "cw-node-label"}, abbreviated))
      g.append(svg("text", {x: 10, y: 36, class: "cw-node-type"}, title(node.id[0]) + (reachable.has(id) ? " · reachable" : "")))
      g.addEventListener("click", () => this.select(node.id, true))
      g.addEventListener("keydown", event => {
        if (event.key === "Enter" || event.key === " ") { event.preventDefault(); this.select(node.id, true) }
      })
      drawing.append(g)
    }
    this.targets.graph.replaceChildren(drawing)
    if (!nodes.length) this.targets.graph.append(html("p", "No dependency nodes in this source."))
    this.targets.summary.textContent = nodes.length + " nodes · " + edges.length + " edges"
  }
  renderInspector() {
    const el = this.targets.inspector
    el.replaceChildren()
    const data = this.view.inspectors?.find(entry => same(entry.id, this.selected))?.data
    if (!data?.record) { el.append(html("p", "Select a node.", "cw-muted")); return }
    const record = data.record, node = this.node(record.id)
    el.append(html("h3", node.label), html("p", record.id.join(" / "), "cw-muted"))
    el.append(html("span", data.reachable ? "Reachable" : "Not reached", data.reachable ? "cw-pill cw-good" : "cw-pill cw-warning"))
    const rename = html("form", undefined, "cw-inline-form")
    const idInput = html("input"); idInput.value = record.id[1]; idInput.setAttribute("aria-label", "Record identity")
    const renameButton = html("button", "Rename", "cw-button"); renameButton.type = "submit"
    rename.append(idInput, renameButton)
    rename.addEventListener("submit", event => {
      event.preventDefault()
      const changed = [record.id[0], idInput.value]
      this.edit({kind: "rename", id: record.id, value: idInput.value}, () => { this.selected = changed })
    })
    el.append(rename)
    if (node.kind !== "process") {
      const seeds = this.pendingSeeds ?? this.data.seeds
      const seeded = seeds.some(id => same(id, record.id))
      el.append(button(seeded ? "Remove starting resource" : "Add starting resource", () =>
        this.changeSeeds(seeded ? seeds.filter(id => !same(id, record.id)) : [...seeds, record.id]), "cw-button"))
    }
    const fields = html("dl", undefined, "cw-fields")
    for (const name of Object.keys(record.definition.properties)) {
      if (record.fields[name] === undefined) continue
      fields.append(html("dt", title(name)), html("dd", String(record.fields[name])))
    }
    el.append(fields)
    const links = [...data.incoming.map(edge => ({edge, peer: edge.source})),
      ...data.outgoing.map(edge => ({edge, peer: edge.target}))]
    this.section(el, "Direct relationships", links.length)
    for (const {edge, peer} of links) {
      const row = html("div", undefined, "cw-edge-row")
      row.append(this.selectButton(peer), html("span", title(edge.role), "cw-muted"))
      for (const [attribute, value] of Object.entries(edge.attributes || {})) {
        if (typeof value !== "number") { row.append(html("span", title(attribute) + ": " + String(value))); continue }
        const index = this.data.chart.edges.findIndex(candidate => same(candidate.address, edge.address))
        if (index < 0) continue
        const form = html("form", undefined, "cw-inline-form")
        const input = html("input"); input.type = "number"; input.step = "any"; input.value = value
        input.setAttribute("aria-label", title(attribute) + " for " + this.label(peer))
        const save = html("button", "Set", "cw-button"); save.type = "submit"
        form.append(html("label", title(attribute)), input, save)
        form.addEventListener("submit", event => {
          event.preventDefault()
          this.edit({kind: "attribute", edge: index, attribute, value: input.value})
        })
        row.append(form)
      }
      el.append(row)
    }
    this.section(el, "Unconnected peers", data.unconnected_peers.length)
    data.unconnected_peers.forEach(id => el.append(this.selectButton(id)))
  }
  section(el, name, count) {
    const head = html("h4", name)
    head.append(html("span", String(count), "cw-count"))
    el.append(head)
  }
  renderCoverage() {
    const el = this.targets.coverage
    const table = html("table", undefined, "cw-table"), head = html("thead"), tr = html("tr")
    for (const name of ["Item", "Inputs", "Uses", "Unconnected peers"]) tr.append(html("th", name))
    head.append(tr); table.append(head)
    const body = html("tbody")
    for (const row of this.panel("coverage_matrix").rows) {
      const tr = html("tr")
      if (same(row.id, this.selected)) tr.classList.add("cw-selected-row")
      const label = html("td"); label.append(this.selectButton(row.id)); tr.append(label)
      for (const number of [row.incoming, row.outgoing, row.unconnected_peers.length]) tr.append(html("td", String(number)))
      body.append(tr)
    }
    table.append(body); el.replaceChildren(table)
  }
  renderAudit() {
    const el = this.targets.audit, audit = this.panel("audit_panel")
    el.replaceChildren(html("p", audit.reachable.length + " reachable · " + audit.unreachable.length + " not reached", "cw-muted"))
    for (const [field, label] of [["unconnected", "Unconnected content"], ["missing_producers", "Missing producers / external gates"],
      ["unused_products", "Unused products"], ["blocked_cycles", "Blocked cycles"]]) {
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
  renderSeeds() {
    const el = this.targets.seeds, seeds = this.pendingSeeds ?? this.data.seeds
    el.replaceChildren()
    if (!seeds.length) el.append(html("p", "No starting resources. Select an entity to add one.", "cw-muted"))
    for (const seed of seeds) {
      const row = html("div", undefined, "cw-seed-row")
      row.append(this.selectButton(seed), button("Remove", () => this.changeSeeds(seeds.filter(id => !same(id, seed))), "cw-button"))
      el.append(row)
    }
  }
}
