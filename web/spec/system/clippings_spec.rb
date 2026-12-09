require "rails_helper"

RSpec.describe "Listing clippings", :aggregate_failures, type: :system do
  let!(:me) { User.create!(email_address: "me@example.com", password: "password") }
  let(:someone_else) { User.create!(email_address: "other@example.com", password: "password") }

  def log_in
    visit new_session_path
    fill_in "Email", with: "me@example.com"
    fill_in "Password", with: "password"
    click_button "Log in"
    expect(page).to have_button("Log out")
  end

  def create_clipping(user: me, clipped_at: Time.current, **attributes)
    attributes = { text: "Some clipped text", url: "https://example.com/page", title: "Example page" }.merge(attributes)
    travel_to(clipped_at) { user.clippings.create!(attributes) }
  end

  # Creates clippings named "Clip 01", "Clip 02", ..., each one minute newer than the previous.
  def create_numbered_clippings(count, user: me)
    count.times do |index|
      create_clipping(user:, text: format("Clip %02d", index + 1), clipped_at: (count - index).minutes.ago)
    end
  end

  def card_names
    all("article").map { |card| card.text[/Clip \d+/] }
  end

  def clip_names(numbers)
    numbers.map { |number| format("Clip %02d", number) }
  end

  def card_names_on_first_two_pages
    first_page = card_names
    click_link "Older clippings"
    expect(page).to have_link("Newer clippings")
    first_page + card_names
  end

  def expect_no_alert
    expect { page.driver.browser.switch_to.alert }.to raise_error(Selenium::WebDriver::Error::NoSuchAlertError)
  end

  describe "ordering and scope" do
    it "shows the newest clipping first, even when it was created first" do
      create_clipping(text: "Clip 02", clipped_at: 1.minute.ago)
      create_clipping(text: "Clip 01", clipped_at: 2.minutes.ago)
      create_clipping(text: "Clip 03", clipped_at: 30.seconds.ago)

      log_in

      expect(card_names).to eq([ "Clip 03", "Clip 02", "Clip 01" ])
    end

    it "shows each of 21 clippings clipped at the same time exactly once across pages" do
      same_time = 1.hour.ago
      21.times { |i| create_clipping(text: format("Clip %02d", i + 1), clipped_at: same_time) }

      log_in

      expect(card_names_on_first_two_pages.sort).to eq(clip_names(1..21))
    end

    it "never shows another user's clippings" do
      create_clipping(text: "Mine")
      create_clipping(user: someone_else, text: "Theirs")

      log_in

      expect(page).to have_css("article", text: "Mine")
      expect(page).to have_no_text("Theirs")
    end

    it "shows the empty state when only another user has clippings" do
      create_clipping(user: someone_else, text: "Theirs")

      log_in

      expect(page).to have_css("#empty_state")
      expect(page).to have_no_css("article")
    end

    it "shows the empty state when the user has no clippings" do
      log_in

      expect(page).to have_css("#empty_state")
    end

    it "does not show the empty state when the user has clippings" do
      create_clipping

      log_in

      expect(page).to have_css("article")
      expect(page).to have_no_css("#empty_state")
    end
  end

  describe "a card" do
    context "with a titled clipping" do
      before do
        create_clipping(text: "Clipped words", url: "https://news.example.org/story", title: "A story",
                        clipped_at: Time.utc(2026, 12, 8, 13, 5))
        travel_to(Time.utc(2026, 12, 8, 16, 5)) { log_in }
      end

      it "shows the text, the host and a title link to the source in a new tab" do
        expect(find("article")).to have_text("Clipped words").and have_text("news.example.org")
        expect(find("article")).to have_css(
          "a[href='https://news.example.org/story'][target='_blank'][rel='noopener noreferrer']", text: "A story"
        )
      end

      it "shows the clipped-at time relative to now, with the exact time on hover" do
        expect(find("article")).to have_css(
          "time[datetime='2026-12-08T13:05:00Z'][title='8 Dec 2026, 13:05 UTC']", text: "3 hours ago"
        )
      end
    end

    it "uses the URL as link text when the clipping has no title" do
      create_clipping(url: "https://example.com/untitled", title: nil)

      log_in

      expect(page).to have_link("https://example.com/untitled", href: "https://example.com/untitled")
    end

    it "uses the URL as link text when the title is blank" do
      create_clipping(url: "https://example.com/blank", title: "  ")

      log_in

      expect(page).to have_link("https://example.com/blank", href: "https://example.com/blank")
    end

    it "shows line breaks in the text" do
      create_clipping(text: "first line\nsecond line")

      log_in

      expect(find("article").text).to include("first line\nsecond line")
    end
  end

  describe "long text" do
    it "shows text of exactly 300 characters in full, without Show more" do
      create_clipping(text: "a" * 300)

      log_in

      expect(page).to have_text("a" * 300)
      expect(page).to have_no_button("Show more")
    end

    it "shows text of 299 characters without Show more" do
      create_clipping(text: "a" * 299)

      log_in

      expect(page).to have_text("a" * 299)
      expect(page).to have_no_button("Show more")
    end

    context "with text longer than 300 characters" do
      before do
        create_clipping(text: "#{"a" * 300}Z")
        log_in
      end

      it "shows only the first 300 characters" do
        expect(page).to have_text("#{"a" * 300}…")
        expect(page).to have_no_text("Z")
      end

      it "reveals the rest in place on Show more" do
        click_button "Show more"

        expect(page).to have_text("#{"a" * 300}Z").and have_no_text("#{"a" * 300}…")
        expect(page).to have_no_button("Show more")
        expect(page).to have_current_path(root_path)
      end
    end

    it "counts multibyte characters as single characters" do
      create_clipping(text: "é" * 300, clipped_at: 1.minute.ago)
      create_clipping(text: "#{"é" * 300}ü")

      log_in

      expect(page).to have_text("é" * 300, count: 2).and have_no_text("ü")
      expect(page).to have_button("Show more", count: 1)
    end

    it "keeps markup in long text literal before and after Show more" do
      create_clipping(text: "<b>bold</b> #{"a" * 300}")

      log_in

      expect(page).to have_text("<b>bold</b>").and have_no_css("article b")

      click_button "Show more"

      expect(page).to have_text("<b>bold</b> #{"a" * 300}").and have_no_css("article b")
    end
  end

  describe "pagination" do
    it "shows no page controls for exactly 20 clippings" do
      create_numbered_clippings(20)

      log_in

      expect(card_names.size).to eq(20)
      expect(page).to have_no_link("Older clippings")
      expect(page).to have_no_link("Newer clippings")
    end

    context "with 21 clippings" do
      before do
        create_numbered_clippings(21)
        log_in
      end

      it "shows the newest 20 first, without a Newer link" do
        expect(card_names).to eq(clip_names(21.downto(2)))
        expect(page).to have_no_link("Newer clippings")
      end

      it "shows the oldest on the next page, without an Older link" do
        click_link "Older clippings"

        expect(page).to have_link("Newer clippings").and have_no_link("Older clippings")
        expect(card_names).to eq([ "Clip 01" ])
      end

      it "goes back to the newest 20 with the Newer link" do
        click_link "Older clippings"
        click_link "Newer clippings"

        expect(page).to have_link("Older clippings").and have_no_link("Newer clippings")
        expect(card_names).to eq(clip_names(21.downto(2)))
      end
    end

    it "shows both controls on a middle page" do
      create_numbered_clippings(41)

      log_in
      click_link "Older clippings"

      expect(page).to have_link("Newer clippings").and have_link("Older clippings")
      expect(card_names).to eq(clip_names(21.downto(2)))
    end

    it "shows no cards, no empty state and a Newer link past the last page" do
      create_numbered_clippings(3)

      log_in
      visit root_path(page: 99)

      expect(page).to have_link("Newer clippings")
      expect(page).to have_no_css("article, #empty_state")
    end

    it "does not count another user's clippings" do
      create_numbered_clippings(20)
      create_numbered_clippings(5, user: someone_else)

      log_in

      expect(card_names.size).to eq(20)
      expect(page).to have_no_link("Older clippings")
    end
  end

  describe "markup in clippings" do
    it "renders script and HTML tags in text and title literally" do
      create_clipping(text: "<script>alert(1)</script> <b>x</b>", title: "<script>alert(1)</script> <b>x</b>")

      log_in

      expect(find("article")).to have_text("<script>alert(1)</script> <b>x</b>", count: 2)
      expect(find("article")).to have_no_css("script, b", visible: :all)
      expect_no_alert
    end

    it "escapes markup in an untitled clipping's URL" do
      url = %q{https://example.com/?q="><script>alert(1)</script>}
      create_clipping(url:, title: nil)

      log_in

      expect(find("article")).to have_link(url, href: url).and have_no_css("script", visible: :all)
      expect_no_alert
    end
  end
end
