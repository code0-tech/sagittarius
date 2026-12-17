# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'project storageFolders Query' do
  include GraphqlHelpers

  let(:query) do
    <<~QUERY
      query($namespaceId: NamespaceID!, $projectId: NamespaceProjectID!, $folderId: StorageFolderID) {
        namespace(id: $namespaceId) {
          project(id: $projectId) {
            storageFolders(parentId: $folderId) { nodes { id name } }
            storageObjects(folderId: $folderId) { nodes { id path folder { id } } }
          }
        }
      }
    QUERY
  end

  let(:folder_query) do
    <<~QUERY
      query($namespaceId: NamespaceID!, $projectId: NamespaceProjectID!, $folderId: StorageFolderID!) {
        namespace(id: $namespaceId) {
          project(id: $projectId) {
            storageFolder(id: $folderId) {
              name
              path
              parent { id }
              ancestors { name }
              storageFolders { nodes { name } }
              storageObjects { nodes { fileName } }
              userAbilities { createStorageObject updateStorageObject deleteStorageObject }
            }
          }
        }
      }
    QUERY
  end

  let(:current_user) { create(:user) }
  let(:namespace) { current_user.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let!(:docs) { create(:storage_folder, project: project, name: 'docs') }
  let!(:archive) { create(:storage_folder, project: project, parent: docs, name: 'archive') }
  let(:foreign_folder) { create(:storage_folder) }
  let(:folder_id) { nil }
  let(:variables) do
    { namespaceId: namespace.to_global_id.to_s, projectId: project.to_global_id.to_s, folderId: folder_id }
  end

  before do
    create(:storage_folder, project: project, parent: archive, name: 'old')
    create(:storage_object, :committed, project: project, file_name: 'readme.md')
    create(:storage_object, :committed, project: project, folder: docs, file_name: 'a.pdf')
  end

  it 'can list the project tree or only descendants of a selected folder' do
    tree = query.sub('parentId: $folderId', 'parentId: $folderId, recursive: true')
    post_graphql tree, variables: variables, current_user: current_user
    expect(graphql_data_at(:namespace, :project, :storage_folders, :nodes, :name)).to match_array(%w[docs archive old])
    post_graphql tree, variables: variables.merge(folderId: docs.to_global_id.to_s), current_user: current_user
    expect(graphql_data_at(:namespace, :project, :storage_folders, :nodes, :name)).to match_array(%w[archive old])
    post_graphql tree, variables: variables.merge(folderId: foreign_folder.to_global_id.to_s),
                       current_user: current_user
    expect(graphql_data_at(:namespace, :project, :storage_folders, :nodes)).to be_empty
  end

  context 'without a folder' do
    before { post_graphql query, variables: variables, current_user: current_user }

    it 'lists the root level' do
      expect(graphql_data_at(:namespace, :project, :storage_folders, :nodes, :name)).to eq(['docs'])
      expect(graphql_data_at(:namespace, :project, :storage_objects, :nodes, :path)).to eq(['/readme.md'])
    end
  end

  context 'with a folder' do
    let(:folder_id) { docs.to_global_id.to_s }

    before { post_graphql query, variables: variables, current_user: current_user }

    it 'lists the folder' do
      expect(graphql_data_at(:namespace, :project, :storage_folders, :nodes, :name)).to eq(['archive'])
      expect(graphql_data_at(:namespace, :project, :storage_objects, :nodes, :path)).to eq(['/docs/a.pdf'])
    end
  end

  context 'when querying a single folder' do
    let(:folder_id) { archive.to_global_id.to_s }

    before { post_graphql folder_query, variables: variables, current_user: current_user }

    it 'returns its path, ancestors and contents' do
      folder = graphql_data_at(:namespace, :project, :storage_folder)

      expect(folder).to include('name' => 'archive', 'path' => '/docs/archive',
                                'parent' => { 'id' => docs.to_global_id.to_s })
      expect(folder['ancestors']).to eq([{ 'name' => 'docs' }])
      expect(folder['storageFolders']['nodes']).to eq([{ 'name' => 'old' }])
      expect(folder['userAbilities']).to eq('createStorageObject' => true, 'updateStorageObject' => true,
                                            'deleteStorageObject' => true)
    end
  end

  context 'when querying a folder of another project' do
    let(:folder_id) { foreign_folder.to_global_id.to_s }

    before { post_graphql folder_query, variables: variables, current_user: current_user }

    it { expect(graphql_data_at(:namespace, :project, :storage_folder)).to be_nil }
  end
end
