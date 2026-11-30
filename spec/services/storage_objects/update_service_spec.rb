# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageObjects::UpdateService do
  subject(:service_response) do
    described_class.new(create_authentication(current_user), storage_object, **params).execute
  end

  let(:current_user) { create(:user) }
  let(:namespace) { current_user.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:storage_object) { create(:storage_object, :committed, project: project, file_name: 'old.txt') }
  let(:params) { { file_name: 'new.txt' } }

  context 'when the storage object is nil' do
    let(:storage_object) { nil }

    it { is_expected.to be_error }
    it { expect(service_response.payload[:error_code]).to eq(:storage_object_not_found) }
  end

  context 'when the user has no access to the project' do
    let(:project) { create(:namespace_project) }

    it { is_expected.to be_error }
    it { expect(service_response.payload[:error_code]).to eq(:storage_object_not_found) }
    it { expect { service_response }.not_to change { storage_object.reload.file_name } }
  end

  context 'when the user may read but not update it' do
    let(:project) { create(:namespace_project) }

    before do
      stub_allowed_ability(NamespacePolicy, :create_namespace_project, user: current_user, subject: project.namespace)
    end

    it { is_expected.to be_error }
    it { expect(service_response.payload[:error_code]).to eq(:missing_permission) }
    it { expect { service_response }.not_to change { storage_object.reload.file_name } }
  end

  context 'when the user may update it' do
    it { is_expected.to be_success }
    it { expect { service_response }.to change { storage_object.reload.file_name }.from('old.txt').to('new.txt') }

    it do
      is_expected.to create_audit_event(
        :storage_object_updated,
        author_id: current_user.id,
        entity_type: 'StorageObject',
        details: { 'file_name' => 'new.txt' },
        target_type: 'NamespaceProject',
        target_id: project.id
      )
    end

    context 'when setting an expiry' do
      let(:expires_at) { 2.days.from_now.change(usec: 0) }
      let(:params) { { expires_at: expires_at } }

      it { expect { service_response }.to change { storage_object.reload.expires_at }.from(nil).to(expires_at) }
    end

    context 'when removing the expiry' do
      let(:storage_object) { create(:storage_object, :committed, project: project, expires_at: 1.day.from_now) }
      let(:params) { { expires_at: nil } }

      it { expect { service_response }.to change { storage_object.reload.expires_at }.to(nil) }
    end

    context 'when the expiry lies in the past' do
      let(:params) { { expires_at: 1.minute.ago } }

      it { is_expected.to be_error }
      it { expect(service_response.payload[:error_code]).to eq(:expires_at_in_past) }
      it { expect { service_response }.not_to change { storage_object.reload.expires_at } }
    end

    context 'when the file name is blank' do
      let(:params) { { file_name: '' } }

      it { is_expected.to be_error }
      it { expect(service_response.payload[:error_code]).to eq(:invalid_storage_object) }
      it { expect { service_response }.not_to change { storage_object.reload.file_name } }
    end

    context 'when other attributes are passed' do
      let(:params) { { file_name: 'new.txt', byte_size: 1 } }

      it { expect { service_response }.not_to change { storage_object.reload.byte_size } }
    end
  end
end
