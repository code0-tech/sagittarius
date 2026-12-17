# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'storageFoldersUpdate Mutation' do
  include GraphqlHelpers

  let(:mutation) do
    <<~QUERY
      mutation($input: StorageFoldersUpdateInput!) {
        storageFoldersUpdate(input: $input) {
          #{error_query}
          storageFolder { id name path }
        }
      }
    QUERY
  end

  let(:current_user) { create(:user) }
  let(:project) { create(:namespace_project, namespace: current_user.ensure_namespace) }
  let(:target) { create(:storage_folder, project: project, name: 'target') }
  let(:folder) { create(:storage_folder, project: project, parent: target, name: 'old') }

  before { post_graphql mutation, variables: { input: input }, current_user: current_user }

  context 'when only renaming' do
    let(:input) { { id: folder.to_global_id.to_s, name: 'new' } }

    it 'keeps the parent' do
      expect(graphql_data_at(:storage_folders_update, :storage_folder, :path)).to eq('/target/new')
    end
  end

  context 'when moving to the root with an explicit null' do
    let(:input) { { id: folder.to_global_id.to_s, parentId: nil } }

    it { expect(graphql_data_at(:storage_folders_update, :storage_folder, :path)).to eq('/old') }
  end

  context 'when moving into its own subfolder' do
    let(:input) { { id: target.to_global_id.to_s, parentId: folder.to_global_id.to_s } }

    it 'returns the error code' do
      expect(graphql_data_at(:storage_folders_update, :errors, :error_code)).to eq(['STORAGE_FOLDER_CYCLE'])
    end
  end
end
