require "rails_helper"

RSpec.describe "Managing an account", :aggregate_failures, type: :request do
  let(:confirmation_sent) { /we need to verify your new email address/ }
  let(:confirmation_link_path) do
    ActionMailer::Base.deliveries.last.body.to_s[%r{/users/confirmation\?confirmation_token=[^"]+}]
  end
  let(:emails_sent_to) { ActionMailer::Base.deliveries.flat_map(&:to) }

  def log_in(browser = self, remember_me: "0")
    browser.post user_session_path, params: { user: { email: "me@example.com", password: "password", remember_me: } }
  end

  def log_in_with_google(browser = self)
    mock_google_account(uid: "google-uid-1", email: "me@example.com")
    browser.post user_google_oauth2_omniauth_authorize_path
    browser.follow_redirect!
  end

  def log_out
    delete destroy_user_session_path
  end

  def update_account(**user)
    put user_registration_path, params: { user: }
  end

  def account_page
    get edit_user_registration_path
    response.parsed_body
  end

  def logged_in_user_email(browser = self)
    browser.get root_path
    browser.response.parsed_body.at_css("#current_user_email")&.text
  end

  # Takes the browser's location rather than redirect_to, which only looks at the default browser's response.
  def expect_login_required(browser = self)
    browser.get root_path
    expect(browser.response.location).to eq(new_user_session_url)
  end

  def log_in_afresh(email:, password:)
    log_out
    post user_session_path, params: { user: { email:, password: } }
  end

  def expect_login_works(email:, password:)
    log_in_afresh(email:, password:)
    expect(response).to redirect_to(root_path)
  end

  def expect_login_refused(email:, password:)
    log_in_afresh(email:, password:)
    expect(response.body).to include("Invalid email or password.")
  end

  def expect_refused_with(message)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.at_css("#error_explanation").text).to include(message)
  end

  # The browser drops its session cookie when it restarts, leaving only the remember cookie.
  def restart(browser = self)
    browser.cookies.delete("_web_session")
  end

  describe "the account page" do
    it "is linked from the header as Account" do
      create_confirmed_user
      log_in
      get root_path

      expect(response.parsed_body.at_css("header a[href='#{edit_user_registration_path}']")&.text).to eq("Account")
    end

    it "sends a logged-out visitor to the login page" do
      get edit_user_registration_path

      expect(response).to redirect_to(new_user_session_path)
    end

    context "with a user with a password" do
      before do
        create_confirmed_user
        log_in
      end

      it "shows the email" do
        expect(account_page.at_css("#account_email")&.text).to eq("me@example.com")
        expect(response).to have_http_status(:ok)
      end

      it "has a form to change email and password and a Delete account button" do
        page = account_page

        expect(page.css("#account_form input").pluck("name"))
          .to include("user[email]", "user[password]", "user[password_confirmation]")
        expect(page.at_css("#delete_account_form button")&.text).to eq("Delete account")
      end

      it "asks for the current password to change the account and to delete it" do
        page = account_page

        expect(page.at_css("#account_form input[name='user[current_password]']")).to be_present
        expect(page.at_css("#delete_account_form input[name='user[current_password]']")).to be_present
      end
    end

    context "with a Google-only user" do
      before do
        create_google_user
        log_in_with_google
      end

      it "asks for no current password" do
        expect(account_page.css("input[name='user[current_password]']")).to be_empty
      end

      it "still has the Delete account button" do
        expect(account_page.at_css("#delete_account_form button")&.text).to eq("Delete account")
      end
    end
  end

  describe "a user with a password" do
    let!(:user) { create_confirmed_user }

    before { log_in }

    context "when changing the email with the correct current password" do
      before { perform_enqueued_jobs { update_account(email: "new@example.com", current_password: "password") } }

      it "sends a confirmation link to the new address only and says so" do
        expect(emails_sent_to).to eq([ "new@example.com" ])
        expect(confirmation_link_path).to be_present
        expect(flash[:notice]).to match(confirmation_sent)
      end

      it "shows the new address as waiting for confirmation" do
        expect(account_page.at_css("#pending_email").text).to include("new@example.com")
      end

      it "keeps the old email for login until the link is followed" do
        expect_login_works(email: "me@example.com", password: "password")
        expect_login_refused(email: "new@example.com", password: "password")
      end

      it "logs in only with the new email once the link is followed" do
        get confirmation_link_path

        expect_login_works(email: "new@example.com", password: "password")
        expect_login_refused(email: "me@example.com", password: "password")
      end
    end

    it "changes nothing and sends no email when the current password is wrong" do
      expect { update_account(email: "new@example.com", current_password: "wrong-password") }
        .not_to(change { user.reload.attributes })

      expect_refused_with("Current password is invalid")
      expect(enqueued_jobs).to be_empty
    end

    it "keeps the password when the current password is empty" do
      update_account(password: "new-password", password_confirmation: "new-password", current_password: "")

      expect_refused_with("Current password can't be blank")
      expect(user.reload.valid_password?("password")).to be(true)
    end

    it "refuses an email already used by another account" do
      other_user = create_confirmed_user(email: "other@example.com")

      expect { update_account(email: "other@example.com", current_password: "password") }
        .not_to(change { [ user.reload.attributes, other_user.reload.attributes ] })
      expect_refused_with("Email has already been taken")
    end

    it "refuses a new password whose confirmation does not match" do
      update_account(password: "new-password", password_confirmation: "different", current_password: "password")

      expect_refused_with("Password confirmation doesn't match Password")
      expect(user.reload.valid_password?("password")).to be(true)
    end

    # The user is already logged in, so a wrong current password is not a guess at the login.
    it "does not lock the account after repeated wrong current passwords" do
      6.times { update_account(email: "new@example.com", current_password: "wrong-password") }
      6.times { delete user_registration_path, params: { user: { current_password: "wrong-password" } } }

      expect(user.reload).not_to be_access_locked
      expect(user.failed_attempts).to eq(0)
    end

    context "when changing the password" do
      def change_password
        update_account(password: "new-password", password_confirmation: "new-password", current_password: "password")
      end

      it "makes only the new password log in" do
        change_password

        expect_login_refused(email: "me@example.com", password: "password")
        expect_login_works(email: "me@example.com", password: "new-password")
      end

      it "keeps this browser logged in" do
        change_password

        expect(logged_in_user_email).to eq("me@example.com")
      end

      it "logs out another browser on its next request" do
        other_browser = open_session { |browser| log_in(browser) }

        change_password

        expect_login_required(other_browser)
      end

      it "does not let another browser back in with its remember cookie" do
        other_browser = open_session { |browser| log_in(browser, remember_me: "1") }

        change_password
        restart(other_browser)

        expect_login_required(other_browser)
      end

      it "does not start remembering this browser when it was not remembered" do
        change_password
        restart

        expect_login_required
      end

      it "keeps this browser remembered across a restart when it was remembered" do
        log_out
        log_in(remember_me: "1")

        change_password
        restart

        expect(logged_in_user_email).to eq("me@example.com")
      end
    end
  end

  describe "a Google-only user" do
    let!(:user) { create_google_user }

    before { log_in_with_google }

    context "when setting a password with a matching confirmation" do
      before { update_account(password: "new-password", password_confirmation: "new-password") }

      it "logs in with email and that password" do
        expect(response).to redirect_to(root_path)
        expect_login_works(email: "me@example.com", password: "new-password")
      end

      it "still logs in with Google to the same account" do
        log_out
        log_in_with_google

        expect(logged_in_user_email).to eq("me@example.com")
        expect(user.reload).to have_attributes(provider: "google_oauth2", uid: "google-uid-1")
      end

      it "keeps this browser logged in, also across a restart" do
        expect(logged_in_user_email).to eq("me@example.com")

        restart
        expect(logged_in_user_email).to eq("me@example.com")
      end
    end

    it "logs out another browser logged in with Google once a password is set" do
      other_browser = open_session { |browser| log_in_with_google(browser) }

      update_account(password: "new-password", password_confirmation: "new-password")

      expect_login_required(other_browser)
      restart(other_browser)
      expect_login_required(other_browser)
    end

    {
      "a too short password" => [ "short", "short", "Password is too short (minimum is 8 characters)" ],
      "a mismatched confirmation" => [ "new-password", "different", "Password confirmation doesn't match Password" ]
    }.each do |case_name, (password, password_confirmation, message)|
      it "refuses #{case_name} and stays without a password" do
        update_account(password:, password_confirmation:)

        expect_refused_with(message)
        expect(user.reload).to be_google_only
      end
    end

    context "when changing the email" do
      before do
        perform_enqueued_jobs { update_account(email: "new@example.com", password: "", password_confirmation: "") }
      end

      it "sends a confirmation link to the new address and keeps the old email until then" do
        expect(flash[:notice]).to match(confirmation_sent)
        expect(emails_sent_to).to eq([ "new@example.com" ])
        expect(user.reload.email).to eq("me@example.com")
      end

      it "takes the new email once the link is followed" do
        get confirmation_link_path

        expect(user.reload.email).to eq("new@example.com")
      end
    end
  end
end
