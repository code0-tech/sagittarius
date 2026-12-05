# frozen_string_literal: true

module Types
  module Input
    class CaptchaInput < BaseInputObject
      description 'Input type for captcha responses'

      argument :cloudflare_turnstile_response, GraphQL::Types::String,
               required: false,
               description: 'The response for the Cloudflare Turnstile challenge'

      require_one_of %i[cloudflare_turnstile_response]
    end
  end
end
