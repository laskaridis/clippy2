require "rails_helper"

RSpec.describe "Logging in with Google", :aggregate_failures, type: :system do
  before { mock_google_account(email: "me@example.com") }

  it "lands on / with the user's email in the header" do
    visit new_user_session_path
    click_button "Log in with Google"

    expect(page).to have_current_path(root_path)
    expect(find("header")).to have_text("me@example.com")
  end
end
