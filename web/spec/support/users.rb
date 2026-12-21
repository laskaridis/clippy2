module UserFixtures
  def create_confirmed_user(email: "me@example.com", password: "password")
    User.create!(email:, password:, confirmed_at: Time.current)
  end
end

RSpec.configure do |config|
  config.include UserFixtures
  config.include Devise::Test::IntegrationHelpers, type: :request
  config.include Devise::Test::IntegrationHelpers, type: :system
end
