require "rails_helper"

RSpec.describe Clipping, type: :model do
  let(:user) { create_confirmed_user }

  def build_clipping(**attributes)
    user.clippings.build({ text: "Some text", url: "https://www.example.com/a/b", title: "A page" }.merge(attributes))
  end

  # The validation error codes on the attribute of a clipping built with the given attributes.
  def error_codes(attribute, **attributes)
    build_clipping(**attributes).tap(&:validate).errors.details[attribute].pluck(:error)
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
    %w[ http https ].each do |scheme|
      it "accepts #{scheme}" do
        expect(build_clipping(url: "#{scheme}://example.com/")).to be_valid
      end
    end

    [
      "ftp://example.com/file", "javascript:alert(1)", "file:///etc/passwd", "chrome://settings",
      "http://exa mple.com", "https://", "http:/path-only", "not a url"
    ].each do |url|
      it "rejects the non-http(s), malformed or hostless URL #{url.inspect}" do
        expect(error_codes(:url, url:)).to include(:invalid)
      end
    end

    it "rejects a blank URL" do
      expect(error_codes(:url, url: "")).to include(:blank)
    end

    it "rejects a missing URL" do
      expect(error_codes(:url, url: nil)).to include(:blank)
    end
  end

  describe "text" do
    [ "", "   ", "\t\t", "\n\r\n", " \t\n " ].each do |text|
      it "rejects the whitespace-only text #{text.inspect} as blank" do
        expect(error_codes(:text, text:)).to eq([ :blank ])
      end
    end

    it "rejects missing text as blank" do
      expect(error_codes(:text, text: nil)).to eq([ :blank ])
    end

    it "accepts exactly 50,000 characters after trimming surrounding whitespace" do
      expect(build_clipping(text: "  \n#{"a" * 50_000}\t ")).to be_valid
    end

    it "rejects 50,001 characters after trimming as too long" do
      expect(error_codes(:text, text: " #{"a" * 50_001} ")).to eq([ :too_long ])
    end

    it "accepts 50,000 multibyte characters" do
      expect(build_clipping(text: "é" * 50_000)).to be_valid
    end

    it "rejects 50,001 multibyte characters as too long" do
      expect(error_codes(:text, text: "é" * 50_001)).to eq([ :too_long ])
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

  describe "labels" do
    let(:clipping) { build_clipping.tap(&:save!) }
    let(:other_clipping) { build_clipping.tap(&:save!) }

    it "are in alphabetical order in every alphabet, whatever order they were added in" do
      names = %w[ écru Ideas read\ later Ruby Zebra αθήνα Άρθρα Ωμέγα ]

      names.values_at(4, 7, 0, 5, 2, 6, 1, 3).each { |name| clipping.add_label(name) }

      expect(label_names(clipping)).to eq(names)
    end

    it "get a new label on that clipping only", :aggregate_failures do
      other_clipping

      expect { clipping.add_label("Ruby") }.to change(Label, :count).by(1)

      expect(label_names(clipping)).to eq([ "Ruby" ])
      expect(label_names(other_clipping)).to be_empty
    end

    it "get the label the user already has", :aggregate_failures do
      clipping.add_label("Ruby")

      expect { other_clipping.add_label("ruby") }.not_to change(Label, :count)

      expect([ label_names(clipping), label_names(other_clipping) ]).to all(eq([ "Ruby" ]))
    end

    it "keep a label once when it is added again", :aggregate_failures do
      2.times { clipping.add_label("Ruby") }

      expect(clipping.add_label("RUBY")).to be_valid
      expect(label_names(clipping)).to eq([ "Ruby" ])
    end

    it "stay as they are when a name is refused", :aggregate_failures do
      clipping.add_label("Ruby")

      expect { expect(clipping.add_label("a" * 51).errors).to be_of_kind(:name, :too_long) }
        .not_to change(Label, :count)
      expect(label_names(clipping)).to eq([ "Ruby" ])
    end
  end
end
