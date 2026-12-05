# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ValidateCaptchaService do
  subject(:service_response) { described_class.new(captcha_input).execute }

  let(:captcha_input) { { cloudflare_turnstile_response: 'turnstile-token' } }
  let(:stubs) { Faraday::Adapter::Test::Stubs.new }
  let(:turnstile_config) { { sitekey: 'sitekey', secret_key: 'secret' } }
  let(:captcha_provider) { { enabled: true, cloudflare_turnstile: turnstile_config } }

  before do
    stub_application_settings(captcha_provider: captcha_provider)

    allow(Faraday).to receive(:new).and_wrap_original do |original, *args, &block|
      original.call(*args) do |f|
        block&.call(f)
        f.adapter :test, stubs
      end
    end
  end

  context 'when captcha is disabled' do
    let(:captcha_provider) { { enabled: false } }

    it { is_expected.to be_success }
    it { expect(service_response.payload).to eq(:captcha_disabled) }

    context 'when no input is given' do
      let(:captcha_input) { nil }

      it { is_expected.to be_success }
    end

    it 'does not contact the provider' do
      service_response

      expect(Faraday).not_to have_received(:new)
    end
  end

  context 'when captcha is enabled' do
    context 'when no input is given' do
      let(:captcha_input) { nil }

      it { is_expected.to be_error }
      it { expect(service_response.payload[:error_code]).to eq(:captcha_required) }

      it 'does not contact the provider' do
        service_response

        expect(Faraday).not_to have_received(:new)
      end
    end

    context 'when no provider is configured' do
      let(:captcha_provider) { { enabled: true } }

      it { is_expected.to be_error }
      it { expect(service_response.payload[:error_code]).to eq(:captcha_failed) }
      it { expect(service_response.payload[:details]).to eq('Invalid configuration') }
    end

    context 'when using cloudflare turnstile' do
      let(:request_bodies) { [] }

      def stub_siteverify(status: 200, body: {})
        stubs.post('/turnstile/v0/siteverify') do |env|
          request_bodies << JSON.parse(env.body)
          [status, { 'Content-Type' => 'application/json' }, body.to_json]
        end
      end

      context 'when the challenge is solved' do
        before { stub_siteverify(body: { success: true }) }

        it { is_expected.to be_success }
        it { expect(service_response.payload).to eq(:captcha_passed) }

        it 'sends secret, response and idempotency key to cloudflare' do
          service_response

          expect(request_bodies.size).to eq(1)
          expect(request_bodies.first).to include(
            'secret' => 'secret',
            'response' => 'turnstile-token',
            'idempotency_key' => be_present
          )
        end
      end

      context 'when the challenge is rejected' do
        before { stub_siteverify(body: { success: false, 'error-codes': ['invalid-input-response'] }) }

        it { is_expected.to be_error }
        it { expect(service_response.payload[:error_code]).to eq(:captcha_failed) }
        it { expect(service_response.payload[:details]).to eq(['invalid-input-response']) }
      end

      context 'when cloudflare cannot be reached' do
        before do
          stubs.post('/turnstile/v0/siteverify') { raise Faraday::ConnectionFailed, 'connection failed' }
        end

        it { is_expected.to be_error }
        it { expect(service_response.payload[:error_code]).to eq(:captcha_failed) }
        it { expect(service_response.payload[:details]).to eq('Internal error') }
      end

      context 'when the request times out' do
        before do
          stubs.post('/turnstile/v0/siteverify') { raise Faraday::TimeoutError, 'timeout' }
        end

        it { is_expected.to be_error }
        it { expect(service_response.payload[:error_code]).to eq(:captcha_failed) }
        it { expect(service_response.payload[:details]).to eq('Internal error') }
      end
    end
  end
end
