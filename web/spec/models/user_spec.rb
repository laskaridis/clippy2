require "rails_helper"

RSpec.describe User, type: :model do
  def build_user(email_address: "me@example.com", password: "password", password_confirmation: password)
    described_class.new(email_address:, password:, password_confirmation:)
  end

  it { is_expected.to have_many(:clippings).dependent(:destroy) }

  describe "email address" do
    it "is stored trimmed and lowercase" do
      user = described_class.create!(email_address: "  Me@Example.COM ", password: "password")

      expect(user.reload.email_address).to eq("me@example.com")
    end

    it "is unique regardless of case" do
      described_class.create!(email_address: "me@example.com", password: "password")
      user = build_user(email_address: "ME@example.com")

      user.validate

      expect(user.errors[:email_address]).to include("has already been taken")
    end

    it "is unique at the database level even when validations are bypassed" do
      described_class.create!(email_address: "me@example.com", password: "password")
      duplicate = build_user(email_address: "me@example.com")

      expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "must be present" do
      expect(build_user(email_address: "")).not_to be_valid
    end

    it "must be well formed" do
      expect(build_user(email_address: "not-an-email")).not_to be_valid
    end
  end

  describe "password" do
    it "rejects 7 characters" do
      expect(build_user(password: "a" * 7)).not_to be_valid
    end

    it "accepts 8 characters" do
      expect(build_user(password: "a" * 8)).to be_valid
    end

    it "has no complexity rules" do
      expect(build_user(password: "aaaaaaaa")).to be_valid
    end

    it "must match its confirmation" do
      expect(build_user(password: "password", password_confirmation: "different")).not_to be_valid
    end
  end

  describe ".authenticate_by" do
    before { described_class.create!(email_address: "me@example.com", password: "password") }

    it "finds the user by email regardless of case and surrounding whitespace" do
      user = described_class.authenticate_by(email_address: " ME@Example.com ", password: "password")

      expect(user&.email_address).to eq("me@example.com")
    end

    it "returns nil for a wrong password" do
      expect(described_class.authenticate_by(email_address: "me@example.com", password: "wrong-password")).to be_nil
    end
  end
end
