import { Controller } from "@hotwired/stimulus"
import flatpickr from "flatpickr"

// Usage:
//   <input data-controller="datepicker">                             -> date (Y-m-d)
//   <input data-controller="datepicker" data-datepicker-mode-value="datetime">
//   <input data-controller="datepicker" data-datepicker-mode-value="time">
// Exposes clear() so filter reset logic can empty pickers like trellixe's.
export default class extends Controller {
  static values = { mode: { type: String, default: "date" } }

  connect() {
    // flatpickr in static mode wraps the input, which Stimulus observes as
    // disconnect + reconnect. A reconnect with a live instance is a move,
    // not a birth — return quietly or the wrap/init cycle never ends.
    if (this.element._flatpickr) return

    const options = {
      allowInput: true,
      disableMobile: true,
      // A body-appended calendar paints under a native <dialog>'s top layer
      // and cannot be clicked. Inside a dialog, render it inline beneath the
      // input instead. Full-page pickers keep flatpickr's default behaviour.
      static: this.element.closest("dialog") !== null
    }

    if (this.modeValue === "datetime") {
      options.enableTime = true
      options.dateFormat = "Y-m-d H:i"
    } else if (this.modeValue === "time") {
      options.enableTime = true
      options.noCalendar = true
      options.dateFormat = "H:i"
    } else {
      options.dateFormat = "Y-m-d"
    }

    this.element._flatpickr = flatpickr(this.element, options)
  }

  disconnect() {
    // The wrap's transient removal must not trigger teardown. Defer a
    // microtask: a move settles with the element still connected; a real
    // removal (frame replaced, navigation) still destroys the instance.
    queueMicrotask(() => {
      if (!this.element.isConnected && this.element._flatpickr) {
        this.element._flatpickr.destroy()
        this.element._flatpickr = undefined
      }
    })
  }

  clear() {
    this.element._flatpickr?.clear()
  }
}
