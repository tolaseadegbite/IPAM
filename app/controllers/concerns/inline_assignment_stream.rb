module InlineAssignmentStream
  extend ActiveSupport::Concern

  private

    # Re-render the Branch / Department / Owner selects on an asset form after
    # one of those records was created from inside the modal. The response is
    # plain Turbo Streams: the server renders the new <option selected>, so no
    # client-side DOM building is involved.
    def render_inline_assignment_stream(branch:, department: nil, employee: nil, notice:)
      employees = department ? Employee.where(department_id: department.id, status: :active) : Employee.none
      employees = employees.or(Employee.where(id: employee.id)) if employee

      render turbo_stream: [
        turbo_stream.replace(
          "branch_options_frame",
          partial: "branches/select_options",
          locals: { selected_branch_id: branch.id }
        ),
        turbo_stream.replace(
          "add_department_link",
          partial: "devices/inline_new_link",
          locals: {
            url: new_department_path(branch_id: branch.id, inline: "device"),
            id: "add_department_link",
            aria_label: "Add new department"
          }
        ),
        turbo_stream.replace(
          "add_owner_link",
          partial: "devices/inline_new_link",
          locals: {
            url: new_employee_path(department_id: department&.id, inline: "device"),
            id: "add_owner_link",
            aria_label: "Add new owner"
          }
        ),
        turbo_stream.replace(
          "department_options_frame",
          partial: "departments/select_options",
          locals: {
            departments: department ? Department.where(branch_id: branch.id).order(:name) : Department.none,
            selected_department_id: department&.id,
            target_model: "device",
            frame_id: "department_options_frame",
            prompt: "Select Branch to see Departments"
          }
        ),
        turbo_stream.replace(
          "employee_options_frame",
          partial: "employees/select_options",
          locals: {
            employees: employees.order(:first_name),
            selected_employee_id: employee&.id,
            prompt: "Unassigned"
          }
        ),
        turbo_stream.update(
          "flash_messages",
          partial: "shared/flash",
          locals: { notice: notice }
        )
      ]
    end
end
