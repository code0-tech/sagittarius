# frozen_string_literal: true

class UpdateRuntimesForProjectJob < ApplicationJob
  # Already queued jobs can still contain a single project ID.
  def perform(project_ids)
    assignments = NamespaceProjectRuntimeAssignment.where(namespace_project_id: project_ids)
    Runtime.where(id: assignments.select(:runtime_id)).find_each do |runtime|
      FlowHandler.update_runtime(runtime)
    end
  end
end
