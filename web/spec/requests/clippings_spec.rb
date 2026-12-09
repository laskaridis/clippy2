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
    context "with page=#{invalid_page}" do
      before { get root_path(page: invalid_page) }

      it("responds with 200") { expect(response).to have_http_status(:ok) }
      it("shows the newest clipping") { expect(response.body).to include("Clip 21") }
      it("does not show the oldest clipping") { expect(response.body).not_to include("Clip 01") }
    end
  end

  %w[ 999999999999999999 99999999999999999999 ].each do |huge_page|
    context "with page=#{huge_page}, past the end" do
      before { get root_path(page: huge_page) }

      it("responds with 200") { expect(response).to have_http_status(:ok) }
      it("links to newer clippings") { expect(response.body).to include("Newer clippings") }
      it("shows no clippings") { expect(response.body).not_to include("Clip ") }
      it("does not show the empty state") { expect(response.body).not_to include("empty_state") }
    end
  end
end
