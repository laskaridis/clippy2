require "rails_helper"

RSpec.describe "Changing labels before the last change is answered", :aggregate_failures, :label_popover,
  type: :system do
  let(:me) { create_confirmed_user }
  let!(:first) { create_clipping("Clip 01") }

  before do
    create_clipping("Clip 02")
    %w[ Ruby Work ].each { |name| first.add_labels(name) }
    log_in
  end

  def create_clipping(text)
    me.clippings.create!(text:, url: "https://example.com/page")
  end

  def removing(name)
    -> { remove_label_from("Clip 01", name) }
  end

  def adding(name)
    open_popover_on("Clip 01")
    fill_in "New label", with: name
    -> { click_button "Add 1 label" }
  end

  def opening_popover_on(text)
    -> { card(text).click_button("+ Add labels") }
  end

  # The browser's log also has what earlier examples left, until it is read.
  def browser_errors
    page.driver.browser.logs.get(:browser)
  end

  def while_offline
    browser = page.driver.browser
    browser.network_conditions = { offline: true, latency: 0, throughput: 0 }
    yield
    expect(page).to have_no_css("form[aria-busy]")
  ensure
    browser.delete_network_conditions
  end

  it "takes away both labels when a second one is removed" do
    in_quick_succession(removing("Ruby"), removing("Work")) do
      expect_labels("Clip 01", [ "Work" ])
      expect_announced("Removed Ruby from this clipping.")
    end

    expect_no_labels("Clip 01")
  end

  it "takes away the label and opens the popover, which has the label as not added" do
    in_quick_succession(removing("Ruby"), opening_popover_on("Clip 01")) { expect_labels("Clip 01", [ "Work" ]) }

    expect(card("Clip 01")).to have_unchecked_field("Ruby", focused: true)
    expect(label_list).to eq([ "Ruby", "Work Added" ])
  end

  it "shows the added label and opens the popover on another clipping" do
    in_quick_succession(adding("New"), opening_popover_on("Clip 02")) do
      expect_labels("Clip 01", %w[ New Ruby Work ])
      expect(page).to have_no_field("New label")
    end

    expect(card("Clip 02")).to have_unchecked_field("New", focused: true)
  end

  it "removes a label of the clipping that another one was added to" do
    in_quick_succession(adding("New"), removing("Ruby")) { expect_labels("Clip 01", %w[ New Ruby Work ]) }

    expect(card("Clip 01")).to have_no_button("Remove Ruby from this clipping")
    expect_labels("Clip 01", %w[ New Work ])
  end

  describe "leaving the list" do
    def remove_label_and_leave_with(button_or_link, to:)
      with_late_answer_to(removing("Ruby")) do
        click_on button_or_link
        expect(page).to have_css("h1", text: to)
      end
    end

    it "stays logged out after logging out" do
      remove_label_and_leave_with("Log out", to: "Log in")

      visit root_path

      expect(page).to have_css("h1", text: "Log in").and have_current_path(new_user_session_path)
    end

    it "stays on the page of a link, without an error" do
      browser_errors
      remove_label_and_leave_with("Account", to: "Account")

      expect(page).to have_css("h1", text: "Account").and have_current_path(edit_user_registration_path)
      expect(browser_errors).to be_empty
    end
  end

  it "can be done after a change that failed because the network was down" do
    while_offline { remove_label_from("Clip 01", "Ruby") }

    remove_label_from("Clip 01", "Work")

    expect_labels("Clip 01", [ "Ruby" ])
  end
end
