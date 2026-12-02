require "test_helper"

class DashboardsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:lazaro_nixon)
  end

  test "assigned events have a chart colour and legend entry" do
    assert_equal "--chart-assigned", DashboardData::TREND_COLORS["assigned"]

    get dashboard_url

    assert_response :success
    assert_includes response.body, "Assigned"
    assert_includes response.body, "Critical"
    assert_includes response.body, "High"
    assert_includes response.body, "Medium"
  end
end
