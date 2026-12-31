require "rails_helper"

RSpec.describe "Adding labels", :aggregate_failures, :label_popover, type: :system do
  let(:me) { create_confirmed_user }
  let!(:first) { create_clipping("Clip 01") }

  before { create_clipping("Clip 02") }

  def create_clipping(text, user: me)
    user.clippings.create!(text:, url: "https://example.com/page")
  end

  def create_label(name, user: me)
    user.labels.create!(name:)
  end

  def choose_labels(text, *names, written: "")
    open_popover_on(text)
    names.each { |name| check name }
    fill_in "New label", with: written
  end

  def expect_choices(chosen:, not_chosen:)
    expect(label_list).to match_array(chosen + not_chosen)
    expect(chosen.map { |name| find_field(name) }).to all(be_checked)
    expect(page).to have_unchecked_field(type: "checkbox", count: not_chosen.size)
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

  describe "the label list" do
    it "is not there when I have no labels" do
      log_in

      open_popover_on("Clip 01")

      expect(page).to have_field("New label", focused: true).and have_no_field(type: "checkbox", disabled: :all)
      expect(card("Clip 01")).to have_no_css("form[aria-label='Add labels'] ul")
    end

    it "has a label written on another clipping before, without a page reload" do
      log_in_and_mark_window
      add_label_to("Clip 01", "Ruby")

      open_popover_on("Clip 02")

      expect(page).to have_unchecked_field("Ruby")
      expect_window_still_marked
    end
  end

  describe "choosing labels" do
    before do
      %w[ Ideas Ruby Work ].each { |name| create_label(name) }
      log_in_and_expand_text
    end

    describe "together with a written one" do
      before do
        choose_labels("Clip 01", "Ideas", "Ruby", written: "Writing")
        click_button "Add 3 labels"
      end

      it "adds them all in place" do
        expect_labels("Clip 01", %w[ Ideas Ruby Writing ])
        expect_updated_in_place
      end

      it "closes the popover, gives the focus back and announces them all" do
        expect(card("Clip 01")).to have_button("+ Add labels", focused: true).and have_no_field("New label")
        expect_announced("Added Ideas, Ruby, Writing.")
      end
    end
  end

  describe "refused choices" do
    before do
      %w[ Ideas Ruby Work ].each { |name| create_label(name) }
      log_in
    end

    def add_too_long_label_with_choices
      choose_labels("Clip 01", "Ideas", "Ruby", written: "a" * 51)
      click_button "Add 3 labels"
      expect_refused("Clip 01", error: "A label can have up to 50 characters.")
    end

    # Deletes "Ruby" between choosing and adding it.
    def add_deleted_label_with_others
      choose_labels("Clip 01", "Ideas", "Ruby", written: "New")
      me.labels.find_by!(name: "Ruby").destroy!
      click_button "Add 3 labels"
      expect_refused("Clip 01", error: "A label you chose no longer exists.")
    end

    it "adds nothing and keeps the choices and the text when the written label is refused" do
      add_too_long_label_with_choices

      expect(page).to have_field("New label", with: "a" * 51, focused: true).and have_button("Add 3 labels")
      expect_choices(chosen: %w[ Ideas Ruby ], not_chosen: [ "Work" ])
      expect(saved_labels).to eq([ 3, 0 ])
    end

    it "adds the kept choices and the text after correcting it" do
      add_too_long_label_with_choices

      fill_in "New label", with: "Writing"
      click_button "Add 3 labels"

      expect_labels("Clip 01", %w[ Ideas Ruby Writing ])
    end

    it "adds nothing when a chosen label was deleted, and keeps the other choices and the text" do
      add_deleted_label_with_others

      expect_choices(chosen: [ "Ideas" ], not_chosen: [ "Work" ])
      expect(page).to have_field("New label", with: "New").and have_button("Add 2 labels")
      expect(saved_labels).to eq([ 2, 0 ])
    end

    it "adds the other choices and the text after a chosen label was deleted" do
      add_deleted_label_with_others

      click_button "Add 2 labels"

      expect_labels("Clip 01", %w[ Ideas New ])
    end
  end

  describe "a new label" do
    it "is shown on that clipping only" do
      log_in

      add_label_to("Clip 01", "Ruby")

      expect_labels("Clip 01", [ "Ruby" ])
      expect_no_labels("Clip 02")
    end

    it "is shown in place, without reloading the window or collapsing an expanded text" do
      log_in_and_expand_text

      add_label_to("Clip 01", "Ruby")

      expect_labels("Clip 01", [ "Ruby" ])
      expect_updated_in_place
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

    it "is announced literally and does not run" do
      add_label_to("Clip 01", markup)

      expect_announced("Added #{markup}.")
      expect_markup_not_run
    end
  end

  describe "a refused label" do
    let(:too_long) { "A label can have up to 50 characters." }

    # Checks that the error is in the popover at the clipping.
    def write_refused_label(written, error:)
      open_popover_on("Clip 01")
      fill_in "New label", with: written
      click_button(type: "submit", text: /\AAdd/)
      expect_refused("Clip 01", error:)
    end

    it "shows an error, keeps the text and saves nothing" do
      log_in

      write_refused_label("a" * 51, error: too_long)

      expect(card("Clip 01")).to have_field("New label", with: "a" * 51, focused: true)
      expect(saved_labels).to eq([ 0, 0 ])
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
      first.add_labels("Ruby")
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
