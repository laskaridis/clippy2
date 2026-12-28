module UserFixtures
  def create_confirmed_user(email: "me@example.com", password: "password")
    User.create!(email:, password:, confirmed_at: Time.current)
  end

  def create_unconfirmed_user(email: "me@example.com", password: "password")
    User.create!(email:, password:)
  end

  # Created by a Google login, so confirmed and without a password.
  def create_google_user(uid: "google-uid-1", email: "me@example.com")
    User.create!(email:, provider: "google_oauth2", uid:, confirmed_at: Time.current)
  end

  def create_clippings(user, count: 2, url: "https://example.com/page")
    Array.new(count) { |index| user.clippings.create!(text: "Clip #{index + 1}", url:) }
  end
end

RSpec.configure do |config|
  config.include UserFixtures
  config.include Devise::Test::IntegrationHelpers, type: :request
  config.include Devise::Test::IntegrationHelpers, type: :system
end
