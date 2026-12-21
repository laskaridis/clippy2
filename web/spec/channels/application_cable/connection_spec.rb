require "rails_helper"

RSpec.describe ApplicationCable::Connection, type: :channel do
  let(:user) { create_confirmed_user }
  let(:rack_session) { ActionController::TestSession.new }

  # A real Warden proxy over the browser's session, like the one Warden's middleware puts in the request env, so
  # Devise's hooks (timeout, confirmation) run when the connection reads the user.
  def warden
    env = Rack::MockRequest.env_for("/cable", Rails.application.env_config.merge("rack.session" => rack_session))
    Warden::Proxy.new(env, Warden::Manager.new(nil))
  end

  def log_in(user)
    warden.set_user(user, scope: :user)
  end

  it "is identified as the logged-in user" do
    log_in(user)

    connect "/cable", env: { "warden" => warden }

    expect(connection.current_user).to eq(user)
  end

  it "is rejected when logged out" do
    expect { connect "/cable", env: { "warden" => warden } }.to have_rejected_connection
  end

  it "is rejected, without raising, after 2 weeks without requests" do
    log_in(user)
    travel 2.weeks + 1.minute

    expect { connect "/cable", env: { "warden" => warden } }.to have_rejected_connection
  end

  it "is rejected, without raising, when the account is no longer confirmed" do
    log_in(user)
    user.update!(confirmed_at: nil)

    expect { connect "/cable", env: { "warden" => warden } }.to have_rejected_connection
  end
end
