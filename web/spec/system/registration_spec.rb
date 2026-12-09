require "rails_helper"

RSpec.describe "Registration", :aggregate_failures, type: :system do
  def sign_up(email_address:, password: "password", password_confirmation: password)
    visit new_registration_path
    fill_in "Email", with: email_address
    fill_in "Password", with: password
    fill_in "Password confirmation", with: password_confirmation
    click_button "Sign up"
  end

  it "is reachable from the login page" do
    visit new_session_path
    click_link "Sign up"

    expect(page).to have_field("Email")
    expect(page).to have_field("Password")
    expect(page).to have_field("Password confirmation")
  end

  it "creates the account" do
    sign_up(email_address: "me@example.com")

    expect(page).to have_current_path(root_path)
    expect(User.count).to eq(1)
  end

  it "logs the user in and shows their empty clippings list" do
    sign_up(email_address: "me@example.com")

    within("header") { expect(page).to have_text("me@example.com").and have_button("Log out") }
    expect(page).to have_text("You have no clippings yet")
  end

  it "rejects an email already taken in a different case" do
    User.create!(email_address: "me@example.com", password: "password")

    sign_up(email_address: "ME@example.com")

    expect(page).to have_text("Email address has already been taken")
    expect(page).not_to have_button("Log out")
    expect(User.count).to eq(1)
  end

  it "rejects an invalid email" do
    sign_up(email_address: "not-an-email")

    expect(page).to have_text("Email address is invalid")
    expect(User.count).to eq(0)
  end

  it "rejects a password shorter than 8 characters" do
    sign_up(email_address: "me@example.com", password: "a" * 7)

    expect(page).to have_text("Password is too short (minimum is 8 characters)")
    expect(User.count).to eq(0)
  end

  it "rejects a password confirmation that does not match" do
    sign_up(email_address: "me@example.com", password: "password", password_confirmation: "different")

    expect(page).to have_text("Password confirmation doesn't match Password")
    expect(User.count).to eq(0)
  end

  it "shows an error for each invalid field" do
    sign_up(email_address: "not-an-email", password: "short", password_confirmation: "different")

    expect(page).to have_text("Email address is invalid")
    expect(page).to have_text("Password is too short (minimum is 8 characters)")
    expect(page).to have_text("Password confirmation doesn't match Password")
    expect(User.count).to eq(0)
  end
end
