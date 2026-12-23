require "rails_helper"

RSpec.describe "Request log", :aggregate_failures, type: :request do
  let(:extension_headers) { { "Origin" => "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" } }

  def request_line
    expect(collected_lines.size).to eq(1)
    JSON.parse(collected_lines.first)
  end

  it "has one line per request with the id of its trace" do
    sign_in create_confirmed_user
    get root_path

    expect(request_line).to include("method" => "GET", "path" => "/", "controller" => "ClippingsController",
      "action" => "index", "status" => 200, "trace_id" => request_span.hex_trace_id)
  end

  describe "requests refused by Devise" do
    it "have the 401 the API answers" do
      get api_v1_clippings_path(url: "https://private.example/page"), headers: extension_headers

      expect(response).to have_http_status(:unauthorized)
      expect(request_line).to include("path" => "/api/v1/clippings", "controller" => "Api::V1::ClippingsController",
        "action" => "index", "status" => 401, "trace_id" => request_span.hex_trace_id)
      expect(logged_output).not_to include("private.example")
    end

    it "have the redirect to the login" do
      get root_path

      expect(request_line).to include("path" => "/", "controller" => "ClippingsController", "status" => 302)
    end

    it "have the 422 of a failed login, without a line for the login page shown again" do
      post user_session_path, params: { user: { email: "someone@example.com", password: "s3cret" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(request_line).to include("method" => "POST", "path" => "/users/sign_in", "action" => "create",
        "status" => 422)
      expect(collected_lines.first).not_to match(/someone|s3cret/)
    end

    it "have the redirect after the session timed out" do
      sign_in create_confirmed_user
      get root_path
      travel(3.weeks) { get root_path }

      expect(collected_lines.map { |line| JSON.parse(line)["status"] }).to eq([ 200, 302 ])
    end
  end

  describe "sensitive values" do
    it "leaves out password reset tokens" do
      get edit_user_password_path(reset_password_token: "s3cret")

      expect(request_line).to include("path" => "/users/password/edit", "status" => 200)
      expect(collected_lines.first).not_to include("s3cret")
    end

    it "leaves out the code and state Google sends back" do
      mock_google_account
      get user_google_oauth2_omniauth_callback_path(code: "s3cret-code", state: "s3cret-state")

      expect(request_line).to include("path" => "/users/auth/google_oauth2/callback")
      expect(collected_lines.first).not_to include("s3cret")
    end

    it "leaves out the query of the page a login returns to" do
      user = create_confirmed_user
      get root_path(token: "s3cret")
      post user_session_path, params: { user: { email: user.email, password: user.password } }

      expect(response).to redirect_to(root_path(token: "s3cret"))
      expect(collected_lines).to match([ String, a_string_including(%("location":"#{root_url}")) ])
    end

    # A JSON body sent as a form arrives as the name of a parameter.
    it "leaves out the names of unexpected parameters" do
      sign_in create_confirmed_user
      delete user_registration_path, params: '{"password":"s3cret"}'

      expect(request_line).to include("controller" => "Users::RegistrationsController", "action" => "destroy")
      expect(collected_lines.first).not_to include("s3cret")
    end

    it "keeps only the type of an exception" do
      sign_in(user = create_confirmed_user)
      allow(user).to receive(:clippings).and_raise(ArgumentError, "s3cret")
      expect { get root_path }.to raise_error(ArgumentError)

      expect(request_line).to include("status" => 500, "error" => "ArgumentError")
      expect(collected_lines.first).not_to include("s3cret")
    end
  end

  describe "messages that are not request lines" do
    it "are not collected when they hold SQL values or emails" do
      create_confirmed_user(email: "someone@example.com")
      perform_enqueued_jobs { post user_password_path, params: { user: { email: "someone@example.com" } } }

      expect(logged_output).to include("someone@example.com", "reset_password_token=")
      expect(request_line).to include("path" => "/users/password")
      expect(collected_lines.first).not_to match(/someone|token/)
    end

    it "are not collected when they quote a malformed request body" do
      json = { "Content-Type" => "application/json" }
      expect { post user_session_path, params: %({\n"password": s3cret\n}), headers: json }.to raise_error(/parsing/)

      expect(logged_output).to include("s3cret")
      expect(collected_lines.join).not_to include("s3cret")
    end
  end
end
