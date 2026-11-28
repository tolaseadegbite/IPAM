require "test_helper"

class DepartmentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:lazaro_nixon)
  end

  test "should show department" do
    get department_url(departments(:one))
    assert_response :success
  end

  test "select_options answers frame requests with turbo stream" do
    get select_options_departments_url(branch_id: branches(:one).id),
        headers: { "Turbo-Frame" => "department_options_frame" }
    assert_response :success
    assert_match(/turbo-stream action="update" target="department_options_frame"/, response.body)
  end

  test "select_options renders bare partial without frame" do
    get select_options_departments_url(branch_id: branches(:one).id)
    assert_response :success
    assert_no_match(/turbo-stream/, response.body)
  end

  test "inline create refreshes asset dropdowns with the new department selected" do
    assert_difference "Department.count", 1 do
      post departments_url(format: :turbo_stream),
        params: { inline: "device", department: { name: "Inline Dept Probe", branch_id: branches(:one).id } },
        headers: { "Turbo-Frame" => "modal" }
    end

    assert_response :success
    assert_match(/turbo-stream action="replace" target="department_options_frame"/, response.body)
    assert_match(/Inline Dept Probe<\/option>/, response.body)
    assert_match(/selected="selected" value="#{branches(:one).id}"/, response.body)
  end

  test "select_options can select and lock a department for owner-driven assignment" do
    department = departments(:two)
    department.update!(branch: branches(:one))

    get select_options_departments_url(
      branch_id: branches(:one).id,
      selected_department_id: department.id,
      locked: "true",
      target_model: "device"
    ), headers: { "Turbo-Frame" => "department_options_frame" }

    assert_response :success
    assert_match(/selected="selected" value="#{department.id}"/, response.body)
    assert_match(/<select[^>]*disabled="disabled"[^>]*>/, response.body)
  end
end
