# frozen_string_literal: true

require 'rails_helper'

RSpec.describe FileHandler do
  let(:runtime) { create(:runtime) }
  let(:project) { create(:namespace_project) }
  let(:docs) { create(:storage_folder, project: project, name: 'docs') }
  let!(:file) { create(:storage_object, :committed, project: project, folder: docs, file_name: 'a.pdf') }

  before { create(:namespace_project_runtime_assignment, runtime: runtime, namespace_project: project) }

  def call(method, **attributes)
    request_class = {
      stat: 'FileStatRequest', list_folder: 'FolderListRequest', create_folder: 'FolderCreateRequest',
      move_file: 'FileMoveRequest', delete_file: 'FileDeleteRequest', move_folder: 'FolderMoveRequest',
      delete_folder: 'FolderDeleteRequest', get_file_upload_url: 'GetFileUploadUrlRequest'
    }.fetch(method)
    request = Tucana::Sagittarius::Rails.const_get(request_class)
                                        .new(project_id: project.id, execution_identifier: 'exec-1', **attributes)

    Code0::ZeroTrack::Context.with_context(runtime: { id: runtime.id, namespace_id: nil }) do
      described_class.new.public_send(method, request, nil)
    end
  end

  describe '#get_file_upload_url' do
    it 'uploads into a folder path with the requested conflict strategy' do
      response = call(:get_file_upload_url, file_name: 'a.pdf', content_type: 'application/pdf',
                                            folder_path: '/docs', on_conflict: :FAIL)

      expect(response.error).to have_attributes(code: 'storage_name_taken')
    end

    it 'defaults to renaming' do
      response = call(:get_file_upload_url, file_name: 'a.pdf', content_type: 'application/pdf', folder_path: '/docs')

      expect(StorageObject.find(response.id)).to be_on_conflict_rename
    end
  end

  describe '#stat' do
    it { expect(call(:stat, file_id: file.id).file).to have_attributes(id: file.id, path: '/docs/a.pdf') }
    it { expect(call(:stat, path: '/docs/a.pdf').file.id).to eq(file.id) }
    it { expect(call(:stat, path: '/docs').folder).to have_attributes(id: docs.id, name: 'docs', path: '/docs') }

    it 'reports nothing for a missing path without an error' do
      response = call(:stat, path: '/missing')

      expect(response.entry).to be_nil
      expect(response.error).to be_nil
    end

    it { expect(call(:stat, path: '/a/../b').error.code).to eq('invalid_storage_path') }

    it 'treats a project of another runtime as missing' do
      other = create(:namespace_project)
      response = Code0::ZeroTrack::Context.with_context(runtime: { id: runtime.id, namespace_id: nil }) do
        described_class.new.stat(Tucana::Sagittarius::Rails::FileStatRequest.new(project_id: other.id, path: '/'), nil)
      end

      expect(response.error.code).to eq('project_not_found')
    end
  end

  describe '#list_folder' do
    before { create(:storage_object, :committed, project: project, file_name: 'root.txt') }

    it 'lists with paths' do
      listing = call(:list_folder, path: '/').listing

      expect(listing.files.map(&:path)).to eq(['/root.txt'])
      expect(listing.folders.map(&:path)).to eq(['/docs'])
    end

    it 'lists recursively with a pattern and pages' do
      response = call(:list_folder, path: '/', recursive: true, pattern: '*.pdf', limit: 1)

      expect(response.listing.files.map(&:path)).to eq(['/docs/a.pdf'])
      expect(response.listing.next_cursor).to be_empty
    end

    it { expect(call(:list_folder, path: '/missing').error.code).to eq('storage_folder_not_found') }
  end

  describe '#create_folder' do
    it 'creates missing folders and is idempotent' do
      first = call(:create_folder, path: '/docs/2026/q1')
      second = call(:create_folder, path: 'docs/2026/q1')

      expect(first.folder.path).to eq('/docs/2026/q1')
      expect(second.folder.id).to eq(first.folder.id)
    end

    it { expect(call(:create_folder, path: '/docs/a.pdf/x').error.code).to eq('invalid_storage_path') }
    it { expect(call(:create_folder, path: '/').error.code).to eq('invalid_storage_path') }
  end

  describe '#move_file' do
    it 'moves by id and keeps the id' do
      response = call(:move_file, file_id: file.id, destination_path: '/archive/')

      expect(response.file).to have_attributes(id: file.id, path: '/archive/a.pdf')
    end

    it 'moves by path' do
      expect(call(:move_file, path: '/docs/a.pdf', destination_path: '/b.pdf').file.path).to eq('/b.pdf')
    end

    it 'fails on a taken name by default' do
      create(:storage_object, :committed, project: project, file_name: 'b.pdf')

      expect(call(:move_file, file_id: file.id, destination_path: '/b.pdf').error.code).to eq('storage_name_taken')
    end

    it 'renames on request' do
      create(:storage_object, :committed, project: project, file_name: 'b.pdf')

      response = call(:move_file, file_id: file.id, destination_path: '/b.pdf', on_conflict: :RENAME)
      expect(response.file.path).to eq('/b (1).pdf')
    end

    it { expect(call(:move_file, file_id: 0, destination_path: '/x').error.code).to eq('storage_object_not_found') }
  end

  describe '#delete_file' do
    it 'deletes and returns the metadata' do
      response = call(:delete_file, path: '/docs/a.pdf')

      expect(response.file).to have_attributes(id: file.id, path: '/docs/a.pdf')
      expect(StorageObject.exists?(file.id)).to be(false)
    end
  end

  describe '#move_folder' do
    it 'moves the folder with its files' do
      expect(call(:move_folder, path: '/docs', destination_path: '/archive/docs').folder.path).to eq('/archive/docs')
      expect(file.reload.path).to eq('/archive/docs/a.pdf')
    end

    it { expect(call(:move_folder, path: '/', destination_path: '/x').error.code).to eq('invalid_storage_path') }

    it {
      expect(call(:move_folder, path: '/nope', destination_path: '/x').error.code).to eq('storage_folder_not_found')
    }
  end

  describe '#delete_folder' do
    it 'refuses a non-empty folder without recursive' do
      expect(call(:delete_folder, path: '/docs').error.code).to eq('storage_folder_not_empty')
    end

    it 'deletes recursively and reports the counts' do
      create(:storage_folder, project: project, parent: docs, name: 'sub')
      response = call(:delete_folder, path: '/docs', recursive: true)

      expect(response).to have_attributes(deleted_files: 1, deleted_folders: 2)
      expect(StorageObject.exists?(file.id)).to be(false)
    end
  end
end
