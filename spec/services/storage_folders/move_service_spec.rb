# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageFolders::MoveService do
  subject(:service_response) do
    described_class.new(create_authentication(current_user), folder, destination_path: destination).execute
  end

  let(:current_user) { create(:user) }
  let(:project) { create(:namespace_project, namespace: current_user.ensure_namespace) }
  let(:folder) { create(:storage_folder, project: project, name: 'docs') }
  let(:destination) { '/archive/2026' }

  it 'moves and renames, creating missing parents' do
    file = create(:storage_object, :committed, project: project, folder: folder, file_name: 'a.txt')

    expect(service_response.payload.path).to eq('/archive/2026')
    expect(file.reload.path).to eq('/archive/2026/a.txt')
  end

  context 'when the destination is an existing folder' do
    let(:destination) { '/archive' }

    before { create(:storage_folder, project: project, name: 'archive') }

    it { expect(service_response.payload.path).to eq('/archive/docs') }
  end

  context 'when the destination lies inside the folder' do
    let(:destination) { '/docs/sub/docs' }

    before { folder }

    it 'fails and leaves no created folders behind' do
      expect { service_response }.not_to change { StorageFolder.count }
      expect(service_response.payload[:error_code]).to eq(:storage_folder_cycle)
    end
  end

  context 'when the name is taken by a file' do
    let(:destination) { '/taken' }

    before { create(:storage_object, :committed, project: project, file_name: 'taken') }

    it { expect(service_response.payload[:error_code]).to eq(:storage_name_taken) }
  end
end
