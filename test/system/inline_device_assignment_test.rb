require "application_system_test_case"

class InlineDeviceAssignmentTest < ApplicationSystemTestCase
  setup do
    @user = users(:lazaro_nixon)

    visit sign_in_path
    fill_in "Username", with: @user.username
    fill_in "Password", with: "Secret1*3*5*"
    click_on "Sign in"
    assert_text "Needs attention"
  end

  test "creates branch department and owner inline without leaving the device form" do
    visit new_device_url

    fill_in "Hostname", with: "Inline Asset Probe"

    find("#add_branch_link").click
    assert_selector "dialog[open]"
    fill_in "Name", with: "Inline Branch Probe"
    click_button "Create Branch"
    assert_no_selector "dialog[open]"
    assert_equal "Inline Branch Probe", find("#branch_id option:checked").text
    assert_equal "Inline Asset Probe", find_field("Hostname").value

    find("#add_department_link").click
    assert_selector "dialog[open]"
    fill_in "Department name", with: "Inline Dept Probe"
    click_button "Create Department"
    assert_no_selector "dialog[open]"
    assert_equal "Inline Dept Probe", find("#device_department_id option:checked").text
    assert_equal "Inline Asset Probe", find_field("Hostname").value

    find("#add_owner_link").click
    assert_selector "dialog[open]"
    fill_in "First name", with: "Inline"
    fill_in "Last name", with: "Owner"
    click_button "Create Employee"
    assert_no_selector "dialog[open]"
    assert_equal "Inline Owner", find("#device_employee_id option:checked").text
    assert_equal "Inline Asset Probe", find_field("Hostname").value

    click_button "Save Device"

    assert_text "Device registered."
    device = Device.find_by!(name: "Inline Asset Probe")
    assert_equal "Inline Dept Probe", device.department.name
    assert_equal "Inline Owner", device.employee.full_name
  end
end
