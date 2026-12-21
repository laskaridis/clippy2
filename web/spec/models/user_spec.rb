require "rails_helper"

RSpec.describe User, type: :model do
  def build_user(email: "me@example.com", password: "password", password_confirmation: password)
    described_class.new(email:, password:, password_confirmation:)
  end

  it { is_expected.to have_many(:clippings).dependent(:destroy) }

  it "resets a forgotten password through a link valid for 6 hours, which logs in", :aggregate_failures do
    expect(described_class.devise_modules).to include(:recoverable)
    expect(described_class).to have_attributes(reset_password_within: 6.hours, sign_in_after_reset_password: true)
  end

  it "locks after 5 failed attempts and unlocks by email link or after 1 hour", :aggregate_failures do
    expect(described_class.devise_modules).to include(:lockable)
    expect(described_class).to have_attributes(lock_strategy: :failed_attempts, maximum_attempts: 5,
      unlock_strategy: :both, unlock_keys: [ :email ], unlock_in: 1.hour)
  end

  it "offers Google as the only login provider" do
    expect(described_class.omniauth_providers).to eq([ :google_oauth2 ])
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

  describe "created from Google" do
    def build_google_user(uid: "google-uid-1", email: "me@example.com")
      described_class.new(email:, provider: "google_oauth2", uid:, confirmed_at: Time.current)
    end

    it "needs no password" do
      expect(build_google_user).to be_valid
    end

    it "still validates a password once one is set" do
      user = build_google_user.tap(&:save!)

      user.password = "a" * 7

      expect(user.tap(&:validate).errors[:password]).to be_present
    end
  end

  it "needs a password when not created from Google" do
    expect(build_user(password: nil).tap(&:validate).errors[:password]).to include("can't be blank")
  end

  describe "remember value" do
    it "is present for a user without a password" do
      expect(create_google_user(uid: "google-uid-1").rememberable_value).to be_present
    end

    it "does not reveal the Google uid of a user without a password" do
      expect(create_google_user(uid: "google-uid-1").rememberable_value).not_to include("google-uid-1")
    end

    it "is stable for a user without a password" do
      user = create_google_user(uid: "google-uid-1")

      expect(user.rememberable_value).to eq(described_class.find(user.id).rememberable_value)
    end

    it "differs between Google users" do
      expect(create_google_user(uid: "google-uid-1").rememberable_value)
        .not_to eq(create_google_user(uid: "google-uid-2", email: "other@example.com").rememberable_value)
    end

    it "is the password salt for a user with a password, even when linked to Google" do
      user = described_class.create!(email: "me@example.com", password: "password", provider: "google_oauth2",
        uid: "google-uid-1")

      expect(user.rememberable_value).to eq(user.authenticatable_salt)
    end
  end

  describe "Google-only" do
    it "is a user without a password" do
      expect(create_google_user).to be_google_only
    end

    it "is not a user with a password" do
      expect(build_user).not_to be_google_only
    end

    it "is not a user linked to Google who also has a password" do
      user = described_class.new(email: "me@example.com", password: "password", provider: "google_oauth2",
        uid: "google-uid-1")

      expect(user).not_to be_google_only
    end
  end

  describe "confirmation" do
    it "keeps a newly registered user from logging in until the email is confirmed" do
      user = described_class.create!(email: "me@example.com", password: "password")

      expect { user.confirm }.to change(user, :active_for_authentication?).from(false).to(true)
    end
  end
end
