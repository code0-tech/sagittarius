# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'storageFoldersCreate Mutation' do
  include GraphqlHelpers

  let(:mutation) do
    <<~QUERY
      mutation($input: StorageFoldersCreateInput!) {
        storageFoldersCreate(input: $input) {
          #{error_query}
          storageFolder { id name path }
        }
      }
    QUERY
  end

  let(:current_user) { create(:user) }
  let(:project) { create(:namespace_project, namespace: current_user.ensure_namespace) }
  let(:parent) { create(:storage_folder, project: project, name: 'data') }
  let(:input) { { projectId: project.to_global_id.to_s, parentId: parent.to_global_id.to_s, name: 'exports' } }

  before { post_graphql mutation, variables: { input: input }, current_user: current_user }

  it 'creates the folder' do
    expect(graphql_data_at(:storage_folders_create, :storage_folder, :path)).to eq('/data/exports')
    expect(project.storage_folders.find_by(name: 'exports').parent).to eq(parent)
  end

  context 'without a parent' do
    let(:input) { { projectId: project.to_global_id.to_s, name: 'exports' } }

    it { expect(graphql_data_at(:storage_folders_create, :storage_folder, :path)).to eq('/exports') }
  end

  context 'when the name is taken' do
    let(:input) { { projectId: project.to_global_id.to_s, name: parent.name } }

    it 'returns the error code' do
      expect(graphql_data_at(:storage_folders_create, :storage_folder)).to be_nil
      expect(graphql_data_at(:storage_folders_create, :errors, :error_code)).to eq(['STORAGE_NAME_TAKEN'])
    end
  end
end
