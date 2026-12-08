require "rails_helper"

RSpec.describe "Logging in and out", type: :system do
  before { User.create!(email_address: "me@example.com", password: "password") }

  def log_in(email_address: "me@example.com", password: "password")
    visit new_session_path
    fill_in "Email", with: email_address
    fill_in "Password", with: password
    click_button "Log in"
  end

  it "redirects a logged-out visitor from / to the login page, which links to sign-up" do
    visit root_path

    expect(page).to have_current_path(new_session_path)
    expect(page).to have_link("Sign up")
  end

  it "lands on / with the user's email and a Log out button in the header" do
    log_in

    expect(page).to have_current_path(root_path)
    within("header") do
      expect(page).to have_text("me@example.com")
      expect(page).to have_button("Log out")
    end
  end

  it "accepts the email in any case and with surrounding whitespace" do
    log_in(email_address: " ME@Example.com ")

    expect(page).to have_current_path(root_path)
    expect(page).to have_button("Log out")
  end

  it "shows a generic error for a wrong password" do
    log_in(password: "wrong-password")

    expect(page).to have_current_path(new_session_path)
    expect(page).to have_text("Invalid email or password.")
  end

  it "shows the same generic error for an unknown email" do
    log_in(email_address: "nobody@example.com")

    expect(page).to have_current_path(new_session_path)
    expect(page).to have_text("Invalid email or password.")
  end

  it "logs out to the login page and requires logging in again to visit /" do
    log_in
    click_button "Log out"

    expect(page).to have_current_path(new_session_path)
    visit root_path
    expect(page).to have_current_path(new_session_path)
  end

  it "explains how to clip with the extension when there are no clippings" do
    log_in

    expect(page).to have_text("Install the Clippy extension")
    expect(page).to have_text('select text on any web page, right-click and choose "Clip to Clippy"')
  end
end
