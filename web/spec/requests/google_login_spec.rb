require "rails_helper"

RSpec.describe "Logging in with Google", :aggregate_failures, type: :request do
  let(:google_error) { "Could not log you in with Google. Please try again." }
  let(:unverified_error) { "Could not log you in with Google because your Google email is not verified." }

  # OmniAuth test mode answers the request phase with a redirect to the callback, which runs the login.
  def log_in_with_google
    post user_google_oauth2_omniauth_authorize_path
    follow_redirect!
  end

  def log_in_with_password(email: "me@example.com", password: "password")
    post user_session_path, params: { user: { email:, password: } }
  end

  def logged_in_user_email
    get root_path
    response.parsed_body.at_css("#current_user_email")&.text
  end

  def expect_login_required
    get root_path
    expect(response).to redirect_to(new_user_session_path)
  end

  def expect_refused_with(message)
    expect(response).to redirect_to(new_user_session_path)
    expect(flash[:alert]).to eq(message)
    expect_login_required
  end

  def set_cookie_header(name)
    Array(response.headers["Set-Cookie"]).join("\n").lines.find { |line| line.start_with?("#{name}=") }
  end

  describe "the login page" do
    let(:google_form) do
      get new_user_session_path
      response.parsed_body.at_css("form[action='#{user_google_oauth2_omniauth_authorize_path}']")
    end

    it "has a Log in with Google button" do
      expect(google_form.at_css("button")&.text).to eq("Log in with Google")
    end

    it "starts the Google login with a POST" do
      expect(google_form["method"]).to eq("post")
    end

    # Turbo would follow the redirect to Google with fetch, which Google's cross-origin page refuses.
    it "leaves the redirect to Google to the browser rather than Turbo" do
      expect(google_form["data-turbo"]).to eq("false")
    end
  end

  describe "starting the Google login" do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    before { mock_google_account }

    it "goes to Google when the POST carries the CSRF token from the login page" do
      get new_user_session_path
      token = response.parsed_body.at_css("form[action='#{user_google_oauth2_omniauth_authorize_path}'] " \
        "input[name=authenticity_token]")["value"]

      post user_google_oauth2_omniauth_authorize_path, params: { authenticity_token: token }

      expect(response).to redirect_to(user_google_oauth2_omniauth_callback_path)
    end

    it "is refused without a valid CSRF token" do
      post user_google_oauth2_omniauth_authorize_path

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "is not started by a GET" do
      get user_google_oauth2_omniauth_authorize_path

      expect(response).to have_http_status(:not_found)
    end
  end

  context "with an unknown verified Google email" do
    before { mock_google_account(uid: "google-uid-1", email: "new@example.com") }

    let(:created_user) { User.find_by(email: "new@example.com") }

    it "creates one user linked to the Google account" do
      expect { log_in_with_google }.to change(User, :count).by(1)
      expect(created_user).to have_attributes(provider: "google_oauth2", uid: "google-uid-1")
    end

    it "creates a confirmed user without a password" do
      log_in_with_google

      expect(created_user).to be_confirmed
      expect(created_user.encrypted_password).to eq("")
    end

    it "sends no confirmation email" do
      expect { log_in_with_google }.not_to have_enqueued_mail
    end

    it "lands on / logged in" do
      log_in_with_google

      expect(response).to redirect_to(root_path)
      expect(logged_in_user_email).to eq("new@example.com")
    end

    it "leaves a user that cannot log in with any password" do
      log_in_with_google
      delete destroy_user_session_path

      log_in_with_password(email: "new@example.com", password: "password")
      expect(response.body).to include("Invalid email or password.")
    end
  end

  context "with the verified email of a confirmed user with a password" do
    let!(:user) { create_confirmed_user(email: "me@example.com") }

    before { mock_google_account(uid: "google-uid-1", email: "me@example.com") }

    it "links that user to the Google account without creating a user" do
      expect { log_in_with_google }.not_to change(User, :count)
      expect(user.reload).to have_attributes(provider: "google_oauth2", uid: "google-uid-1")
    end

    it "lands on / logged in as that user" do
      log_in_with_google

      expect(response).to redirect_to(root_path)
      expect(logged_in_user_email).to eq("me@example.com")
    end

    it "keeps the user's password working" do
      log_in_with_google
      delete destroy_user_session_path

      log_in_with_password
      expect(response).to redirect_to(root_path)
    end

    it "matches the email regardless of case" do
      mock_google_account(uid: "google-uid-1", email: "Me@Example.COM")

      expect { log_in_with_google }.not_to change(User, :count)
      expect(user.reload.uid).to eq("google-uid-1")
    end
  end

  context "with the verified email of an unconfirmed user with a password" do
    let!(:user) { create_unconfirmed_user(email: "me@example.com", password: "password") }

    before do
      mock_google_account(uid: "google-uid-1", email: "me@example.com")
      log_in_with_google
    end

    it "links and confirms that user" do
      expect(user.reload).to be_confirmed.and have_attributes(provider: "google_oauth2", uid: "google-uid-1")
    end

    it "lands on / logged in as that user" do
      expect(response).to redirect_to(root_path)
      expect(logged_in_user_email).to eq("me@example.com")
    end

    # Whoever set that password never proved they own the email, so it must not open the account now.
    it "drops the password set before confirmation" do
      delete destroy_user_session_path

      log_in_with_password
      expect(response.body).to include("Invalid email or password.")
      expect_login_required
    end
  end

  context "with a Google account already linked to a user" do
    let!(:user) { create_google_user(uid: "google-uid-1", email: "me@example.com") }

    it "logs in to the same user without creating another" do
      mock_google_account(uid: "google-uid-1", email: "me@example.com")

      expect { log_in_with_google }.not_to change(User, :count)
      expect(logged_in_user_email).to eq("me@example.com")
    end

    context "when the user changed their Clippy email" do
      before do
        user.tap(&:skip_reconfirmation!).update!(email: "changed@example.com")
        mock_google_account(uid: "google-uid-1", email: "me@example.com")
      end

      it "finds the user by Google account" do
        log_in_with_google

        expect(logged_in_user_email).to eq("changed@example.com")
      end

      it "logs in to that user even when another user has the Google email" do
        other_user = create_confirmed_user(email: "me@example.com")

        log_in_with_google

        expect(logged_in_user_email).to eq("changed@example.com")
        expect(other_user.reload.uid).to be_nil
      end
    end

    it "logs in to the linked user even when Google now reports the email unverified" do
      mock_unverified_google_account(uid: "google-uid-1", email: "me@example.com")

      log_in_with_google

      expect(logged_in_user_email).to eq("me@example.com")
    end
  end

  context "with the verified email of a user linked to another Google account" do
    let!(:user) { create_google_user(uid: "google-uid-1", email: "me@example.com") }

    before do
      mock_google_account(uid: "google-uid-2", email: "me@example.com")
      log_in_with_google
    end

    it("refuses with an error on the login page") { expect_refused_with(google_error) }
    it("keeps the existing link") { expect(user.reload.uid).to eq("google-uid-1") }
    it("sets no remember cookie") { expect(set_cookie_header("remember_user_token")).to be_nil }
  end

  context "with an unverified Google email" do
    before { mock_unverified_google_account(uid: "google-uid-1", email: "me@example.com") }

    it "creates no user" do
      expect { log_in_with_google }.not_to change(User, :count)
    end

    it "refuses with an error on the login page" do
      log_in_with_google

      expect_refused_with(unverified_error)
    end

    it "sets no remember cookie" do
      log_in_with_google

      expect(set_cookie_header("remember_user_token")).to be_nil
    end

    it "does not link, confirm or clear the password of an unconfirmed user with that email" do
      user = create_unconfirmed_user(email: "me@example.com")

      expect { log_in_with_google }.not_to(change { user.reload.attributes })
    end
  end

  context "with a locked account linked to the Google account" do
    let!(:user) { create_google_user(uid: "google-uid-1", email: "me@example.com").tap(&:lock_access!) }

    before { mock_google_account(uid: "google-uid-1", email: "me@example.com") }

    it "refuses with the generic Google error, which does not reveal the lock" do
      log_in_with_google

      expect_refused_with(google_error)
    end

    it "does not count the refused login as a failed attempt" do
      expect { log_in_with_google }.not_to(change { user.reload.failed_attempts })
    end

    it "leaves no return path, so the next login lands on /" do
      log_in_with_google
      user.unlock_access!

      log_in_with_google
      expect(response).to redirect_to(root_path)
    end

    it "logs in once the account is unlocked" do
      user.unlock_access!

      log_in_with_google

      expect(logged_in_user_email).to eq("me@example.com")
    end
  end

  context "with the verified email of a locked, unconfirmed user not linked to Google" do
    let!(:user) { create_unconfirmed_user(email: "me@example.com").tap(&:lock_access!) }

    before { mock_google_account(uid: "google-uid-1", email: "me@example.com") }

    it "refuses with the generic Google error" do
      log_in_with_google

      expect_refused_with(google_error)
    end

    it "does not link, confirm or clear the password of that user" do
      expect { log_in_with_google }.not_to(change { user.reload.attributes })
    end
  end

  context "with an account that has 3 failed password attempts" do
    let!(:user) { create_confirmed_user(email: "me@example.com") }

    before do
      3.times { log_in_with_password(password: "wrong-password") }
      mock_google_account(uid: "google-uid-1", email: "me@example.com")
    end

    # Only password logins count. A successful login of any kind starts the count again.
    it "logs in with Google and starts the count again rather than adding to it" do
      expect { log_in_with_google }.to change { user.reload.failed_attempts }.from(3).to(0)
      expect(logged_in_user_email).to eq("me@example.com")
    end
  end

  {
    "a cancelled consent" => :access_denied,
    "another Google failure" => :invalid_credentials
  }.each do |case_name, error|
    context "with #{case_name}" do
      before do
        mock_google_failure(error)
        log_in_with_google
      end

      it("refuses with an error on the login page") { expect_refused_with(google_error) }
      it("sets no remember cookie") { expect(set_cookie_header("remember_user_token")).to be_nil }
    end
  end

  describe "remember me" do
    let(:remember_cookie) { set_cookie_header("remember_user_token") }

    {
      "a Google-only user" => -> { create_google_user },
      "a user with a password" => -> { create_confirmed_user }
    }.each do |case_name, create_user|
      context "with #{case_name}" do
        before do
          instance_exec(&create_user)
          mock_google_account(uid: "google-uid-1", email: "me@example.com")
          log_in_with_google
        end

        it "sets a remember cookie that expires in 2 weeks" do
          expect(Time.httpdate(remember_cookie[/expires=([^;]+)/i, 1])).to be_within(1.minute).of(2.weeks.from_now)
        end

        it("sets an HttpOnly remember cookie") { expect(remember_cookie).to match(/;\s*httponly/i) }
        it("sets a SameSite=Lax remember cookie") { expect(remember_cookie).to match(/;\s*samesite=lax/i) }
      end
    end

    context "with a Google-only user" do
      let!(:user) { create_google_user(uid: "google-uid-1") }

      before do
        mock_google_account(uid: "google-uid-1", email: "me@example.com")
        log_in_with_google
        cookies.delete("_web_session")
      end

      it "keeps the user logged in after the browser drops the session" do
        travel 13.days
        get root_path

        expect(response).to have_http_status(:ok)
      end

      it "no longer logs in after 2 weeks" do
        travel 2.weeks + 1.minute

        expect_login_required
      end

      # The cookie is signed, not encrypted, so the browser can read what it holds.
      it "does not reveal the Google uid in the remember cookie" do
        jar = ActionDispatch::TestRequest.create.cookie_jar
        jar["remember_user_token"] = cookies["remember_user_token"]
        cookie_content = jar.signed["remember_user_token"].to_s

        expect(cookie_content).to include(user.id.to_s)
        expect(cookie_content).not_to include("google-uid-1")
      end

      it "stops working once the user sets a password" do
        user.update!(password: "password")

        expect_login_required
      end
    end
  end
end
