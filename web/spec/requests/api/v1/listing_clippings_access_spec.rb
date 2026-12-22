require "rails_helper"

RSpec.describe "Access to GET /api/v1/clippings", type: :request do
  let!(:user) { create_confirmed_user }
  let(:page_url) { "https://secret-host.example/secret-path?secret-query=1" }
  # Matches any part of the page's URL, raw or encoded.
  let(:page_url_trace) { /secret-(host|path|query)/ }

  before { user.clippings.create!(text: "Some text", url: page_url) }

  def log_in
    post user_session_path, params: { user: { email: "me@example.com", password: "password" } }
  end

  def list(accept: "*/*", origin: nil, params: { url: page_url })
    get api_v1_clippings_path, params:, headers: { "Accept" => accept, "Origin" => origin }
  end

  def json
    response.parsed_body
  end

  # Logs in and returns the cursor of a list with older clippings.
  def find_cursor
    20.times { user.clippings.create!(text: "Some text", url: page_url) }
    log_in
    list
    json.fetch("next_cursor")
  end

  shared_examples "a JSON refusal" do |status, body|
    it("responds with #{status}") { expect(response).to have_http_status(status) }
    it("does not redirect") { expect(response.location).to be_nil }
    it("responds in JSON") { expect(response.media_type).to eq("application/json") }
    it("has only the error") { expect(json).to match(body) }

    it "keeps no trace of the page URL or the request in the session" do
      expect(session.to_hash.to_json).not_to match(Regexp.union(page_url_trace, "/api/"))
    end
  end

  # A client that names no format, a browser and an API client.
  [
    nil, "*/*", "text/html", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", "application/json"
  ].each do |accept|
    context "without a login, with Accept #{accept.inspect}" do
      before { list(accept:) }

      it_behaves_like "a JSON refusal", :unauthorized, "error" => String
    end
  end

  it "has no path with a format suffix, which would override JSON" do
    get "#{api_v1_clippings_path}.html", params: { url: page_url }

    expect(response).to have_http_status(:not_found)
  end

  context "with a login that ended, without asking for JSON" do
    before { log_in }

    context "when logged out" do
      before do
        delete destroy_user_session_path
        list
      end

      it_behaves_like "a JSON refusal", :unauthorized, "error" => String
    end

    context "when the session timed out" do
      before do
        travel 2.weeks + 1.minute
        list
      end

      it_behaves_like "a JSON refusal", :unauthorized, "error" => String
    end

    context "when the account is locked" do
      before do
        user.lock_access!
        list
      end

      it_behaves_like "a JSON refusal", :unauthorized, "error" => String
    end

    context "when the account is no longer confirmed" do
      before do
        user.update!(confirmed_at: nil)
        list
      end

      it_behaves_like "a JSON refusal", :unauthorized, "error" => String
    end
  end

  it "refuses a cursor from an earlier answer after logout" do
    cursor = find_cursor
    delete destroy_user_session_path

    list(params: { url: page_url, cursor: })

    expect([ response.status, json ]).to match([ 401, { "error" => String } ])
  end

  it "checks the login before the parameters" do
    list(params: {})

    expect(response).to have_http_status(:unauthorized)
  end

  it "leads to the clippings list on the login after a refusal" do
    list

    log_in

    expect(response).to redirect_to(root_path)
  end

  [ "text/html", "*/*" ].each do |accept|
    it "leaves HTML pages redirecting to the login and back, with Accept #{accept}" do
      get root_path(page: 2), headers: { "Accept" => accept }
      login_redirect = response.location
      log_in

      expect([ login_redirect, response.location ]).to eq([ new_user_session_url, root_url(page: 2) ])
    end
  end

  [ nil, "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" ].each do |origin|
    it "answers a logged-in request with Origin #{origin.inspect}" do
      log_in

      list(origin:)

      expect([ response.status, json["clippings"].size ]).to eq([ 200, 1 ])
    end
  end

  # session_spec.rb covers more foreign origins, which the same rule refuses.
  [ "https://evil.example", "null" ].each do |origin|
    context "with a login and the foreign Origin #{origin.inspect}" do
      before do
        log_in
        list(origin:)
      end

      it_behaves_like "a JSON refusal", :forbidden, { "error" => "forbidden_origin" }
    end
  end

  context "with a foreign Origin and no login" do
    before { list(origin: "https://evil.example") }

    it_behaves_like "a JSON refusal", :forbidden, { "error" => "forbidden_origin" }
  end

  it "checks the Origin before the parameters" do
    list(origin: "https://evil.example", params: {})

    expect(response).to have_http_status(:forbidden)
  end

  describe "privacy" do
    let(:log) { StringIO.new }
    # Production logs at info level. At debug level the SQL log holds the page URL, which is accepted.
    let(:info_logger) { ActiveSupport::Logger.new(log, level: :info) }

    after { Rails.logger.stop_broadcasting_to(info_logger) }

    def list_and_capture_log(**request)
      Rails.logger.broadcast_to(info_logger)
      list(**request)
      log.string
    end

    # The path and parameters must be logged, so that an empty log does not pass.
    def expect_request_without_page_url(logged)
      expect([ logged.scan(/Started GET|Parameters:/), logged[page_url_trace] ])
        .to eq([ [ "Started GET", "Parameters:" ], nil ])
    end

    it "saves no clipping when listing" do
      log_in

      expect { list(params: { url: "#{page_url}&new=1" }) }.not_to change(Clipping, :count)
    end

    it "keeps no trace of the page URL in the session when listing" do
      log_in

      list

      expect(session.to_hash.to_json).not_to match(page_url_trace)
    end

    it "keeps the page URL out of the log when listing with a cursor" do
      cursor = find_cursor

      expect_request_without_page_url(list_and_capture_log(params: { url: page_url, cursor: }))
    end

    it "keeps the page URL out of the log when refusing a request without a login" do
      expect_request_without_page_url(list_and_capture_log)
    end

    {
      "listing" => {},
      "refusing a cursor" => { params: { url: "https://secret-host.example/", cursor: "x" } },
      "refusing a list as url" => { params: { url: [ "https://secret-host.example/" ] } },
      "refusing an object as url" => { params: { url: { a: "https://secret-host.example/" } } },
      "refusing a foreign Origin" => { origin: "https://evil.example" }
    }.each do |action, request|
      it "keeps the page URL out of the log when #{action}" do
        log_in

        expect_request_without_page_url(list_and_capture_log(**request))
      end
    end
  end
end
