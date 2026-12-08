# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Namespaces::Projects::UpdateService do
  subject(:service_response) do
    described_class.new(create_authentication(current_user), namespace_project, **params).execute
  end

  let(:namespace) { create(:namespace) }
  let(:namespace_project) { create(:namespace_project, namespace: namespace) }
  let(:namespace_project_name) { generate(:namespace_project_name) }
  let(:runtime) do
    create(:runtime, namespace: namespace).tap do |r|
      create(:namespace_project_runtime_assignment, namespace_project: namespace_project, runtime: r)
    end
  end
  let(:params) { { name: namespace_project_name, primary_runtime: runtime } }

  context 'when user is nil' do
    let(:current_user) { nil }

    it { is_expected.not_to be_success }
    it { expect(service_response.payload[:error_code]).to eq(:missing_permission) }
    it { expect { service_response }.not_to change { namespace_project.reload.name } }
    it { expect { service_response }.not_to change { namespace_project.reload.primary_runtime } }

    it do
      expect { service_response }.not_to create_audit_event
    end
  end

  context 'when user is not a member' do
    let(:current_user) { create(:user) }

    it { is_expected.not_to be_success }
    it { expect(service_response.payload[:error_code]).to eq(:missing_permission) }
    it { expect { service_response }.not_to change { namespace_project.reload.name } }
    it { expect { service_response }.not_to change { namespace_project.reload.primary_runtime } }

    it do
      expect { service_response }.not_to create_audit_event
    end
  end

  context 'when user is a member' do
    let(:current_user) { create(:user) }

    before do
      create(:namespace_member, namespace: namespace_project.namespace, user: current_user)
      stub_allowed_ability(NamespaceProjectPolicy, :update_namespace_project, user: current_user,
                                                                              subject: namespace_project)
    end

    it { is_expected.to be_success }
    it { expect(service_response.payload.name).to eq(namespace_project_name) }

    it do
      expect { service_response }.to change {
        namespace_project.reload.name
      }.from(namespace_project.name).to(params[:name]).and change {
                                                             namespace_project.primary_runtime
                                                           }.from(nil).to(runtime)
    end

    it do
      expect { service_response }.to create_audit_event(
        :namespace_project_updated,
        author_id: current_user.id,
        entity_id: namespace_project.id,
        entity_type: 'NamespaceProject',
        details: { name: namespace_project_name, primary_runtime_id: runtime.id },
        target_id: namespace_project.id,
        target_type: 'NamespaceProject'
      )
    end

    it 'queues job to update runtimes' do
      allow(UpdateRuntimeCompatibilityJob).to receive(:perform_later)

      service_response

      expect(UpdateRuntimeCompatibilityJob).to have_received(:perform_later).with(
        { namespace_project_id: namespace_project.id }
      )
    end

    it 'queues job to reassign definitions' do
      allow(ReassignProjectFlowDefinitionsJob).to receive(:perform_later)

      service_response

      expect(ReassignProjectFlowDefinitionsJob).to have_received(:perform_later).with(namespace_project.id)
    end

    context 'when changing the slug' do
      let(:params) { { slug: 'new-project-slug' } }

      let!(:valid_flow) do
        create(:flow, project: namespace_project, validation_status: :valid)
      end

      let!(:invalid_flow) do
        create(:flow, project: namespace_project, validation_status: :invalid)
      end

      before do
        namespace_project.update!(primary_runtime: runtime)
      end

      it 're-pushes the project valid flows to the runtime' do
        allow(UpdateFlowForProjectJob).to receive(:perform_later)

        service_response

        expect(UpdateFlowForProjectJob).to have_received(:perform_later).with(valid_flow.id)
        expect(UpdateFlowForProjectJob).not_to have_received(:perform_later).with(invalid_flow.id)
      end
    end

    context 'without changing the slug' do
      let(:params) { { name: namespace_project_name } }

      it 'does not re-push the project flows to the runtime' do
        allow(UpdateFlowForProjectJob).to receive(:perform_later)

        service_response

        expect(UpdateFlowForProjectJob).not_to have_received(:perform_later)
      end
    end

    context 'without changing the primary runtime' do
      let(:params) { { name: namespace_project_name } }

      it 'does not queue job to update runtimes' do
        allow(UpdateRuntimeCompatibilityJob).to receive(:perform_later)

        service_response

        expect(UpdateRuntimeCompatibilityJob).not_to have_received(:perform_later)
      end

      it 'does not queue job to reassign definitions' do
        allow(ReassignProjectFlowDefinitionsJob).to receive(:perform_later)

        service_response

        expect(ReassignProjectFlowDefinitionsJob).not_to have_received(:perform_later)
      end
    end

    context 'when setting an incompatible runtime as primary' do
      let(:second_runtime) do
        create(:runtime, namespace: namespace).tap do |r|
          create(
            :namespace_project_runtime_assignment,
            namespace_project: namespace_project,
            runtime: r,
            compatible: false
          )
        end
      end

      let(:params) { { primary_runtime: second_runtime } }

      before do
        namespace_project.update!(primary_runtime: runtime)
      end

      it { is_expected.not_to be_success }
      it { expect(service_response.payload[:error_code]).to eq(:runtime_not_compatible) }
    end
  end
end
