require "rails_helper"

RSpec.describe "Deleting clippings", :aggregate_failures, type: :system do
  let(:confirmation) { "Delete this clipping? This cannot be undone." }

  let!(:me) { User.create!(email_address: "me@example.com", password: "password") }

  # A full page reload discards window state, so a marker that survives a delete proves the update happened in place.
  def log_in_and_mark_window
    log_in
    page.execute_script("window.pageMarker = true")
  end

  def log_in
    visit new_session_path
    fill_in "Email", with: "me@example.com"
    fill_in "Password", with: "password"
    click_button "Log in"
    expect(page).to have_button("Log out")
  end

  def create_clipping(text, clipped_at: Time.current)
    travel_to(clipped_at) { me.clippings.create!(text:, url: "https://example.com/page") }
  end

  def card_texts
    all("article").map { |card| card.text[/Clip \d+/] }
  end

  def click_delete_on(text)
    within("article", text:) { click_button "Delete" }
  end

  def expect_window_still_marked
    expect(page.evaluate_script("window.pageMarker")).to be(true)
  end

  context "when the deletion is confirmed" do
    before do
      create_clipping("Clip 01", clipped_at: 3.minutes.ago)
      create_clipping("Clip 02", clipped_at: 2.minutes.ago)
      create_clipping("Clip 03", clipped_at: 1.minute.ago)
      log_in_and_mark_window
      accept_confirm(confirmation) { click_delete_on("Clip 02") }
    end

    it "removes only that card in place" do
      expect(page).to have_no_css("article", text: "Clip 02")
      expect(card_texts).to eq([ "Clip 03", "Clip 01" ])
      expect(page).to have_current_path(root_path)
      expect_window_still_marked
    end

    it "deletes the clipping for good" do
      expect(page).to have_no_css("article", text: "Clip 02")
      expect(Clipping.where(text: "Clip 02")).not_to exist

      visit root_path

      expect(card_texts).to eq([ "Clip 03", "Clip 01" ])
    end
  end

  it "keeps the clipping when the confirmation is cancelled" do
    clipping = create_clipping("Clip 01")
    log_in_and_mark_window

    dismiss_confirm(confirmation) { click_delete_on("Clip 01") }

    expect(page).to have_css("article", text: "Clip 01")
    expect(Clipping.exists?(clipping.id)).to be(true)
  end

  it "shows the empty state in place after deleting the last clipping" do
    create_clipping("Clip 01")
    log_in_and_mark_window

    accept_confirm(confirmation) { click_delete_on("Clip 01") }

    expect(page).to have_css("#empty_state").and have_no_css("article")
    expect_window_still_marked
  end
end
