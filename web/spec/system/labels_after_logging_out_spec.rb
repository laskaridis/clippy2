require "rails_helper"

RSpec.describe "Labels after logging out in another tab", :aggregate_failures, :label_popover, type: :system do
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    create_clippings(create_confirmed_user, count: 1)
    log_in
  end

  def expect_login_page
    expect(page).to have_css("h1", text: "Log in").and have_no_text("Content missing")
      .and have_current_path(new_user_session_path)
  end

  def expect_login_to_show_the_clippings
    log_in_here
    expect(page).to have_css("article", text: "Clip 1").and have_current_path(root_path)
  end

  def log_in_here
    fill_in "Email", with: "me@example.com"
    fill_in "Password", with: "password"
    click_button "Log in"
  end

  it "adds a label while still logged in" do
    add_label_to("Clip 1", "Ruby")

    expect_labels("Clip 1", [ "Ruby" ])
  end

  it "leads to the login page when opening the popover, and back to the clippings" do
    log_out_in_another_tab

    click_button "+ Add labels"

    expect_login_page
    expect_login_to_show_the_clippings
  end

  describe "adding a label from an open popover" do
    before do
      open_popover_on("Clip 1")
      fill_in "New label", with: "Ruby"
      log_out_in_another_tab
      click_button "Add 1 label"
    end

    it "leads to the login page and saves nothing" do
      expect_login_page
      expect(saved_labels).to eq([ 0, 0 ])
    end

    it "leads back to the clippings after logging in" do
      expect_login_page
      expect_login_to_show_the_clippings
    end
  end
end
