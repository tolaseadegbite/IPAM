require "test_helper"

class EmployeesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:lazaro_nixon)
  end

  test "should show employee" do
    get employee_url(employees(:one))
    assert_response :success
  end

  test "select_options answers frame requests with turbo stream" do
    get select_options_employees_url(department_id: departments(:one).id),
        headers: { "Turbo-Frame" => "employee_options_frame" }
    assert_response :success
    assert_match(/turbo-stream action="update" target="employee_options_frame"/, response.body)
  end

  test "inline create refreshes asset dropdowns with the new owner selected" do
    assert_difference "Employee.count", 1 do
      post employees_url(format: :turbo_stream),
        params: {
          inline: "device",
          employee: {
            first_name: "Inline", last_name: "Owner",
            department_id: departments(:one).id, status: "active"
          }
        },
        headers: { "Turbo-Frame" => "modal" }
    end

    assert_response :success
    assert_match(/turbo-stream action="replace" target="employee_options_frame"/, response.body)
    assert_match(/Inline Owner<\/option>/, response.body)
    assert_match(/turbo-stream action="replace" target="add_owner_link"/, response.body)
  end

  test "inline create with invalid data re-renders the dialog" do
    post employees_url(format: :turbo_stream),
      params: {
        inline: "device",
        employee: { first_name: "", last_name: "", department_id: departments(:one).id }
      },
      headers: { "Turbo-Frame" => "modal" }

    assert_response :unprocessable_entity
  end

  test "select_options without a department lists active employees with hierarchy" do
    employee = employees(:two)
    employee.update!(status: :active)

    get select_options_employees_url, headers: { "Turbo-Frame" => "employee_options_frame" }

    assert_response :success
    assert_match(/turbo-stream action="update" target="employee_options_frame"/, response.body)
    assert_match(/#{Regexp.escape(employee.full_name)}/, response.body)
    assert_match(/data-department-id="#{employee.department_id}"/, response.body)
  end
end
