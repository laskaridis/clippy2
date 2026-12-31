require "rails_helper"

RSpec.describe "Logging in and out", :aggregate_failures, type: :system do
  before { create_confirmed_user }

  def log_in(email: "me@example.com", password: "password")
    visit new_user_session_path
    fill_in "Email", with: email
    fill_in "Password", with: password
    click_button "Log in"
  end

  it "redirects a logged-out visitor from / to the login page, which links to sign-up" do
    visit root_path

    expect(page).to have_current_path(new_user_session_path)
    expect(page).to have_link("Sign up")
    expect(page).to have_checked_field("Remember me")
  end

  it "lands on / with the user's email, an Account link and a Log out button in the header" do
    log_in

    expect(page).to have_current_path(root_path)
    expect(find("header")).to have_text("me@example.com").and have_button("Log out")
      .and have_link("Account", href: edit_user_registration_path)
  end

  it "accepts the email in any case and with surrounding whitespace" do
    log_in(email: " ME@Example.com ")

    expect(page).to have_current_path(root_path)
    expect(page).to have_button("Log out")
  end

  it "shows a generic error for a wrong password and keeps the email" do
    log_in(password: "wrong-password")

    expect(page).to have_text("Invalid email or password.")
    expect(page).to have_field("Email", with: "me@example.com")
    expect(page).to have_no_button("Log out")
  end

  it "stays on the sign-up page when a wrong password is answered after going there" do
    visit new_user_session_path
    fill_in "Email", with: "me@example.com"
    fill_in "Password", with: "wrong-password"

    with_late_answer_to(-> { click_button "Log in" }) { click_link("Sign up") && find("h1", text: "Sign up") }

    expect(page).to have_css("h1", text: "Sign up").and have_current_path(new_user_registration_path)
  end

  it "shows the same generic error for an unknown email" do
    log_in(email: "nobody@example.com")

    expect(page).to have_text("Invalid email or password.")
    expect(page).to have_no_button("Log out")
  end

  it "logs out to the login page and requires logging in again to visit /" do
    log_in
    click_button "Log out"

    expect(page).to have_current_path(new_user_session_path)
    visit root_path
    expect(page).to have_current_path(new_user_session_path)
  end

  it "explains how to clip with the extension when there are no clippings" do
    log_in

    expect(page).to have_text("Install the Clippy extension")
    expect(page).to have_text('select text on any web page, right-click and choose "Clip to Clippy"')
  end
end
