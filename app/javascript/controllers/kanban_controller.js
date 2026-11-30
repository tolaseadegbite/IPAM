import { Controller } from "@hotwired/stimulus"
// This now looks at vendor/javascript/sortablejs.js
import Sortable from "sortablejs"

// Card moves touch the board, which broadcasts a Turbo Morph refresh. A
// second drag started while that morph replaces card DOM nodes uses stale
// elements and gets reverted. Keep one move in flight across all columns.
let moving = false
const instances = new Set()

function unlockAfterRefresh() {
  let done = false
  const finish = () => {
    if (done) return
    done = true
    document.removeEventListener("turbo:morph", finish)
    clearTimeout(timer)
    moving = false
    delete document.documentElement.dataset.kanbanMoving
    instances.forEach((instance) => {
      try { instance.option("disabled", false) } catch { /* gone with the morph */ }
    })
  }

  document.addEventListener("turbo:morph", finish)
  const timer = setTimeout(finish, 800) // no broadcast delivered (offline, etc.)
}

export default class extends Controller {
  // Each List container will be a target
  static values = { url: String }

  connect() {
    this.sortable = Sortable.create(this.element, {
      group: 'kanban', // Allows dragging BETWEEN lists
      animation: 150,
      // Handle-only dragging keeps the card's many action buttons clickable.
      handle: '[data-kanban-handle]',
      // A visible drop placeholder in the target column; plain Tailwind
      // tints are invisible in the dark theme.
      ghostClass: 'kanban-card-ghost',
      chosenClass: 'kanban-card-chosen',
      removeCloneOnHide: true,
      // Native HTML5 drag: proven working for cards. (forceFallback was
      // tried here and silently broke all card drops, so it stays off.
      // Column dragging uses the owned Pointer Events controller.)
      onEnd: this.end.bind(this)
    })
    instances.add(this.sortable)
  }

  disconnect() {
    instances.delete(this.sortable)
    this.sortable?.destroy()
  }

  end(event) {
    if (moving) return
    moving = true
    document.documentElement.dataset.kanbanMoving = "true"
    instances.forEach((instance) => {
      try { instance.option("disabled", true) } catch { /* already gone */ }
    })

    const cardId = event.item.dataset.id
    const newListId = event.to.dataset.listId
    // Count only cards: an empty-state message is also a child of the list,
    // and would otherwise skew the 1-based acts_as_list position.
    const cards = [ ...event.to.querySelectorAll("[data-id]") ]
    const newIndex = cards.indexOf(event.item) + 1

    // Construct the URL: /cards/:id/move
    const url = this.urlValue.replace(":id", cardId)

    fetch(url, {
      method: "PATCH",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": this.#csrfToken()
      },
      body: JSON.stringify({
        list_id: newListId,
        position: newIndex
      })
    })
      .then((response) => {
        if (!response.ok) this.#revert(response)
      })
      .finally(() => unlockAfterRefresh())
  }

  #csrfToken() {
    const token = document.querySelector("meta[name='csrf-token']")?.content
      || document.querySelector("[name='csrf-token']")?.content
    if (!token) console.error("[kanban] CSRF meta tag missing; move PATCH will fail.")
    return token
  }

  // The server rejected the move but Sortable already moved the DOM node.
  // Show the error and restore server truth so the board never lies.
  async #revert(response) {
    let message = "Could not move task."
    try {
      const body = await response.json()
      if (body?.errors) message = body.errors
    } catch {
      // Non-JSON failure — keep the generic message.
    }
    this.#notify(message)

    const frame = document.getElementById("board_results")
    if (frame) {
      frame.reload()
    } else {
      Turbo.visit(window.location.href, { action: "replace" })
    }
  }

  #notify(message) {
    const host = document.getElementById("flash_messages")
    if (!host) return
    const flash = document.createElement("div")
    flash.className = "flash flash--negative"
    flash.dataset.controller = "flash"
    const content = document.createElement("div")
    content.className = "flash__content"
    content.textContent = message
    flash.appendChild(content)
    host.appendChild(flash)
  }
}
