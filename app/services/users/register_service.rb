# frozen_string_literal: true

module Users
  class RegisterService
    include Sagittarius::Database::Transactional
    include Code0::ZeroTrack::Loggable

    attr_reader :username, :email, :password, :captcha

    def initialize(username, email, password, captcha: nil)
      @username = username
      @email = email
      @password = password
      @captcha = captcha
    end

    def execute
      unless ApplicationSetting.current[:user_registration_enabled]
        return ServiceResponse.error(message: 'User registration is disabled', error_code: :registration_disabled)
      end

      captcha_response = ValidateCaptchaService.new(captcha).execute
      return captcha_response unless captcha_response.success?

      transactional do |t|
        user = User.create(username: username, email: email, password: password, enforce_password_policy: true)
        user.ensure_namespace
        unless user.persisted?
          return ServiceResponse.error(message: 'User is invalid', error_code: :invalid_user, details: user.errors)
        end

        validate_user_limit!(t)

        user_session = UserSession.create(user: user)
        unless user_session.persisted?
          t.rollback_and_return! ServiceResponse.error(message: 'UserSession is invalid',
                                                       error_code: :invalid_user_session,
                                                       details: user_session.errors)
        end

        email_verification_response = EmailVerificationSendService.new(
          Sagittarius::Authentication.new(:session, user_session),
          user
        ).execute

        unless email_verification_response.success?
          t.rollback_and_return! ServiceResponse.error(message: 'Failed to send verification email',
                                                       error_code: :email_verification_send_failed,
                                                       details: email_verification_response.payload)
        end

        AuditService.audit(
          :user_registered,
          author_id: user.id,
          entity: user,
          details: { username: username, email: email },
          target: user
        )

        logger.info(message: 'Created new user', user_id: user.id, username: user.username)
        ServiceResponse.success(payload: user_session)
      end
    end

    protected

    def validate_user_limit!(*)
      # overridden in EE
    end
  end
end

Users::RegisterService.prepend_extensions
