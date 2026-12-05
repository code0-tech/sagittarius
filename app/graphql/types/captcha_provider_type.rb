# frozen_string_literal: true

module Types
  class CaptchaProviderType < BaseObject
    class CloudflareTurnstile < CaptchaProviderBasicType::CloudflareTurnstileBasic
      field :secret_key, GraphQL::Types::String,
            null: false,
            description: 'The secret key for validation'
    end

    description 'Application setting configuration for the captcha provider'

    field :enabled, GraphQL::Types::Boolean,
          null: false,
          description: 'Whether the configured captcha provider is enabled or not'

    field :cloudflare_turnstile, CloudflareTurnstile,
          null: true,
          description: 'Configuration for Cloudflare Turnstile'
  end
end
