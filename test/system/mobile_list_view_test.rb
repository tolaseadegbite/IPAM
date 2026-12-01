require "application_system_test_case"

class MobileListViewTest < ApplicationSystemTestCase
  setup do
    @user = users(:lazaro_nixon)
    @board = boards(:one)

    visit sign_in_path
    fill_in "Username", with: @user.username
    fill_in "Password", with: "Secret1*3*5*"
    click_on "Sign in"
    assert_text "Needs attention"
  end

  teardown do
    page.current_window.resize_to(1400, 1400)
  end

  test "mobile screens always land in the list view" do
    page.current_window.resize_to(390, 844)

    visit board_path(@board)

    assert_current_path board_cards_path(@board)
    assert_no_link "Board view"
    assert_text "Search & Filter"
  end

  test "desktop keeps the board view and its toggle" do
    page.current_window.resize_to(1400, 1400)

    visit board_path(@board)

    assert_current_path board_path(@board)
    assert_link "List view"

    click_link "List view"

    assert_current_path board_cards_path(@board)
    assert_link "Board view"
  end

  test "mobile list keeps assignees and delete action" do
    page.current_window.resize_to(390, 844)
    card = cards(:one)

    visit board_cards_path(@board)

    within("#card_#{card.id}") do
      assert_text @user.username
      assert_selector "a[title='Delete']"
    end
  end
end
