require "rails_helper"

RSpec.describe "Deleting labels", :aggregate_failures, :label_popover, type: :system do
  let(:me) { create_confirmed_user }
  let!(:first) { create_clipping("Clip 01") }
  let!(:second) { create_clipping("Clip 02") }

  def create_clipping(text)
    me.clippings.create!(text:, url: "https://example.com/page")
  end

  def create_labels(*names)
    names.each { |name| me.labels.create!(name:) }
  end

  def put_labels(clipping, *names)
    clipping.add_labels(nil, chosen_ids: names.map { |name| me.labels.find_or_create_by_name(name).id })
  end

  def delete_clipping(text)
    accept_confirm { card(text).click_button("Delete") }
    expect(page).to have_no_css("article", text:)
  end

  def open_popover_and_delete_label(text, name)
    open_popover_on(text)
    accept_deleting_label(name)
    expect_deleted_from_list(name)
  end

  # Leaves "Clip 01" and "Clip 02" on the second page.
  def fill_first_page
    Array.new(20) { |index| create_clipping("Newer #{index}") }
  end

  def confirmation(name, effect)
    %(Delete the label "#{name}"? #{effect} This cannot be undone.)
  end

  def one_clipping
    "It will also be removed from 1 clipping."
  end

  def expect_effects(effects)
    shown = effects.keys.index_with { |name| cancel_deleting_label(name) }
    expect(shown).to eq(effects.to_h { |name, effect| [ name, confirmation(name, effect) ] })
  end

  def expect_effect(name, effect)
    expect(page).to have_css("button[data-turbo-confirm*='#{effect}'][aria-label='Delete the label #{name}']")
    expect_effects(name => effect)
  end

  def expect_deleted_from_list(name)
    expect(page).to have_no_button("Delete the label #{name}").and have_field("New label")
  end

  def choose_and_write(*names, written:)
    names.each { |name| check name }
    fill_in "New label", with: written
  end

  describe "the delete button" do
    before do
      put_labels(first, "Ruby")
      put_labels(second, "Work")
      create_labels("Ideas")
      log_in
      open_popover_on("Clip 01")
    end

    it "is on every label in the list, also on those already on the clipping" do
      expect(label_list).to eq([ "Ideas", "Ruby Added", "Work" ])
      %w[ Ideas Ruby Work ].each do |name|
        expect(find_button("Delete the label #{name}")[:title]).to eq("Delete label")
      end
    end

    it "is not what Enter in the text field presses" do
      fill_in "New label", with: "New\n"

      expect_labels("Clip 01", %w[ New Ruby ])
      expect(Label.pluck(:name)).to contain_exactly("Ideas", "New", "Ruby", "Work")
    end
  end

  describe "the confirmation" do
    describe "for labels on clippings of two pages" do
      before do
        fill_first_page.first(2).each { |clipping| put_labels(clipping, "Ruby", "Work") }
        put_labels(first, "Ruby")
        put_labels(second, "Ruby", "Once")
        create_labels("Ideas")
        log_in
        open_popover_on("Newer 19")
      end

      it "tells how many clippings have the label, on all pages" do
        expect_effects("Ruby" => "It will also be removed from 4 clippings.",
          "Work" => "It will also be removed from 2 clippings.")
      end

      it "tells when one clipping has the label" do
        expect_effects("Once" => one_clipping)
      end

      it "tells when no clipping has the label" do
        expect_effects("Ideas" => "No clippings have it.")
      end
    end

    describe "for a label with markup and quotes" do
      let(:markup) { %("><script>alert(1)</script> & 'x') }

      before do
        put_labels(first, markup)
        log_in
        open_popover_on("Clip 01")
      end

      it "shows it literally, and so does the status message" do
        message = accept_deleting_label(markup)

        expect(message).to eq(confirmation(markup, one_clipping))
        expect_announced("Deleted the label #{markup}.")
        expect(page).to have_no_css("article script, [role=status] script", visible: :all)
        expect { page.driver.browser.switch_to.alert }.to raise_error(Selenium::WebDriver::Error::NoSuchAlertError)
      end
    end
  end

  describe "the number in the confirmation, without a page reload" do
    after { expect_window_still_marked }

    describe "for a label on one clipping" do
      before do
        put_labels(first, "Ruby")
        log_in_and_mark_window
      end

      it "is right after adding the label" do
        add_label_to("Clip 02", "Ruby")

        open_popover_on("Clip 01")

        expect_effect("Ruby", "It will also be removed from 2 clippings.")
      end

      it "is right after deleting the clipping" do
        delete_clipping("Clip 01")

        open_popover_on("Clip 02")

        expect_effect("Ruby", "No clippings have it.")
      end
    end

    describe "for a label on two clippings" do
      before do
        [ first, second ].each { |clipping| put_labels(clipping, "Ruby") }
        create_labels("Work")
        log_in_and_mark_window
      end

      it "is right after removing the label" do
        remove_label_from("Clip 01", "Ruby")
        expect_no_labels("Clip 01")

        open_popover_on("Clip 01")

        expect_effect("Ruby", one_clipping)
      end

      it "is right after a refused label" do
        open_popover_on("Clip 01")
        fill_in "New label", with: "a" * 51
        click_button "Add 1 label"
        expect_refused("Clip 01", error: "A label can have up to 50 characters.")

        expect_effects("Ruby" => "It will also be removed from 2 clippings.", "Work" => "No clippings have it.")
      end
    end

    describe "while a popover with a choice and a text is open" do
      let!(:third) { create_clipping("Clip 03") }

      before { create_labels("Ideas") }

      def open_and_fill_in(chosen)
        log_in_and_mark_window
        open_popover_on("Clip 01")
        choose_and_write(chosen, written: "New")
      end

      def expect_kept(chosen)
        expect(page).to have_checked_field(chosen).and have_field("New label", with: "New")
          .and have_button("Add 2 labels")
      end

      it "is right after removing the label from the same clipping" do
        [ first, second ].each { |clipping| put_labels(clipping, "Ruby") }
        open_and_fill_in("Ideas")

        remove_label_from("Clip 01", "Ruby")

        expect_effect("Ruby", one_clipping)
        expect_kept("Ideas")
      end

      it "is right after removing the label, which is chosen, from another clipping" do
        [ second, third ].each { |clipping| put_labels(clipping, "Ruby") }
        open_and_fill_in("Ruby")

        remove_label_from("Clip 02", "Ruby")

        expect_effect("Ruby", one_clipping)
        expect_kept("Ruby")
      end

      it "is right for every label of a deleted clipping, and unchanged for others" do
        { second => %w[ Ruby Work ], third => %w[ Ruby Ideas ] }.each { |clipping, names| put_labels(clipping, *names) }
        open_and_fill_in("Ruby")

        delete_clipping("Clip 02")

        expect_effects("Ruby" => one_clipping, "Work" => "No clippings have it.", "Ideas" => one_clipping)
        expect_kept("Ruby")
      end
    end
  end

  describe "accepting the confirmation" do
    describe "for a label on two clippings on screen" do
      before do
        [ first, second ].each { |clipping| put_labels(clipping, "Ruby", "Work") }
        create_clipping("Long #{"a" * 300}Z")
        log_in_and_mark_window
        click_button "Show more"
        open_popover_on("Clip 01")
      end

      def expect_only_work_left_in_place
        [ "Clip 01", "Clip 02" ].each { |text| expect_labels(text, [ "Work" ]) }
        expect(label_list).to eq([ "Work Added" ])
        expect(page).to have_css("article", count: 3).and have_text("aZ")
        expect_window_still_marked
      end

      it "takes the label out of the list and off both clippings, in place" do
        accept_deleting_label("Ruby")

        expect_deleted_from_list("Ruby")
        expect_only_work_left_in_place
        expect(Clipping.count).to eq(3)
      end

      it "does the same without an error when the label was already deleted in another tab" do
        me.labels.find_by!(name: "Ruby").destroy!

        accept_deleting_label("Ruby")

        expect_deleted_from_list("Ruby")
        expect_only_work_left_in_place
        expect_announced("Deleted the label.")
      end

      it "takes it also off a clipping that got it in another tab, which the number did not include" do
        put_labels(me.clippings.find_by!("text LIKE 'Long%'"), "Ruby")

        message = accept_deleting_label("Ruby")

        expect(message).to include("2 clippings")
        expect_deleted_from_list("Ruby")
        expect(ClippingLabel.joins(:label).distinct.pluck(:name)).to eq([ "Work" ])
      end

      it "lets me write the label again as a new one, on that clipping only" do
        accept_deleting_label("Ruby")
        fill_in "New label", with: "ruby\n"

        expect_labels("Clip 01", %w[ ruby Work ])
        expect_labels("Clip 02", [ "Work" ])
        expect(Label.pluck(:name)).to contain_exactly("ruby", "Work")
      end
    end

    describe "for a label on clippings of two pages, after a reload" do
      before do
        [ first, fill_first_page.last ].each { |clipping| put_labels(clipping, "Ruby") }
        log_in
        open_popover_and_delete_label("Newer 19", "Ruby")
        page.refresh
      end

      it "leaves the label on no page, and keeps every clipping" do
        expect_no_labels("Newer 19")
        click_link "Older clippings"
        expect_no_labels("Clip 01")
        expect(Clipping.count).to eq(22)
      end

      it "leaves the label out of the list" do
        open_popover_on("Newer 19")

        expect(label_list).to be_empty
      end
    end

    describe "with other choices and a text" do
      before do
        create_labels("Ideas", "Ruby", "Work")
        log_in
        open_popover_on("Clip 01")
        choose_and_write("Ideas", "Ruby", written: "New")
      end

      it "keeps them, no longer counts the deleted one, and saves nothing" do
        expect(page).to have_button("Add 3 labels")

        accept_deleting_label("Ruby")

        expect(page).to have_checked_field("Ideas").and have_unchecked_field("Work")
          .and have_field("New label", with: "New").and have_button("Add 2 labels")
        expect(saved_labels).to eq([ 2, 0 ])
      end

      it "lets me add them" do
        accept_deleting_label("Ruby")
        click_button "Add 2 labels"

        expect_labels("Clip 01", %w[ Ideas New ])
      end
    end

    it "leaves the popover open and adds nothing when nothing is chosen or written" do
      create_labels("Ideas", "Ruby")
      log_in

      open_popover_and_delete_label("Clip 01", "Ruby")

      expect(label_list).to eq([ "Ideas" ])
      expect(saved_labels).to eq([ 1, 0 ])
    end

    describe "for my only label, with the keyboard" do
      before do
        create_labels("Ruby")
        log_in
        open_popover_on("Clip 01")
        accept_confirm { find_button("Delete the label Ruby").send_keys(:enter) }
      end

      it "gives the focus to the text field and announces the deletion" do
        expect_announced("Deleted the label Ruby.")
        expect(page).to have_field("New label", focused: true)
      end

      it "hides the list" do
        expect_deleted_from_list("Ruby")
        expect(card("Clip 01")).to have_no_css("form ul")
      end
    end
  end

  describe "cancelling the confirmation" do
    before do
      put_labels(first, "Ruby")
      create_labels("Ideas")
      log_in_and_mark_window
      open_popover_on("Clip 01")
      choose_and_write("Ideas", written: "New")
      cancel_deleting_label("Ruby")
    end

    it "leaves the clipping, the list and the saved labels as they are" do
      expect_labels("Clip 01", [ "Ruby" ])
      expect(label_list).to eq([ "Ideas", "Ruby Added" ])
      expect(saved_labels).to eq([ 2, 1 ])
    end

    it "keeps the choice and the text" do
      expect(page).to have_checked_field("Ideas").and have_field("New label", with: "New")
        .and have_button("Add 2 labels")
      expect_window_still_marked
    end
  end

  describe "on the second page" do
    before do
      [ first, fill_first_page.last ].each { |clipping| put_labels(clipping, "Ruby") }
      log_in
      visit_first_page_as_linked
      click_link "Older clippings"
      open_popover_and_delete_label("Clip 01", "Ruby")
    end

    # Turbo caches by URL, so an outdated copy needs the same URL as in the "Newer clippings" link.
    def visit_first_page_as_linked
      visit root_path(page: 1)
      page.execute_script("window.pageMarker = true")
      expect_labels("Newer 19", [ "Ruby" ])
    end

    it "takes the label off the first page too, when I go there with the Back button" do
      page.go_back

      expect_no_labels("Newer 19")
      expect_window_still_marked
    end

    it "shows no outdated copy of the first page while it loads" do
      click_button "Cancel"

      with_late_answer_to(-> { click_link "Newer clippings" }) do
        expect(page).to have_css("article", text: "Clip 01").and have_no_css("article", text: "Newer 19")
      end

      expect_no_labels("Newer 19")
    end
  end
end
