require "rails_helper"

RSpec.describe Label, type: :model do
  let(:user) { create_confirmed_user }

  def write_label(name, user: self.user)
    user.labels.find_or_create_by_name(name)
  end

  def error_codes(name)
    write_label(name).errors.details[:name].pluck(:error)
  end

  it { is_expected.to belong_to(:user) }

  describe "name" do
    {
      "  read   later " => "read later",
      "\u00A0read\u00A0\t\n\u3000later\u3000" => "read later",
      "Books, to buy" => "Books, to buy",
      "Écru Ιδέα" => "Écru Ιδέα"
    }.each do |written, name|
      it "is #{name.inspect} when #{written.inspect} is written" do
        expect(write_label(written).reload.name).to eq(name)
      end
    end

    it "leaves out NUL characters, which the database cannot store" do
      expect(write_label("Ru\0by").name).to eq("Ruby")
    end

    [ nil, "", "   ", "\u00A0\u00A0", "\0" ].each do |written|
      it "is refused as blank when #{written.inspect} is written" do
        expect(error_codes(written)).to eq([ :blank ])
      end
    end

    it "accepts exactly 50 characters" do
      expect(write_label("a" * 50)).to be_persisted
    end

    it "refuses 51 characters" do
      expect(error_codes("a" * 51)).to eq([ :too_long ])
    end

    it "counts the characters after dropping extra whitespace" do
      expect(write_label("  #{"a" * 24}  \u00A0 #{"b" * 25}  ")).to be_persisted
    end

    it "counts a decomposed letter as one character" do
      expect(write_label("e\u0301" * 50)).to be_persisted
    end

    it "accepts 50 characters whose folded form is longer" do
      expect(write_label("ß" * 50)).to be_persisted
    end

    it "refuses a name that is too long, also when a shorter label has the same folded form" do
      write_label("ß" * 50)

      expect(error_codes("s" * 100)).to eq([ :too_long ])
    end
  end

  describe "finding the label a name was written for before" do
    {
      "ruby" => "Ruby",
      "RUBY" => "Ruby",
      "  RUBY " => "Ruby",
      "ιδέα" => "Ιδέα",
      "ΙΔΈΕΣ" => "ιδέες",
      "Cafe\u0301" => "Caf\u00E9",
      "caf\u00E9" => "Cafe\u0301",
      # The uppercase of ΐ has no composed form.
      "ΤΑΪ́ΖΩ" => "ταΐζω",
      "read later" => "Read \u00A0 later"
    }.each do |written, existing|
      it "finds #{existing.inspect} for #{written.inspect} and keeps its spelling", :aggregate_failures do
        label = write_label(existing)

        expect { expect(write_label(written)).to eq(label) }.not_to change(described_class, :count)
        expect(label.reload.name).to eq(existing.unicode_normalize(:nfc).gsub(/[[:space:]]+/, " "))
      end
    end

    it "treats a letter with and without an accent as different" do
      expect(write_label("ιδεα")).not_to eq(write_label("ιδέα"))
    end

    it "never finds another user's label", :aggregate_failures do
      theirs = write_label("Ruby", user: create_confirmed_user(email: "other@example.com"))

      mine = write_label("ruby")

      expect(mine).not_to eq(theirs)
      expect(mine).to have_attributes(name: "ruby", user:)
      expect(theirs.reload.name).to eq("Ruby")
    end
  end
end
