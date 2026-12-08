require "rails_helper"

RSpec.describe Clipping, type: :model do
  let(:user) { User.create!(email_address: "me@example.com", password: "password") }

  def build_clipping(text: "Some text", url: "https://www.example.com/a/b", title: "A page", **attributes)
    user.clippings.build(text:, url:, title:, **attributes)
  end

  def error_codes(clipping, attribute)
    clipping.validate
    clipping.errors.details[attribute].pluck(:error)
  end

  it { is_expected.to belong_to(:user) }

  it "is valid without a title" do
    expect(build_clipping(title: nil)).to be_valid
  end

  describe "host" do
    it "is derived from the URL" do
      clipping = build_clipping(url: "https://www.example.com/a/b")

      clipping.validate

      expect(clipping.host).to eq("www.example.com")
    end

    it "ignores an assigned host" do
      clipping = build_clipping(url: "https://www.example.com/a/b", host: "evil.example")

      clipping.save!

      expect(clipping.reload.host).to eq("www.example.com")
    end
  end

  describe "URL" do
    it "accepts http and https" do
      expect(build_clipping(url: "http://example.com/")).to be_valid
      expect(build_clipping(url: "https://example.com/")).to be_valid
    end

    %w[ ftp://example.com/file javascript:alert(1) file:///etc/passwd chrome://settings ].each do |url|
      it "rejects the non-http(s) URL #{url}" do
        expect(error_codes(build_clipping(url:), :url)).to include(:invalid)
      end
    end

    [ "http://exa mple.com", "https://", "http:/path-only", "not a url" ].each do |url|
      it "rejects the malformed or hostless URL #{url.inspect}" do
        expect(error_codes(build_clipping(url:), :url)).to include(:invalid)
      end
    end

    it "rejects a blank URL" do
      expect(error_codes(build_clipping(url: ""), :url)).to include(:blank)
    end

    it "rejects a missing URL" do
      expect(error_codes(build_clipping(url: nil), :url)).to include(:blank)
    end
  end

  describe "text" do
    [ "", "   ", "\t\t", "\n\r\n", " \t\n " ].each do |text|
      it "rejects the whitespace-only text #{text.inspect} as blank" do
        expect(error_codes(build_clipping(text:), :text)).to eq([ :blank ])
      end
    end

    it "rejects missing text as blank" do
      expect(error_codes(build_clipping(text: nil), :text)).to eq([ :blank ])
    end

    it "accepts exactly 50,000 characters after trimming surrounding whitespace" do
      expect(build_clipping(text: "  \n#{"a" * 50_000}\t ")).to be_valid
    end

    it "rejects 50,001 characters after trimming as too long" do
      expect(error_codes(build_clipping(text: " #{"a" * 50_001} "), :text)).to eq([ :too_long ])
    end

    it "counts multibyte characters as single characters" do
      expect(build_clipping(text: "é" * 50_000)).to be_valid
      expect(error_codes(build_clipping(text: "é" * 50_001), :text)).to eq([ :too_long ])
    end

    it "is stored as given, untrimmed and with line breaks unchanged" do
      text = "  First line\nSecond line\r\n\nThird line\t "

      clipping = build_clipping(text:)
      clipping.save!

      expect(clipping.reload.text).to eq(text)
    end
  end

  describe "clipped-at time" do
    it "is set by the server on create, ignoring any given value" do
      freeze_time do
        clipping = build_clipping(clipped_at: 3.days.ago)

        clipping.save!

        expect(clipping.reload.clipped_at).to eq(Time.current)
      end
    end
  end
end
