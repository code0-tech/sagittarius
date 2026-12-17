# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'storageObjectsUpdate Mutation' do
  include GraphqlHelpers

  let(:mutation) do
    <<~QUERY
      mutation($input: StorageObjectsUpdateInput!) {
        storageObjectsUpdate(input: $input) {
          #{error_query}
          storageObject {
            id
            fileName
            expiresAt
            path
          }
        }
      }
    QUERY
  end

  let(:current_user) { create(:user) }
  let(:namespace) { current_user.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:storage_object) { create(:storage_object, :committed, project: project, expires_at: 1.day.from_now) }
  let(:expires_at) { 3.days.from_now.change(usec: 0) }
  let(:input) { { id: storage_object.to_global_id.to_s, fileName: 'renamed.txt', expiresAt: expires_at.iso8601 } }

  before do
    post_graphql mutation, variables: { input: input }, current_user: current_user
  end

  it 'renames the file and changes its expiry' do
    expect(graphql_data_at(:storage_objects_update, :storage_object, :file_name)).to eq('renamed.txt')
    expect(storage_object.reload).to have_attributes(file_name: 'renamed.txt', expires_at: expires_at)
  end

  context 'when expiresAt is null' do
    let(:input) { { id: storage_object.to_global_id.to_s, expiresAt: nil } }

    it 'removes the expiry and keeps the name' do
      expect(graphql_data_at(:storage_objects_update, :storage_object, :expires_at)).to be_nil
      expect(storage_object.reload.expires_at).to be_nil
      expect(storage_object.file_name).not_to eq('renamed.txt')
    end
  end

  context 'when moving the file into a folder' do
    let(:folder) { create(:storage_folder, project: project, name: 'inbox') }
    let(:input) { { id: storage_object.to_global_id.to_s, folderId: folder.to_global_id.to_s } }

    it 'moves it and keeps its id' do
      expect(graphql_data_at(:storage_objects_update, :storage_object, :id)).to eq(storage_object.to_global_id.to_s)
      expect(graphql_data_at(:storage_objects_update, :storage_object, :path))
        .to eq("/inbox/#{storage_object.file_name}")
    end
  end

  context 'when moving the file to the root with an explicit null' do
    let(:storage_object) do
      create(:storage_object, :committed, project: project, folder: create(:storage_folder, project: project))
    end
    let(:input) { { id: storage_object.to_global_id.to_s, folderId: nil } }

    it { expect(storage_object.reload.folder).to be_nil }
  end

  context 'when the new name is taken in the folder' do
    let(:input) { { id: storage_object.to_global_id.to_s, fileName: 'taken.txt' } }
    let(:storage_object) do
      create(:storage_object, :committed, project: project, file_name: 'taken.txt')
      create(:storage_object, :committed, project: project)
    end

    it 'returns the error code' do
      expect(graphql_data_at(:storage_objects_update, :errors, :error_code)).to eq(['STORAGE_NAME_TAKEN'])
    end
  end

  context 'when the id does not point to a storage object' do
    let(:input) { { id: 'gid://sagittarius/StorageObject/0', fileName: 'renamed.txt' } }

    it 'returns an error' do
      expect(graphql_data_at(:storage_objects_update, :storage_object)).to be_nil
      expect(graphql_data_at(:storage_objects_update, :errors)).not_to be_empty
    end
  end
end
