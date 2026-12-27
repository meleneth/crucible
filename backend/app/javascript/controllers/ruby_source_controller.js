import { Controller } from "@hotwired/stimulus"
import hljs from "highlight-core"
import ruby from "highlight-ruby"

hljs.registerLanguage("ruby", ruby)

export default class extends Controller {
  connect() {
    this.input = this.element.querySelector("textarea")
    this.preview = this.element.querySelector("pre")
    this.input.addEventListener("scroll", this.syncScroll)
    this.resize = new ResizeObserver(() => this.align())
    this.resize.observe(this.input)
    this.highlight()
  }

  disconnect() {
    this.input.removeEventListener("scroll", this.syncScroll)
    this.resize.disconnect()
    this.element.classList.remove("cw-highlighted")
  }

  highlight() {
    // Highlight.js escapes the source. Keep the native textarea as the only
    // editable copy, even for incomplete Ruby and pasted markup.
    const source = this.input.value
    this.preview.innerHTML = hljs.highlight(source, { language: "ruby" }).value
    if (source.endsWith("\n")) this.preview.append("\u200b")
    this.element.classList.add("cw-highlighted")
    this.align()
  }

  align() {
    // Match the area inside the border and scrollbars, including after a
    // hidden tab becomes visible or the user resizes the textarea.
    const { clientLeft, clientTop, clientWidth, clientHeight } = this.input
    Object.assign(this.preview.style, {
      left: clientLeft + "px", top: clientTop + "px",
      width: clientWidth + "px", height: clientHeight + "px"
    })
    this.syncScroll()
  }

  syncScroll = () => {
    this.preview.scrollTop = this.input.scrollTop
    this.preview.scrollLeft = this.input.scrollLeft
  }
}
