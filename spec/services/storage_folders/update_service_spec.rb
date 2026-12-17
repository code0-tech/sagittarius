# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageFolders::UpdateService do
  subject(:service_response) { described_class.new(create_authentication(current_user), folder, **params).execute }

  let(:current_user) { create(:user) }
  let(:namespace) { current_user.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:folder) { create(:storage_folder, project: project, name: 'old') }
  let(:target) { create(:storage_folder, project: project, name: 'target') }
  let(:params) { { name: 'new' } }

  context 'when the folder is nil' do
    let(:folder) { nil }

    it { expect(service_response.payload[:error_code]).to eq(:storage_folder_not_found) }
  end

  context 'when the user has no access to the project' do
    let(:project) { create(:namespace_project) }

    it { expect(service_response.payload[:error_code]).to eq(:storage_folder_not_found) }
    it { expect { service_response }.not_to change { folder.reload.name } }
  end

  context 'when the user may read but not update' do
    let(:project) { create(:namespace_project) }

    before do
      stub_allowed_ability(NamespacePolicy, :create_namespace_project, user: current_user, subject: project.namespace)
    end

    it { expect(service_response.payload[:error_code]).to eq(:missing_permission) }
  end

  context 'when renaming' do
    it { expect { service_response }.to change { folder.reload.name }.from('old').to('new') }

    it do
      is_expected.to create_audit_event(
        :storage_folder_updated,
        author_id: current_user.id,
        entity_type: 'StorageFolder',
        details: { 'name' => 'new' },
        target_type: 'NamespaceProject',
        target_id: project.id
      )
    end

    context 'when the name is taken' do
      before { create(:storage_object, :committed, project: project, file_name: 'new') }

      it { expect(service_response.payload[:error_code]).to eq(:storage_name_taken) }
    end
  end

  context 'when moving' do
    let(:params) { { parent: target } }

    it 'keeps the files inside and their ids' do
      file = create(:storage_object, project: project, folder: folder)

      expect(service_response).to be_success
      expect(file.reload.path).to eq("/target/old/#{file.file_name}")
    end

    context 'when moving to the root' do
      let(:folder) { create(:storage_folder, project: project, parent: target, name: 'old') }
      let(:params) { { parent: nil } }

      it { expect { service_response }.to change { folder.reload.parent }.from(target).to(nil) }
    end

    context 'when moving into its own subfolder' do
      let(:target) { create(:storage_folder, project: project, parent: folder, name: 'target') }

      it { expect(service_response.payload[:error_code]).to eq(:storage_folder_cycle) }
    end

    context 'when moving into a folder of another project' do
      let(:target) { create(:storage_folder) }

      it { expect(service_response.payload[:error_code]).to eq(:storage_folder_not_found) }
    end
  end
end
