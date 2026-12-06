# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'StorageObjects' do
  let(:namespace) { create(:namespace) }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:storage_object) do
    create(:storage_object, project: project, byte_size: 0, checksum: nil, origin: :execution_output, created_by: nil)
  end
  let(:signature) { StorageObjects::SignedUrl.encode_upload(storage_object).token }

  def put_upload(body: 'hello signed upload')
    put "/storage_objects/upload?#{{ signature: signature }.to_query}",
        headers: { 'CONTENT_TYPE' => 'application/octet-stream' },
        env: { 'rack.input' => StringIO.new(body), 'CONTENT_LENGTH' => body.bytesize.to_s }
  end

  describe 'PUT /storage_objects/upload' do
    it 'rejects a body that exceeds the namespace license quota' do
      create(:license, namespace: namespace, restrictions: { storage_bytes: 3 })
      put_upload

      expect(response).to have_http_status(:content_too_large)
      expect(response.parsed_body['error_code']).to eq('quota_exceeded')
      expect(storage_object.reload).to be_status_pending
    end
  end
end
