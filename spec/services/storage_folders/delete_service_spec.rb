# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageFolders::DeleteService do
  include ActiveJob::TestHelper

  subject(:service_response) { described_class.new(create_authentication(current_user), folder).execute }

  let(:current_user) { create(:user) }
  let(:namespace) { current_user.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:folder) { create(:storage_folder, project: project, name: 'a') }
  let(:subfolder) { create(:storage_folder, project: project, parent: folder, name: 'b') }
  let!(:files) do
    [create(:storage_object, :committed, project: project, folder: folder),
     create(:storage_object, :committed, project: project, folder: subfolder)]
  end
  let!(:outside) { create(:storage_object, :committed, project: project) }

  context 'when the user has no access to the project' do
    let(:project) { create(:namespace_project) }

    it { expect(service_response.payload[:error_code]).to eq(:storage_folder_not_found) }
    it { expect { service_response }.not_to change { StorageObject.count } }
  end

  context 'when the user may read but not delete' do
    let(:project) { create(:namespace_project) }

    before do
      stub_allowed_ability(NamespacePolicy, :create_namespace_project, user: current_user, subject: project.namespace)
    end

    it { expect(service_response.payload[:error_code]).to eq(:missing_permission) }
  end

  context 'when the user may delete' do
    it { is_expected.to be_success }

    it 'deletes the folder, its subfolders and all files in them' do
      service_response

      expect(StorageFolder.where(id: [folder.id, subfolder.id])).to be_empty
      expect(StorageObject.where(id: files.map(&:id))).to be_empty
      expect(outside.reload).to be_persisted
    end

    it 'purges the blobs of the deleted files' do
      blob_ids = files.map { |file| file.blob.blob.id }

      perform_enqueued_jobs { service_response }

      expect(ActiveStorage::Blob.where(id: blob_ids)).to be_empty
    end

    it do
      is_expected.to create_audit_event(
        :storage_folder_deleted,
        author_id: current_user.id,
        entity_type: 'StorageFolder',
        details: { 'path' => '/a', 'deleted_files' => 2, 'deleted_folders' => 2 },
        target_type: 'NamespaceProject',
        target_id: project.id
      )
    end
  end
end
