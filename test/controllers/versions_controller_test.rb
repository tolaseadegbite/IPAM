require "test_helper"

class VersionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:lazaro_nixon)
  end

  test "should get index" do
    get versions_url
    assert_response :success
  end

  test "filters versions by username using string actor ids" do
    user = User.create!(
      username: "filter_actor_#{SecureRandom.hex(3)}",
      email: "filter_actor_#{SecureRandom.hex(3)}@example.com",
      password: "Secret1*3*5*", verified: true
    )
    PaperTrail::Version.create!(
      item_type: "Device", item_id: devices(:one).id,
      event: "update", whodunnit: user.id.to_s
    )

    get versions_url(username: user.username)

    assert_response :success
    assert_includes response.body, "Global Audit Log (1)"
  end
end
