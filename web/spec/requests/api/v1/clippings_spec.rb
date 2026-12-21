require "rails_helper"

RSpec.describe "POST /api/v1/clippings", type: :request do
  let!(:user) { create_confirmed_user }
  let(:extension_origin) { "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" }
  let(:valid_clipping) { { text: "Some text", url: "https://www.example.com/a/b", title: "A page" } }

  def log_in
    post user_session_path, params: { user: { email: "me@example.com", password: "password" } }
  end

  def clip(clipping = valid_clipping, origin: extension_origin, body: { clipping: })
    headers = { "Content-Type" => "application/json", "Accept" => "application/json" }
    headers["Origin"] = origin if origin
    post api_v1_clippings_path, params: body.to_json, headers:
  end

  def json
    response.parsed_body
  end

  shared_examples "a rejected clip" do |status, body|
    it("responds with #{status}, not a redirect") { expect(response).to have_http_status(status) }
    it("does not redirect") { expect(response.location).to be_nil }
    it("explains why in JSON") { expect(json).to eq(body) }
    it("saves nothing") { expect(Clipping.count).to eq(0) }
  end

  context "with a valid session and the extension's Origin" do
    before { log_in }

    it "creates a clipping for the session's user" do
      expect { clip }.to change { user.clippings.count }.by(1)
    end

    context "when clipped" do
      around { |example| freeze_time { example.run } }

      before { clip }

      it("responds with 201") { expect(response).to have_http_status(:created) }

      it "saves the clipping with the host and the time set by the server" do
        expect(user.clippings.last).to have_attributes(
          text: "Some text", url: "https://www.example.com/a/b", title: "A page", host: "www.example.com",
          clipped_at: Time.current
        )
      end

      it "returns the created clipping" do
        expect(json).to eq(valid_clipping.stringify_keys.merge(
          "id" => user.clippings.last.id, "host" => "www.example.com", "clipped_at" => Time.current.as_json
        ))
      end
    end

    context "when the client sends host, clipped-at time and user" do
      let(:other_user) { create_confirmed_user(email: "other@example.com") }

      before do
        clip(valid_clipping.merge(host: "evil.example", clipped_at: "2001-01-01T00:00:00Z", user_id: other_user.id))
      end

      it "ignores host and clipped-at time" do
        expect(user.clippings.last)
          .to have_attributes(host: "www.example.com", clipped_at: be_within(1.minute).of(Time.current))
      end

      it("ignores the user") { expect(other_user.clippings).to be_empty }
    end

    context "without a title" do
      before { clip(valid_clipping.except(:title)) }

      it("responds with 201") { expect(response).to have_http_status(:created) }
      it("saves the clipping without a title") { expect(user.clippings.last.title).to be_nil }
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
      end
    end
  end

  context "without a session cookie" do
    before { clip }

    it_behaves_like "a rejected clip", :unauthorized, "error" => "unauthenticated"
  end

  context "when logged out" do
    before do
      log_in
      delete destroy_user_session_path
      clip
    end

    it_behaves_like "a rejected clip", :unauthorized, "error" => "unauthenticated"
  end

  context "with an Origin other than the extension's" do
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
      context "with Origin #{origin.inspect}" do
        before { clip(origin:) }

        it_behaves_like "a rejected clip", :forbidden, "error" => "forbidden_origin"
      end
    end

    it "checks the Origin before the session" do
      delete destroy_user_session_path

      clip(origin: "https://evil.example")

      expect(response).to have_http_status(:forbidden)
    end
  end

  context "with an invalid clipping" do
    before { log_in }

    context "with whitespace-only text" do
      before { clip(valid_clipping.merge(text: " \n\t ")) }

      it_behaves_like "a rejected clip", :unprocessable_content, "errors" => { "text" => [ { "error" => "blank" } ] }
    end

    context "with text over 50,000 characters" do
      before { clip(valid_clipping.merge(text: "a" * 50_001)) }

      it_behaves_like "a rejected clip", :unprocessable_content,
                      "errors" => { "text" => [ { "error" => "too_long", "count" => 50_000 } ] }
    end

    context "with a non-http(s) URL" do
      before { clip(valid_clipping.merge(url: "javascript:alert(1)")) }

      it_behaves_like "a rejected clip", :unprocessable_content, "errors" => { "url" => [ { "error" => "invalid" } ] }
    end

    context "without a URL" do
      before { clip(valid_clipping.except(:url)) }

      it_behaves_like "a rejected clip", :unprocessable_content, "errors" => { "url" => [ { "error" => "blank" } ] }
    end

    context "without the clipping key" do
      before { clip(body: {}) }

      it_behaves_like "a rejected clip", :bad_request, "error" => "bad_request"
    end
  end
end
