# Uses the labels of a clipping in the browser, as a user does.
module LabelPopover
  ADD_LABELS = "+ Add labels".freeze

  # A full page load discards window state, so a marker that survives proves the page was updated in place.
  def log_in_and_mark_window
    log_in
    page.execute_script("window.pageMarker = true")
  end

  # Skips the login form, which has its own specs, because filling it in is slow.
  def log_in
    sign_in User.find_by!(email: "me@example.com")
    visit root_path
    expect(page).to have_css("h1", text: "Your clippings")
  end

  def log_out_in_another_tab
    within_window(open_new_window) do
      visit root_path
      click_button "Log out"
      expect(page).to have_css("h1", text: "Log in")
    end
  end

  def card(text)
    find("article", text:)
  end

  # The focus moves into the popover last.
  def open_popover_on(text)
    within(card(text)) do
      click_button ADD_LABELS
      expect(page).to have_css("form[aria-label='Add labels'] :focus")
    end
  end

  # The label list in the open popover, with "Added" after the labels that are already on the clipping.
  def label_list
    all("form[aria-label='Add labels'] li").map { |row| row.text.squish }
  end

  def add_label_to(text, name)
    open_popover_on(text)
    fill_in "New label", with: name
    click_button "Add 1 label"
    expect(page).to have_no_field("New label")
  end

  def remove_label_from(text, name)
    card(text).click_button("Remove #{name} from this clipping")
  end

  # Both return the text of the confirmation.
  def accept_deleting_label(name)
    accept_confirm { click_button "Delete the label #{name}" }
  end

  def cancel_deleting_label(name)
    dismiss_confirm { click_button "Delete the label #{name}" }
  end

  def expect_labels(text, names)
    expect(card(text).all("ul[aria-label='Labels'] li > span", count: names.size).map(&:text)).to eq(names)
  end

  def expect_refused(text, error:)
    expect(card(text)).to have_css("form [role=alert]", text: error, exact_text: true)
  end

  def expect_no_labels(text)
    expect(card(text)).to have_button(ADD_LABELS).and have_no_css("li")
  end

  # The status message is only for screen readers.
  def expect_announced(message)
    expect(page).to have_css("[role=status]", text: message, exact_text: true, visible: :all)
  end

  def expect_window_still_marked
    expect(page.evaluate_script("window.pageMarker")).to be(true)
  end
end

RSpec.configure { |config| config.include LabelPopover, :label_popover }
