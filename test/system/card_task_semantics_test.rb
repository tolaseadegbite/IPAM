require "application_system_test_case"

class CardTaskSemanticsTest < ApplicationSystemTestCase
  setup do
    @user = users(:lazaro_nixon)
    @board = boards(:one)
    @done = @board.lists.find_or_create_by!(name: "Done")
    @open_list = @board.lists.where.not(id: @done.id).order(:position).first

    visit sign_in_path
    fill_in "Username", with: @user.username
    fill_in "Password", with: "Secret1*3*5*"
    click_on "Sign in"
    assert_text "Needs attention"
  end

  test "completing a task moves it to Done and reopening moves it back" do
    card = cards(:one)

    visit board_path(@board)

    within("#card_#{card.id}") do
      find("button[title='Mark complete']").click
    end

    assert_text "Task completed"
    assert_selector "#list_#{@done.id} #card_#{card.id}"
    assert_equal @done, card.reload.list
    assert_predicate card, :completed?

    within("#card_#{card.id}") do
      find("button[title='Reopen']").click
    end

    assert_text "Task reopened"
    assert_selector "#list_#{@open_list.id} #card_#{card.id}"
    assert_equal @open_list, card.reload.list
    assert_not card.completed?
  end

  test "completing a card removes the empty-state from the Done column" do
    card = cards(:one)

    visit board_path(@board)

    within("#cards_list_#{@done.id}") { assert_text "No matching tasks" }
    within("#card_#{card.id}") { find("button[title='Mark complete']").click }

    within("#cards_list_#{@done.id}") do
      assert_no_text "No matching tasks"
      assert_selector "#card_#{card.id}"
    end
  end

  test "two consecutive card drags both persist" do
    card = cards(:one)
    progress = @board.lists.find_or_create_by!(name: "In Progress")
    done_card = @done.cards.create!(title: "Existing Done")
    progress_card = progress.cards.create!(title: "Existing Progress")

    visit board_path(@board)

    find("#card_#{card.id} [data-kanban-handle]").drag_to(find("#card_#{done_card.id}"))
    assert_selector "#cards_list_#{@done.id} #card_#{card.id}"
    assert_no_selector "html[data-kanban-moving='true']"

    find("#card_#{card.id} [data-kanban-handle]").drag_to(find("#card_#{progress_card.id}"))
    assert_selector "#cards_list_#{progress.id} #card_#{card.id}"

    assert_equal progress, card.reload.list
  end

  test "list view completion keeps the card visible with a reopen action" do
    card = cards(:one)

    visit board_cards_path(@board)
    within("#card_#{card.id}") { find("button[title='Mark complete']").click }

    assert_text "Task completed"
    assert_selector "#card_#{card.id}", text: card.title
    assert_selector "#card_#{card.id} button[title='Reopen']"
  end

  test "list view Open filter removes completed cards until reload" do
    card = cards(:one)

    visit board_cards_path(@board, status: "open")
    assert_selector "#card_#{card.id}"

    within("#card_#{card.id}") { find("button[title='Mark complete']").click }

    assert_no_selector "#card_#{card.id}"
    visit board_cards_path(@board, status: "open")
    assert_no_selector "#card_#{card.id}"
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

  test "due date picker opens inside the task dialog" do
    visit new_card_path(list_id: @board.lists.first.id)

    within("dialog[open]") do
      find("input[name='card[due_at]']").click
      assert_selector ".flatpickr-calendar.open"
      find(".flatpickr-calendar.open .flatpickr-day:not(.prevMonthDay):not(.nextMonthDay)", match: :first).click
      assert_not_equal "", find("input[name='card[due_at]']").value
    end
  end

  test "new task from a column locks board and status" do
    list = @board.lists.first

    visit new_card_path(list_id: list.id)

    within("dialog[open]") do
      assert_text list.board.name
      assert_text list.name
      assert_no_selector "select[name='board_id']"
      assert_selector "input[type=hidden][name='card[list_id]']", visible: :all
      fill_in "Task Title", with: "Locked Task"
      click_on "Save Task"
    end

    assert_text "Task created successfully."
    assert_equal list, Card.find_by!(title: "Locked Task").list
  end

  test "list view header opens the task dialog" do
    visit board_cards_path(@board)

    click_on "New task"

    assert_selector "dialog[open]"
    assert_text "New Task"
  end
end
