# Let the owner choose: deriving a device's branch and department from its employee

A short engineering note about a small UX change that turned into a useful lesson in data modelling, Hotwire, and testing what users actually see.

## The starting point

In our Rails 8 network-inventory app, registering a device meant filling in a chain of fields:

```text
Branch → Department → Owner → hostname, type, MAC, interfaces…
```

The owner dropdown was populated **after** a department was chosen. That made sense if you thought of the device as the source of truth for location. But the organisation hierarchy already told a different story:

```mermaid
graph LR
  Branch --> Department --> Employee
  Department --> Device
  Employee -->|owns| Device
```

`Employee` belongs to a `Department`; `Department` belongs to a `Branch`. An employee already carries both answers. Asking the operator to re-enter them was redundant, and when the employee did not exist yet it meant leaving the device form, creating the employee elsewhere, and coming back — exactly the back-and-forth we had just removed with inline creation dialogs.

## What the data actually said

Before changing anything we measured the production-shaped development data:

- 45 devices had an owner.
- 107 devices were ownerless — store spares, shared machines, printers, biometrics.
- One device had an owner whose department differed from the device's department, though both were in the same branch.

The existing spreadsheet importer already constructed devices as `department: department, employee: resolve_employee(person, department, ...)`, so it enforced agreement by construction. The mismatch was legacy data, not a rule.

That last point mattered: any solution had to keep the manual path for ownerless devices and had to avoid silently rewriting the one legacy record.

## Options we considered

### 1. Delete `devices.department_id` and derive it from the employee

Rejected. Department is not just a display value. It carries counter caches, Ransack filters, branch pages, subnet scoping, and it is required for the 107 ownerless devices. Removing it would have been a large schema migration for a UI convenience.

### 2. Add a model-level validation

```ruby
validate :employee_belongs_to_department
```

Attractive because it would make the invariant true everywhere, but it would immediately block editing the one mismatched device. We deferred it pending an explicit decision about that record.

### 3. Derive in the UI, keep the manual path

Chosen. If an owner is selected, the employee is authoritative; if no owner is selected, the old branch → department flow stays exactly as it was.

We also decided that the department should be **locked** while an owner is selected. Changing department while keeping an owner is what produced the legacy mismatch in the first place. To change department, you clear the owner first.

## How it works

### The owner list

With no department selected, the owner dropdown lists all active employees, labelled like this:

```text
Engineer Ravi — Engr Ravi Office / Headquarters
```

Once a department is known, the list stays scoped to that department as before.

### The Stimulus controller

Each option carries `data-department-id` and `data-branch-id`. A small `owner-assignment` controller reads them on `change` and sets the branch filter, the department select, and a hidden `device[department_id]` field.

The hidden field is necessary: a disabled select is not submitted with the form.

Two details were easy to get wrong:

- On page load we skip derivation for persisted records, so an existing mismatch is not silently corrected. Derivation runs only when the operator actually changes the owner.
- When the dependent-select reloads the owner list for the new department, we pass `employee_id` along so the chosen owner stays selected.

### The Turbo Stream response

We deliberately did not build `<option>` elements in JavaScript. Instead the controller loads the department frame with:

```text
branch_id, selected_department_id, locked=true, target_model=device
```

`DepartmentsController#select_options` passes those to the existing `departments/_select_options` partial, which renders the correct option as selected and disables the select. The visible form and the submitted value cannot disagree.

## The modal bug we hit

The first implementation looked correct in code and failed on screen: the branch populated, the owner populated, but the department stayed blank.

Two separate causes:

1. The department select had no options yet when we set its value programmatically, so the assignment was ignored. The frame reload then rendered the prompt because it did not know the selected department id.
2. When the **Add new owner** dialog was open, both the dialog and the asset form behind it contained a frame with the id `department_options_frame`. Turbo Stream `update` targets the first match in document order — the background form — so the dialog's dependent select never updated.

The fixes were to send `selected_department_id` and `locked` from the server, and to give the inline dialog its own id, `modal_department_options_frame`, wired through `data-dependent-select-frame-id-value`.

## Testing

- Controller tests cover the new select-options params and the inline create streams.
- System tests cover the full flow: pick owner → branch and department derive → save device.
- A second system test opens the inline owner dialog, changes Branch, and asserts that the dialog updates while the form behind it does not.

One test initially passed for the wrong reason: it checked the hidden department field, which was correct, while the visible select was blank. We changed it to assert the **visible** value and disabled state. That is the check that caught the real bug.

Final run: 221 model/controller tests and 54 system tests, all green.

## Takeaways

- If an association already encodes the answer, make the UI consume it instead of asking again.
- Redundant columns are not always mistakes; they often serve unassigned records, filtering, and counters.
- Preserve the manual path for the case where the derived value does not exist.
- Be careful with DOM ids when two copy-on-write contexts (a page and a modal) share partials.
- Test what the user sees, not just what the form submits.
