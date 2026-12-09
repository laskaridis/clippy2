require "rails_helper"

RSpec.describe "Authentication", type: :request do
  let!(:user) { User.create!(email_address: "me@example.com", password: "password") }

  def log_in(email_address: "me@example.com", password: "password")
    post session_path, params: { email_address:, password: }
  end

  def session_cookie_header
    Array(response.headers["Set-Cookie"]).join("\n").lines.find { |line| line.start_with?("session_id=") }
  end

  describe "logging in" do
    it "sets a persistent session cookie" do
      log_in

      expires_at = Time.httpdate(session_cookie_header[/expires=([^;]+)/i, 1])
      expect(expires_at).to be > 1.year.from_now
    end

    it "sets an HttpOnly session cookie" do
      log_in

      expect(session_cookie_header).to match(/;\s*httponly/i)
    end

    it "sets a SameSite=Lax session cookie" do
      log_in

      expect(session_cookie_header).to match(/;\s*samesite=lax/i)
    end

    it "creates a session for the user" do
      expect { log_in }.to change { user.sessions.count }.by(1)
    end

    context "with wrong credentials" do
      before { log_in(password: "wrong-password") }

      it("does not start a session") { expect(Session.count).to eq(0) }
      it("does not set a session cookie") { expect(session_cookie_header).to be_nil }
    end

    context "with more than 10 attempts within 3 minutes" do
      # The test environment caches nothing, so the rate limit's counter is stubbed past its limit.
      before do
        allow(SessionsController.cache_store).to receive(:increment).and_return(11)
        log_in
      end

      it("does not start a session") { expect(Session.count).to eq(0) }

      it("sends the user back to the login page") { expect(response).to redirect_to(new_session_path) }
      it("tells the user to try again later") { expect(flash[:alert]).to eq("Try again later.") }
    end
  end

  describe "logging out" do
    before { log_in }

    it "ends the session" do
      expect { delete session_path }.to change(Session, :count).by(-1)
    end

    it "requires logging in again to visit /" do
      delete session_path

      get root_path
      expect(response).to redirect_to(new_session_path)
    end

    it "does not accept the session cookie from before logging out" do
      session_id_before_logout = cookies[:session_id]
      delete session_path

      cookies[:session_id] = session_id_before_logout
      get root_path

      expect(response).to redirect_to(new_session_path)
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
      it("does not start a session") { expect(Session.count).to eq(0) }
    end

    context "with a sign-up without an authenticity token" do
      before do
        post registration_path, params: {
          user: { email_address: "new@example.com", password: "password", password_confirmation: "password" }
        }
      end

      it("rejects it") { expect(response).to have_http_status(:unprocessable_content) }
      it("does not create the user") { expect(User.exists?(email_address: "new@example.com")).to be(false) }
    end
  end

  it "has no password reset routes" do
    paths = Rails.application.routes.routes.map { |route| route.path.spec.to_s }

    expect(paths.grep(/password/i)).to be_empty
  end
end
