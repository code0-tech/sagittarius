# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageObjects::PrepareUploadService do
  subject(:service_response) do
    described_class.new(authentication, project: project, file_name: file_name, content_type: content_type,
                                        expires_at: expires_at, execution_identifier: 'exec-1').execute
  end

  let(:current_user) { create(:user) }
  let(:authentication) { create_authentication(current_user) }
  let(:namespace) { current_user.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:file_name) { 'report.pdf' }
  let(:content_type) { 'application/pdf' }
  let(:expires_at) { nil }

  context 'when the project is nil' do
    let(:project) { nil }

    it { is_expected.to be_error }
    it { expect(service_response.payload[:error_code]).to eq(:project_not_found) }
  end

  context 'when the user has no access to the project' do
    let(:project) { create(:namespace_project) }

    it { expect(service_response.payload[:error_code]).to eq(:project_not_found) }
    it { expect { service_response }.not_to change { StorageObject.count } }
  end

  context 'when the user may read but not create' do
    let(:project) { create(:namespace_project) }

    before do
      stub_allowed_ability(NamespacePolicy, :create_namespace_project, user: current_user, subject: project.namespace)
    end

    it { expect(service_response.payload[:error_code]).to eq(:missing_permission) }
    it { expect { service_response }.not_to change { StorageObject.count } }
  end

  context 'when the file name is blank' do
    let(:file_name) { '' }

    it { expect(service_response.payload[:error_code]).to eq(:invalid_storage_path) }
    it { expect { service_response }.not_to change { StorageObject.count } }
  end

  context 'when a file of that name already exists in the folder' do
    subject(:service_response) do
      described_class.new(authentication, project: project, file_name: file_name, content_type: content_type,
                                          conflict_strategy: conflict_strategy).execute
    end

    let(:conflict_strategy) { :rename }

    before { create(:storage_object, :committed, project: project, file_name: 'report.pdf') }

    it 'keeps the name, which is settled when the upload commits' do
      expect(service_response.payload).to have_attributes(file_name: 'report.pdf', conflict_strategy: 'rename')
    end

    context 'when the upload must not replace or rename' do
      let(:conflict_strategy) { :fail }

      it { expect(service_response.payload[:error_code]).to eq(:storage_name_taken) }
      it { expect { service_response }.not_to change { StorageObject.count } }
    end

    context 'when the upload replaces it' do
      let(:conflict_strategy) { :replace }

      it { expect(service_response.payload).to have_attributes(file_name: 'report.pdf', conflict_strategy: 'replace') }
    end
  end

  context 'when a folder of that name already exists in the folder' do
    subject(:service_response) do
      described_class.new(authentication, project: project, file_name: 'notes', content_type: content_type,
                                          conflict_strategy: :replace).execute
    end

    before { create(:storage_folder, project: project, name: 'notes') }

    it 'never replaces the folder' do
      expect(service_response.payload[:error_code]).to eq(:storage_name_taken)
    end
  end

  context 'when uploading into a folder path' do
    subject(:service_response) do
      described_class.new(authentication, project: project, file_name: 'scans/report.pdf', folder_path: '/inbox/2026',
                                          content_type: content_type).execute
    end

    it { expect(service_response.payload.path).to eq('/inbox/2026/scans/report.pdf') }
    it { expect { service_response }.to change { StorageFolder.count }.by(3) }

    context 'when the folder path is invalid' do
      subject(:service_response) do
        described_class.new(authentication, project: project, file_name: 'report.pdf', folder_path: '/a/../b',
                                            content_type: content_type).execute
      end

      it { expect(service_response.payload[:error_code]).to eq(:invalid_storage_path) }
    end
  end

  context 'when the file name is a path' do
    let(:file_name) { 'exports/2026/report.pdf' }

    it { is_expected.to be_success }
    it { expect { service_response }.to change { StorageFolder.count }.by(2) }

    it 'stores the file in the innermost folder' do
      expect(service_response.payload).to have_attributes(file_name: 'report.pdf', path: '/exports/2026/report.pdf')
    end

    context 'when some folders exist already' do
      let!(:exports) { create(:storage_folder, project: project, name: 'exports') }

      it { expect { service_response }.to change { StorageFolder.count }.by(1) }
      it { expect(service_response.payload.folder.parent).to eq(exports) }
    end

    context 'when a file is in the way' do
      before { create(:storage_object, :committed, project: project, file_name: 'exports') }

      it { expect(service_response.payload[:error_code]).to eq(:invalid_storage_path) }
      it { expect { service_response }.not_to change { StorageObject.count } }
    end

    %w[a/../b.pdf a//b.pdf a/./b.pdf a/ ../b.pdf].each do |invalid|
      context "when the path is #{invalid}" do
        let(:file_name) { invalid }

        it { expect(service_response.payload[:error_code]).to eq(:invalid_storage_path) }
        it { expect { service_response }.not_to change { StorageFolder.count } }
      end
    end
  end

  context 'when uploading into a folder' do
    subject(:service_response) do
      described_class.new(authentication, project: project, folder: folder, file_name: file_name,
                                          content_type: content_type).execute
    end

    let(:folder) { create(:storage_folder, project: project, name: 'inbox') }

    it { expect(service_response.payload.path).to eq('/inbox/report.pdf') }

    context 'with a relative path' do
      let(:file_name) { 'scans/report.pdf' }

      it { expect(service_response.payload.path).to eq('/inbox/scans/report.pdf') }
    end

    context 'with an absolute path' do
      let(:file_name) { '/scans/report.pdf' }

      it { expect(service_response.payload.path).to eq('/scans/report.pdf') }
    end

    context 'when the folder belongs to another project' do
      let(:folder) { create(:storage_folder) }

      it { expect(service_response.payload[:error_code]).to eq(:storage_folder_not_found) }
    end
  end

  context 'when the content type is blank' do
    let(:content_type) { '' }

    it 'falls back to a binary type' do
      expect(service_response.payload.content_type).to eq('application/octet-stream')
    end
  end

  context 'when allowed' do
    let(:expires_at) { 1.day.from_now.change(usec: 0) }

    it { is_expected.to be_success }

    it 'creates an empty pending user upload' do
      expect(service_response.payload).to have_attributes(
        status: 'pending', origin: 'user_upload', created_by: current_user, project: project, byte_size: 0,
        file_name: 'report.pdf', content_type: 'application/pdf', expires_at: expires_at,
        execution_identifier: 'exec-1'
      )
      expect(service_response.payload.blob).not_to be_attached
    end

    it { expect { service_response }.not_to change { AuditEvent.count } }
  end

  context 'when authenticated as a runtime' do
    let(:runtime) { create(:runtime, namespace: namespace) }
    let(:authentication) { create_authentication(runtime, :runtime) }

    context 'when the runtime is assigned to the project' do
      before { create(:namespace_project_runtime_assignment, runtime: runtime, namespace_project: project) }

      it 'creates a pending execution output without author' do
        expect(service_response.payload).to have_attributes(status: 'pending', origin: 'execution_output',
                                                            created_by: nil)
      end
    end

    context 'when the runtime is not assigned to the project' do
      it { expect(service_response.payload[:error_code]).to eq(:project_not_found) }
      it { expect { service_response }.not_to change { StorageObject.count } }
    end
  end
end
