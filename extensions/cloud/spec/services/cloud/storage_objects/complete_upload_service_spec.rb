# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageObjects::CompleteUploadService do
  subject(:service_response) { described_class.new(storage_object, io: io).execute }

  let(:namespace) { create(:namespace) }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:storage_object) do
    create(:storage_object, project: project, origin: :execution_output, created_by: nil, byte_size: 0, checksum: nil)
  end
  let(:io) { StringIO.new('hello world') } # 11 bytes

  it { expect(described_class).to include_module(CLOUD::StorageObjects::CompleteUploadService) }

  context 'when the namespace license quota is exhausted' do
    before { create(:license, namespace: namespace, restrictions: { storage_bytes: 5 }) }

    it { expect(service_response.payload[:error_code]).to eq(:quota_exceeded) }
    it { expect { service_response }.not_to(change { storage_object.reload.status }) }
  end

  context 'when the upload fits within the license quota' do
    before { create(:license, namespace: namespace, restrictions: { storage_bytes: 1.megabyte }) }

    it { is_expected.to be_success }
  end

  context 'without a license' do
    it 'falls back to the free tier and succeeds' do
      is_expected.to be_success
    end
  end
end
