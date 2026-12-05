# frozen_string_literal: true

module Types
  module Input
    class CaptchaProviderInputType < BaseInputObject
      class CloudflareTurnstile < BaseInputObject
        description 'Configuration for Cloudflare Turnstile'

        argument :sitekey, GraphQL::Types::String,
                 required: true,
                 description: 'The public sitekey'

        argument :secret_key, GraphQL::Types::String,
                 required: true,
                 description: 'The secret key for validation'
      end

      description 'Application setting configuration for the captcha provider'

      argument :enabled, GraphQL::Types::Boolean,
               required: true,
               description: 'Set whether the configured captcha provider is enabled or not'

      argument :cloudflare_turnstile, CloudflareTurnstile,
               required: false,
               description: 'Configuration for Cloudflare Turnstile'
    end
  end
end
