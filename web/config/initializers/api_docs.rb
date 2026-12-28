# Serves Swagger UI at /api-docs, mounted in config/routes.rb. The rswag gems that do so are installed only for
# development.
if Rails.env.development?
  Rswag::Api.configure do |config|
    # Same folder as openapi_root in spec/swagger_helper.rb, where the file is generated.
    config.openapi_root = Rails.root.join("openapi").to_s
  end

  Rswag::Ui.configure do |config|
    config.openapi_endpoint "/api-docs/v1/openapi.yaml", "Clippy Web API v1"
  end
end
