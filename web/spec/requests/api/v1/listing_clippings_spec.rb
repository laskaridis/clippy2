require "rails_helper"

RSpec.describe "GET /api/v1/clippings", type: :request do
  let!(:me) { create_confirmed_user }
  let(:page_url) { "https://example.com/a?id=1" }
  let(:noon) { Time.utc(2026, 12, 1, 12) }

  before { post user_session_path, params: { user: { email: "me@example.com", password: "password" } } }

  # Creates a clipping with the exact clipped-at time, which the model otherwise takes from the clock.
  def create_clipping(at: noon, user: me, **attributes)
    travel_to(at, with_usec: true) do
      user.clippings.create!({ text: "Some text", url: page_url }.merge(attributes))
    end
  end

  # Creates clippings one minute apart and returns their ids, newest first.
  def create_page_clippings(count, **)
    Array.new(count) { |index| create_clipping(at: noon + index.minutes, **).id }.reverse
  end

  def list(url: page_url, **params)
    get api_v1_clippings_path, params: { url:, **params }, headers: { "Accept" => "application/json" }
    json
  end

  def json
    response.parsed_body
  end

  def listed_ids(answer = json)
    answer.fetch("clippings").pluck("id")
  end

  # Follows next_cursor from an answer to the end and returns the later answers. The limit stops a cursor that does not
  # advance from being followed forever.
  def list_older_than(answer, limit: 10)
    cursor = answer["next_cursor"]
    return [] unless cursor && limit.positive?

    older = list(cursor:)
    [ older, *list_older_than(older, limit: limit - 1) ]
  end

  describe "the answer" do
    it "lists only the page's clippings" do
      clipping = create_clipping
      create_clipping(url: "https://example.com/other")

      list

      expect(listed_ids).to eq([ clipping.id ])
    end

    it "lists the newest first" do
      middle, oldest, newest = [ 2, 1, 3 ].map { |hours| create_clipping(at: noon + hours.hours).id }

      list

      expect(listed_ids).to eq([ newest, middle, oldest ])
    end

    it "lists clippings with the same fields as the answer to creating them" do
      post api_v1_clippings_path, params: { clipping: { text: "Some text", url: page_url, title: "A page" } },
        headers: { "Origin" => Rails.configuration.x.clippy_extension_origin }
      created = json

      expect(list).to eq("clippings" => [ created ], "next_cursor" => nil)
    end

    it "has the URL, text and missing title as stored" do
      text = "First line\r\n<script>alert(1)</script>\n#{"a" * 50_000}"[0, 50_000]
      create_clipping(url: "#{page_url}#intro", text:, title: nil)

      expect(list["clippings"].sole).to include("url" => "#{page_url}#intro", "text" => text, "title" => nil)
    end

    it "is an empty list for a page without clippings" do
      create_clipping(url: "https://example.com/other")

      expect(list).to eq("clippings" => [], "next_cursor" => nil)
    end

    [ "chrome://settings", "not a url" ].each do |url|
      it "is an empty list for #{url.inspect}, which cannot be clipped" do
        expect(list(url:)).to eq("clippings" => [], "next_cursor" => nil)
      end
    end

    it "has all clippings and no next cursor for exactly 20" do
      ids = create_page_clippings(20)
      # Older, but not from the page.
      create_clipping(at: noon - 1.hour, url: "https://example.com/other")

      expect(list).to include("clippings" => have_attributes(size: ids.size), "next_cursor" => nil)
    end

    it "has the newest 20 clippings and a next cursor for 21" do
      ids = create_page_clippings(21)

      list

      expect([ listed_ids, json["next_cursor"] ]).to match([ ids.first(20), be_a(String) ])
    end
  end

  describe "the page" do
    [
      [ "https://example.com/a?id=1#intro", "https://example.com/a?id=1", "without the fragment" ],
      [ "https://example.com/a?id=1#intro", "https://example.com/a?id=1#intro", "with the same fragment" ],
      [ "https://example.com/a?id=1#intro", "https://example.com/a?id=1#notes", "with another fragment" ],
      [ "https://example.com/a?id=1#intro", "https://example.com/a?id=1#", "with an empty fragment" ],
      [ "https://example.com/a?id=1#intro", "https://example.com/a?id=1#/b?id=2#c", "with a # in the fragment" ],
      [ "https://example.com/a?id=1", "https://example.com/a?id=1#notes", "with a fragment the clipping lacks" ],
      [ "https://example.com/s?q=a+b&x=%C3%A9", "https://example.com/s?q=a+b&x=%C3%A9", "with &, + and escapes" ],
      [ "https://example.com/a%25b_c", "https://example.com/a%25b_c", "with % and _" ]
    ].each do |stored_url, url, difference|
      it "includes a clipping from #{stored_url} when asked for #{url}, #{difference}" do
        clipping = create_clipping(url: stored_url)

        list(url:)

        expect(listed_ids).to eq([ clipping.id ])
      end
    end

    [
      [ "https://example.com/a?id=1#intro", "https://example.com/a?id=2", "another query string" ],
      [ "https://example.com/a?id=1#intro", "https://example.com/a", "no query string" ],
      [ "https://example.com/a?id=1#intro", "http://example.com/a?id=1", "another scheme" ],
      [ "https://example.com/a?id=1&b=2", "https://example.com/a?b=2&id=1", "another query order" ],
      [ "https://example.com/a?id=1", "https://example.com/a?id=1&utm_source=x", "a tracking parameter" ],
      [ "https://example.com/a", "https://example.com/a/", "a trailing slash" ],
      [ "https://example.com/a", "https://EXAMPLE.com/a", "another host case" ],
      [ "https://example.com/a", "https://www.example.com/a", "a www host" ],
      [ "https://example.com/a", "https://example.com:443/a", "an explicit port" ],
      [ "https://example.com/abc", "https://example.com/a", "a URL that is only a prefix" ],
      [ "https://example.com/a%23b", "https://example.com/a", "an escaped # in the clipping" ],
      [ "https://example.com/aXb", "https://example.com/a_b", "a LIKE wildcard" ],
      [ "https://example.com/aX25b", "https://example.com/a%25b", "another LIKE wildcard" ]
    ].each do |stored_url, url, difference|
      it "excludes a clipping from #{stored_url} when asked for #{url}, #{difference}" do
        create_clipping(url: stored_url)

        list(url:)

        expect(listed_ids).to be_empty
      end
    end

    it "includes clippings with different fragments in one list" do
      ids = [ "#a", "", "#b" ].each_with_index.map do |fragment, index|
        create_clipping(at: noon - index.minutes, url: "#{page_url}#{fragment}").id
      end

      list

      expect(listed_ids).to eq(ids)
    end
  end

  describe "following next_cursor" do
    it "lists every clipping of the page once, 20 at a time" do
      ids = create_page_clippings(45, url: "#{page_url}#intro")
      create_page_clippings(45, url: "https://example.com/other")

      newest = list

      expect([ newest, *list_older_than(newest) ].map { |answer| listed_ids(answer) }).to eq(ids.each_slice(20).to_a)
    end

    it "ends without an empty answer when the last one is full" do
      create_page_clippings(40)

      expect(list_older_than(list).map { |answer| listed_ids(answer).size }).to eq([ 20 ])
    end

    it "lists every clipping once when all have the same clipped-at time" do
      ids = Array.new(45) { create_clipping.id }

      newest = list

      expect([ newest, *list_older_than(newest) ].flat_map { |answer| listed_ids(answer) }).to eq(ids.reverse)
    end

    it "lists every clipping once when their times differ by microseconds" do
      # The oldest has the highest id, so only the time can give this order.
      ids = Array.new(45) { |index| create_clipping(at: noon + Rational(100 - index, 1_000_000)).id }

      newest = list

      expect([ newest, *list_older_than(newest) ].flat_map { |answer| listed_ids(answer) }).to eq(ids)
    end

    it "works with another fragment of the page's URL" do
      ids = create_page_clippings(21)

      list(url: "#{page_url}#b", cursor: list(url: "#{page_url}#a")["next_cursor"])

      expect(listed_ids).to eq(ids.last(1))
    end

    it "gives the same answer when repeated" do
      create_page_clippings(45)
      cursor = list["next_cursor"]
      first_answer = list(cursor:)

      expect(list(cursor:)).to eq(first_answer)
    end

    context "when clippings change after the newest 25 were loaded" do
      let!(:ids) { create_page_clippings(25) }
      let!(:newest) { list }

      it "leaves out a clipping added since" do
        create_clipping(at: noon + 1.day)

        expect(list_older_than(newest).flat_map { |answer| listed_ids(answer) }).to eq(ids.last(5))
      end

      { "last" => 19, "first" => 0 }.each do |position, index|
        it "lists every older clipping once when the #{position} one listed is deleted" do
          Clipping.destroy(ids[index])

          expect(list_older_than(newest).flat_map { |answer| listed_ids(answer) }).to eq(ids.last(5))
        end
      end

      it "leaves out an older clipping deleted since" do
        Clipping.destroy(ids[21])

        expect(list_older_than(newest).flat_map { |answer| listed_ids(answer) }).to eq(ids.last(5) - [ ids[21] ])
      end

      it "gives an empty list when all older clippings are deleted" do
        Clipping.destroy(ids.last(5))

        expect(list_older_than(newest)).to eq([ { "clippings" => [], "next_cursor" => nil } ])
      end
    end
  end

  describe "another user's clippings of the page" do
    let(:other_user) { create_confirmed_user(email: "other@example.com") }

    it "are left out" do
      mine = create_clipping
      create_clipping(user: other_user)

      list

      expect(listed_ids).to eq([ mine.id ])
    end

    it "do not show when I have none" do
      create_page_clippings(21, user: other_user)

      expect(list).to eq("clippings" => [], "next_cursor" => nil)
    end

    context "with a cursor from that user's answer" do
      let!(:cursor) do
        create_page_clippings(25, user: other_user)
        sign_in other_user
        list["next_cursor"]
      end

      it "are left out" do
        mine = create_clipping(at: noon - 1.hour)
        sign_in me

        list(cursor:)

        expect(listed_ids).to eq([ mine.id ])
      end
    end
  end

  describe "a malformed request" do
    let(:cursor) do
      create_page_clippings(21)
      list["next_cursor"]
    end

    {
      "without a url" => "",
      "with an empty url" => "url=",
      "with a whitespace-only url" => "url=%20%0A",
      "with a list as url" => "url[]=https://example.com/a",
      "with an object as url" => "url[a]=https://example.com/a",
      "with a NUL byte in url" => "url=https://example.com/%00"
    }.each do |problem, query|
      it "is rejected #{problem}, even with a valid cursor" do
        get "#{api_v1_clippings_path}?#{query}&#{{ cursor: }.to_query}"

        expect([ response.status, json ]).to eq([ 400, { "error" => "bad_request" } ])
      end
    end

    {
      "blank" => "cursor=",
      "without a value" => "cursor",
      "that is free text" => "cursor=not+a+cursor",
      "that is Base64 of random bytes" => { cursor: Base64.strict_encode64("\xFF\x00\x9C") }.to_query,
      "that is Base64 of {}" => { cursor: Base64.strict_encode64("{}") }.to_query,
      "with an impossible time" => { cursor: Base64.strict_encode64('["9999999-99-99",1]') }.to_query,
      "with an id out of range" => { cursor: Base64.strict_encode64("[\"2026-12-01\",#{10**30}]") }.to_query,
      "that is a list" => "cursor[]=x",
      "that is an object" => "cursor[a]=x",
      "with a NUL byte" => "cursor=%00"
    }.each do |problem, query|
      it "is rejected with a cursor #{problem}" do
        get "#{api_v1_clippings_path}?#{{ url: page_url }.to_query}&#{query}"

        expect([ response.status, json ]).to eq([ 400, { "error" => "bad_request" } ])
      end
    end

    # Rails refuses these before the endpoint runs, so only the status is part of the contract.
    { "url" => "url=%FF", "cursor" => "url=https://example.com/a&cursor=%FF" }.each do |name, query|
      it "is rejected with invalid UTF-8 in #{name}" do
        get "#{api_v1_clippings_path}?#{query}"

        expect(response).to have_http_status(:bad_request)
      end
    end

    it "is rejected with a cursor whose position was altered" do
      position, signature = cursor.split("--")
      altered = Base64.strict_encode64(Base64.decode64(position).sub("2026", "9999"))

      list(cursor: "#{altered}--#{signature}")

      expect([ response.status, json ]).to eq([ 400, { "error" => "bad_request" } ])
    end
  end
end
