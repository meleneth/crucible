import { Controller } from "@hotwired/stimulus"
import { WorkbenchView } from "workbench_view"

export default class extends Controller {
  static values = { initialUrl: String, previewUrl: String, editUrl: String }

  connect() {
    this.view = new WorkbenchView(this.element, {
      initial: this.initialUrlValue, preview: this.previewUrlValue, edit: this.editUrlValue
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
