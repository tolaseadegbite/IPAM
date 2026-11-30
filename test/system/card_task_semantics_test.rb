require "application_system_test_case"

class CardTaskSemanticsTest < ApplicationSystemTestCase
  setup do
    @user = users(:lazaro_nixon)
    @board = boards(:one)

    visit sign_in_path
    fill_in "Username", with: @user.username
    fill_in "Password", with: "Secret1*3*5*"
    click_on "Sign in"
    assert_text "Needs attention"
  end

  test "completing a task in place" do
    card = cards(:one)

    visit board_path(@board)

    within("#card_#{card.id}") do
      find("button[title='Mark complete']").click
    end

    assert_text "Task completed"
    assert_predicate card.reload, :completed?
    assert_selector "#card_#{card.id} button[title='Reopen']"
  end

  test "logging goal progress from the board" do
    card = @board.lists.first.cards.create!(title: "Goal Task", target_count: 2)

    visit board_path(@board)

    within("#card_#{card.id}") do
      find("button[title='Log progress']").click
    end

    assert_text "Progress updated"
    assert_equal 1, card.reload.progress_count
  end

  test "logging participation from the board" do
    card = cards(:one)

    visit board_path(@board)

    within("#card_#{card.id}") do
      click_on "I participated"
    end

    assert_text "Participation logged"
    assert card.reload.participated?(@user)
  end

  test "flat list view shows the same tasks" do
    card = cards(:one)

    visit board_cards_path(@board)

    assert_selector "#card_#{card.id}", text: card.title
  end
end
