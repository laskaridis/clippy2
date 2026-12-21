require "rails_helper"

RSpec.describe "Resetting a forgotten password", :aggregate_failures, type: :system do
  let(:reset_link_path) do
    ActionMailer::Base.deliveries.last.body.to_s[%r{/users/password/edit\?reset_password_token=[^"]+}]
  end

  def log_out
    click_button "Log out"
    find_button("Log in") # waits for the login page
  end

  def log_in(password:)
    fill_in "Email", with: "me@example.com"
    fill_in "Password", with: password
    click_button "Log in"
  end

  # The app server runs in another thread, so its email jobs must run as soon as they are enqueued.
  around { |example| perform_enqueued_jobs { example.run } }

  before do
    create_confirmed_user
    visit new_user_session_path
    click_link "Forgot your password?"
    find("h1", text: "Forgot your password?") # else typing can land in the login page's Email field
    fill_in "Email", with: "me@example.com"
    click_button "Send me password reset instructions"
    find_by_id("notice") # waits for the request, and its email, to complete
    visit reset_link_path
    fill_in "New password", with: "new-password"
    fill_in "Confirm new password", with: "new-password"
    click_button "Change my password"
  end

  it "lands logged in" do
    expect(page).to have_current_path(root_path)
    expect(page).to have_button("Log out")
  end

  it "makes the new password, not the old one, log in" do
    log_out
    log_in(password: "password")
    expect(page).to have_text("Invalid email or password.")

    log_in(password: "new-password")
    expect(page).to have_button("Log out")
  end
end
