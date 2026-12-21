require "rails_helper"

RSpec.describe User, type: :model do
  def build_user(email: "me@example.com", password: "password", password_confirmation: password)
    described_class.new(email:, password:, password_confirmation:)
  end

  it { is_expected.to have_many(:clippings).dependent(:destroy) }

  it "does not enable password recovery, lockout or Google login yet" do
    expect(described_class.devise_modules).not_to include(:recoverable, :lockable, :omniauthable)
  end

  describe "email" do
    it "is stored trimmed and lowercase" do
      user = described_class.create!(email: "  Me@Example.COM ", password: "password")

      expect(user.reload.email).to eq("me@example.com")
    end

    it "is unique regardless of case" do
      described_class.create!(email: "me@example.com", password: "password")
      user = build_user(email: "ME@example.com")

      user.validate

      expect(user.errors[:email]).to include("has already been taken")
    end

    it "is unique at the database level even when validations are bypassed" do
      described_class.create!(email: "me@example.com", password: "password")
      duplicate = build_user(email: "me@example.com")

      expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "must be present" do
      expect(build_user(email: "")).not_to be_valid
    end

    it "must be well formed" do
      expect(build_user(email: "not-an-email")).not_to be_valid
    end
  end

  describe "password" do
    it "rejects 7 characters" do
      expect(build_user(password: "a" * 7).tap(&:validate).errors[:password]).to be_present
    end

    it "accepts 8 characters" do
      expect(build_user(password: "a" * 8)).to be_valid
    end

    it "accepts 72 characters" do
      expect(build_user(password: "a" * 72)).to be_valid
    end

    it "rejects 73 characters" do
      expect(build_user(password: "a" * 73).tap(&:validate).errors[:password]).to be_present
    end

    it "has no complexity rules" do
      expect(build_user(password: "aaaaaaaa")).to be_valid
    end

    it "must match its confirmation" do
      expect(build_user(password: "password", password_confirmation: "different")).not_to be_valid
    end
  end

  describe "confirmation" do
    it "keeps a newly registered user from logging in until the email is confirmed" do
      user = described_class.create!(email: "me@example.com", password: "password")

      expect { user.confirm }.to change(user, :active_for_authentication?).from(false).to(true)
    end
  end
end
