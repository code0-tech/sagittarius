# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageFolders::CreateService do
  subject(:service_response) do
    described_class.new(create_authentication(current_user), project: project, parent: parent, name: name).execute
  end

  let(:current_user) { create(:user) }
  let(:namespace) { current_user.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:parent) { nil }
  let(:name) { 'exports' }

  context 'when the user has no access to the project' do
    let(:project) { create(:namespace_project) }

    it { expect(service_response.payload[:error_code]).to eq(:project_not_found) }
    it { expect { service_response }.not_to change { StorageFolder.count } }
  end

  context 'when the user may read but not create' do
    let(:project) { create(:namespace_project) }

    before do
      stub_allowed_ability(NamespacePolicy, :create_namespace_project, user: current_user, subject: project.namespace)
    end

    it { expect(service_response.payload[:error_code]).to eq(:missing_permission) }
  end

  context 'when the user may create' do
    it { is_expected.to be_success }
    it { expect(service_response.payload).to have_attributes(name: 'exports', parent: nil, created_by: current_user) }

    it do
      is_expected.to create_audit_event(
        :storage_folder_created,
        author_id: current_user.id,
        entity_type: 'StorageFolder',
        details: { 'name' => 'exports', 'parent_id' => nil },
        target_type: 'NamespaceProject',
        target_id: project.id
      )
    end

    context 'with a parent' do
      let(:parent) { create(:storage_folder, project: project, name: 'data') }

      it { expect(service_response.payload.path).to eq('/data/exports') }
    end

    context 'with a parent of another project' do
      let(:parent) { create(:storage_folder) }

      it { expect(service_response.payload[:error_code]).to eq(:storage_folder_not_found) }
    end

    context 'when the name is taken by a file' do
      before { create(:storage_object, :committed, project: project, file_name: 'exports') }

      it { expect(service_response.payload[:error_code]).to eq(:storage_name_taken) }
    end

    context 'when the name is invalid' do
      let(:name) { 'a/b' }

      it { expect(service_response.payload[:error_code]).to eq(:invalid_storage_folder) }
    end
  end
end
