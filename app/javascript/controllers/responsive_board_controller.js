import { Controller } from "@hotwired/stimulus"

// Mobile cannot drag cards reliably, so it always uses the flat task list.
// Desktop keeps the drag board and the explicit view toggle.
export default class extends Controller {
  static values = { boardPath: String, listPath: String }

  connect() {
    this.media = window.matchMedia("(max-width: 767px)")
    this.onChange = () => this.#sync()
    this.media.addEventListener("change", this.onChange)
    this.#sync()
  }

  disconnect() {
    this.media?.removeEventListener("change", this.onChange)
  }

  #sync() {
    // Mobile is forced to the list view. Desktop keeps its explicit toggle,
    // so never redirect a desktop user away from the list page.
    if (!this.media.matches || window.location.pathname === this.listPathValue) return

    const url = new URL(this.listPathValue, window.location.origin)
    url.search = window.location.search

    Turbo.visit(url.pathname + url.search, { action: "replace" })
  }
}
