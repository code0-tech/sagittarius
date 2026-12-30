# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Namespaces::Projects::Flows::TriggerExecutionService do
  subject(:service_response) do
    described_class.new(
      create_authentication(current_user),
      flow: flow,
      runtime: runtime,
      input: input
    ).execute
  end

  let(:current_user) { create(:user) }
  let(:runtime) { create(:runtime) }
  let(:project) { create(:namespace_project, primary_runtime: runtime) }
  let(:flow) { create(:flow, project: project, validation_status: :valid) }
  let(:input) { { 'value' => 42 } }

  before do
    allow(ExecutionHandler).to receive(:send_execution_request)
  end

  context 'when user cannot trigger execution' do
    it 'returns an error' do
      expect(service_response).to be_error
      expect(service_response.payload[:error_code]).to eq(:missing_permission)
      expect(ExecutionHandler).not_to have_received(:send_execution_request)
    end
  end

  context 'when user can trigger execution' do
    before do
      namespace_role = create(:namespace_role, namespace: project.namespace)
      namespace_member = create(:namespace_member, namespace: project.namespace, user: current_user)

      create(:namespace_role_ability, namespace_role: namespace_role, ability: :read_namespace_project)
      create(:namespace_member_role, role: namespace_role, member: namespace_member)
    end

    it { is_expected.to be_success }

    it 'sends a test execution request to the selected runtime' do
      service_response

      expect(ExecutionHandler).to have_received(:send_execution_request) do |runtime_id, request|
        expect(runtime_id).to eq(runtime.id)
        expect(request).to be_a(Tucana::Sagittarius::Gateway::TestExecutionRequest)
        expect(request.flow_id).to eq(flow.id)
        expect(request.execution_identifier).to eq(service_response.payload)
        expect(request.body.to_ruby(true)).to eq(input)
      end
    end

    it 'sends the latest flow when the runtime assignment is compatible' do
      create(:namespace_project_runtime_assignment, namespace_project: project, runtime: runtime, compatible: true)
      current_flow = Flow.find(flow.id)
      current_flow.update!(name: 'Edited flow')

      service_response

      expect(ExecutionHandler).to have_received(:send_execution_request)
        .with(runtime.id, have_attributes(flow: current_flow.to_grpc))
    end

    it 'omits the flow when only a different runtime is assigned' do
      create(:namespace_project_runtime_assignment, namespace_project: project, compatible: true)

      service_response

      expect(ExecutionHandler).to have_received(:send_execution_request).with(runtime.id, have_attributes(flow: nil))
    end

    it 'omits the flow when the runtime assignment is incompatible' do
      create(:namespace_project_runtime_assignment, namespace_project: project, runtime: runtime, compatible: false)

      service_response

      expect(ExecutionHandler).to have_received(:send_execution_request).with(runtime.id, have_attributes(flow: nil))
    end

    it 'omits the flow when it is no longer valid' do
      create(:namespace_project_runtime_assignment, namespace_project: project, runtime: runtime, compatible: true)
      Flow.find(flow.id).update!(validation_status: :invalid)

      service_response

      expect(ExecutionHandler).to have_received(:send_execution_request).with(runtime.id, have_attributes(flow: nil))
    end

    context 'when the runtime is not connected to the gateway' do
      before do
        allow(ExecutionHandler).to receive(:send_execution_request).and_raise(GRPC::Unavailable)
      end

      it 'returns an error instead of raising' do
        expect(service_response).to be_error
        expect(service_response.payload[:error_code]).to eq(:runtime_unavailable)
      end
    end
  end
end
