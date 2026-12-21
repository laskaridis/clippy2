require "rails_helper"

RSpec.describe "Deleting an account", :aggregate_failures, type: :system do
  let(:confirmation) { "Delete your account and all your clippings? This cannot be undone." }
  let(:deleted) { "Your account and all your clippings have been deleted." }

  def log_in
    visit new_user_session_path
    fill_in "Email", with: "me@example.com"
    fill_in "Password", with: "password"
    click_button "Log in"
    expect(page).to have_button("Log out")
  end

  def log_in_with_google
    mock_google_account
    visit new_user_session_path
    click_button "Log in with Google"
    expect(page).to have_button("Log out")
  end

  def open_account_page
    click_link "Account"
    expect(page).to have_current_path(edit_user_registration_path)
  end

  def expect_deleted(user)
    expect(page).to have_current_path(new_user_session_path).and have_text(deleted).and have_no_button("Log out")
    expect(User.where(id: user)).not_to exist
    expect(Clipping.where(user:)).not_to exist
  end

  context "with a user with a password" do
    let!(:user) { create_confirmed_user.tap { |user| create_clippings(user) } }

    before do
      log_in
      open_account_page
    end

    it "deletes the account and its clippings after the password and the prompt" do
      within("#delete_account_form") { fill_in "Password", with: "password" }
      accept_confirm(confirmation) { click_button "Delete account" }

      expect_deleted(user)
    end

    it "keeps the account and shows an error when the password is wrong" do
      within("#delete_account_form") { fill_in "Password", with: "wrong-password" }
      accept_confirm(confirmation) { click_button "Delete account" }

      expect(page).to have_current_path(edit_user_registration_path)
      expect(page).to have_text("Current password is invalid")
      expect(User.exists?(user.id)).to be(true)
    end
  end

  context "with a Google-only user" do
    let!(:user) { create_google_user.tap { |user| create_clippings(user) } }

    before do
      log_in_with_google
      open_account_page
    end

    it "deletes the account and its clippings after the prompt alone" do
      accept_confirm(confirmation) { click_button "Delete account" }

      expect_deleted(user)
    end

    it "keeps the account when the prompt is dismissed" do
      dismiss_confirm(confirmation) { click_button "Delete account" }

      expect(page).to have_current_path(edit_user_registration_path)
      expect(page).to have_button("Log out")
      expect(User.exists?(user.id)).to be(true)
    end
  end
end
