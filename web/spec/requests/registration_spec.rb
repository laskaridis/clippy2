require "rails_helper"

RSpec.describe "Registration", type: :request do
  def sign_up(email: "new@example.com", password: "password", password_confirmation: password)
    post user_registration_path, params: { user: { email:, password:, password_confirmation: } }
  end

  # The error paragraph in the closest block around the field.
  def field_error(field)
    response.parsed_body.at_xpath("//input[@id='#{field}']/ancestor::div[p][1]/p")&.text
  end

  before { ActionMailer::Base.deliveries.clear }

  it "shows a form with email, password and password confirmation" do
    get new_user_registration_path

    expect(response.parsed_body.css("input").pluck("name"))
      .to include("user[email]", "user[password]", "user[password_confirmation]")
  end

  context "with valid details" do
    let(:email) { ActionMailer::Base.deliveries.sole }

    before { perform_enqueued_jobs { sign_up } }

    it("creates an unconfirmed user") { expect(User.sole).not_to be_confirmed }
    it("sends the confirmation email to that address") { expect(email.to).to eq([ "new@example.com" ]) }
    it("sends it from the app's sender") { expect(email[:from].to_s).to eq(Rails.configuration.x.mailer_from) }

    it "links to the confirmation page from the email" do
      expect(email.body.to_s).to include("/users/confirmation?confirmation_token=")
    end

    it "asks to check the email" do
      expect(flash[:notice]).to match(/confirmation link has been sent to your email/i)
    end

    it("goes to the login page") { expect(response).to redirect_to(new_user_session_path) }

    it "does not log the user in" do
      get root_path

      expect(response).to redirect_to(new_user_session_path)
    end
  end

  describe "sending the confirmation email" do
    it "enqueues it as a background job instead of sending it during the request", :aggregate_failures do
      expect { sign_up }.to have_enqueued_mail(Devise::Mailer, :confirmation_instructions)
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "enqueues nothing when the registration fails" do
      expect { sign_up(email: "not-an-email") }.not_to have_enqueued_mail
    end
  end

  context "with an email already taken in a different case" do
    before do
      create_confirmed_user(email: "me@example.com")
      sign_up(email: "ME@example.com")
    end

    it("creates no user") { expect(User.count).to eq(1) }
    it("responds with 422") { expect(response).to have_http_status(:unprocessable_content) }
    it("says the email is taken") { expect(field_error(:user_email)).to eq("Email has already been taken") }
  end

  context "with an invalid email, a short password and a mismatched confirmation" do
    before { sign_up(email: "not-an-email", password: "short", password_confirmation: "different") }

    it("creates no user") { expect(User.count).to eq(0) }
    it("responds with 422") { expect(response).to have_http_status(:unprocessable_content) }
    it("explains the email error next to it") { expect(field_error(:user_email)).to eq("Email is invalid") }

    it "explains the password error next to it" do
      expect(field_error(:user_password)).to eq("Password is too short (minimum is 8 characters)")
    end

    it "explains the confirmation error next to it" do
      expect(field_error(:user_password_confirmation)).to eq("Password confirmation doesn't match Password")
    end
  end
end
