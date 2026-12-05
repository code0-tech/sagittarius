# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'userPasswordResetRequest Mutation' do
  include GraphqlHelpers

  subject(:mutate!) { post_graphql mutation, variables: variables }

  let(:mutation) do
    <<~QUERY
      mutation($input: UsersPasswordResetRequestInput!) {
        usersPasswordResetRequest(input: $input) {
          #{error_query}
          message
        }
      }
    QUERY
  end

  let(:current_user) { create(:user, email_verified_at: Time.zone.now) }
  let(:email) { current_user.email }
  let(:input) do
    {
      email: email,
    }
  end

  let(:variables) { { input: input } }

  it 'sends reset email' do
    mutate!

    expect(graphql_data_at(:users_password_reset_request, :message)).to be_present
    message = graphql_data_at(:users_password_reset_request, :message)

    expect(message).to eq('Sent password reset email')

    is_expected.to create_audit_event(
      :password_reset_requested,
      author_id: current_user.id,
      entity_id: current_user.id,
      entity_type: 'User',
      details: { email: current_user.email },
      target_id: current_user.id,
      target_type: 'User'
    )
  end

  context 'when users email is not verified' do
    let(:current_user) { create(:user, email_verified_at: nil) }

    it do
      mutate!

      is_expected.not_to create_audit_event(:password_reset_requested)
    end
  end

  context 'when a captcha provider is enabled' do
    let(:captcha_provider) do
      { enabled: true, cloudflare_turnstile: { sitekey: 'sitekey', secret_key: 'secret' } }
    end
    let(:captcha) { { cloudflareTurnstileResponse: 'turnstile-token' } }

    before do
      stub_application_settings(captcha_provider: captcha_provider)
    end

    context 'when no captcha is given' do
      it 'returns captcha_required and sends no email' do
        mutate!

        expect(graphql_data_at(:users_password_reset_request, :message)).to be_nil
        expect(graphql_data_at(:users_password_reset_request, :errors, :error_code)).to include('CAPTCHA_REQUIRED')
        is_expected.not_to create_audit_event(:password_reset_requested)
      end
    end

    context 'when the captcha is invalid' do
      let(:input) { { email: email, captcha: captcha } }

      before do
        allow(ValidateCaptchaService).to receive(:new).and_return(
          instance_double(ValidateCaptchaService,
                          execute: ServiceResponse.error(error_code: :captcha_failed,
                                                         details: ['invalid-input-response']))
        )
      end

      it 'returns captcha_failed and sends no email' do
        mutate!

        expect(graphql_data_at(:users_password_reset_request, :message)).to be_nil
        expect(graphql_data_at(:users_password_reset_request, :errors, :error_code)).to include('CAPTCHA_FAILED')
        is_expected.not_to create_audit_event(:password_reset_requested)
      end
    end

    context 'when the captcha is valid' do
      let(:input) { { email: email, captcha: captcha } }

      before do
        allow(ValidateCaptchaService).to receive(:new).and_return(
          instance_double(ValidateCaptchaService, execute: ServiceResponse.success(payload: :captcha_passed))
        )
      end

      it 'sends the reset email' do
        mutate!

        expect(graphql_data_at(:users_password_reset_request, :message)).to eq('Sent password reset email')
        is_expected.to create_audit_event(:password_reset_requested, entity_id: current_user.id)
      end
    end
  end
end
