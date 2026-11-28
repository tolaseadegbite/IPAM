import { Controller } from "@hotwired/stimulus"

// When an owner is picked, the employee's department/branch are authoritative.
// Derive the assignment fields from the selected option and lock them until
// the owner is cleared. Ownerless devices keep the manual branch -> department
// flow.
export default class extends Controller {
  static targets = [ "owner", "department", "branch", "departmentHidden" ]
  static values = { persisted: Boolean, departmentUrl: String }

  #reapply = (event) => {
    if (event.target.id === "department_options_frame") {
      this.apply()
      if (this.ownerTarget.value) this.departmentTarget.dispatchEvent(new Event("change", { bubbles: true }))
    } else if (event.target.id === "employee_options_frame") {
      this.apply()
    }
  }

  #onStreamRender = (event) => {
    if (event.target?.getAttribute?.("target") !== "department_options_frame") return

    // Streams replace the frame's contents after this event, so wait for the
    // new select to land before re-locking and re-scoping subnets.
    requestAnimationFrame(() => {
      this.apply()
      if (this.ownerTarget.value) this.departmentTarget.dispatchEvent(new Event("change", { bubbles: true }))
    })
  }

  connect() {
    document.addEventListener("turbo:frame-load", this.#reapply)
    document.addEventListener("turbo:before-stream-render", this.#onStreamRender)
    // Leave existing records alone on load; legacy owner/department mismatches
    // stay untouched until the user actually changes the owner.
    if (!this.persistedValue) this.apply()
  }

  disconnect() {
    document.removeEventListener("turbo:frame-load", this.#reapply)
    document.removeEventListener("turbo:before-stream-render", this.#onStreamRender)
  }

  apply(event) {
    const option = this.ownerTarget.selectedOptions[0]
    const departmentId = option?.dataset.departmentId
    const branchId = option?.dataset.branchId
    const previousDepartmentId = this.departmentTarget.value

    if (!departmentId || !branchId) {
      this.branchTarget.disabled = false
      this.departmentTarget.disabled = false
      this.departmentHiddenTarget.disabled = true
      return
    }

    this.branchTarget.value = branchId
    this.branchTarget.disabled = true
    this.departmentTarget.value = departmentId
    this.departmentTarget.disabled = true
    this.departmentHiddenTarget.value = departmentId
    this.departmentHiddenTarget.disabled = false

    // The department select starts with no options when there is no branch,
    // so asking the server for the derived options with the right one selected
    // is what makes the visible field populate.
    if (event && previousDepartmentId !== departmentId) {
      const scope = this.departmentTarget.closest('[data-controller~="dependent-select"]')
      scope?.setAttribute("data-dependent-select-extra-param-value", `employee_id=${this.ownerTarget.value}`)

      const url = new URL(this.departmentUrlValue, window.location.origin)
      url.searchParams.set("branch_id", branchId)
      url.searchParams.set("frame_id", "department_options_frame")
      url.searchParams.set("target_model", "device")
      url.searchParams.set("selected_department_id", departmentId)
      url.searchParams.set("locked", "true")
      document.getElementById("department_options_frame").src = url.toString()
    }
  }
}
