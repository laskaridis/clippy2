require "rails_helper"

RSpec.describe "Adding labels", :aggregate_failures, :label_popover, type: :system do
  let(:me) { create_confirmed_user }
  let!(:first) { create_clipping("Clip 01") }
  let!(:second) { create_clipping("Clip 02") }

  def create_clipping(text, user: me)
    user.clippings.create!(text:, url: "https://example.com/page")
  end

  # Expands a long text on another clipping, which only an update in place leaves expanded.
  def log_in_and_expand_text
    create_clipping("Long #{"a" * 300}Z")
    log_in_and_mark_window
    click_button "Show more"
  end

  def expect_updated_in_place
    expect(page).to have_text("aZ")
    expect_window_still_marked
  end

  describe "seeing labels" do
    it "shows a clipping's labels in alphabetical order, and none on one without labels" do
      [ "Zebra", "Άρθρα", "écru", "αθήνα", "Ideas" ].each { |name| first.add_label(name) }

      log_in

      expect_labels("Clip 01", [ "écru", "Ideas", "Zebra", "αθήνα", "Άρθρα" ])
      expect_no_labels("Clip 02")
    end

    it "shows labels on the second page too" do
      first.add_label("Ruby")
      19.times { |index| create_clipping("Newer #{index}") }

      log_in
      click_link "Older clippings"

      expect_labels("Clip 01", [ "Ruby" ])
    end

    it "never shows another user's labels" do
      create_clipping("Theirs", user: create_confirmed_user(email: "other@example.com")).add_label("Secret")

      log_in
      open_popover_on("Clip 01")

      expect(page).to have_no_text("Secret")
    end

    it "shows no label list and no way to remove or delete a label" do
      first.add_label("Ruby")

      log_in
      open_popover_on("Clip 01")

      expect(card("Clip 01").all("button").map(&:text)).to contain_exactly("Delete", "+ Add labels", "Add", "Cancel")
      expect(card("Clip 01")).to have_css("li", count: 1).and have_no_field(type: "checkbox")
    end
  end

  describe "a new label" do
    it "is shown on that clipping only" do
      log_in

      add_label_to("Clip 01", "Ruby")

      expect_labels("Clip 01", [ "Ruby" ])
      expect_no_labels("Clip 02")
    end

    it "is still there after a reload, on that clipping only" do
      log_in
      add_label_to("Clip 01", "Ruby")

      page.refresh

      expect_labels("Clip 01", [ "Ruby" ])
      expect_no_labels("Clip 02")
    end

    it "is shown in place, without reloading the window or collapsing an expanded text" do
      log_in_and_expand_text

      add_label_to("Clip 01", "Ruby")

      expect_labels("Clip 01", [ "Ruby" ])
      expect_updated_in_place
    end

    it "takes its alphabetical place among the labels already shown" do
      %w[ Ideas Zebra ].each { |name| first.add_label(name) }
      log_in

      add_label_to("Clip 01", "read later")

      expect_labels("Clip 01", [ "Ideas", "read later", "Zebra" ])
    end

    it "is shown without extra spaces" do
      log_in

      add_label_to("Clip 01", "  read   later ")

      expect_labels("Clip 01", [ "read later" ])
    end

    it "is added with Enter, gives the focus back and is announced" do
      log_in
      open_popover_on("Clip 01")

      fill_in "New label", with: "Ruby\n"

      expect(card("Clip 01")).to have_button("+ Add labels", focused: true).and have_no_field("New label")
      expect_announced("Added Ruby.")
    end
  end

  describe "a label with markup" do
    let(:markup) { "<script>alert(1)</script>" }

    before { log_in }

    def expect_markup_not_run
      expect(page).to have_no_css("article script, [role=status] script", visible: :all)
      expect { page.driver.browser.switch_to.alert }.to raise_error(Selenium::WebDriver::Error::NoSuchAlertError)
    end

    it "is shown literally below the clipping and does not run" do
      add_label_to("Clip 01", markup)

      expect_labels("Clip 01", [ markup ])
      expect_markup_not_run
    end

    it "is shown literally after a reload and does not run" do
      add_label_to("Clip 01", markup)
      page.refresh

      expect_labels("Clip 01", [ markup ])
      expect_markup_not_run
    end

    it "is announced literally and does not run" do
      add_label_to("Clip 01", markup)

      expect_announced("Added #{markup}.")
      expect_markup_not_run
    end
  end

  describe "a label I already have" do
    before do
      second.add_label("Ruby")
      log_in
    end

    it "is shown and announced as first written" do
      add_label_to("Clip 01", "ruby")

      expect_labels("Clip 01", [ "Ruby" ])
      expect_announced("Added Ruby.")
    end

    it "stays once on a clipping that has it, without an error" do
      add_label_to("Clip 02", "ruby")

      expect_labels("Clip 02", [ "Ruby" ])
      expect(page).to have_no_css("[role=alert]")
    end
  end

  describe "a refused label" do
    let(:too_long) { "A label can have up to 50 characters." }

    # Checks that the error is in the popover at the clipping.
    def write_refused_label(written, error:)
      open_popover_on("Clip 01")
      fill_in "New label", with: written
      click_button(type: "submit", text: /\AAdd/)
      expect(card("Clip 01")).to have_css("form [role=alert]", text: error, exact_text: true)
    end

    {
      "a" * 51 => "A label can have up to 50 characters.",
      "   " => "Choose a label or write a new one.",
      "" => "Choose a label or write a new one."
    }.each do |written, error|
      it "shows an error, keeps the text and saves nothing for #{written.inspect}" do
        log_in

        write_refused_label(written, error:)

        expect(card("Clip 01")).to have_field("New label", with: written, focused: true)
        expect(saved_labels).to eq([ 0, 0 ])
      end
    end

    it "marks the text field as invalid and described by the error" do
      log_in

      write_refused_label("a" * 51, error: too_long)

      expect(find_field("New label"))
        .to match_css("[aria-invalid=true][aria-describedby='#{find("[role=alert]")[:id]}']")
    end

    it "can be corrected and added" do
      log_in
      write_refused_label("a" * 51, error: too_long)

      find_field("New label").send_keys(:backspace, :enter)

      expect(page).to have_no_field("New label")
      expect_labels("Clip 01", [ "a" * 50 ])
    end

    it "is gone when the popover is opened again" do
      log_in
      write_refused_label("a" * 51, error: too_long)
      click_button "Cancel"

      open_popover_on("Clip 01")

      expect(page).to have_field("New label", with: "").and have_no_css("[role=alert]")
    end

    it "leaves the rest of the page as it is" do
      log_in_and_expand_text

      write_refused_label("a" * 51, error: too_long)

      expect_updated_in_place
    end
  end

  describe "deleting a clipping that has a label" do
    before do
      first.add_label("Ruby")
      log_in_and_mark_window
      accept_confirm { card("Clip 01").click_button("Delete") }
    end

    it "removes the clipping in place and keeps the label" do
      expect(page).to have_no_css("article", text: "Clip 01")
      expect_window_still_marked
      expect(saved_labels).to eq([ 1, 0 ])
    end
  end
end
