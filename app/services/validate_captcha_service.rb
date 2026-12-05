# frozen_string_literal: true

class ValidateCaptchaService
  include Code0::ZeroTrack::Memoize
  include Code0::ZeroTrack::Loggable

  attr_reader :captcha_input

  def initialize(captcha_input)
    @captcha_input = captcha_input
  end

  def execute
    return ServiceResponse.success(payload: :captcha_disabled) unless captcha_provider[:enabled]
    return ServiceResponse.error(error_code: :captcha_required) unless captcha_input

    if captcha_provider[:cloudflare_turnstile]
      validate_cloudflare_turnstile(captcha_provider[:cloudflare_turnstile])
    else
      ServiceResponse.error(error_code: :captcha_failed, details: 'Invalid configuration')
    end
  end

  private

  def validate_cloudflare_turnstile(config)
    client = Faraday.new(
      {
        url: 'https://challenges.cloudflare.com',
        request: {
          open_timeout: 1,
          read_timeout: 2,
          write_timeout: 2,
        },
      }
    ) do |f|
      f.request :retry, { methods: [:post], exceptions: Faraday::Retry::Middleware::DEFAULT_EXCEPTIONS + [Faraday::ConnectionFailed] }
      f.request :json
      f.response :json
    end

    response = client.post('/turnstile/v0/siteverify', {
                             secret: config[:secret_key],
                             response: captcha_input[:cloudflare_turnstile_response],
                             idempotency_key: SecureRandom.uuid_v7,
                           })

    body = response.body
    if response.success? && body.is_a?(Hash) && body['success'] == true
      ServiceResponse.success(payload: :captcha_passed)
    else
      logger.info(message: 'Captcha validation failed', error_codes: response.body['error-codes'])
      ServiceResponse.error(error_code: :captcha_failed, details: response.body['error-codes'])
    end
  rescue Faraday::Error => e
    logger.error(message: 'Failed to validate captcha', exception: e)
    ServiceResponse.error(error_code: :captcha_failed, details: 'Internal error')
  end

  def captcha_provider
    memoize(:captcha_provider) do
      ApplicationSetting.current[:captcha_provider]
    end
  end
end
