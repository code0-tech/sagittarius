# frozen_string_literal: true

class ApplicationSetting < ApplicationRecord
  include Code0::ZeroTrack::Loggable

  # Custom class used for policy association
  class ApplicationSettings < ActiveSupport::HashWithIndifferentAccess
  end

  class MissingApplicationSettings < StandardError
  end

  SETTINGS = {
    user_registration_enabled: 1,
    organization_creation_restricted: 2,
    identity_providers: 3,
    admin_status_visible: 4,
    terms_and_conditions_url: 5,
    privacy_url: 6,
    legal_notice_url: 7,
    runtime_max_heartbeat_interval_minutes: 8,
    captcha_provider: 9,
  }.with_indifferent_access

  BOOLEAN_OPTIONS = %i[user_registration_enabled organization_creation_restricted admin_status_visible].freeze
  URL_OPTIONS = %i[terms_and_conditions_url privacy_url legal_notice_url].freeze
  NUMBER_OPTIONS = %i[runtime_max_heartbeat_interval_minutes].freeze

  enum :setting, SETTINGS

  validates :setting, presence: true,
                      uniqueness: true,
                      inclusion: {
                        in: SETTINGS.keys.map(&:to_s),
                      }
  validate :validate_value

  validate :validate_identity_providers, if: :identity_providers?

  BOOLEAN_OPTIONS.each do |option|
    validates :value, inclusion: { in: [false, true] }, if: :"#{option}?"
  end

  URL_OPTIONS.each do |option|
    validates :value,
              length: { maximum: 2048 },
              format: URI::DEFAULT_PARSER.make_regexp(%w[http https]),
              allow_nil: true,
              if: :"#{option}?"
  end

  NUMBER_OPTIONS.each do |option|
    validates :value, numericality: true, if: :"#{option}?"
  end

  validates :value, 'sagittarius/validators/json_schema': {
                      filename: 'application_settings/CaptchaProvider',
                      hash_conversion: true,
                    },
                    if: :captcha_provider?

  def validate_value
    return if URL_OPTIONS.map(&:to_s).include?(setting) && value.nil?

    errors.add(:value, :blank) if value.nil?
  end

  def validate_identity_providers
    value.each do |provider|
      provider.deep_symbolize_keys!
      if provider[:id].nil? || provider[:type].nil? || provider[:config].nil?
        next errors.add(:value, :id_type_or_config_missing)
      end

      provider_instance = Code0::Identities::IdentityProvider.for_type(provider[:type]).new(provider[:config].compact)

      begin
        provider_instance.validate_config!
      rescue Code0::Identities::MissingConfigurationError
        errors.add(:value, :missing_identity_provider_config)
      rescue Code0::Identities::InvalidConfigurationError
        errors.add(:value, :invalid_identity_provider_config)
      end
    end
  end

  def self.assert_settings_present!(records = ApplicationSetting.all)
    missing_settings = SETTINGS.keys - records.map(&:setting)
    return if missing_settings.empty?

    logger.error 'Some application settings are missing. Create them with the seed.'
    logger.error 'bundle exec rake db:seed_fu FILTER=01_application_settings'
    raise MissingApplicationSettings,
          "Missing application settings: #{missing_settings.inspect}"
  end

  def self.current
    records = ApplicationSetting.all
    assert_settings_present!(records)

    overrides = Sagittarius::Configuration.application_setting_overrides

    records.each_with_object(ApplicationSettings.new) do |record, acc|
      acc[record.setting] = overrides.fetch(record.setting.to_sym, record.value)
    end
  end
end
