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
    this.view.reset()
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
    this.view?.dispose()
  }
  reset() {
    if (!this.view.dirty || window.confirm("Reload saved source and discard the unsaved draft?")) this.view.reset()
  }
  apply() { this.view.apply() }
  discard() { this.view.discard() }
  draftChanged() { this.view.draftChanged() }
  clearSeeds() { this.view.changeSeeds([]) }
}
