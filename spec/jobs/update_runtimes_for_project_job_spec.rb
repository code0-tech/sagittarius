# frozen_string_literal: true

require 'rails_helper'

RSpec.describe UpdateRuntimesForProjectJob do
  include ActiveJob::TestHelper

  let(:flow) { create(:flow) }
  let(:runtimes) { create_list(:runtime, 2, namespace: flow.project.namespace) }
  let!(:other_runtime) { create(:runtime, namespace: flow.project.namespace) }

  before do
    runtimes.each do |runtime|
      create(:namespace_project_runtime_assignment, namespace_project: flow.project, runtime: runtime)
    end
  end

  it 'refreshes shared runtimes once across projects, including incompatible assignments' do
    second = create(:namespace_project, namespace: flow.project.namespace)
    create(:namespace_project_runtime_assignment, namespace_project: second, runtime: runtimes.first, compatible: false)
    create(:namespace_project_runtime_assignment, namespace_project: second, runtime: other_runtime, compatible: false)
    allow(FlowHandler).to receive(:update_runtime)

    perform_enqueued_jobs { described_class.perform_later([flow.project.id, second.id, second.id]) }

    (runtimes + [other_runtime]).each do |runtime|
      expect(FlowHandler).to have_received(:update_runtime).with(runtime).once
    end
  end

  it 'sends update to all relevant runtimes' do
    allow(FlowHandler).to receive(:update_runtime)

    perform_enqueued_jobs do
      described_class.perform_later(flow.project.id)
    end

    runtimes.each do |runtime|
      expect(FlowHandler).to have_received(:update_runtime).with(runtime)
    end

    expect(FlowHandler).not_to have_received(:update_runtime).with(other_runtime)
  end
end
