# frozen_string_literal: true

module Types
  class CaptchaProviderBasicType < BaseObject
    class CloudflareTurnstileBasic < BaseObject
      description 'Configuration for Cloudflare Turnstile'

      field :sitekey, GraphQL::Types::String,
            null: false,
            description: 'The public sitekey'
    end

    description 'Public configuration for the captcha provider'

    field :enabled, GraphQL::Types::Boolean,
          null: false,
          description: 'Whether the configured captcha provider is enabled or not'

    field :cloudflare_turnstile, CloudflareTurnstileBasic,
          null: true,
          description: 'Configuration for Cloudflare Turnstile'
  end
end
