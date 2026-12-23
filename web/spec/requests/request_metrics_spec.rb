require "rails_helper"

RSpec.describe "Request metrics", :aggregate_failures, type: :request do
  let(:extension_headers) { { "Origin" => "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" } }

  it "count each request by controller, action, status, format and method" do
    sign_in create_confirmed_user
    get root_path

    expect(counted_requests).to eq(request_labels => 1)
  end

  it "leave out the health check" do
    get rails_health_check_path

    expect(response).to have_http_status(:ok)
    expect(counted_requests).to be_empty
  end

  it "count a request that raised as a 500" do
    sign_in(user = create_confirmed_user)
    allow(user).to receive(:clippings).and_raise(ArgumentError)
    expect { get root_path }.to raise_error(ArgumentError)

    expect(counted_requests).to eq(request_labels(status: 500) => 1)
  end

  describe "requests refused by Devise" do
    it "have the 401 the API answers" do
      get api_v1_clippings_path(url: "https://private.example/page"), headers: extension_headers

      expect(counted_requests).to eq(
        request_labels(controller: "Api::V1::ClippingsController", status: 401, format: :json) => 1
      )
    end

    it "have the redirect to the login" do
      get root_path

      expect(counted_requests).to eq(request_labels(status: 302) => 1)
    end

    it "have the 422 of a failed login, without counting the login page shown again" do
      post user_session_path, params: { user: { email: "someone@example.com", password: "s3cret" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(counted_requests).to eq(
        request_labels(controller: "Users::SessionsController", action: "create", status: 422, method: "post") => 1
      )
    end
  end

  describe "values a user can choose freely" do
    let(:made_up_labels) { request_labels.transform_values { "made-up" } }

    it "are not counted as paths" do
      get "/made/up"

      expect(response).to have_http_status(:not_found)
      expect(counted_requests).to be_empty
    end

    it "do not become labels when they are parameters" do
      get new_user_session_path(format: "made-up", controller: "made-up", action: "made-up", _method: "made-up")

      expect(counted_requests.size).to eq(1)
      expect(counted_requests.keys.to_s).not_to include("made")
    end

    # OmniAuth calls the controller of a failed login without the router, so nothing overrides these parameters.
    it "do not become labels when a Google login fails" do
      mock_google_failure(:access_denied)
      get user_google_oauth2_omniauth_callback_path, params: made_up_labels

      expect(counted_requests).to eq(request_labels(
        controller: "Users::OmniauthCallbacksController", action: "failure", status: 302, format: nil
      ) => 1)
    end

    it "do not become labels when they are a malformed body" do
      headers = { "Content-Type" => "application/json" }
      expect { post user_session_path, params: "{made-up", headers: }.to raise_error(/parsing/)

      expect(counted_requests).to eq(
        request_labels(controller: "Users::SessionsController", action: "create", status: 400, method: "post") => 1
      )
    end

    [ {}, { "X-Requested-With" => "XMLHttpRequest" } ].each do |headers|
      it "do not become labels when they are an Accept header with #{headers.presence || "no others"}" do
        get new_user_session_path, headers: headers.merge("Accept" => "made/up")

        expect(counted_requests.size).to eq(1)
        expect(counted_requests.keys.to_s).not_to include("made")
      end
    end
  end
end
