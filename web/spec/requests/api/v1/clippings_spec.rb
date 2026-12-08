require "rails_helper"

RSpec.describe "POST /api/v1/clippings", type: :request do
  let!(:user) { User.create!(email_address: "me@example.com", password: "password") }
  let(:extension_origin) { "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" }
  let(:valid_clipping) { { text: "Some text", url: "https://www.example.com/a/b", title: "A page" } }

  def log_in
    post session_path, params: { email_address: "me@example.com", password: "password" }
  end

  def clip(clipping = valid_clipping, origin: extension_origin, body: { clipping: })
    headers = { "Content-Type" => "application/json", "Accept" => "application/json" }
    headers["Origin"] = origin if origin
    post api_v1_clippings_path, params: body.to_json, headers:
  end

  def json
    response.parsed_body
  end

  context "with a valid session and the extension's Origin" do
    before { log_in }

    it "creates the clipping for the session's user and returns it" do
      freeze_time do
        expect { clip }.to change { user.clippings.count }.by(1)

        expect(response).to have_http_status(:created)
        clipping = user.clippings.last
        expect(clipping).to have_attributes(
          text: "Some text", url: "https://www.example.com/a/b", title: "A page", host: "www.example.com",
          clipped_at: Time.current
        )
        expect(json).to eq(
          "id" => clipping.id, "text" => "Some text", "url" => "https://www.example.com/a/b", "title" => "A page",
          "host" => "www.example.com", "clipped_at" => Time.current.as_json
        )
      end
    end

    it "ignores host, clipped-at time and user sent by the client" do
      other_user = User.create!(email_address: "other@example.com", password: "password")

      clip(valid_clipping.merge(host: "evil.example", clipped_at: "2001-01-01T00:00:00Z", user_id: other_user.id))

      clipping = user.clippings.last
      expect(clipping.host).to eq("www.example.com")
      expect(clipping.clipped_at).to be_within(1.minute).of(Time.current)
      expect(other_user.clippings).to be_empty
    end

    it "accepts a clipping without a title" do
      clip(valid_clipping.except(:title))

      expect(response).to have_http_status(:created)
      expect(user.clippings.last.title).to be_nil
    end

    it "keeps line breaks in the text" do
      clip(valid_clipping.merge(text: "First line\nSecond line\r\n\nThird"))

      expect(user.clippings.last.text).to eq("First line\nSecond line\r\n\nThird")
    end

    it "creates a second clipping when the same clip is repeated" do
      clip

      expect { clip }.to change { user.clippings.count }.from(1).to(2)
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

        expect { clip }.to change { user.clippings.count }.by(1)
        expect(response).to have_http_status(:created)
      end
    end
  end

  context "without a valid session" do
    it "returns 401 JSON, not a redirect, when there is no session cookie" do
      expect { clip }.not_to change(Clipping, :count)

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "unauthenticated")
    end

    it "returns 401 JSON after logging out" do
      log_in
      delete session_path

      expect { clip }.not_to change(Clipping, :count)

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "unauthenticated")
    end
  end

  context "from an origin other than the extension" do
    before { log_in }

    [
      nil,
      "https://evil.example",
      "chrome-extension://ponmlkjihgfedcbaponmlkjihgfedcba",
      "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}x",
      "xchrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}",
      "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}.evil.example",
      "null"
    ].each do |origin|
      it "returns 403 JSON and saves nothing for Origin #{origin.inspect}" do
        expect { clip(origin:) }.not_to change(Clipping, :count)

        expect(response).to have_http_status(:forbidden)
        expect(json).to eq("error" => "forbidden_origin")
      end
    end

    it "checks the Origin before the session" do
      delete session_path

      clip(origin: "https://evil.example")

      expect(response).to have_http_status(:forbidden)
    end
  end

  context "with an invalid clipping" do
    before { log_in }

    it "returns 422 with the blank code for whitespace-only text" do
      expect { clip(valid_clipping.merge(text: " \n\t ")) }.not_to change(Clipping, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("errors" => { "text" => [ { "error" => "blank" } ] })
    end

    it "returns 422 with the too_long code for text over 50,000 characters" do
      expect { clip(valid_clipping.merge(text: "a" * 50_001)) }.not_to change(Clipping, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("errors", "text")).to eq([ { "error" => "too_long", "count" => 50_000 } ])
    end

    it "returns 422 with the invalid code for a non-http(s) URL" do
      expect { clip(valid_clipping.merge(url: "javascript:alert(1)")) }.not_to change(Clipping, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("errors" => { "url" => [ { "error" => "invalid" } ] })
    end

    it "returns 422 with the blank code for a missing URL" do
      expect { clip(valid_clipping.except(:url)) }.not_to change(Clipping, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("errors" => { "url" => [ { "error" => "blank" } ] })
    end

    it "returns 400 JSON when the clipping key is missing" do
      expect { clip(body: {}) }.not_to change(Clipping, :count)

      expect(response).to have_http_status(:bad_request)
      expect(json).to eq("error" => "bad_request")
    end
  end
end
