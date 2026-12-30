require "rails_helper"

RSpec.describe "Removing labels", :aggregate_failures, :label_popover, type: :system do
  let(:me) { create_confirmed_user }
  let!(:first) { create_clipping("Clip 01") }
  let!(:second) { create_clipping("Clip 02") }

  def create_clipping(text)
    me.clippings.create!(text:, url: "https://example.com/page")
  end

  def find_label(name)
    me.labels.find_by!(name:)
  end

  def expect_no_chip_and_focus_on_add_labels
    expect(card("Clip 01")).to have_no_button("Remove Ruby from this clipping")
      .and have_button("+ Add labels", focused: true)
  end

  describe "one of two labels, with one of them on another clipping too" do
    before do
      %w[ Ruby Work ].each { |name| first.add_labels(name) }
      second.add_labels("Ruby")
      create_clipping("Long #{"a" * 300}Z")
      log_in_and_mark_window
      click_button "Show more"
      remove_label_from("Clip 01", "Ruby")
      expect_labels("Clip 01", [ "Work" ])
    end

    it "takes it away in place, without a confirmation, and keeps it on the other clipping" do
      expect_labels("Clip 02", [ "Ruby" ])
      expect(page).to have_text("aZ")
      expect_window_still_marked
    end

    it "is still so after a reload" do
      page.refresh

      expect_labels("Clip 01", [ "Work" ])
      expect_labels("Clip 02", [ "Ruby" ])
    end
  end

  it "takes away a label that was just added" do
    log_in_and_mark_window
    add_label_to("Clip 01", "Ruby")

    remove_label_from("Clip 01", "Ruby")

    expect_no_labels("Clip 01")
    expect_window_still_marked
  end

  describe "a label that is on no clipping any more" do
    before do
      first.add_labels("Ruby")
      log_in
    end

    it "stays in the label list after it was removed from its only clipping" do
      remove_label_from("Clip 01", "Ruby")
      expect_no_labels("Clip 01")

      open_popover_on("Clip 01")

      expect(label_list).to eq([ "Ruby" ])
      expect(page).to have_unchecked_field("Ruby")
    end

    it "stays in the label list after its only clipping was deleted" do
      accept_confirm { card("Clip 01").click_button("Delete") }
      expect(page).to have_no_css("article", text: "Clip 01")

      open_popover_on("Clip 02")

      expect(label_list).to eq([ "Ruby" ])
      expect(page).to have_unchecked_field("Ruby")
    end
  end

  describe "a label that is already gone elsewhere" do
    before do
      %w[ Ruby Work ].each { |name| first.add_labels(name) }
      log_in_and_mark_window
    end

    def expect_only_work_left_in_place
      expect_labels("Clip 01", [ "Work" ])
      expect_window_still_marked
    end

    it "goes away without an error when it was already removed from the clipping" do
      first.clipping_labels.delete_by(label: find_label("Ruby"))

      remove_label_from("Clip 01", "Ruby")

      expect_only_work_left_in_place
      expect_announced("Removed Ruby from this clipping.")
      expect(me.labels.pluck(:name)).to contain_exactly("Ruby", "Work")
    end

    it "goes away without an error when it was deleted" do
      find_label("Ruby").destroy!

      remove_label_from("Clip 01", "Ruby")

      expect_only_work_left_in_place
      expect_announced("Removed the label from this clipping.")
    end
  end

  describe "with an open popover that has a choice and a text" do
    before do
      first.add_labels("Ruby")
      second.add_labels("Ruby")
      %w[ Ideas Work ].each { |name| me.labels.create!(name:) }
      log_in
      open_popover_on("Clip 01")
      check "Work"
      fill_in "New label", with: "New"
    end

    def expect_choice_and_text_kept
      expect(page).to have_checked_field("Work").and have_field("New label", with: "New")
        .and have_button("Add 2 labels")
    end

    it "keeps them, and lets me choose the removed label again" do
      remove_label_from("Clip 01", "Ruby")

      expect(page).to have_unchecked_field("Ruby")
      expect(label_list).to eq(%w[ Ideas Ruby Work ])
      expect_choice_and_text_kept
    end

    it "adds the removed label again with the rest" do
      remove_label_from("Clip 01", "Ruby")
      check "Ruby"
      click_button "Add 3 labels"

      expect_labels("Clip 01", %w[ New Ruby Work ])
    end

    it "keeps them, and the label as added, when it is removed from another clipping" do
      remove_label_from("Clip 02", "Ruby")

      expect_no_labels("Clip 02")
      expect(label_list).to eq([ "Ideas", "Ruby Added", "Work" ])
      expect(page).to have_checked_field("Ruby", disabled: true)
      expect_choice_and_text_kept
    end

    it "keeps them, and takes the label out of the list, when it was deleted elsewhere" do
      find_label("Ruby").destroy!

      remove_label_from("Clip 01", "Ruby")

      expect(page).to have_no_field("Ruby", disabled: :all)
      expect(label_list).to eq(%w[ Ideas Work ])
      expect_choice_and_text_kept
    end

    it "gives the focus to '+ Add labels' and leaves the popover open" do
      card("Clip 01").find_button("Remove Ruby from this clipping").send_keys(:enter)

      expect_no_chip_and_focus_on_add_labels
      expect_choice_and_text_kept
    end
  end

  # The page still shows a label that was removed in another tab, while the label list of the popover is current.
  describe "a label that is chosen again after it was removed elsewhere" do
    before do
      first.add_labels("Ruby")
      log_in
      first.clipping_labels.delete_all
      open_popover_on("Clip 01")
      check "Ruby"
      fill_in "New label", with: "New"
    end

    it "is no longer chosen, and no longer counted on the button" do
      remove_label_from("Clip 01", "Ruby")

      expect(page).to have_unchecked_field("Ruby").and have_button("Add 1 label")
    end

    it "is no longer counted on the button when it was deleted, and an empty label list is hidden" do
      find_label("Ruby").destroy!

      remove_label_from("Clip 01", "Ruby")

      expect(page).to have_no_field("Ruby").and have_button("Add 1 label")
      expect(card("Clip 01")).to have_no_css("form ul")
    end
  end

  describe "with an open popover that has no choice and no text" do
    before do
      first.add_labels("Ruby")
      log_in
      open_popover_on("Clip 01")
    end

    it "leaves the popover open when the button is pressed with the keyboard" do
      card("Clip 01").find_button("Remove Ruby from this clipping").send_keys(:enter)

      expect_no_chip_and_focus_on_add_labels
      expect(page).to have_unchecked_field("Ruby").and have_field("New label")
    end

    it "closes the popover when the button is clicked" do
      remove_label_from("Clip 01", "Ruby")

      expect_no_labels("Clip 01")
      expect(page).to have_no_field("New label")
    end
  end

  describe "the remove button" do
    before do
      %w[ Ruby Work ].each { |name| first.add_labels(name) }
      log_in
    end

    it "names its label and has a tooltip" do
      %w[ Ruby Work ].each do |name|
        button = card("Clip 01").find_button("Remove #{name} from this clipping")

        expect(button[:title]).to eq("Remove from this clipping")
      end
    end

    it "gives the focus to '+ Add labels' and announces the removal" do
      card("Clip 01").find_button("Remove Ruby from this clipping").send_keys(:enter)

      expect_no_chip_and_focus_on_add_labels
      expect_announced("Removed Ruby from this clipping.")
    end
  end

  describe "a label with markup and quotes" do
    let(:markup) { %("><script>alert(1)</script>) }

    before do
      first.add_labels(markup)
      log_in
    end

    it "is named and announced literally and does not run" do
      remove_label_from("Clip 01", markup)

      expect_no_labels("Clip 01")
      expect_announced("Removed #{markup} from this clipping.")
      expect(page).to have_no_css("article script, [role=status] script", visible: :all)
      expect { page.driver.browser.switch_to.alert }.to raise_error(Selenium::WebDriver::Error::NoSuchAlertError)
    end
  end
end
