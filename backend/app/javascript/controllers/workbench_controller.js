import { Controller } from "@hotwired/stimulus"
import { WorkbenchView } from "workbench_view"

export default class extends Controller {
  static values = { initialUrl: String, previewUrl: String, editUrl: String }

  connect() {
    this.view = new WorkbenchView(this.element, {
      initial: this.initialUrlValue, preview: this.previewUrlValue, edit: this.editUrlValue
    })
    this.view.reset()
  }

  disconnect() { this.view?.dispose() }
  reset() { this.view.reset() }
  apply() { this.view.apply() }
  discard() { this.view.discard() }
  draftChanged() { this.view.draftChanged() }
  clearSeeds() { this.view.changeSeeds([]) }
}
