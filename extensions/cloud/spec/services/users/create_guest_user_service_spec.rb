# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Users::CreateGuestUserService do
  subject(:service_response) do
    described_class.new(current_authentication, email: email, captcha: captcha).execute
  end

  let(:email) { generate(:email) }
  let(:captcha) { nil }

  before do
    stub_application_settings(user_registration_enabled: true)
  end

  shared_examples 'does not create a guest user' do
    before { current_authentication }

    it { is_expected.to be_error }

    it 'does not create a user' do
      expect { service_response }.not_to change { User.count }
    end

    it { expect { service_response }.not_to create_audit_event }
  end

  context 'when authenticated as crater' do
    let!(:crater_user) { create(:user, :crater) }
    let(:current_authentication) do
      Sagittarius::Authentication.new(:crater, CLOUD::ApplicationController::CraterToken.new(user: crater_user))
    end

    it { is_expected.to be_success }

    it 'creates a guest user' do
      expect { service_response }.to change { User.count }.by(1)
    end

    it 'sets the guest user type' do
      expect(service_response.payload).to be_guest
    end

    it 'sets email and generates a username from it' do
      expect(service_response.payload.username).to eq(email.split('@').first)
      expect(service_response.payload.email).to eq(email)
    end

    it do
      is_expected.to create_audit_event(
        :guest_user_created,
        author_id: crater_user.id,
        entity_type: 'User',
        details: { 'username' => email.split('@').first, 'email' => email },
        target_type: 'global'
      )
    end

    it_behaves_like 'sends an email' do
      let(:mailer_class) { GuestUserMailer }
      let(:mail_method) { :guest_user_created }
      let(:mail_params) { { user: an_instance_of(User) } }
    end

    context 'when the generated username is already taken' do
      let!(:existing_user) { create(:user, username: email.split('@').first) }

      it 'appends a random suffix to make it unique' do
        expect(service_response.payload.username).to start_with(email.split('@').first)
        expect(service_response.payload.username).not_to eq(existing_user.username)
      end
    end

    context 'when user registration is disabled' do
      before { stub_application_settings(user_registration_enabled: false) }

      it_behaves_like 'does not create a guest user'

      it { expect(service_response.message).to eq('User registration is disabled') }
      it { expect(service_response.payload[:error_code]).to eq(:registration_disabled) }
    end

    context 'when captcha is given' do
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

        it 'does not create a user' do
          expect { service_response }.not_to change { User.count }
        end

        context 'when user registration is disabled' do
          before { stub_application_settings(user_registration_enabled: false) }

          it 'rejects before checking the captcha' do
            expect(service_response.payload[:error_code]).to eq(:registration_disabled)
            expect(ValidateCaptchaService).not_to have_received(:new)
          end
        end
      end

      context 'when captcha validation succeeds' do
        let(:captcha_response) { ServiceResponse.success(payload: :captcha_passed) }

        it { is_expected.to be_success }
        it { expect { service_response }.to change { User.count }.by(1) }
      end
    end
  end

  context 'when not authenticated as crater' do
    let(:current_authentication) { create_authentication(create(:user)) }

    it_behaves_like 'does not create a guest user'
  end

  context 'when anonymous' do
    let(:current_authentication) { create_authentication(nil) }

    it_behaves_like 'does not create a guest user'
  end
end
