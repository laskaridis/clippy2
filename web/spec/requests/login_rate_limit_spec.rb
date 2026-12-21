require "rails_helper"

RSpec.describe "Login rate limit", :aggregate_failures, type: :request do
  # Not the default of 10, so these examples prove the configured limit is used, whatever the developer's env sets.
  let(:limit) { 3 }
  let(:attempts_store) { ActiveSupport::Cache::MemoryStore.new }

  around do |example|
    configured_limit = Rails.configuration.x.login_rate_limit
    Rails.configuration.x.login_rate_limit = limit
    example.run
  ensure
    Rails.configuration.x.login_rate_limit = configured_limit
  end

  # The test cache is a null store, which never counts attempts, so count them in a real store for these examples.
  before do
    create_confirmed_user
    allow(Users::SessionsController.cache_store).to receive(:increment) do |*args, **options|
      attempts_store.increment(*args, **options)
    end
  end

  def log_in(password: "password", ip: "203.0.113.1")
    post user_session_path, params: { user: { email: "me@example.com", password: } }, env: { "REMOTE_ADDR" => ip }
  end

  def use_up_attempts(ip: "203.0.113.1")
    limit.times { log_in(password: "wrong-password", ip:) }
  end

  it "answers every attempt within the limit as usual" do
    limit.times do
      log_in(password: "wrong-password")
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  context "when the limit is used up within 3 minutes" do
    before { use_up_attempts }

    it "refuses the next attempt and asks to try again later" do
      log_in

      expect(response).to redirect_to(new_user_session_path)
      expect(flash[:alert]).to eq("Try again later.")
    end

    it "does not log in even with the right password" do
      log_in
      get root_path

      expect(response).to redirect_to(new_user_session_path)
    end

    it "still shows the login page" do
      get new_user_session_path

      expect(response).to have_http_status(:ok)
    end

    it "allows attempts from another IP address" do
      log_in(ip: "198.51.100.7")

      expect(response).to redirect_to(root_path)
    end

    it "does not count refused attempts as failed attempts on the account" do
      expect { log_in(password: "wrong-password") }.not_to(change { User.sole.reload.failed_attempts })
      expect(flash[:alert]).to eq("Try again later.")
    end

    it "allows attempts again after 3 minutes" do
      travel 3.minutes + 1.second
      log_in

      expect(response).to redirect_to(root_path)
    end
  end
end
