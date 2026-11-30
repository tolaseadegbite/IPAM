import { Controller } from "@hotwired/stimulus"

// Live due label. The fallback is rendered by the server so the text is
// useful before JS connects and when a due date is malformed.
export default class extends Controller {
  static values = { dueAt: String, fallback: String }

  connect() {
    this.update()
    this.timer = setInterval(() => this.update(), 30000)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  update() {
    if (!this.dueAtValue) return

    const due = new Date(this.dueAtValue)
    if (Number.isNaN(due.getTime())) return

    const seconds = Math.round((due.getTime() - Date.now()) / 1000)
    this.element.textContent = seconds < 0 ? this.#ago(-seconds) : this.#soon(seconds)
  }

  #ago(seconds) {
    if (seconds < 3600) return `Overdue · ${Math.max(1, Math.round(seconds / 60))}m ago`
    if (seconds < 86400) return `Overdue · ${Math.round(seconds / 3600)}h ago`
    return `Overdue · ${Math.round(seconds / 86400)}d ago`
  }

  #soon(seconds) {
    if (seconds < 3600) return "Due in <1h"
    if (seconds < 86400) return `Due in ${Math.round(seconds / 3600)}h`
    return `Due in ${Math.round(seconds / 86400)}d`
  }
}
