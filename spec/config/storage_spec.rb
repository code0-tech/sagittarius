# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'config/storage.yml' do # rubocop:disable RSpec/DescribeClass -- a config file, no class
  subject(:s3_config) { ActiveStorage::Service::Configurator.new(storage_config).send(:config_for, :s3) }

  let(:storage_config) do
    ActiveSupport::ConfigurationFile.parse(Rails.root.join('config/storage.yml'))
  end
  let(:s3_settings) { {} }

  before do
    config = Sagittarius::Configuration.defaults.deep_merge(rails: { file_storage: { s3: s3_settings } })
    allow(Sagittarius::Configuration).to receive(:config).and_return(config)
  end

  it 'uses the defaults without endpoint and credentials' do
    expect(s3_config).to eq(service: 'S3', bucket: nil, region: 'us-east-1', force_path_style: false)
  end

  context 'with a self-hosted bucket' do
    let(:s3_settings) do
      {
        bucket: 'codezero-files',
        region: 'garage',
        endpoint: 'http://minio:9000',
        force_path_style: 'true',
        access_key_id: 'access',
        secret_access_key: 'secret',
      }
    end

    it 'passes every setting to the S3 service' do
      expect(s3_config).to eq(
        service: 'S3',
        bucket: 'codezero-files',
        region: 'garage',
        endpoint: 'http://minio:9000',
        force_path_style: true,
        access_key_id: 'access',
        secret_access_key: 'secret'
      )
    end

    it 'builds the S3 service' do
      service = ActiveStorage::Service::Configurator.new(storage_config).build(:s3)

      expect(service).to be_a(ActiveStorage::Service::S3Service)
      expect(service.bucket.name).to eq('codezero-files')
      expect(service.client.client.config.endpoint.to_s).to eq('http://minio:9000')
      expect(service.client.client.config.force_path_style).to be(true)
    end
  end
end
