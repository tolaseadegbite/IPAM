require "test_helper"

class CardTest < ActiveSupport::TestCase
  setup do
    @card = cards(:one)
    @board = boards(:one)
  end

  test "should record creation" do
    card = nil
    assert_difference "@board.cards.count", 1 do
      assert_difference "CardActivity.count", 1 do
        card = @board.lists.first.cards.create!(title: "Fresh task")
      end
    end

    activity = card.activities.recent.first
    assert_predicate activity, :created?
    assert_equal "Fresh task", activity.metadata["task_title"]
  end

  test "should record rename as edit" do
    assert_difference "@card.activities.count", 1 do
      @card.update!(title: "Renamed task")
    end

    activity = @card.activities.recent.first
    assert_predicate activity, :edited?
    assert_equal "Title", activity.metadata["field"]
  end

  test "should record column move with from and to names" do
    target = @board.lists.create!(name: "Target")

    assert_difference "@card.activities.count", 1 do
      @card.update!(list: target)
    end

    activity = @card.activities.recent.first
    assert_predicate activity, :moved?
    assert_equal lists(:one).name, activity.metadata["from_list"]
    assert_equal "Target", activity.metadata["to_list"]
  end

  test "should record reprioritize with humanized names" do
    @card.update!(priority: :high)

    activity = @card.activities.recent.first
    assert_predicate activity, :reprioritized?
    assert_equal "Medium", activity.metadata["from"]
    assert_equal "High", activity.metadata["to"]
  end

  test "should not record position-only touches" do
    assert_no_difference "@card.activities.count" do
      @card.touch
    end
  end

  test "should record assign and unassign with assignee snapshot" do
    user = User.create!(username: "crew_ops", email: "crew_ops@example.com",
      password: "Secret1*3*5*", verified: true)

    assert_difference "@card.activities.count", 1 do
      @card.users << user
    end
    assert_predicate @card.activities.recent.first, :assigned?
    assert_equal "crew_ops", @card.activities.recent.first.metadata["assignee_name"]

    assert_difference "@card.activities.count", 1 do
      @card.users.destroy(user)
    end
    assert_predicate @card.activities.recent.first, :unassigned?
  end

  test "moving into Done completes the card and logs it" do
    done = @board.lists.create!(name: "Done")

    assert_difference "@card.activities.count", 2 do
      @card.update!(list: done)
    end

    assert_predicate @card.reload, :completed?
    assert @card.activities.exists?(action: :completed)
  end

  test "moving out of Done reopens the card" do
    done = @board.lists.create!(name: "Done")
    @card.update!(list: done)

    @card.update!(list: lists(:one))

    assert_not @card.reload.completed?
    assert @card.activities.exists?(action: :reopened)
  end

  test "explicit completion does not move the card" do
    list_id = @card.list_id

    @card.update!(completed_at: Time.current)

    assert_equal list_id, @card.reload.list_id
    assert_predicate @card, :completed?
  end

  test "task scopes reflect completion and time" do
    open_card = cards(:one)
    done_card = cards(:two)
    done_card.update!(completed_at: Time.current)
    overdue = @board.lists.first.cards.create!(title: "Late", due_at: 2.days.ago)
    today = @board.lists.first.cards.create!(title: "Today", due_at: Time.current)
    mine = @board.lists.first.cards.create!(title: "Mine")
    mine.users << users(:lazaro_nixon)

    assert_includes Card.open, open_card
    assert_not_includes Card.open, done_card
    assert_includes Card.done, done_card
    assert_includes Card.overdue, overdue
    assert_includes Card.due_today, today
    assert_includes Card.mine(users(:lazaro_nixon)), mine
  end

  test "goal progress is validated and bounded by its target" do
    card = @board.lists.first.cards.create!(title: "Goal", target_count: 2)

    assert_equal 0, card.progress_count
    assert_not card.update(progress_count: -1)
    assert_not card.update(progress_count: 3)
    assert card.update(progress_count: 2)
  end

  test "completion permission follows assignment and admin role" do
    member = User.create!(username: "crew_member", email: "crew_member@example.com",
      password: "Secret1*3*5*", verified: true)
    admin = users(:lazaro_nixon)

    assert @card.completable_by?(admin)
    assert_not @card.completable_by?(member)

    @card.users << member
    assert @card.completable_by?(member)
  end

  test "destroying a card removes its activities" do
    @card.activities.create!(action: :edited, metadata: { task_title: @card.title })

    assert_difference "CardActivity.count", -1 do
      @card.destroy
    end
  end

  test "participation is unique per user and queryable" do
    member = User.create!(username: "crew_participant", email: "crew_participant@example.com",
      password: "Secret1*3*5*", verified: true)

    @card.card_participations.create!(user: member)
    assert @card.participated?(member)

    duplicate = @card.card_participations.build(user: member)
    assert_not duplicate.valid?
  end
end
