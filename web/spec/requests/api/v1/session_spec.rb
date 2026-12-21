require "rails_helper"

RSpec.describe "GET /api/v1/session", type: :request do
  let!(:user) { create_confirmed_user }

  let(:extension_origin) { "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" }

  def log_in
    post user_session_path, params: { user: { email: "me@example.com", password: "password" } }
  end

  def log_out
    delete destroy_user_session_path
  end

  def check_session(origin: extension_origin, accept: "application/json")
    headers = {}
    headers["Accept"] = accept if accept
    headers["Origin"] = origin if origin
    get api_v1_session_path, headers:
  end

  def json
    response.parsed_body
  end

  shared_examples "an unauthenticated JSON response" do
    it("responds with 401") { expect(response).to have_http_status(:unauthorized) }
    it("does not redirect") { expect(response.location).to be_nil }
    it("responds in JSON") { expect(response.media_type).to eq("application/json") }
    it("explains why in JSON") { expect(response.body).to eq(%({"error":"unauthenticated"})) }
  end

  shared_examples "a forbidden origin JSON response" do
    it("responds with 403, not a redirect") { expect(response).to have_http_status(:forbidden) }
    it("explains why in JSON") { expect(json).to eq("error" => "forbidden_origin") }
  end

  context "with a valid session and the extension's Origin" do
    before { log_in }

    context "when checked" do
      before { check_session }

      it("responds with 204") { expect(response).to have_http_status(:no_content) }
      it("returns an empty body") { expect(response.body).to be_empty }
    end

    context "when forgery protection is enabled" do
      around do |example|
        ActionController::Base.allow_forgery_protection = true
        example.run
      ensure
        ActionController::Base.allow_forgery_protection = false
      end

      it "does not require an authenticity token" do
        ActionController::Base.allow_forgery_protection = false
        log_in
        ActionController::Base.allow_forgery_protection = true

        check_session

        expect(response).to have_http_status(:no_content)
      end
    end
  end

  context "without a session cookie" do
    before { check_session }

    it_behaves_like "an unauthenticated JSON response"
  end

  # The extension always asks for JSON, but a 401 must not depend on it.
  context "without a session cookie or an Accept header" do
    before { check_session(accept: nil) }

    it_behaves_like "an unauthenticated JSON response"
  end

  context "when logged out" do
    before do
      log_in
      log_out
      check_session
    end

    it_behaves_like "an unauthenticated JSON response"
  end

  context "when the session timed out after 2 weeks without requests" do
    before do
      log_in
      travel 2.weeks + 1.minute
      check_session
    end

    it_behaves_like "an unauthenticated JSON response"
  end

  context "when the account is no longer confirmed" do
    before do
      log_in
      user.update!(confirmed_at: nil)
      check_session
    end

    it_behaves_like "an unauthenticated JSON response"
  end

  context "when the account is locked after logging in" do
    before do
      log_in
      user.lock_access!
      check_session
    end

    it_behaves_like "an unauthenticated JSON response"
  end

  # Chrome sends no Origin on a GET from the extension, because host_permissions bypass CORS.
  context "without an Origin" do
    it "returns 204 with a valid session" do
      log_in

      check_session(origin: nil)

      expect(response).to have_http_status(:no_content)
    end

    context "without a session" do
      before { check_session(origin: nil) }

      it_behaves_like "an unauthenticated JSON response"
    end
  end

  context "with an Origin other than the extension's" do
    before { log_in }

    [
      "https://evil.example",
      "chrome-extension://ponmlkjihgfedcbaponmlkjihgfedcba",
      "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}x",
      "xchrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}",
      "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}.evil.example",
      "null"
    ].each do |origin|
      context "with Origin #{origin.inspect}" do
        before { check_session(origin:) }

        it_behaves_like "a forbidden origin JSON response"
      end
    end

    # The Origin is checked before the session.
    context "without a session either" do
      before do
        log_out
        check_session(origin: "https://evil.example")
      end

      it_behaves_like "a forbidden origin JSON response"
    end
  end
end
