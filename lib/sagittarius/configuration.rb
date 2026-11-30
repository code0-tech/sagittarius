# frozen_string_literal: true

module Sagittarius
  class Configuration
    extend Code0::ZeroTrack::Memoize

    CONFIG_FILES_ENV = 'SAGITTARIUS_CONFIG_FILES'

    def self.config
      memoize(:config) do
        configured_files = ENV.fetch(CONFIG_FILES_ENV, nil)
        config_files(configured_files).reduce(defaults) do |config, config_file|
          file_config = YAML.safe_load_file(config_file, fallback: {}).deep_symbolize_keys
          config.deep_merge(file_config)
        end
      rescue Errno::ENOENT
        raise if configured_files.present?

        defaults
      end
    end

    def self.config_files(configured_files = ENV.fetch(CONFIG_FILES_ENV, nil))
      return [Rails.root.join('config/sagittarius.yml')] if configured_files.blank?

      configured_files.split(',').map(&:strip).reject(&:empty?)
    end

    def self.application_setting_overrides
      config[:application_setting_overrides]
    end

    def self.external_url
      web_config = config.dig(:rails, :web, :external)
      protocol = web_config[:protocol]
      port = web_config[:port]
      host = "#{protocol}://#{web_config[:host]}"

      if (protocol == 'http' && port == 80) || (protocol == 'https' && port == 443)
        host
      else
        "#{host}:#{port}"
      end
    end

    # Base URL of the gateway HTTP ingress as reachable by actions; signed file URLs are built from it.
    def self.file_storage_external_url
      config.dig(:rails, :file_storage, :external_url).to_s.chomp('/')
    end

    # ActiveStorage service (a key of config/storage.yml) holding the file bytes: `local` or `s3`.
    def self.file_storage_service
      config.dig(:rails, :file_storage, :service).to_s.presence&.to_sym || :local
    end

    def self.defaults
      {
        rails: {
          web: {
            threads: 3,
            port: 3000,
            force_ssl: nil,
            bind: nil,
            external: {
              host: 'localhost',
              port: 3000,
              protocol: 'http',
            },
          },
          grpc: {
            threads: 3,
            host: '0.0.0.0:50051',
          },
          gateway: {
            host: 'localhost:50060',
            jwt_secret: nil,
            jwt_ttl_seconds: 300,
          },
          file_storage: {
            external_url: 'http://localhost:8080',
            service: 'local',
            s3: {
              bucket: nil,
              region: 'us-east-1',
              endpoint: nil,
              force_path_style: false,
              access_key_id: nil,
              secret_access_key: nil,
            },
          },
          log_level: 'info',
          mailer: {
            from: 'Code0 <testmail@code0.tech>',
            smtp_settings: {
              address: 'smtp.example.com',
              port: 587,
              domain: nil,
              user_name: nil,
              password: nil,
            },
          },
          db: {
            host: 'localhost',
            port: 5433,
            username: 'sagittarius',
            password: 'sagittarius',
            pool_size: 4,
            encryption: {
              primary_key: 'YzaMv4bXYK84unYIQI4Ms4sV3ucbvWs0',
              deterministic_key: 'jgTaxTqzM15ved1S8HdXrqrjfCfF5R0h',
              key_derivation_salt: 'Z6zcLTgobXLYjXUslRsLMKxvXKq3j6DJ',
            },
          },
          secret_key_base: 'MVMD6CtQwEWrQ28TdokQakbG2FG5abOn',
        },
        velorum: {
          enabled: false,
          host: 'localhost:50052',
          jwt_secret: nil,
          jwt_ttl_minutes: 8,
        },
        crater: {
          jwt_secret: nil,
          jwt_ttl_minutes: 5,
        },
        opentelemetry: {
          enabled: false,
          service_name: 'sagittarius',
          logs_endpoint: nil,
          metrics_endpoint: nil,
          traces_endpoint: nil,
        },
        cron_jobs: cron_jobs,
        application_setting_overrides: {},
      }
    end

    def self.cron_jobs
      jobs = {
        partition_manager_sync_job: {
          cron: '0 * * * *',
          class: 'PartitionManagerSyncJob',
          set: { queue: 'cron' },
        },
        sweep_stale_runtime_statuses: {
          cron: '* * * * *',
          class: 'SweepStaleRuntimeStatusesJob',
          set: { queue: 'cron' },
        },
        reset_expired_flow_disables: {
          cron: '0 * * * *',
          class: 'ResetExpiredFlowDisablesJob',
          set: { queue: 'cron' },
        },
        cleanup_storage_objects: {
          cron: '0 * * * *',
          class: 'StorageObjects::CleanupJob',
          set: { queue: 'cron' },
        },
      }

      Sagittarius::Extensions.ee do
        jobs[:sweep_unlicensed_runtime_flows] = {
          cron: '0 */6 * * *',
          class: 'SweepUnlicensedRuntimeFlowsJob',
          set: { queue: 'cron' },
        }
      end

      jobs
    end
  end
end
