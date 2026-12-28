require "swagger_helper"

RSpec.describe "OpenAPI docs of clippings", type: :request do
  include_context "with a logged-in extension"

  let(:page_url) { "https://www.example.com/a/b" }

  path "/api/v1/clippings" do
    get "List the user's clippings of a page" do
      tags "Clippings"
      operationId "listClippings"
      description "Lists the newest clippings first, #{Api::V1::ClippingsController::PER_PAGE} at a time."
      produces "application/json"
      parameter "$ref" => "#/components/parameters/optional_origin"
      parameter name: :url, in: :query, required: true, schema: { type: :string },
        description: "The URL of the page. The fragment is ignored.", example: "https://www.example.com/a/b"
      parameter name: :cursor, in: :query, required: false, schema: { type: :string },
        description: "The `next_cursor` of an earlier answer, to list older clippings."

      let(:url) { page_url }

      response "200", "The page's clippings, if any" do
        schema "$ref" => "#/components/schemas/clippings_page"

        before { create_clippings(user, count: 21, url: page_url) }

        run_test!("returns the newest clippings and a cursor") do
          expect(response.parsed_body).to match("clippings" => have_attributes(size: 20), "next_cursor" => String)
        end

        context "with a cursor" do
          let(:cursor) { user.clippings.second.id.to_s }

          run_test!("returns the older clippings and no cursor") do
            expect(response.parsed_body).to match("clippings" => have_attributes(size: 1), "next_cursor" => nil)
          end
        end
      end

      response "400", "Missing or empty `url`, or empty `cursor`" do
        schema "$ref" => "#/components/schemas/bad_request"

        let(:url) { "" }

        run_test!
      end

      it_behaves_like "an operation only for the logged-in extension"
    end

    post "Save a clipping" do
      tags "Clippings"
      operationId "createClipping"
      consumes "application/json"
      produces "application/json"
      parameter "$ref" => "#/components/parameters/required_origin"
      parameter name: :body, in: :body, required: true, schema: { "$ref" => "#/components/schemas/new_clipping" }

      let(:clipping) { { text: "Some text", url: page_url, title: "A page" } }
      let(:body) { { clipping: } }

      response "201", "The saved clipping" do
        schema "$ref" => "#/components/schemas/clipping"

        run_test! { expect(response.parsed_body).to include(clipping.stringify_keys) }

        context "without a title" do
          let(:clipping) { { text: "Some text", url: page_url } }

          run_test!("returns a null title") { expect(response.parsed_body).to include("title" => nil) }
        end
      end

      response "400", "Missing or empty `clipping`" do
        schema "$ref" => "#/components/schemas/bad_request"

        let(:body) { {} }

        run_test!
      end

      it_behaves_like "an operation only for the logged-in extension"

      response "422", "Invalid text or URL, so nothing was saved" do
        schema "$ref" => "#/components/schemas/invalid_clipping"

        [
          [ "blank text and URL", { text: " ", url: "" } ],
          [ "too long text and an invalid URL", { text: "a" * 50_001, url: "javascript:alert(1)" } ]
        ].each do |name, invalid_clipping|
          context "with #{name}" do
            let(:clipping) { invalid_clipping }

            run_test! { expect(response.parsed_body["errors"].keys).to contain_exactly("text", "url") }
          end
        end
      end
    end
  end
end
