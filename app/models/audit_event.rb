# frozen_string_literal: true

class AuditEvent < ApplicationRecord
  include Code0::ZeroTrack::Database::Partitioning::PartitionedTable

  ACTION_TYPES = {
    user_registered: 1,
    user_logged_in: 2,
    organization_created: 3,
    application_setting_updated: 4,
    namespace_role_created: 5,
    namespace_member_invited: 6,
    namespace_member_roles_updated: 7,
    namespace_role_abilities_updated: 8,
    namespace_role_updated: 9,
    organization_updated: 10,
    namespace_member_deleted: 11,
    organization_deleted: 12,
    namespace_role_deleted: 13,
    license_created: 14, # EE-specific
    namespace_project_created: 15,
    license_deleted: 16, # EE-specific
    namespace_project_deleted: 17,
    namespace_project_updated: 18,
    runtime_created: 19,
    runtime_updated: 20,
    runtime_deleted: 21,
    runtime_token_rotated: 22,
    namespace_role_projects_updated: 23,
    mfa_enabled: 24,
    backup_codes_rotated: 25,
    user_updated: 26,
    user_identity_linked: 27,
    user_identity_unlinked: 28,
    attachment_updated: 29,
    project_runtimes_assigned: 30,
    flow_created: 31,
    flow_updated: 32,
    flow_deleted: 33,
    email_verification_sent: 34,
    email_verified: 35,
    password_reset_requested: 36,
    password_reset: 37,
    user_deleted: 38,
    user_created: 39,
    project_module_configurations_updated: 40,
    mfa_disabled: 41,
    user_namespace_pins_updated: 42,
    user_project_pins_updated: 43,
    guest_user_created: 44, # Cloud-specific
    guest_profile_completed: 45, # Cloud-specific
    user_custom_attribute_updated: 46, # Cloud-specific
    storage_object_created: 47,
    storage_object_deleted: 48,
    storage_object_updated: 49,
    storage_folder_created: 50,
    storage_folder_updated: 51,
    storage_folder_deleted: 52,
  }.with_indifferent_access

  # rubocop:disable-next Lint/StructNewOverride
  GLOBAL_TARGET = Struct.new(:id, :class).new(0, Struct.new(:name).new('global'))

  partition_by :created_at, strategy: :monthly

  self.table_name = 'p_audit_events'
  self.primary_key = %i[id created_at]

  enum :action_type, ACTION_TYPES, prefix: :action

  belongs_to :author, class_name: 'User', inverse_of: :authored_audit_events, optional: true

  validates :author_id, presence: true, on: :create
  validates :entity_id, presence: true
  validates :entity_type, presence: true
  validates :action_type, presence: true,
                          inclusion: {
                            in: ACTION_TYPES.keys.map(&:to_s),
                          }
  validate :validate_details
  validates :target_id, presence: true
  validates :target_type, presence: true

  def validate_details
    errors.add(:details, :blank) if details.nil?

    errors.add(:details, :invalid) unless details.is_a?(Hash)
  end
end
