class Device < ApplicationRecord
  has_paper_trail ignore: [ :updated_at, :created_at ]

  include PgSearch::Model

  before_validation :normalize_mac_address
  before_destroy :release_ip_addresses

  # Search by Name, Serial, or Tag.
  multisearchable against: [ :name ]

  belongs_to :department, counter_cache: true
  belongs_to :employee, optional: true # Optional: New laptops might be in storage (no owner)

  # When a device is deleted/retired, the IP is automatically freed (set to null)
  has_many :ip_addresses, dependent: :nullify

  # Recon events are history: keep them, but detach the deleted device.
  has_many :network_events, dependent: :nullify

  accepts_nested_attributes_for :ip_addresses, allow_destroy: false, reject_if: :all_blank

  # Enable linking tasks to devices
  has_many :cards, as: :referenceable, dependent: :nullify

  # Delegations for convenience (e.g., calling @device.branch_name)
  delegate :branch, to: :department
  delegate :name, to: :department, prefix: true

  # Order by the last numeric group in the name, so HQ-ACCT-2-PC sorts before
  # HQ-ACCT-11-PC. The suffix (-PC, -LAPTOP, ...) is a tiebreaker.
  NATURAL_ORDER_SQL = <<~'SQL'.squish
    CASE WHEN name ~ '[0-9]'
      THEN lower(regexp_replace(name, '^(.*)([0-9]+)([^0-9]*)$', '\1'))
      ELSE lower(name)
    END,
    CASE WHEN name ~ '[0-9]'
      THEN regexp_replace(name, '^(.*)([0-9]+)([^0-9]*)$', '\2')::bigint
      ELSE 0
    END,
    lower(regexp_replace(name, '^(.*)([0-9]+)([^0-9]*)$', '\3')),
    lower(name)
  SQL

  scope :natural_order, -> { order(Arel.sql(NATURAL_ORDER_SQL)) }

  enum :device_type, { desktop: 0, all_in_one: 1, laptop: 2, printer: 3, server: 4, tablet: 5, biometrics_machine: 6, router: 7 }
  enum :status, { active: 0, in_storage: 1, in_repair: 2, retired: 3, lost: 4 }

  validates :mac_address, uniqueness: { case_sensitive: false }, allow_nil: true
  validates :name, presence: true, uniqueness: { case_sensitive: false }
  validates :device_type, presence: true
  validates :status, presence: true

  # Validation to ensure a device doesn't have an IP assigned if it's "Retired"
  validate :ip_released_if_retired

  # Estate subnet-combination policy (one series per device, exclusive
  # pairs). Runs on the incoming link set so the form, API, console and
  # seeds all obey the same rules.
  validate :ip_subnet_combination_valid

  def ip_subnet_combination_valid
    DeviceSubnetPolicy.violations(ip_address_ids, exempt: infrastructure?).each do |message|
      errors.add(:ip_addresses, message)
    end
  end

  def self.ransackable_attributes(auth_object = nil)
    %w[ name mac_address device_type critical status location created_at updated_at ]
  end

  def self.ransackable_associations(auth_object = nil)
    %w[department employee ip_addresses cards]
  end

  private

  def ip_released_if_retired
    if retired? && ip_addresses.present?
      errors.add(:status, "cannot be Retired while holding an IP Address. Release the IP first.")
    end
  end

  def normalize_mac_address
    self.mac_address = nil if mac_address.blank?
    self.mac_address = mac_address.downcase.gsub("-", ":") if mac_address.present?
  end

  def release_ip_addresses
    IpAddress.release_for(self)
  end
end
