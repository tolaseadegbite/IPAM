require "application_system_test_case"

class OwnerDrivenAssignmentTest < ApplicationSystemTestCase
  setup do
    @user = users(:lazaro_nixon)
    @employee = Employee.create!(
      first_name: "Owner", last_name: "Probe",
      department: departments(:one), status: :active
    )

    visit sign_in_path
    fill_in "Username", with: @user.username
    fill_in "Password", with: "Secret1*3*5*"
    click_on "Sign in"
    assert_text "Needs attention"
  end

  test "picking an owner derives branch and department" do
    visit new_device_url

    assert_selector "#device_employee_id option", text: @employee.full_name

    find("#device_employee_id").select("#{@employee.full_name} — #{@employee.department.name} / #{@employee.department.branch.name}")

    assert_equal @employee.department.branch_id.to_s, find("#branch_id").value
    assert_equal @employee.department_id.to_s, find("#device_department_id").value
    assert find("#device_department_id").disabled?
    assert_equal @employee.department_id.to_s, find("#device_department_id_locked", visible: :all).value

    fill_in "Hostname", with: "Owner Driven Probe"
    click_button "Save Device"

    assert_text "Device registered."
    device = Device.find_by!(name: "Owner Driven Probe")
    assert_equal @employee.department, device.department
    assert_equal @employee, device.employee
  end

  test "inline owner dialog has its own working branch and department selects" do
    visit new_device_url

    find("#add_owner_link").click
    assert_selector "dialog[open]"

    within("dialog[open]") do
      select branches(:two).name, from: "branch_id"
      assert_selector "select[name='employee[department_id]'] option", text: departments(:two).name
    end

    # The asset form behind the dialog must not be affected.
    assert_no_selector "#department_options_frame option", text: departments(:two).name
  end
end
