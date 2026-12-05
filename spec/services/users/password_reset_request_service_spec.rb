# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Users::PasswordResetRequestService do
  subject(:service_response) do
    described_class.new(current_user).execute
  end

  let(:current_user) { create(:user) }

  context 'when user does not exist' do
    let(:current_user) { nil }

    it { is_expected.to be_success }
    it { expect(service_response.payload).to eq('Sent password reset email') }
  end

  context 'when user and params are valid' do
    it { is_expected.to be_success }
    it { expect(service_response.payload).to eq('Sent password reset email') }

    it do
      is_expected.to create_audit_event(
        :password_reset_requested,
        author_id: current_user.id,
        entity_type: 'User',
        details: {
          email: current_user.email,
        },
        target_type: 'User'
      )
    end

    it_behaves_like 'sends an email' do
      let(:token) { SecureRandom.base64(10) }
      before do
        # rubocop:disable-next RSpec/AnyInstance -- No other way to mock this
        allow_any_instance_of(User).to receive(:generate_token_for).with(:password_reset).and_return(token)
      end

      let(:mailer_class) { UserMailer }
      let(:mail_method) { :password_reset }
      let(:mail_params) { { verification_code: token, user: instance_of(User) } }
    end
  end

  context 'when captcha is given' do
    subject(:service_response) { described_class.new(current_user, captcha: captcha).execute }

    let(:captcha) { { cloudflare_turnstile_response: 'x' } }

    before do
      allow(ValidateCaptchaService).to receive(:new).with(captcha).and_return(
        instance_double(ValidateCaptchaService, execute: captcha_response)
      )
    end

    context 'when captcha validation fails' do
      let(:captcha_response) { ServiceResponse.error(error_code: :captcha_failed) }

      it { is_expected.to be_error }
      it { expect(service_response.payload[:error_code]).to eq(:captcha_failed) }
      it { is_expected.not_to create_audit_event(:password_reset_requested) }

      context 'when user does not exist' do
        let(:current_user) { nil }

        it { expect(service_response.payload[:error_code]).to eq(:captcha_failed) }
      end
    end

    context 'when captcha validation succeeds' do
      let(:captcha_response) { ServiceResponse.success(payload: :captcha_passed) }

      it { is_expected.to be_success }
      it { expect(service_response.payload).to eq('Sent password reset email') }
    end
  end
end
