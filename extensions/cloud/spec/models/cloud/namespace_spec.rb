# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Namespace do
  it { is_expected.to include_module(CLOUD::Namespace) }

  describe 'associations' do
    it { is_expected.to have_many(:licenses).inverse_of(:namespace) }
  end

  describe 'storage' do
    subject(:namespace) { create(:namespace) }

    let(:project) { create(:namespace_project, namespace: namespace) }

    describe '#storage_used_bytes' do
      it 'sums the committed bytes across all projects of the namespace, ignoring pending ones' do
        create(:storage_object, :committed, project: project, byte_size: 7)
        create(:storage_object, :committed, project: create(:namespace_project, namespace: namespace), byte_size: 5)
        create(:storage_object, project: project, status: :pending, byte_size: 100)

        expect(namespace.storage_used_bytes).to eq(12)
      end
    end

    describe '#storage_quota_bytes' do
      it 'falls back to the free tier without a license' do
        expect(namespace.storage_quota_bytes).to eq(CLOUD::Namespace::FREE_STORAGE_QUOTA_BYTES)
      end

      it 'reads the quota from a license that restricts storage' do
        create(:license, namespace: namespace, restrictions: { storage_bytes: 42 })

        expect(namespace.storage_quota_bytes).to eq(42)
      end

      it 'falls back to the free tier for a license without a storage restriction' do
        create(:license, namespace: namespace, restrictions: {})

        expect(namespace.storage_quota_bytes).to eq(CLOUD::Namespace::FREE_STORAGE_QUOTA_BYTES)
      end
    end

    describe '#storage_available_bytes' do
      it 'is the quota minus the used bytes, floored at zero' do
        create(:license, namespace: namespace, restrictions: { storage_bytes: 10 })
        create(:storage_object, :committed, project: project, byte_size: 15)

        expect(namespace.storage_available_bytes).to eq(0)
      end
    end
  end
end
