# Shared by the specs that generate the OpenAPI file. rswag sends the headers and parameters of an operation from
# methods with their names, such as Origin.
RSpec.shared_context "with a logged-in extension" do
  let!(:user) { create_confirmed_user }
  let(:Origin) { "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}" }

  before { post user_session_path, params: { user: { email: user.email, password: "password" } } }
end

# Documents the refusals of every endpoint.
RSpec.shared_examples "an operation only for the logged-in extension" do
  response "401", "Not logged in" do
    schema "$ref" => "#/components/schemas/unauthenticated"

    before { delete destroy_user_session_path }

    run_test!
  end

  response "403", "Not the extension's origin" do
    schema "$ref" => "#/components/schemas/forbidden_origin"

    let(:Origin) { "https://evil.example" }

    run_test!
  end
end
