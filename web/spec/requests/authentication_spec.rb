require "rails_helper"

RSpec.describe "Authentication", type: :request do
  let!(:user) { create_confirmed_user }

  def log_in(email: "me@example.com", password: "password", remember_me: "0")
    post user_session_path, params: { user: { email:, password:, remember_me: } }
  end

  def set_cookie_header(name)
    Array(response.headers["Set-Cookie"]).join("\n").lines.find { |line| line.start_with?("#{name}=") }
  end

  def expect_login_required
    get root_path
    expect(response).to redirect_to(new_user_session_path)
  end

  describe "the login page" do
    it "is where a logged-out visit to / is sent" do
      get root_path

      expect(response).to redirect_to(new_user_session_path)
    end

    it "links to sign up" do
      get new_user_session_path

      expect(response.parsed_body.at_css("a[href='#{new_user_registration_path}']")&.text).to eq("Sign up")
    end

    it "checks Remember me by default" do
      get new_user_session_path

      expect(response.parsed_body.at_css("input[type=checkbox][name='user[remember_me]']")["checked"]).to be_present
    end
  end

  describe "logging in" do
    it "lands on / with 303 See Other" do
      log_in

      expect(response).to redirect_to(root_path).and have_http_status(:see_other)
    end

    it "opens the clippings list" do
      log_in

      get root_path
      expect(response).to have_http_status(:ok)
    end

    {
      "a wrong password" => { password: "wrong-password" },
      "an unknown email" => { email: "nobody@example.com" }
    }.each do |case_name, credentials|
      context "with #{case_name}" do
        before { log_in(**credentials) }

        it("stays on the login page with 422") { expect(response).to have_http_status(:unprocessable_content) }
        it("shows a generic error") { expect(response.body).to include("Invalid email or password.") }
        it("does not log in") { expect_login_required }
      end
    end

    context "with an unconfirmed account" do
      before do
        User.create!(email: "new@example.com", password: "password")
        log_in(email: "new@example.com")
      end

      it("asks to confirm the email first") { expect(flash[:alert]).to match(/confirm your email/i) }
      it("does not log in") { expect_login_required }
    end
  end

  describe "remember me" do
    context "when checked" do
      before { log_in(remember_me: "1") }

      let(:remember_cookie) { set_cookie_header("remember_user_token") }

      it "sets a remember cookie that expires in 2 weeks" do
        expect(Time.httpdate(remember_cookie[/expires=([^;]+)/i, 1])).to be_within(1.minute).of(2.weeks.from_now)
      end

      it("sets an HttpOnly remember cookie") { expect(remember_cookie).to match(/;\s*httponly/i) }
      it("sets a SameSite=Lax remember cookie") { expect(remember_cookie).to match(/;\s*samesite=lax/i) }

      it "signs the remember cookie" do
        expect(cookies["remember_user_token"]).to match(/--\h+\z/)
      end

      it "keeps the user logged in after the browser drops the session" do
        cookies.delete("_web_session")

        travel 13.days
        get root_path

        expect(response).to have_http_status(:ok)
      end
    end

    context "when unchecked" do
      before { log_in }

      let(:session_cookie) { set_cookie_header("_web_session") }

      it("sets no remember cookie") { expect(set_cookie_header("remember_user_token")).to be_nil }
      it("sets a session cookie that ends with the browser") { expect(session_cookie).not_to match(/expires|max-age/i) }
      it("sets an HttpOnly session cookie") { expect(session_cookie).to match(/;\s*httponly/i) }
      it("sets a SameSite=Lax session cookie") { expect(session_cookie).to match(/;\s*samesite=lax/i) }

      it "keeps the session alive just under 2 weeks without requests" do
        travel 2.weeks - 1.minute
        get root_path

        expect(response).to have_http_status(:ok)
      end

      # Devise logs the user out and sends them back to the page they asked for, which then needs a login.
      it "asks to log in again after 2 weeks without requests" do
        travel 2.weeks + 1.minute
        get root_path
        follow_redirect!

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe "logging out" do
    before { log_in(remember_me: "1") }

    it "goes to the login page with 303 See Other" do
      delete destroy_user_session_path

      expect(response).to redirect_to(new_user_session_path).and have_http_status(:see_other)
    end

    it "requires logging in again to visit /" do
      delete destroy_user_session_path

      expect_login_required
    end

    it "does not accept the remember cookie from before logging out" do
      remember_cookie_before_logout = cookies["remember_user_token"]
      delete destroy_user_session_path

      cookies["remember_user_token"] = remember_cookie_before_logout

      expect_login_required
    end
  end

  describe "CSRF protection" do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    context "with a login without an authenticity token" do
      before { log_in }

      it("rejects it") { expect(response).to have_http_status(:unprocessable_content) }
      it("does not log in") { expect_login_required }
    end

    context "with a sign-up without an authenticity token" do
      before do
        post user_registration_path, params: {
          user: { email: "new@example.com", password: "password", password_confirmation: "password" }
        }
      end

      it("rejects it") { expect(response).to have_http_status(:unprocessable_content) }
      it("does not create the user") { expect(User.exists?(email: "new@example.com")).to be(false) }
    end

    context "with a logout without an authenticity token" do
      before do
        sign_in user
        delete destroy_user_session_path
      end

      it("rejects it") { expect(response).to have_http_status(:unprocessable_content) }
    end
  end

  describe "routes" do
    %w[ /session/new /registration/new /users/password/new ].each do |path|
      it "does not serve #{path}" do
        get path

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
