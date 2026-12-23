require "rails_helper"

RSpec.describe "Tracing requests", :aggregate_failures, type: :request do
  let(:extension_headers) { { "Origin" => "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" } }

  def recorded_query
    Rack::Utils.parse_query(request_span.attributes["url.query"])
  end

  def recorded_status
    request_span.attributes["http.response.status_code"]
  end

  describe "sensitive URL parameters" do
    it "hides password reset tokens" do
      get edit_user_password_path(reset_password_token: "s3cret")

      expect(request_span.name).to eq("GET /users/password/edit")
      expect(recorded_query).to eq("reset_password_token" => "[FILTERED]")
      expect(exported_text).not_to include("s3cret")
    end

    it "hides them in requests that reach no controller" do
      get "/no-such-page?reset_password_token=s3cret&page=2"

      expect(recorded_status).to eq(404)
      expect(recorded_query).to eq("reset_password_token" => "[FILTERED]", "page" => "2")
      expect(exported_text).not_to include("s3cret")
    end

    it "hides the code and state Google sends back" do
      mock_google_account
      get user_google_oauth2_omniauth_callback_path(code: "s3cret-code", state: "s3cret-state")

      expect(recorded_query).to eq("code" => "[FILTERED]", "state" => "[FILTERED]")
      expect(exported_text).not_to include("s3cret")
    end

    it "hides the page URL the extension asks about" do
      sign_in create_confirmed_user
      get api_v1_clippings_path(url: "https://private.example/page"), headers: extension_headers

      expect(recorded_status).to eq(200)
      expect(exported_text).not_to include("private.example")
    end

    it "does not record where a request came from or is redirected to" do
      get root_path(token: "s3cret"), headers: { "Referer" => "http://www.example.com/?token=s3cret" }

      expect(response).to redirect_to(new_user_session_path)
      expect(exported_text).not_to include("s3cret")
    end
  end

  describe "queries" do
    let(:sql) { exported_spans.filter_map { |span| span.attributes["db.statement"] } }

    it "are recorded without their values" do
      post user_session_path, params: { user: { email: "someone@example.com", password: "wrong" } }

      expect(sql).to include(a_string_matching(/SELECT "users".* WHERE "users"."email" = \$\?/))
      expect(exported_text).not_to include("someone@example.com")
    end

    it "are recorded without values written into the SQL" do
      User.where("email = 'someone@example.com'").load

      expect(sql).to include(a_string_including("WHERE (email = ?)"))
      expect(exported_text).not_to include("someone@example.com")
    end
  end

  # Messages and stack traces quote values, and a stack trace also quotes the messages of the causes.
  describe "exceptions" do
    let(:exceptions) { exported_spans.flat_map { |span| span.events.to_a }.map(&:attributes) }

    # A mail server that refuses every email.
    def reject_recipient(message)
      mailer = instance_double(Mail::TestMailer, settings: {})
      allow(mailer).to receive(:deliver!).and_raise(Net::SMTPFatalError, message)
      allow(Mail::TestMailer).to receive(:new).and_return(mailer)
    end

    def expect_only_type(type, without:)
      expect(exceptions).to include({ "exception.type" => type })
      expect(exceptions.flat_map(&:keys).uniq).to eq([ "exception.type" ])
      expect(exported_text).not_to include(without)
    end

    it "keep only their type when a query fails" do
      create_confirmed_user(email: "someone@example.com")
      duplicate = User.new(email: "someone@example.com", password: "password")
      expect { User.transaction(requires_new: true) { duplicate.save!(validate: false) } }
        .to raise_error(ActiveRecord::RecordNotUnique, /someone@example.com/)

      expect_only_type("PG::UniqueViolation", without: "someone@example.com")
    end

    it "keep only their type when the mail server rejects a recipient" do
      create_confirmed_user(email: "someone@example.com")
      reject_recipient("550 5.1.1 <someone@example.com>: Recipient address rejected")
      expect { perform_enqueued_jobs { post user_password_path, params: { user: { email: "someone@example.com" } } } }
        .to raise_error(Minitest::UnexpectedError)

      expect_only_type("Net::SMTPFatalError", without: "someone@example.com")
    end

    it "keep only their type when a request body is malformed" do
      json = { "Content-Type" => "application/json" }
      expect { post user_session_path, params: '{"password": LEAKsecret}', headers: json }
        .to raise_error { |error| expect(error.full_message).to include("LEAKsecret") }

      expect_only_type("ActionView::Template::Error", without: "LEAKsecret")
    end
  end

  it "exports events that carry no attributes" do
    get rails_health_check_path, headers: { "X-Request-Start" => "t=#{Time.current.to_f}" }

    expect(request_span.events.map(&:name)).to eq([ "http.proxy.request.started" ])
  end

  describe "requests refused by Devise" do
    it "records a refused API request as 401" do
      get api_v1_session_path, headers: extension_headers

      expect(response).to have_http_status(:unauthorized)
      expect(recorded_status).to eq(401)
    end

    it "records a refused page as a redirect to the login" do
      get root_path

      expect(recorded_status).to eq(302)
    end

    it "records a refused login as 422" do
      post user_session_path, params: { user: { email: "someone@example.com", password: "wrong" } }

      expect(recorded_status).to eq(422)
    end
  end

  describe "account emails" do
    before { create_confirmed_user(email: "someone@example.com") }

    it "traces the job and the email without the recipient or the reset token" do
      perform_enqueued_jobs { post user_password_path, params: { user: { email: "someone@example.com" } } }
      token = ActionMailer::Base.deliveries.last.body.to_s[/reset_password_token=([^"]+)/, 1]

      expect(exported_spans.map(&:name)).to include("default publish", "default process", "deliver.action_mailer")
      expect(exported_text).not_to include("someone@example.com")
      expect(exported_text).not_to include(token)
    end
  end
end
