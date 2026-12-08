require "rails_helper"

RSpec.describe "Clippings list", type: :request do
  let!(:me) { User.create!(email_address: "me@example.com", password: "password") }

  before do
    21.times do |i|
      travel_to((21 - i).minutes.ago) do
        me.clippings.create!(text: format("Clip %02d", i + 1), url: "https://example.com")
      end
    end
    post session_path, params: { email_address: "me@example.com", password: "password" }
  end

  %w[ 0 -1 abc ].each do |invalid_page|
    it "shows the first page for page=#{invalid_page}" do
      get root_path(page: invalid_page)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Clip 21")
      expect(response.body).not_to include("Clip 01")
    end
  end

  %w[ 999999999999999999 99999999999999999999 ].each do |huge_page|
    it "shows an empty page past the end for page=#{huge_page}" do
      get root_path(page: huge_page)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Newer clippings")
      expect(response.body).not_to include("Clip ")
      expect(response.body).not_to include("empty_state")
    end
  end
end
