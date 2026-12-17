# frozen_string_literal: true

class NamespaceProject < ApplicationRecord
  belongs_to :namespace, inverse_of: :projects
  belongs_to :primary_runtime, class_name: 'Runtime', optional: true

  has_many :runtime_assignments, class_name: 'NamespaceProjectRuntimeAssignment', inverse_of: :namespace_project
  has_many :runtimes, through: :runtime_assignments, inverse_of: :projects

  has_many :role_assignments, class_name: 'NamespaceRoleProjectAssignment',
                              inverse_of: :project
  has_many :assigned_roles, class_name: 'NamespaceRole', through: :role_assignments,
                            inverse_of: :assigned_projects,
                            source: :role
  has_many :flows, class_name: 'Flow', inverse_of: :project
  # No `dependent:` on purpose: projects are removed with a SQL delete (the FK cascades the rows), so
  # blobs are purged explicitly by Namespaces::Projects::DeleteService.
  has_many :storage_objects, inverse_of: :project
  has_many :storage_folders, inverse_of: :project
  has_many :runtime_usage_daily_aggregates, class_name: 'RuntimeUsageDailyAggregate', inverse_of: :project
  has_many :ai_usage_daily_aggregates, class_name: 'AiUsageDailyAggregate', inverse_of: :project

  has_many :user_project_pins, inverse_of: :project

  validates :slug, presence: true,
                   length: { minimum: 3, maximum: 50 },
                   allow_blank: false,
                   uniqueness: { case_sensitive: true },
                   format: { with: /\A[a-zA-Z0-9_-]+\z/ }

  validates :name, presence: true,
                   length: { minimum: 3, maximum: 50 },
                   allow_blank: false,
                   uniqueness: { case_sensitive: false, scope: :namespace_id }

  validates :description, length: { maximum: 500 }, exclusion: { in: [nil] }

  before_validation :strip_whitespace

  validates :primary_runtime, presence: true, if: -> { flows.any? }
  validate :validate_primary_runtime, if: :primary_runtime_changed?

  def validate_primary_runtime
    return if primary_runtime&.namespace.nil?
    return if primary_runtime.namespace == namespace

    errors.add(:primary_runtime, :invalid_namespace, message: 'must belong to the same namespace as the project')
  end

  private

  def strip_whitespace
    name&.strip!
    description&.strip!
  end
end
