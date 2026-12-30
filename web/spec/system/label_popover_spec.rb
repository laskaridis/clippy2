require "rails_helper"

RSpec.describe "Label popover", :aggregate_failures, :label_popover, type: :system do
  let(:me) { create_confirmed_user }

  before do
    [ "Clip 01", "Clip 02", "Long #{"a" * 300}Z" ].each do |text|
      me.clippings.create!(text:, url: "https://example.com/page")
    end
    log_in_and_mark_window
  end

  def add_labels_button(text)
    card(text).find_button("+ Add labels")
  end

  def expect_closed_with_focus_on(text)
    expect(page).to have_no_field("New label")
    expect(card(text)).to have_button("+ Add labels", focused: true)
    expect(add_labels_button(text)["aria-expanded"]).to eq("false")
    expect(Label.count).to eq(0)
  end

  # The driver cannot compose characters, so this sends the event the browser would.
  def press_escape_while_composing
    find_field("New label").execute_script(<<~JS)
      this.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", bubbles: true, isComposing: true }))
    JS
  end

  def click_outside
    find("h1").click
  end

  it "opens at the clipping with the text field focused" do
    expect(add_labels_button("Clip 01")["aria-expanded"]).to eq("false")

    open_popover_on("Clip 01")

    expect(add_labels_button("Clip 01")["aria-expanded"]).to eq("true")
    expect(card("Clip 01")).to have_button("Add", exact: true).and have_button("Cancel")
  end

  it "has an accessible name" do
    open_popover_on("Clip 01")

    expect(card("Clip 01")).to have_css("form[aria-label='Add labels']")
  end

  it "tells on the button how many labels are added" do
    open_popover_on("Clip 01")

    fill_in "New label", with: "Ruby"
    expect(page).to have_button("Add 1 label")

    fill_in "New label", with: "  "
    expect(page).to have_button("Add", exact: true)
  end

  {
    "Escape" => ->(page) { page.send_keys(:escape) },
    "Cancel" => ->(page) { page.click_button("Cancel") },
    "a click on '+ Add labels'" => ->(page) { page.find("article", text: "Clip 01").click_button("+ Add labels") }
  }.each do |way, close|
    it "closes with #{way}, saves nothing and gives the focus back" do
      open_popover_on("Clip 01")
      fill_in "New label", with: "Ruby"

      close.call(page)

      expect_closed_with_focus_on("Clip 01")
    end
  end

  it "stays open when Escape only cancels the character an input method is composing" do
    open_popover_on("Clip 01")
    fill_in "New label", with: "日本"

    press_escape_while_composing

    expect(page).to have_field("New label", with: "日本")
  end

  it "does not keep the written text when it is closed" do
    open_popover_on("Clip 01")
    fill_in "New label", with: "Ruby"
    click_button "Cancel"

    open_popover_on("Clip 01")

    expect(page).to have_field("New label", with: "")
  end

  [ "", "  " ].each do |written|
    it "closes with a click outside when #{written.inspect} is written" do
      open_popover_on("Clip 01")
      fill_in "New label", with: written

      click_outside

      expect(page).to have_no_field("New label")
      expect(add_labels_button("Clip 01")["aria-expanded"]).to eq("false")
    end
  end

  it "stays open with a click outside when something is written" do
    open_popover_on("Clip 01")
    fill_in "New label", with: "Ruby"

    click_outside

    expect(page).to have_field("New label", with: "Ruby")
  end

  it "stays open with a click inside" do
    open_popover_on("Clip 01")

    find("label", text: "New label").click

    expect(page).to have_field("New label")
  end

  it "closes with a click on a control outside, which still works" do
    open_popover_on("Clip 01")

    click_button "Show more"

    expect(page).to have_no_field("New label").and have_text("aZ")
  end

  it "closes when it is opened on another clipping, also with written text" do
    open_popover_on("Clip 01")
    fill_in "New label", with: "Ruby"

    open_popover_on("Clip 02")

    expect(page).to have_field("New label", count: 1, with: "")
    expect([ "Clip 01", "Clip 02" ].map { |text| add_labels_button(text)["aria-expanded"] }).to eq(%w[ false true ])
  end

  it "leaves the rest of the page as it is" do
    click_button "Show more"

    open_popover_on("Clip 01")
    click_button "Cancel"

    expect(page).to have_no_field("New label").and have_text("aZ")
    expect_window_still_marked
  end
end
