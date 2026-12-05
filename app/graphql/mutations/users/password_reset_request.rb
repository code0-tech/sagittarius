# frozen_string_literal: true

module Mutations
  module Users
    class PasswordResetRequest < BaseMutation
      description 'Request an password reset'

      argument :email, String, required: true,
                               description: 'Email of the user to reset the password'

      argument :captcha, Types::Input::CaptchaInput, required: false, description: 'The captcha challenge response'

      field :message, String, null: true,
                              description: 'A message indicating the result of the password reset request'

      def resolve(email:, captcha: nil)
        user = User.where(email: email).where.not(email_verified_at: nil).first
        ::Users::PasswordResetRequestService.new(
          user,
          captcha: captcha
        ).execute.to_mutation_response(success_key: :message)
      end
    end
  end
end
