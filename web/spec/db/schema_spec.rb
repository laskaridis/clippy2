require "rails_helper"

RSpec.describe "Database schema", type: :model do
  let(:connection) { ActiveRecord::Base.connection }

  # Columns for database authenticatable, recoverable, rememberable, confirmable, lockable and Google login.
  let(:devise_columns) do
    %w[ email encrypted_password reset_password_token reset_password_sent_at remember_created_at
        confirmation_token confirmed_at confirmation_sent_at unconfirmed_email
        failed_attempts unlock_token locked_at provider uid ]
  end

  it "has no sessions table, as logins live in the cookie session" do
    expect(connection.table_exists?(:sessions)).to be(false)
  end

  it "has the users columns for every Devise module the app will use" do
    expect(connection.columns(:users).map(&:name)).to include(*devise_columns)
  end

  it "keeps emails unique" do
    expect(connection.index_exists?(:users, :email, unique: true)).to be(true)
  end

  it "links a Google account to one user at most" do
    expect(connection.index_exists?(:users, %i[ provider uid ], unique: true)).to be(true)
  end

  it "keeps clippings tied to existing users" do
    expect(connection.foreign_key_exists?(:clippings, :users)).to be(true)
  end
end
