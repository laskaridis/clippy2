require "rails_helper"

RSpec.describe "Adding labels", :aggregate_failures, :label_popover, type: :system do
  let(:me) { create_confirmed_user }
  let!(:first) { create_clipping("Clip 01") }
  let!(:second) { create_clipping("Clip 02") }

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

  describe "seeing labels" do
    it "shows a clipping's labels in alphabetical order, and none on one without labels" do
      [ "Zebra", "Άρθρα", "écru", "αθήνα", "Ideas" ].each { |name| first.add_labels(name) }

      log_in

      expect_labels("Clip 01", [ "écru", "Ideas", "Zebra", "αθήνα", "Άρθρα" ])
      expect_no_labels("Clip 02")
    end

    it "shows labels on the second page too" do
      first.add_labels("Ruby")
      19.times { |index| create_clipping("Newer #{index}") }

      log_in
      click_link "Older clippings"

      expect_labels("Clip 01", [ "Ruby" ])
    end

    it "never shows another user's labels" do
      create_clipping("Theirs", user: create_confirmed_user(email: "other@example.com")).add_labels("Secret")

      log_in
      open_popover_on("Clip 01")

      expect(page).to have_no_text("Secret")
    end

    it "shows no way to delete a label from the label list" do
      first.add_labels("Ruby")

      log_in
      open_popover_on("Clip 01")

      expect(card("Clip 01").all("form[aria-label='Add labels'] button").map(&:text))
        .to contain_exactly("Add", "Cancel")
    end
  end

  describe "the label list" do
    describe "with labels on this clipping, on another and on none" do
      before do
        first.add_labels("Ruby")
        second.add_labels("écru")
        [ "αθήνα", "Zebra", "Ideas" ].each { |name| create_label(name) }
        log_in
        open_popover_on("Clip 01")
      end

      it "has them all in alphabetical order, with those on the clipping marked as added" do
        expect(label_list).to eq([ "écru", "Ideas", "Ruby Added", "Zebra", "αθήνα" ])
      end

      it "has those on the clipping checked and disabled, and lets me choose the others" do
        expect(page).to have_checked_field("Ruby", disabled: true)
          .and have_unchecked_field(type: "checkbox", count: 4)
      end
    end

    it "lets me choose a label on a clipping that does not have it" do
      first.add_labels("Ruby")
      log_in

      open_popover_on("Clip 02")

      expect(label_list).to eq([ "Ruby" ])
      expect(page).to have_unchecked_field("Ruby")
    end

    it "is not there when I have no labels" do
      log_in

      open_popover_on("Clip 01")

      expect(page).to have_field("New label", focused: true).and have_no_field(type: "checkbox", disabled: :all)
      expect(card("Clip 01")).to have_no_css("form[aria-label='Add labels'] ul")
    end

    describe "when another user has labels too" do
      before do
        someone_else = create_confirmed_user(email: "other@example.com")
        %w[ Ideas Secret ].each { |name| create_label(name, user: someone_else) }
        create_label("Ideas")
      end

      it "has only mine" do
        log_in
        open_popover_on("Clip 01")

        expect(label_list).to eq([ "Ideas" ])
      end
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

    it "adds them to that clipping only" do
      choose_labels("Clip 01", "Ideas", "Work")
      click_button "Add 2 labels"

      expect_labels("Clip 01", %w[ Ideas Work ])
      expect_no_labels("Clip 02")
    end

    it "adds them so that they are still there after a reload" do
      choose_labels("Clip 01", "Ideas", "Work")
      click_button "Add 2 labels"
      expect_labels("Clip 01", %w[ Ideas Work ])

      page.refresh

      expect_labels("Clip 01", %w[ Ideas Work ])
    end

    it "adds them when only spaces are written" do
      choose_labels("Clip 01", "Ruby", written: "   ")
      click_button "Add 1 label"

      expect_labels("Clip 01", [ "Ruby" ])
      expect(Label.count).to eq(3)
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

    def add_nothing
      open_popover_on("Clip 01")
      click_button "Add", exact: true
      expect_refused("Clip 01", error: "Choose a label or write a new one.")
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

    it "asks to choose or write a label when nothing is chosen, also with one already added" do
      first.add_labels("Ruby")
      add_nothing

      expect(label_list).to eq([ "Ideas", "Ruby Added", "Work" ])
      expect(saved_labels).to eq([ 3, 1 ])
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

    it "shows no list when all labels were deleted" do
      choose_labels("Clip 01", "Ruby")
      Label.destroy_all
      click_button "Add 1 label"

      expect_refused("Clip 01", error: "A label you chose no longer exists.")
      expect(card("Clip 01")).to have_no_css("form li")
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
      %w[ Ideas Zebra ].each { |name| first.add_labels(name) }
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

    it "is shown literally in the label list and does not run" do
      add_label_to("Clip 01", markup)

      open_popover_on("Clip 02")

      expect(label_list).to eq([ markup ])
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
      second.add_labels("Ruby")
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
      expect_refused("Clip 01", error:)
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
