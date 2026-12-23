require "rails_helper"

RSpec.describe "Login metrics", :aggregate_failures, type: :request do
  def log_in(email: "me@example.com", password: "password")
    post user_session_path, params: { user: { email:, password:, remember_me: "1" } }
  end

  def log_in_with_google
    post user_google_oauth2_omniauth_authorize_path
    follow_redirect!
  end

  def expect_counted(**logins)
    expect(counted(Yabeda.clippy.logins_total)).to eq(logins.transform_keys { |result| { method:, result: } })
  end

  describe "with a password" do
    let(:method) { :password }
    let!(:user) { create_confirmed_user }

    it "count a success once, not the pages opened after it" do
      log_in
      2.times { get root_path }

      expect_counted(success: 1)
    end

    { "a wrong password" => { password: "made-up" }, "an unknown email" => { email: "made-up@example.com" },
      "no password" => { password: "" }, "no email" => { email: "" } }.each do |case_name, credentials|
      it "count #{case_name} as refused" do
        log_in(**credentials)

        expect_counted(refused: 1)
      end
    end

    it "count an unconfirmed account as unconfirmed only when the password is right" do
      create_unconfirmed_user(email: "new@example.com")
      log_in(email: "new@example.com")
      log_in(email: "new@example.com", password: "made-up")

      expect_counted(unconfirmed: 1, refused: 1)
    end

    it "count a locked account as refused, even with the right password" do
      user.lock_access!
      log_in

      expect_counted(refused: 1)
    end

    # Devise tries the cookie first and then does not check the password.
    it "count a locked account with a remember cookie as refused once" do
      log_in
      cookies.delete("_web_session")
      user.reload.lock_access!
      log_in

      expect_counted(success: 1, refused: 1)
    end

    it "count a success when the lock has expired" do
      user.lock_access!
      travel 61.minutes
      log_in

      expect_counted(success: 1)
    end

    it "count an attempt over the limit as rate_limited" do
      allow(Users::SessionsController.cache_store).to receive(:increment)
        .and_return(Rails.configuration.x.login_rate_limit + 1)
      log_in

      expect_counted(rate_limited: 1)
    end
  end

  describe "with Google" do
    let(:method) { :google }

    it "count a success once, for a new and for a known user" do
      mock_google_account
      2.times { log_in_with_google }
      get root_path

      expect_counted(success: 2)
    end

    it "count a login cancelled at Google as cancelled" do
      mock_google_failure(:access_denied)
      log_in_with_google

      expect_counted(cancelled: 1)
    end

    # Whoever calls the callback chooses the error.
    it "count any other error as failed, without its text" do
      mock_google_failure(:"made-up")
      log_in_with_google

      expect_counted(failed: 1)
    end

    it "count an email Google has not verified as unverified_email" do
      mock_unverified_google_account
      log_in_with_google

      expect_counted(unverified_email: 1)
    end

    it "count a locked account as account_refused" do
      create_google_user.lock_access!
      mock_google_account
      log_in_with_google

      expect_counted(account_refused: 1)
    end

    it "count an account linked to another Google account as account_refused" do
      create_google_user(uid: "google-uid-2")
      mock_google_account
      log_in_with_google

      expect_counted(account_refused: 1)
    end
  end

  describe "after a login" do
    let(:method) { :password }

    before do
      create_confirmed_user
      log_in
    end

    it "leave out the remembered login of a new session" do
      cookies.delete("_web_session")
      get root_path
      expect(response).to have_http_status(:ok)

      expect_counted(success: 1)
    end

    # Devise only sends a logged-in user away from an HTML login. Any other format reaches the controller.
    it "leave out another one that checks no password" do
      %i[ html json ].each { |format| post user_session_path(format:) }
      cookies.delete("_web_session")
      post user_session_path(format: :json)

      expect_counted(success: 1)
    end
  end

  describe "leave out" do
    let(:user) { create_confirmed_user }

    it "a page that needs a login" do
      get root_path

      expect_counted
    end

    it "a session that ends because the account was locked" do
      sign_in user
      get root_path
      user.lock_access!
      get root_path

      expect_counted
    end

    it "confirming the email" do
      get user_confirmation_path(confirmation_token: create_unconfirmed_user.confirmation_token)

      expect_counted
    end

    it "a password reset of an unconfirmed account, which Devise refuses to log in" do
      token = create_unconfirmed_user.send_reset_password_instructions
      put user_password_path, params: { user: { reset_password_token: token, password: "changed-it" } }
      expect(response).to redirect_to(new_user_session_path)

      expect_counted
    end

    it "being logged in by a password reset" do
      token = user.send_reset_password_instructions
      put user_password_path, params: { user: { reset_password_token: token, password: "changed-it" } }
      expect(response).to redirect_to(root_path)

      expect_counted
    end
  end
end
