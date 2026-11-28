class EmployeesController < ApplicationController
  include InlineAssignmentStream

  before_action :set_employee, only: %i[ edit update destroy ]

  def index
    records = Employee.includes(department: :branch).order(:first_name, :last_name)
    @search = records.ransack(params[:q])
    @pagy, @employees = pagy(@search.result)
  end

  def show
    @employee = Employee.includes(:department, devices: :ip_addresses).find(params[:id])
  end

  def new
    @employee = Employee.new
    @employee.department_id = params[:department_id] if params[:department_id].present?
  end

  def edit
  end

  def create
    @employee = Employee.new(employee_params)

    if @employee.save
      respond_to do |format|
        format.html { redirect_to employees_path, notice: "Employee created successfully." }
        format.turbo_stream do
          if params[:inline] == "device" && request.headers["Turbo-Frame"].present?
            render_inline_assignment_stream(
              branch: @employee.department.branch,
              department: @employee.department,
              employee: @employee,
              notice: "Employee created successfully."
            )
          elsif request.headers["Turbo-Frame"].present?
            render turbo_stream: [
              turbo_stream.prepend("employees-list", partial: "employees/employee", locals: { employee: @employee }),

              turbo_stream.prepend(helpers.dom_id(@employee.department, :employees), partial: "departments/employee_show_card", locals: { employee: @employee }),

              turbo_stream.remove("no_employees_message"),

              turbo_stream.update("new_employee", ""),
              turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: "Employee created successfully." })
            ]
          else
            redirect_to employees_path, notice: "Employee created successfully.", status: :see_other
          end
        end
      end
    else
      render :new, status: :unprocessable_entity, formats: :html
    end
  end

  def update
    if @employee.update(employee_params)
      respond_to do |format|
        format.html { redirect_to employees_path, notice: "Employee updated successfully." }
        format.turbo_stream do
          if request.headers["Turbo-Frame"].present?
            render turbo_stream: [
              turbo_stream.replace(@employee, partial: "employees/employee", locals: { employee: @employee }),
              turbo_stream.update(("name"), partial: "employees/name"),
              turbo_stream.update(("profile"), partial: "employees/profile"),
              turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: "Employee updated successfully." })
            ]
          else
            redirect_to employees_path, notice: "Employee updated successfully.", status: :see_other
          end
        end
      end
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    # Constraint check handled by model (restrict_with_error)
    if @employee.destroy
      respond_to do |format|
        format.html { redirect_to employees_path, notice: "Employee deleted." }
        format.turbo_stream do
          render turbo_stream: [
            turbo_stream.remove(@employee),
            turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: "Employee deleted." })
          ]
        end
      end
    else
      # If deletion fails (e.g., has departments), show error
      respond_to do |format|
        format.html { redirect_to employees_path, alert: @employee.errors.full_messages.to_sentence }
        format.turbo_stream do
          render turbo_stream: turbo_stream.update("flash_messages", partial: "shared/flash", locals: { alert: @employee.errors.full_messages.to_sentence })
        end
      end
    end
  end

  def select_options
    base = Employee.includes(department: :branch).where(status: :active)
    @employees = params[:department_id].present? ? base.where(department_id: params[:department_id]) : base
    @employees = @employees.order(:first_name)
    locals = {
      employees: @employees,
      selected_employee_id: params[:employee_id],
      show_hierarchy: params[:department_id].blank?
    }

    if (frame_id = request.headers["Turbo-Frame"].presence)
      render turbo_stream: turbo_stream.update(frame_id, partial: "employees/select_options", locals: locals)
    else
      render partial: "employees/select_options", locals: locals
    end
  end

  private
    def set_employee
      @employee = Employee.find(params[:id])
    end

    def employee_params
      params.require(:employee).permit(:first_name, :last_name, :department_id, :status)
    end
end
