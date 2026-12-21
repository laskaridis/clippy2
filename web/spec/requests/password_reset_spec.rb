require "rails_helper"

RSpec.describe "Resetting a forgotten password", :aggregate_failures, type: :request do
  let!(:user) { create_confirmed_user }
  let(:instructions_sent) do
    "If your email address exists in our database, you will receive a password recovery link at your email address " \
      "in a few minutes."
  end
  let(:reset_link_path) do
    ActionMailer::Base.deliveries.last.body.to_s[%r{/users/password/edit\?reset_password_token=[^"]+}]
  end

  def request_reset(email: "me@example.com")
    post user_password_path, params: { user: { email: } }
  end

  def open_reset_link(email: "me@example.com")
    perform_enqueued_jobs { request_reset(email:) }
    get reset_link_path
  end

  # Submits the form on the current page, which carries the token from the link.
  def set_new_password(password: "new-password", password_confirmation: password)
    reset_password_token = response.parsed_body.at_css("input[name='user[reset_password_token]']")["value"]
    put user_password_path, params: { user: { reset_password_token:, password:, password_confirmation: } }
  end

  def log_in(email: "me@example.com", password: "password")
    post user_session_path, params: { user: { email:, password: } }
  end

  def log_out
    delete destroy_user_session_path
  end

  def set_cookie_header(name)
    Array(response.headers["Set-Cookie"]).join("\n").lines.find { |line| line.start_with?("#{name}=") }
  end

  # Takes the browser's location rather than redirect_to, which only looks at the default browser's response.
  def expect_login_required(browser = self)
    browser.get root_path
    expect(browser.response.location).to eq(new_user_session_url)
  end

  def expect_password(password, of: user)
    expect(of.reload.valid_password?(password)).to be(true)
  end

  it "is linked from the login page as Forgot your password?" do
    get new_user_session_path
    link = response.parsed_body.at_css("a[href='#{new_user_password_path}']")
    get new_user_password_path

    expect(link&.text).to eq("Forgot your password?")
    expect(response).to have_http_status(:ok)
  end

  describe "requesting a reset" do
    context "with the email of an account" do
      before { perform_enqueued_jobs { request_reset } }

      it "goes to the login page saying instructions are on their way" do
        expect(response).to redirect_to(new_user_session_path)
        expect(flash[:notice]).to eq(instructions_sent)
      end

      it "emails a reset link to the account" do
        expect(ActionMailer::Base.deliveries.map { |mail| [ mail.to, mail.subject ] })
          .to eq([ [ [ "me@example.com" ], "Reset password instructions" ] ])
        expect(reset_link_path).to be_present
      end
    end

    context "with an unknown email" do
      let(:outcomes) do
        %w[ nobody@example.com me@example.com ].index_with do |email|
          ActionMailer::Base.deliveries.clear
          perform_enqueued_jobs { request_reset(email:) }
          { status: response.status, location: response.location, notice: flash[:notice],
            emails_sent_to: ActionMailer::Base.deliveries.flat_map(&:to) }
        end
      end

      it "responds exactly as to a known email, without sending an email" do
        expect(outcomes["nobody@example.com"]).to eq(outcomes["me@example.com"].merge(emails_sent_to: []))
        expect(outcomes["me@example.com"][:emails_sent_to]).to eq([ "me@example.com" ])
      end
    end

    it "finds the account regardless of case and surrounding spaces" do
      perform_enqueued_jobs { request_reset(email: "  ME@Example.com ") }

      expect(ActionMailer::Base.deliveries.flat_map(&:to)).to eq([ "me@example.com" ])
    end
  end

  describe "setting a new password through the link" do
    before { open_reset_link }

    context "with a matching confirmation" do
      before { set_new_password }

      it "logs in" do
        expect(response).to redirect_to(root_path)
        get root_path
        expect(response).to have_http_status(:ok)
      end

      it "makes the new password, not the old one, log in" do
        log_out
        log_in(password: "password")
        expect(response).to have_http_status(:unprocessable_content)
        log_in(password: "new-password")
        expect(response).to redirect_to(root_path)
      end

      it("does not remember the browser") { expect(set_cookie_header("remember_user_token")).to be_nil }
    end

    context "with a confirmation that does not match" do
      before { set_new_password(password_confirmation: "different") }

      it "shows the error" do
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Password confirmation doesn&#39;t match Password")
      end

      it("keeps the password") { expect_password("password") }
      it("does not log in") { expect_login_required }

      it "still accepts the link once corrected" do
        set_new_password

        expect_password("new-password")
      end
    end

    context "with a link older than 6 hours" do
      before do
        travel 6.hours + 1.minute
        set_new_password
      end

      it "says the link expired" do
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Reset password token has expired, please request a new one")
      end

      it("keeps the password") { expect_password("password") }
      it("does not log in") { expect_login_required }
    end

    context "with a link already used" do
      before do
        set_new_password
        log_out
        get reset_link_path
        set_new_password(password: "another-password")
      end

      it "says the link is invalid" do
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Reset password token is invalid")
      end

      it("keeps the password set through it") { expect_password("new-password") }
      it("does not log in") { expect_login_required }
    end
  end

  it "accepts a link exactly 6 hours old" do
    freeze_time
    open_reset_link

    travel 6.hours
    set_new_password

    expect_password("new-password")
  end

  describe "other browsers logged in before the reset" do
    def log_in_other_browser(remember_me:)
      open_session do |browser|
        browser.post user_session_path,
          params: { user: { email: "me@example.com", password: "password", remember_me: } }
      end
    end

    it "logs out one without a remember cookie on its next request" do
      other_browser = log_in_other_browser(remember_me: "0")

      open_reset_link
      set_new_password

      expect_login_required(other_browser)
    end

    context "with a remember cookie" do
      let!(:other_browser) { log_in_other_browser(remember_me: "1") }

      before do
        open_reset_link
        set_new_password
      end

      it("logs it out on its next request") { expect_login_required(other_browser) }

      it "does not accept the remember cookie once the browser session ended" do
        other_browser.cookies.delete("_web_session")

        expect_login_required(other_browser)
      end
    end
  end

  describe "a user who only logs in with Google" do
    let!(:google_user) { create_google_user(email: "google@example.com") }

    def log_in_with_google(browser = self)
      mock_google_account(email: "google@example.com")
      browser.post user_google_oauth2_omniauth_authorize_path
      browser.follow_redirect!
    end

    context "when the password is set through the link" do
      before do
        open_reset_link(email: "google@example.com")
        set_new_password
        log_out
      end

      it "logs in with that password" do
        log_in(email: "google@example.com", password: "new-password")

        expect(response).to redirect_to(root_path)
      end

      it "still logs in with Google into the same account" do
        log_in_with_google
        get root_path

        expect(response.parsed_body.at_css("#current_user_email")&.text).to eq("google@example.com")
        expect(google_user.reload).to have_attributes(provider: "google_oauth2", uid: "google-uid-1")
      end
    end

    context "when another browser is remembered through Google" do
      let!(:other_browser) { open_session { |browser| log_in_with_google(browser) } }

      before do
        open_reset_link(email: "google@example.com")
        set_new_password
      end

      it("logs it out on its next request") { expect_login_required(other_browser) }

      it "does not accept the remember cookie once the browser session ended" do
        other_browser.cookies.delete("_web_session")

        expect_login_required(other_browser)
      end
    end
  end

  describe "a locked user" do
    before { user.lock_access!(send_instructions: false) }

    it "gets the reset email like everyone else" do
      perform_enqueued_jobs { request_reset }

      expect(flash[:notice]).to eq(instructions_sent)
      expect(ActionMailer::Base.deliveries.flat_map(&:to)).to eq([ "me@example.com" ])
    end

    it "is unlocked and logged in by the reset" do
      open_reset_link
      set_new_password

      expect(response).to redirect_to(root_path)
      expect(user.reload).not_to be_access_locked
    end
  end

  describe "an unconfirmed user" do
    let!(:unconfirmed_user) { create_unconfirmed_user(email: "new@example.com") }

    before do
      open_reset_link(email: "new@example.com")
      set_new_password
    end

    it("gets the new password") { expect_password("new-password", of: unconfirmed_user) }

    it "is not logged in until the email is confirmed" do
      expect(flash[:alert]).to match(/confirm your email/i)
      expect_login_required
    end
  end
end
