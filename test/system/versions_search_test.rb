require "application_system_test_case"

class VersionsSearchTest < ApplicationSystemTestCase
  setup do
    @user = users(:lazaro_nixon)

    visit sign_in_path
    fill_in "Username", with: @user.username
    fill_in "Password", with: "Secret1*3*5*"
    click_on "Sign in"
    assert_text "Needs attention"
  end

  test "search updates results in place without closing the filter panel" do
    PaperTrail::Version.create!(
      item_type: "Device", item_id: devices(:one).id,
      event: "update", whodunnit: @user.id.to_s
    )

    visit versions_url
    click_on "Search & Filter"
    assert_selector "[data-search-filter-target='filters']:not(.hidden)"

    fill_in "Actor", with: @user.username

    assert_selector "#versions_table", text: "1 version"
    assert_selector "[data-search-filter-target='filters']:not(.hidden)"
  end
end
