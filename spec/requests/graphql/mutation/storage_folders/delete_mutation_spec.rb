# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'storageFoldersDelete Mutation' do
  include GraphqlHelpers

  let(:mutation) do
    <<~QUERY
      mutation($input: StorageFoldersDeleteInput!) {
        storageFoldersDelete(input: $input) {
          #{error_query}
          storageFolder { id }
        }
      }
    QUERY
  end

  let(:current_user) { create(:user) }
  let(:project) { create(:namespace_project, namespace: current_user.ensure_namespace) }
  let(:folder) { create(:storage_folder, project: project) }
  let!(:file) { create(:storage_object, :committed, project: project, folder: folder) }
  let(:input) { { id: folder.to_global_id.to_s } }

  before { post_graphql mutation, variables: { input: input }, current_user: current_user }

  it 'deletes the folder with its files' do
    expect(graphql_data_at(:storage_folders_delete, :storage_folder, :id)).to eq(folder.to_global_id.to_s)
    expect(StorageFolder.exists?(folder.id)).to be(false)
    expect(StorageObject.exists?(file.id)).to be(false)
  end

  context 'when the id does not point to a folder' do
    let(:input) { { id: 'gid://sagittarius/StorageFolder/0' } }

    it { expect(graphql_data_at(:storage_folders_delete, :errors)).not_to be_empty }
  end
end
