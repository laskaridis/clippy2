require "swagger_helper"

RSpec.describe "OpenAPI docs of the session", type: :request do
  include_context "with a logged-in extension"

  path "/api/v1/session" do
    get "Check whether the user is logged in" do
      tags "Session"
      operationId "checkSession"
      produces "application/json"
      parameter "$ref" => "#/components/parameters/optional_origin"

      response "204", "Logged in" do
        run_test! { expect(response.body).to be_empty }
      end

      it_behaves_like "an operation only for the logged-in extension"
    end
  end
end
