class Assignment < ApplicationRecord
  belongs_to :user
  belongs_to :card

  validates :user_id, uniqueness: { scope: :card_id }

  after_create :record_assigned_activity
  after_destroy :record_unassigned_activity

  private

  # Insert directly: CardActivity is append-only (readonly once persisted),
  # and creating it through card.activities during the card's autosave pass
  # makes Rails try to save the new activity a second time.
  def log_assignment_activity(action)
    CardActivity.insert!({
      card_id: card_id,
      user_id: Current.user&.id,
      action: CardActivity.actions.fetch(action),
      metadata: { task_title: card.title, assignee_name: user.username, assignee_id: user.id },
      created_at: Time.current,
      updated_at: Time.current
    })
  end

  def record_assigned_activity
    log_assignment_activity(:assigned)
  end

  def record_unassigned_activity
    # Card teardown nullifies nothing here (assignments use delete_all on
    # the card side); guard direct destroys against a vanished card.
    return if card.nil? || card.destroyed?

    log_assignment_activity(:unassigned)
  end
end
