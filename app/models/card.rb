class Card < ApplicationRecord
  has_paper_trail

  belongs_to :list, touch: true

  # Polymorphic link to Device or IpAddress
  belongs_to :referenceable, polymorphic: true, optional: true

  has_many :assignments, dependent: :delete_all # Join rows only: no callbacks, so card teardown records no phantom unassign events
  has_many :users, through: :assignments

  has_many :card_participations, dependent: :destroy
  has_many :participants, through: :card_participations, source: :user

  has_many :activities, class_name: "CardActivity", dependent: :delete_all

  # This card's position within the List
  acts_as_list scope: :list

  enum :priority, { low: 0, medium: 1, high: 2 }, default: :low, suffix: true

  validates :title, presence: true
  validates :progress_count, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :target_count, numericality: { greater_than: 0, only_integer: true }, allow_nil: true
  validate :progress_within_target

  # A Done column is a resolved state, but the explicit completion toggle
  # does not move a card between columns.
  before_validation :sync_completion_with_list

  after_create :record_created_activity
  after_update :record_update_activities

  scope :open, -> { where(completed_at: nil) }
  scope :done, -> { where.not(completed_at: nil) }
  scope :overdue, -> { open.where("due_at < ?", Time.current) }
  scope :due_today, -> { open.where(due_at: Time.current.beginning_of_day..Time.current.end_of_day) }
  scope :mine, ->(user) { user ? joins(:assignments).where(assignments: { user_id: user.id }) : none }

  # Whitelist attributes for searching
  def self.ransackable_attributes(auth_object = nil)
    %w[title description priority created_at due_at completed_at]
  end

  # Whitelist associations for searching
  # 'users' allows searching by assignee
  # 'referenceable' allows searching the linked Device/IP
  def self.ransackable_associations(auth_object = nil)
    %w[users list referenceable]
  end

  def completed? = completed_at.present?
  def goal? = target_count.present?
  def overdue? = !completed? && due_at.present? && due_at < Time.current
  def participated?(user) = card_participations.exists?(user_id: user&.id)

  # Unassigned cards are team-wide: only an admin may resolve them.
  def completable_by?(user)
    return false if user.nil?

    user.admin? || users.exists?(id: user.id)
  end

  private

  # Whoever triggered this save (nil outside requests: console, seeds,
  # scanner) is recorded as System at read time.
  def activity_actor
    Current.user
  end

  def progress_within_target
    return unless target_count.present? && progress_count > target_count

    errors.add(:progress_count, "can't exceed the target")
  end

  def sync_completion_with_list
    done = list&.name.to_s.downcase == "done"
    if done
      self.completed_at ||= Time.current
    elsif will_save_change_to_list_id?
      self.completed_at = nil
    end
  end

  # Insert directly: CardActivity is append-only (readonly once persisted),
  # and instantiating it here would populate the association target and get
  # re-saved by Rails' autosave callback during the same create/update.
  def log_activity(action, metadata)
    CardActivity.insert!({
      card_id: id,
      user_id: activity_actor&.id,
      action: CardActivity.actions.fetch(action),
      metadata: metadata,
      created_at: Time.current,
      updated_at: Time.current
    })
  end

  def record_created_activity
    log_activity(:created, {
      task_title: title,
      priority: priority,
      list: list.name,
      asset: referenceable_label
    }.compact)
  end

  # One row per meaningful change. Pure position reshuffles (acts_as_list
  # shifting siblings) intentionally record nothing.
  def record_update_activities
    if saved_change_to_list_id?
      from = List.find_by(id: list_id_before_last_save)&.name
      log_activity(:moved, { task_title: title, from_list: from, to_list: list.name }.compact)
    end

    if saved_change_to_completed_at?
      log_activity(completed? ? :completed : :reopened, { task_title: title })
    end

    if saved_change_to_due_at?
      from, to = saved_change_to_due_at
      log_activity(:due_changed, { task_title: title, from: from&.to_s, to: to&.to_s }.compact)
    end

    if saved_change_to_priority?
      from, _to = saved_change_to_priority
      from_name = Card.priorities.key(from)&.humanize || from.to_s.humanize
      log_activity(:reprioritized, { task_title: title, from: from_name, to: priority.humanize })
    end

    %w[title description notes].each do |field|
      next unless saved_change_to_attribute?(field)

      from, to = saved_change_to_attribute(field)
      log_activity(:edited, { task_title: title, field: field.humanize, from: from.to_s.truncate(120), to: to.to_s.truncate(120) })
    end

    if saved_change_to_target_count? || saved_change_to_progress_count?
      log_activity(:progress_logged, { task_title: title, progress: progress_count, target: target_count }.compact)
    end

    if saved_change_to_referenceable_type? || saved_change_to_referenceable_id?
      log_activity(:linked, { task_title: title, asset: referenceable_label }.compact)
    end
  end

  def referenceable_label
    return nil unless referenceable

    referenceable.respond_to?(:name) ? referenceable.name : referenceable.address.to_s
  end
end
