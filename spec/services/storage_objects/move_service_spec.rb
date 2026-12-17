# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageObjects::MoveService do
  subject(:service_response) do
    described_class.new(create_authentication(current_user), file, destination_path: destination,
                                                                   conflict_strategy: conflict_strategy).execute
  end

  let(:current_user) { create(:user) }
  let(:project) { create(:namespace_project, namespace: current_user.ensure_namespace) }
  let(:file) { create(:storage_object, :committed, project: project, file_name: 'a.txt') }
  let(:conflict_strategy) { :fail }
  let(:destination) { '/archive/b.txt' }

  it 'moves and renames, creating missing folders, and keeps the id' do
    expect(service_response).to be_success
    expect(file.reload).to have_attributes(id: file.id, path: '/archive/b.txt')
  end

  context 'when the destination is an existing folder' do
    let(:destination) { '/archive' }

    before { create(:storage_folder, project: project, name: 'archive') }

    it { expect(service_response.payload.path).to eq('/archive/a.txt') }
  end

  context 'when the destination ends with a slash' do
    let(:destination) { '/new/' }

    it { expect(service_response.payload.path).to eq('/new/a.txt') }
  end

  context 'when the destination is the root' do
    let(:file) do
      create(:storage_object, :committed, project: project, file_name: 'a.txt',
                                          folder: create(:storage_folder, project: project))
    end
    let(:destination) { '/' }

    it { expect(service_response.payload.path).to eq('/a.txt') }
  end

  context 'when the name is taken by another file' do
    let!(:other) { create(:storage_object, :committed, project: project, file_name: 'b.txt') }
    let(:destination) { '/b.txt' }

    it { expect(service_response.payload[:error_code]).to eq(:storage_name_taken) }

    context 'with rename' do
      let(:conflict_strategy) { :rename }

      it { expect(service_response.payload.file_name).to eq('b (1).txt') }
    end

    context 'with replace' do
      let(:conflict_strategy) { :replace }

      it 'deletes the other file' do
        expect(service_response.payload.file_name).to eq('b.txt')
        expect(StorageObject.exists?(other.id)).to be(false)
      end
    end
  end

  context 'when a folder has the name' do
    let(:conflict_strategy) { :replace }
    let(:destination) { '/docs/x' }

    before do
      create(:storage_folder, project: project, name: 'x',
                              parent: create(:storage_folder, project: project, name: 'docs'))
    end

    it 'moves into it, as it is an existing folder' do
      expect(service_response.payload.path).to eq('/docs/x/a.txt')
    end
  end

  context 'when a file is in the way of the destination folders' do
    let(:destination) { '/a.txt/b.txt' }

    it 'fails and creates nothing' do
      expect { service_response }.not_to change { StorageFolder.count }
      expect(service_response.payload[:error_code]).to eq(:invalid_storage_path)
    end
  end

  context 'when the destination is invalid' do
    let(:destination) { '/../x' }

    it { expect(service_response.payload[:error_code]).to eq(:invalid_storage_path) }
  end

  context 'when the user may not update' do
    let(:project) { create(:namespace_project) }

    before do
      stub_allowed_ability(NamespacePolicy, :create_namespace_project, user: current_user, subject: project.namespace)
    end

    it { expect(service_response.payload[:error_code]).to eq(:missing_permission) }
  end
end
