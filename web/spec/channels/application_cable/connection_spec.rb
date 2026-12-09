require "rails_helper"

RSpec.describe ApplicationCable::Connection, type: :channel do
  let(:user) { User.create!(email_address: "me@example.com", password: "password") }

  it "identifies the user of the session cookie" do
    cookies.signed[:session_id] = user.sessions.create!.id

    connect "/cable"

    expect(connection.current_user).to eq(user)
  end

  it "rejects a connection without a session cookie" do
    expect { connect "/cable" }.to have_rejected_connection
  end

  it "rejects a connection whose session no longer exists" do
    cookies.signed[:session_id] = 0

    expect { connect "/cable" }.to have_rejected_connection
  end
end
