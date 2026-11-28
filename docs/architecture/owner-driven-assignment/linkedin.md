We removed a field from a form without deleting a single column — and it changed how we think about derived data.

Our device registration form asked for Branch → Department → Owner. But an Employee already belongs to a Department, and a Department already belongs to a Branch. The operator was typing the same information twice.

The tempting move was to delete `device.department_id` and derive it from the owner. That would have broken 107 ownerless devices, counter caches, filters, and subnet scoping. So we took a smaller path:

• Pick an owner → branch and department fill themselves in.
• Pick no owner → the manual path stays exactly as it was.
• While an owner is selected, the department is locked, because that is how a legacy mismatch got in.

Two bugs taught us the most:

1. Setting a select's value before its options exist does nothing. The server now renders the selected option and the locked state into a Turbo Stream.
2. A modal and the page behind it both had a frame with the same DOM id, so the stream updated the wrong one. The dialog needed its own id.

The test that mattered checked the visible select, not the hidden field. The hidden field was right the whole time — the user was still looking at a blank box.

Small change, good reminder: the best architecture decision is often the one that trusts the relationship you already modelled.

#Rails #Hotwire #SoftwareArchitecture #UX #Engineering
