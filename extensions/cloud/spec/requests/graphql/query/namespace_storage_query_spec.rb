# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'namespace storage Query' do
  include GraphqlHelpers

  let(:query) do
    <<~QUERY
      query($namespaceId: NamespaceID!) {
        namespace(id: $namespaceId) {
          storageQuotaBytes
          storageUsedBytes
          storageAvailableBytes
        }
      }
    QUERY
  end

  let(:current_user) { create(:user) }
  let(:namespace) { current_user.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }

  before do
    create(:license, namespace: namespace, restrictions: { storage_bytes: 100 })
    create(:storage_object, :committed, project: project, byte_size: 30)
    post_graphql query, variables: { namespaceId: namespace.to_global_id.to_s }, current_user: current_user
  end

  it 'exposes the license-derived namespace quota' do
    expect(graphql_data_at(:namespace, :storage_quota_bytes)).to eq(100)
    expect(graphql_data_at(:namespace, :storage_used_bytes)).to eq(30)
    expect(graphql_data_at(:namespace, :storage_available_bytes)).to eq(70)
  end
end
