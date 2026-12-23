require "rails_helper"

RSpec.describe "Clipping metrics", :aggregate_failures, type: :request do
  let(:user) { create_confirmed_user }
  let(:valid_clipping) { { text: "Some text", url: "https://example.com/page" } }
  let(:extension_origin) { "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" }

  def clip(clipping = {}, headers: {}, body: { clipping: valid_clipping.merge(clipping) }.to_json)
    post api_v1_clippings_path, params: body,
      headers: { "Content-Type" => "application/json", "Origin" => extension_origin }.merge(headers)
  end

  def expect_counted(created: {}, rejected: {})
    metrics = Yabeda.clippy
    expect(counted(metrics.clippings_created_total)).to eq(created)
    expect(counted(metrics.clips_rejected_total)).to eq(rejected)
  end

  def expect_rejected(reason)
    expect_counted(rejected: { { reason: } => 1 })
    expect(Clipping.count).to eq(0)
  end

  it "count each clipping created, also when it repeats another" do
    sign_in user
    2.times { clip }

    expect_counted(created: { {} => 2 })
  end

  it "leave out listing and deleting clippings" do
    clipping = create_clippings(user, count: 1).first
    sign_in user
    get api_v1_clippings_path(url: clipping.url)
    delete clipping_path(clipping)

    expect_counted
  end

  describe "rejected clips" do
    it "are not_logged_in without a session" do
      clip

      expect_rejected(:not_logged_in)
    end

    it "are not_logged_in when the account was locked after the login" do
      sign_in user
      get root_path
      user.lock_access!
      clip

      expect_rejected(:not_logged_in)
    end

    context "when logged in" do
      before { sign_in user }

      it "are forbidden_origin when they do not come from the extension" do
        clip(headers: { "Origin" => "https://made-up.example" })

        expect_rejected(:forbidden_origin)
      end

      it "are unsupported_browser when the browser is too old for the web app" do
        clip(headers: { "User-Agent" => "Mozilla/5.0 (Macintosh) AppleWebKit/537.36 Chrome/90.0.0.0 Safari/537.36" })

        expect_rejected(:unsupported_browser)
      end

      it "are malformed without a clipping" do
        clip(body: { made: "up" }.to_json)

        expect_rejected(:malformed)
      end

      it "are malformed when the body is not JSON" do
        expect { clip(body: "{made-up") }.to raise_error(/parsing/)

        expect_rejected(:malformed)
      end

      { "a blank selection" => { text: " " }, "a selection that is too long" => { text: "a" * 50_001 },
        "a page that is not on the web" => { url: "file:///made-up" } }.each do |case_name, clipping|
        it "are invalid with #{case_name}" do
          clip(clipping)

          expect_rejected(:invalid)
        end
      end

      it "are an error when the app fails to save them" do
        allow(user).to receive(:clippings).and_raise(ActiveRecord::ConnectionFailed)
        expect { clip }.to raise_error(ActiveRecord::ConnectionFailed)

        expect_rejected(:error)
      end
    end
  end
end
