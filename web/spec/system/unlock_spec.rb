require "rails_helper"

RSpec.describe "Unlocking a locked account", :aggregate_failures, type: :system do
  let(:unlock_link_path) do
    ActionMailer::Base.deliveries.last.body.to_s[%r{/users/unlock\?unlock_token=[^"]+}]
  end

  def log_in
    fill_in "Email", with: "me@example.com"
    fill_in "Password", with: "password"
    click_button "Log in"
  end

  # The app server runs in another thread, so its email jobs must run as soon as they are enqueued.
  around { |example| perform_enqueued_jobs { example.run } }

  before do
    create_confirmed_user.lock_access!(send_instructions: false)
    ActionMailer::Base.deliveries.clear
  end

  context "when the instructions are resent from the login page" do
    before do
      visit new_user_session_path
      click_link "Didn't receive unlock instructions?"
      find("h1", text: "Resend unlock instructions") # else typing can land in the login page's Email field
      fill_in "Email", with: "me@example.com"
      click_button "Resend unlock instructions"
      find_by_id("notice") # waits for the request, and its email, to complete
    end

    it "says an email is on its way if the account exists" do
      expect(page).to have_text("If your account exists, you will receive an email with instructions")
    end

    it "logs in after the link from the unlock email is followed" do
      visit unlock_link_path
      log_in

      expect(page).to have_current_path(root_path)
      expect(page).to have_button("Log out")
    end
  end
end
