# frozen_string_literal: true

class Namespace < ApplicationRecord
  PERSONAL_NAMESPACE_ADMINISTRATOR_ROLE_NAME = 'Administrator'

  belongs_to :parent, polymorphic: true

  has_many :roles, class_name: 'NamespaceRole', inverse_of: :namespace

  has_many :namespace_members, inverse_of: :namespace
  has_many :users, through: :namespace_members, inverse_of: :namespaces

  has_many :projects, class_name: 'NamespaceProject', inverse_of: :namespace

  has_many :runtimes, inverse_of: :namespace

  # Files belong to projects; the namespace is only the quota anchor.
  has_many :storage_objects, through: :projects

  has_many :runtime_usage_daily_aggregates, class_name: 'RuntimeUsageDailyAggregate', inverse_of: :namespace
  has_many :ai_usage_daily_aggregates, class_name: 'AiUsageDailyAggregate', inverse_of: :namespace

  has_many :user_namespace_pins, inverse_of: :namespace
  has_many :user_project_pins, inverse_of: :namespace

  # Applied when a namespace has not set its own override (the columns are NULL).
  DEFAULT_MAX_FILE_SIZE_BYTES = 100.megabytes
  DEFAULT_STORAGE_QUOTA_BYTES = 1.gigabyte

  # Members holding the namespace_administrator ability, plus a personal namespace's owner, who
  # holds it implicitly (see NamespacePolicy). Instance administrators are not included.
  def administrator_users
    admin_member_ids = namespace_members
                       .joins(roles: :abilities)
                       .where(namespace_role_abilities: { ability: :namespace_administrator })
                       .select(:user_id)

    users = User.where(id: admin_member_ids)
    users = users.or(User.where(id: parent_id)) if user_type?
    users
  end

  def effective_max_file_size_bytes
    max_file_size_bytes || DEFAULT_MAX_FILE_SIZE_BYTES
  end

  def effective_storage_quota_bytes
    storage_quota_bytes || DEFAULT_STORAGE_QUOTA_BYTES
  end

  # Only committed objects count against the quota; pending uploads do not.
  def storage_used_bytes
    storage_objects.status_committed.sum(:byte_size)
  end

  def storage_available_bytes
    [effective_storage_quota_bytes - storage_used_bytes, 0].max
  end

  def organization_type?
    parent_type == Organization.name
  end

  def user_type?
    parent_type == User.name
  end

  def owner?
    user_type?
  end

  def member?(user)
    return false if user.nil?

    if namespace_members.loaded?
      namespace_members.any? { |member| member.user.id == user.id }
    else
      namespace_members.exists?(user: user)
    end
  end

  def personal_namespace_owner_member?(member)
    user_type? && member&.namespace_id == id && member.user_id == parent_id
  end

  def personal_namespace_owner_administrator_role?(role)
    return false unless user_type? && role&.namespace_id == id

    role.members.exists?(id: personal_namespace_owner_member&.id) &&
      role.abilities.exists?(ability: :namespace_administrator)
  end

  def ensure_personal_namespace_administrator!
    return unless user_type?

    role = roles.find_or_create_by!(name: PERSONAL_NAMESPACE_ADMINISTRATOR_ROLE_NAME)
    role.abilities.find_or_create_by!(ability: :namespace_administrator)

    member = namespace_members.find_or_create_by!(user_id: parent_id)
    member.member_roles.find_or_create_by!(role: role)
  end

  private

  def personal_namespace_owner_member
    namespace_members.find_by(user_id: parent_id)
  end
end

Namespace.prepend_extensions
