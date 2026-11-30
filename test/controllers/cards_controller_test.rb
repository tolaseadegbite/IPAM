require "test_helper"

class CardsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:lazaro_nixon)
    @board = boards(:one)
  end

  test "select_assets answers frame requests with turbo stream" do
    get select_assets_cards_url(asset_type: "Device"),
        headers: { "Turbo-Frame" => "asset_options_frame" }
    assert_response :success
    assert_match(/turbo-stream action="update" target="asset_options_frame"/, response.body)
  end

  test "should move card between lists" do
    card = cards(:one)
    target = @board.lists.create!(name: "Target")

    patch move_card_url(card), params: { list_id: target.id, position: 1 }
    assert_response :success

    assert_equal target.id, card.reload.list_id
    assert_equal 1, card.position
  end

  test "should reject move to nonexistent list" do
    card = cards(:one)
    list_id = card.list_id

    patch move_card_url(card), params: { list_id: -1, position: 1 }
    assert_response :unprocessable_entity

    assert_equal list_id, card.reload.list_id
  end

  test "should show task history on edit" do
    card = cards(:one)
    card.update!(title: "Renamed for history")

    get edit_card_url(card)
    assert_response :success
    assert_select "h3", text: "Task History"
    assert_includes response.body, "edited title"
  end

  test "should reject duplicate assignees on update" do
    card = cards(:one)
    user_id = users(:lazaro_nixon).id

    patch card_url(card), params: { card: { title: card.title, user_ids: [ user_id, user_id ] } }
    assert_response :unprocessable_entity
  end

  test "should include non-active devices in asset picker" do
    device = devices(:one)
    device.update!(status: :retired, ip_addresses: [])

    get select_assets_cards_url(asset_type: "Device")
    assert_response :success
    assert_includes response.body, device.name
  end

  def member
    @member ||= User.create!(username: "crew_member", email: "crew_member@example.com",
      password: "Secret1*3*5*", verified: true)
  end

  def done_list
    @done_list ||= @board.lists.find_or_create_by!(name: "Done")
  end

  test "admin toggles completion" do
    card = cards(:one)
    done_list

    patch toggle_complete_card_url(card), as: :turbo_stream

    assert_response :success
    assert_equal done_list, card.reload.list
    assert_predicate card, :completed?
  end

  test "non-assignee cannot complete and assignee can" do
    card = cards(:one)
    done_list
    sign_in_as(member)

    patch toggle_complete_card_url(card), as: :turbo_stream
    assert_redirected_to board_path(@board)
    assert_not card.reload.completed?

    card.users << member
    patch toggle_complete_card_url(card), as: :turbo_stream
    assert_response :success
    assert_equal done_list, card.reload.list
    assert_predicate card, :completed?
  end

  test "completion stream removes the card from its old column and appends to Done" do
    card = cards(:one)
    old_list_id = card.list_id
    done_list

    patch toggle_complete_card_url(card), as: :turbo_stream,
      headers: { "Turbo-Frame" => "board_results" }

    assert_response :success
    assert_match(/turbo-stream action="remove" target="card_#{card.id}"/, response.body)
    assert_match(/turbo-stream action="append" target="cards_list_#{done_list.id}"/, response.body)
    assert_equal done_list.id, card.reload.list_id
    assert_not_equal old_list_id, card.list_id
  end

  test "list view completion replaces the card instead of moving columns" do
    card = cards(:one)
    done_list

    patch toggle_complete_card_url(card, view: "list", status: "all"), as: :turbo_stream,
      headers: { "Turbo-Frame" => "cards_list" }

    assert_response :success
    assert_match(/turbo-stream action="replace" target="card_#{card.id}"/, response.body)
    assert_no_match(/turbo-stream action="append"/, response.body)
    assert_equal done_list, card.reload.list
  end

  test "completion without a Done column reports an alert" do
    @board.lists.where("lower(name) = ?", "done").destroy_all
    card = cards(:one)

    patch toggle_complete_card_url(card), as: :turbo_stream,
      headers: { "Turbo-Frame" => "board_results" }

    assert_response :success
    assert_match(/Add a Done column/, response.body)
    assert_not card.reload.completed?
  end

  test "only admin may delete a task" do
    card = cards(:one)
    sign_in_as(member)

    assert_no_difference "Card.count" do
      delete card_url(card)
    end
    assert_redirected_to board_path(@board)
  end

  test "goal progress steps are clamped" do
    card = @board.lists.first.cards.create!(title: "Goal", target_count: 2)

    patch step_progress_card_url(card, delta: 5), as: :turbo_stream
    assert_equal 1, card.reload.progress_count

    patch step_progress_card_url(card, delta: 5), as: :turbo_stream
    assert_equal 2, card.reload.progress_count

    patch step_progress_card_url(card, delta: -5), as: :turbo_stream
    assert_equal 1, card.reload.progress_count
  end

  test "participation can be logged and removed by any user" do
    card = cards(:one)

    assert_difference "CardParticipation.count", 1 do
      patch participate_card_url(card), as: :turbo_stream
    end
    assert_response :success

    assert_difference "CardParticipation.count", -1 do
      patch participate_card_url(card), as: :turbo_stream
    end
    assert_response :success
  end

  test "board filters narrow the visible tasks" do
    completed = cards(:one)
    completed.update!(completed_at: Time.current)
    open = @board.lists.first.cards.create!(title: "Late Task", due_at: 2.days.ago)

    get board_url(@board, status: "done")
    assert_response :success
    assert_select "#lists-container", text: /#{Regexp.escape(completed.title)}/, count: 1
    assert_select "#lists-container", text: /#{Regexp.escape(open.title)}/, count: 0

    get board_url(@board, filter: "overdue")
    assert_response :success
    assert_select "#lists-container", text: /#{Regexp.escape(open.title)}/, count: 1
    assert_select "#lists-container", text: /#{Regexp.escape(completed.title)}/, count: 0
  end

  test "flat list view renders the board tasks" do
    card = cards(:one)

    get board_cards_url(@board)

    assert_response :success
    assert_includes response.body, card.title
  end

  test "new task from a column locks board and status" do
    list = @board.lists.first

    get new_card_url(list_id: list.id), headers: { "Turbo-Frame" => "modal" }

    assert_response :success
    assert_select "input[type=hidden][name='card[list_id]'][value='#{list.id}']", count: 1
    assert_select "select[name='board_id']", count: 0
  end

  test "creates a task with assignees and due date" do
    assert_difference "Card.count", 1 do
      post cards_url, params: {
        card: {
          title: "Assigned Probe", list_id: @board.lists.first.id,
          due_at: "2026-12-04 12:00", target_count: "",
          user_ids: [ "", users(:lazaro_nixon).id.to_s ]
        }
      }
    end

    assert_redirected_to board_path(@board)
    card = Card.find_by!(title: "Assigned Probe")
    assert_predicate card, :persisted?
    assert_equal 1, card.users.count
    assert card.activities.exists?(action: :created)
    assert card.activities.exists?(action: :assigned)
  end

  test "global new task keeps board and status selectors" do
    get new_card_url, headers: { "Turbo-Frame" => "modal" }

    assert_response :success
    assert_select "select[name='board_id']", count: 1
  end
end
