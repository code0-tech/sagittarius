# frozen_string_literal: true

module Users
  class PasswordResetRequestService
    include Sagittarius::Database::Transactional

    attr_reader :user, :captcha

    def initialize(user, captcha: nil)
      @user = user
      @captcha = captcha
    end

    def execute
      captcha_response = ValidateCaptchaService.new(captcha).execute
      return captcha_response unless captcha_response.success?

      if user.nil?
        return ServiceResponse.success(payload: 'Sent password reset email') # Do not reveal whether user exists
      end

      UserMailer.with(
        user: user,
        verification_code: user.generate_token_for(:password_reset)
      ).password_reset.deliver_later

      AuditService.audit(
        :password_reset_requested,
        author_id: user.id,
        entity: user,
        target: user,
        details: {
          email: user.email,
        }
      )

      ServiceResponse.success(payload: 'Sent password reset email')
    end
  end
end
