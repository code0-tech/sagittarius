# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageObjects::CompleteUploadService do
  subject(:service_response) { described_class.new(storage_object, io: io).execute }

  let(:user) { create(:user) }
  let(:namespace) { user.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:storage_object) do
    create(:storage_object, project: project, created_by: user, file_name: 'a.txt', content_type: 'text/plain',
                            byte_size: 0, checksum: nil)
  end
  let(:io) { StringIO.new('hello world') }

  context 'when the name is taken by the time the upload commits' do
    let!(:existing) { create(:storage_object, :committed, project: project, file_name: 'a.txt') }
    let(:storage_object) do
      create(:storage_object, project: project, created_by: user, file_name: 'a.txt', byte_size: 0,
                              conflict_strategy: conflict_strategy)
    end

    context 'with rename' do
      let(:conflict_strategy) { :rename }

      it 'commits under the next free name' do
        expect(service_response).to be_success
        expect(storage_object.reload.file_name).to eq('a (1).txt')
        expect(existing.reload).to be_persisted
      end
    end

    context 'with replace' do
      let(:conflict_strategy) { :replace }

      it 'deletes the existing file and takes its name' do
        expect(service_response).to be_success
        expect(storage_object.reload.file_name).to eq('a.txt')
        expect(StorageObject.exists?(existing.id)).to be(false)
      end

      it 'records the replaced file' do
        service_response
        expect(AuditEvent.last.details).to include('replaced_id' => existing.id)
      end
    end

    context 'with fail' do
      let(:conflict_strategy) { :fail }

      it 'rejects the upload and keeps it pending' do
        expect(service_response.payload[:error_code]).to eq(:storage_name_taken)
        expect(storage_object.reload).to be_status_pending
        expect(existing.reload).to be_persisted
      end
    end

    context 'when a folder has the name' do
      let(:conflict_strategy) { :replace }
      let!(:existing) { create(:storage_folder, project: project, name: 'a.txt') }

      it 'never replaces the folder' do
        expect(service_response.payload[:error_code]).to eq(:storage_name_taken)
        expect(existing.reload).to be_persisted
      end
    end
  end

  context 'when the object is pending' do
    it { is_expected.to be_success }

    it 'commits with size, sha256 checksum and an attached blob using the prepared name and type' do
      service_response
      storage_object.reload

      expect(storage_object).to be_status_committed
      expect(storage_object.byte_size).to eq(11)
      expect(storage_object.checksum).to eq("sha256:#{Digest::SHA256.hexdigest('hello world')}")
      expect(storage_object.blob).to be_attached
      expect(storage_object.blob.download).to eq('hello world')
      expect(storage_object.blob.filename.to_s).to eq('a.txt')
      expect(storage_object.blob.content_type).to eq('text/plain')
    end

    it 'counts the committed bytes' do
      expect { service_response }.to change {
        project.storage_objects.status_committed.sum(:byte_size)
      }.from(0).to(11)
    end

    it do
      is_expected.to create_audit_event(
        :storage_object_created,
        author_id: user.id,
        entity_type: 'StorageObject',
        target_type: 'NamespaceProject',
        target_id: project.id
      )
    end

    context 'without a creating user (runtime output)' do
      before { storage_object.update!(created_by: nil, origin: :execution_output) }

      it { is_expected.to be_success }
      it { expect { service_response }.not_to change { AuditEvent.count } }
    end
  end

  context 'when the object is already committed' do
    let(:storage_object) { create(:storage_object, :committed, project: project) }

    it { is_expected.to be_error }
    it { expect(service_response.payload[:error_code]).to eq(:storage_object_not_found) }
  end

  context 'when the object was committed concurrently' do
    it 'rejects the stale instance after re-reading it under the lock' do
      StorageObject.find(storage_object.id).update!(status: :committed)

      expect(service_response.payload[:error_code]).to eq(:storage_object_not_found)
      expect(storage_object.reload.blob).not_to be_attached
    end
  end

  context 'when the file exceeds the per-file size limit' do
    before { stub_application_settings(storage_max_file_size_bytes: 5) }

    it { expect(service_response.payload[:error_code]).to eq(:file_too_large) }
    it { expect { service_response }.not_to(change { storage_object.reload.status }) }
  end
end
