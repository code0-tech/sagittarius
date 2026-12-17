# frozen_string_literal: true

class UpdateRuntimeCompatibilityJob < ApplicationJob
  def perform(conditions)
    assignments = NamespaceProjectRuntimeAssignment.where(conditions).includes(
      :runtime, namespace_project: :primary_runtime
    )

    project_ids = assignments.map do |assignment|
      res = Runtimes::CheckRuntimeCompatibilityService.new(assignment.runtime, assignment.namespace_project).execute

      assignment.compatible = res.success?
      assignment.save!

      assignment.namespace_project_id
    end

    # A refresh replaces the entire runtime catalog. Finish checking the batch
    # before scheduling a single refresh for each affected runtime.
    UpdateRuntimesForProjectJob.perform_later(project_ids.uniq) if project_ids.any?
  end
end
