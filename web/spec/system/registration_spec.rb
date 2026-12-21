require "rails_helper"

RSpec.describe "Registration", :aggregate_failures, type: :system do
  let(:confirmation_link_path) do
    ActionMailer::Base.deliveries.last.body.to_s[%r{/users/confirmation\?confirmation_token=[^"]+}]
  end

  def sign_up(email: "me@example.com", password: "password", password_confirmation: password)
    fill_in "Email", with: email
    fill_in "Password", with: password
    fill_in "Password confirmation", with: password_confirmation
    click_button "Sign up"
  end

  def log_in
    fill_in "Email", with: "me@example.com"
    fill_in "Password", with: "password"
    click_button "Log in"
  end

  # The app server runs in another thread, so its email jobs must run as soon as they are enqueued.
  around { |example| perform_enqueued_jobs { example.run } }

  before { ActionMailer::Base.deliveries.clear }

  context "when signing up from the login page" do
    before do
      visit new_user_session_path
      click_link "Sign up"
      find("h1", text: "Sign up") # else typing can land in the login page's Email field
      sign_up
      find_by_id("notice") # waits for the sign-up, and its email, to complete
    end

    it "asks to check the email without logging in" do
      expect(page).to have_text("A message with a confirmation link has been sent to your email address")
        .and have_no_button("Log out")
    end

    it "refuses to log in until the email is confirmed" do
      log_in

      expect(page).to have_text("You have to confirm your email address before continuing")
        .and have_no_button("Log out")
    end

    context "when the link from the confirmation email is followed" do
      before do
        visit confirmation_link_path
        log_in
      end

      it "logs in to the clippings with the email, an Account link and a Log out button in the header" do
        expect(page).to have_current_path(root_path)
        expect(find("header")).to have_text("me@example.com").and have_button("Log out")
          .and have_link("Account", href: edit_user_registration_path)
      end

      it "logs out to the login page" do
        click_button "Log out"

        expect(page).to have_current_path(new_user_session_path)
      end
    end
  end

  it "shows an error next to each invalid field and creates no account" do
    visit new_user_registration_path
    sign_up(email: "not-an-email", password: "short", password_confirmation: "different")

    expect(page).to have_text("Email is invalid").and have_text("Password confirmation doesn't match Password")
      .and have_text("Password is too short (minimum is 8 characters)")
    expect(User.count).to eq(0)
  end
end
