# frozen_string_literal: true

class FlowValidationJob < ApplicationJob
  # The worker must read the new parameters, even with an in-process queue.
  self.enqueue_after_transaction_commit = true

  def perform(flow_id)
    flow = Flow.find_by(id: flow_id)
    return if flow.nil?

    Namespaces::Projects::Flows::ValidationService.new(flow).execute
  end
end
