require "rails_helper"

RSpec.describe "GET /api/v1/session", type: :request do
  let!(:user) { User.create!(email_address: "me@example.com", password: "password") }
  let(:extension_origin) { "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" }

  def log_in
    post session_path, params: { email_address: "me@example.com", password: "password" }
  end

  def check_session(origin: extension_origin)
    headers = { "Accept" => "application/json" }
    headers["Origin"] = origin if origin
    get api_v1_session_path, headers:
  end

  def json
    response.parsed_body
  end

  context "with a valid session and the extension's Origin" do
    before { log_in }

    it "returns 204 with an empty body" do
      check_session

      expect(response).to have_http_status(:no_content)
      expect(response.body).to be_empty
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

  context "without a valid session" do
    it "returns 401 JSON, not a redirect, when there is no session cookie" do
      check_session

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "unauthenticated")
    end

    it "returns 401 JSON after logging out" do
      log_in
      delete session_path

      check_session

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "unauthenticated")
    end
  end

  # Chrome sends no Origin on a GET from the extension, because host_permissions bypass CORS.
  context "without an Origin" do
    it "returns 204 with a valid session" do
      log_in

      check_session(origin: nil)

      expect(response).to have_http_status(:no_content)
    end

    it "returns 401 JSON, not a redirect, without a session" do
      check_session(origin: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "unauthenticated")
    end
  end

  context "from an origin other than the extension" do
    before { log_in }

    [
      "https://evil.example",
      "chrome-extension://ponmlkjihgfedcbaponmlkjihgfedcba",
      "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}x",
      "xchrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}",
      "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}.evil.example",
      "null"
    ].each do |origin|
      it "returns 403 JSON, not a redirect, for Origin #{origin.inspect}" do
        check_session(origin:)

        expect(response).to have_http_status(:forbidden)
        expect(json).to eq("error" => "forbidden_origin")
      end
    end

    it "checks the Origin before the session" do
      delete session_path

      check_session(origin: "https://evil.example")

      expect(response).to have_http_status(:forbidden)
      expect(json).to eq("error" => "forbidden_origin")
    end
  end
end
