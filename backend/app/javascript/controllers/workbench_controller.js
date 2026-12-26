import { Controller } from "@hotwired/stimulus"
import { WorkbenchView } from "workbench_view"

export default class extends Controller {
  static values = { initialUrl: String, previewUrl: String, editUrl: String, draftUrl: String, metaUrl: String, carbnUrl: String }

  connect() {
    this.view = new WorkbenchView(this.element, {
      initial: this.initialUrlValue, preview: this.previewUrlValue, edit: this.editUrlValue, draft: this.draftUrlValue, meta: this.metaUrlValue
    })
    this.beforeUnload = event => {
      if (this.view.dirty) { event.preventDefault(); event.returnValue = "" }
    }
    this.beforeVisit = event => {
      if (this.view.dirty && !window.confirm("Leave this project with unsaved source?")) event.preventDefault()
    }
    window.addEventListener("beforeunload", this.beforeUnload)
    document.addEventListener("turbo:before-visit", this.beforeVisit)
    this.savedReady = this.view.reset()
    this.overlayDialog = this.element.querySelector("[data-overlay-dialog]")
    if (this.overlayDialog) {
      this.overlayDialog.addEventListener("cancel", this.overlayCancel = event => { event.preventDefault(); this.declineOverlay() })
      this.reviewOverlay()
    }
    // The existing Rails view is usable during the WASM boot. Carbn takes over
    // dependency-driven region invalidation once loaded.
    const view = this.view
    this.element.dataset.reactivity = "loading"
    if (!this.hasCarbnUrlValue) { this.element.dataset.reactivity = "fallback"; return }
    import(this.carbnUrlValue).then(runtime => runtime.boot()).then(reactivity => {
      if (view.disposed) { reactivity.close(); return }
      view.reactivity = reactivity
      this.element.dataset.reactivity = "carbn"
      if (view.data && !view.busy && view.dirty) view.draftChanged()
    }).catch(error => {
      if (view.disposed) return
      this.element.dataset.reactivity = "fallback"
      console.warn("Carbn runtime unavailable; using the direct renderer", error)
    })
  }

  disconnect() {
    window.removeEventListener("beforeunload", this.beforeUnload)
    document.removeEventListener("turbo:before-visit", this.beforeVisit)
    this.stopOverlay()
    if (this.overlayCancel) this.overlayDialog?.removeEventListener("cancel", this.overlayCancel)
    this.view?.dispose()
  }
  reset() {
    if (!this.view.dirty || window.confirm("Reload saved source and discard the unsaved draft?")) {
      this.stopOverlay()
      this.savedReady = this.view.reset()
      if (this.overlayDialog) this.reviewOverlay()
    }
  }
  guardDependencyChange(event) {
    if (this.view.dirty && !window.confirm("Dependency changes reload the saved project. Discard unsaved edits?")) event.preventDefault()
    else if (!window.confirm("Build dependencies? Git gemspecs can execute code in the isolated builder.")) event.preventDefault()
  }
  showDependencies() { document.getElementById("cw-trigger-external")?.click() }
  overlayStatus(message) {
    for (const target of this.element.querySelectorAll("[data-overlay-status], [data-overlay-preview-status]")) target.textContent = message
  }
  clearSvg() {
    if (this.svgUrl) URL.revokeObjectURL(this.svgUrl)
    this.svgUrl = null
    const preview = this.element.querySelector("[data-overlay-preview]")
    if (preview) { preview.hidden = true; preview.removeAttribute("src") }
  }
  showSvg(artifact) {
    this.clearSvg()
    const preview = this.element.querySelector("[data-overlay-preview]")
    if (!preview || !artifact || artifact.type !== "image/svg+xml") return
    this.svgUrl = URL.createObjectURL(new Blob([artifact.data], {type:"image/svg+xml"}))
    preview.src = this.svgUrl
    preview.hidden = false
  }
  stopOverlay() {
    this.overlayAbort?.abort()
    this.overlayGuest?.close()
    this.overlayAbort = null
    this.overlayGuest = null
    this.clearSvg()
    for (const run of this.element.querySelectorAll("[data-overlay-run], [data-overlay-render]")) run.hidden = true
  }
  reviewOverlay() {
    if (!this.overlayDialog || this.overlayDialog.open) return
    this.stopOverlay()
    this.overlayStatus("External code has not been loaded.")
    this.overlayDialog.showModal()
  }
  declineOverlay() {
    this.stopOverlay()
    this.overlayDialog?.close()
    this.overlayStatus("Static editor only — external code was not executed.")
  }
  async loadOverlay() {
    if (!this.overlayDialog || this.overlayAbort || !this.hasCarbnUrlValue) {
      if (this.overlayDialog && !this.hasCarbnUrlValue) this.overlayDialog.querySelector("[data-overlay-prompt-status]").textContent = "Ruby/WASM assets are unavailable."
      return
    }
    const abort = this.overlayAbort = new AbortController()
    const prompt = this.overlayDialog.querySelector("[data-overlay-prompt-status]")
    const button = this.overlayDialog.querySelector("[data-overlay-load]")
    button.disabled = true
    prompt.textContent = "Verifying artifact and loading isolated Ruby…"
    try {
      await this.savedReady
      const descriptor = JSON.parse(this.overlayDialog.dataset.overlayDescriptor)
      if (this.view.data?.dependency_overlay?.digest !== descriptor.digest) throw new Error("Project dependencies changed. Reload the page.")
      const module = await import(new URL("./overlay_runtime.js", new URL(this.carbnUrlValue, location.href)).href)
      const guest = await module.bootOverlay({artifactUrl: this.overlayDialog.dataset.artifactUrl, digest: descriptor.digest, descriptor, signal: abort.signal})
      if (abort.signal.aborted) { guest.close(); return }
      this.overlayGuest = guest
      this.overlayDialog.close()
      this.overlayStatus("External dependencies loaded in the isolated guest.")
      for (const run of this.element.querySelectorAll("[data-overlay-run], [data-overlay-render]")) run.hidden = false
      await this.runOverlay()
    } catch (error) {
      if (!abort.signal.aborted) {
        prompt.textContent = error.message || String(error)
        this.overlayStatus(prompt.textContent)
        this.stopOverlay()
      }
    } finally { button.disabled = false }
  }
  async runOverlay() {
    if (!this.overlayGuest || !this.view.data) return
    const buttons = this.element.querySelectorAll("[data-overlay-run], [data-overlay-render]")
    const output = this.element.querySelector("[data-overlay-output]")
    for (const button of buttons) button.disabled = true
    this.overlayStatus("Executing current DSL in isolated Ruby…")
    try {
      const result = await this.overlayGuest.run(this.view.targets.source.value)
      output.textContent = [result.output, result.ok ? result.result : result.error].filter(Boolean).join("\n")
      this.showSvg(result.ok ? result.artifact : null)
      this.overlayStatus(result.ok ? "Project Ruby completed." : "Project Ruby reported an error.")
    } catch (error) {
      output.textContent = error.message || String(error)
      this.overlayStatus("Guest execution stopped; review and load to retry.")
      this.stopOverlay()
    } finally { for (const button of buttons) button.disabled = false }
  }
  apply() { this.view.apply() }
  discard() { this.view.discard() }
  draftChanged() { this.view.draftChanged() }
  clearSeeds() { this.view.changeSeeds([]) }
}
