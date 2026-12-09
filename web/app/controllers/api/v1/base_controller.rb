# The Clippy extension authenticates with the web app's session cookie. Instead of authenticity tokens, CSRF is
# prevented by accepting only the extension's Origin (docs/adrs/2026-11-06-extension-security.md).
class Api::V1::BaseController < ApplicationController
  skip_forgery_protection
  prepend_before_action :require_extension_origin

  private
    # Chrome sends no Origin on the extension's GET requests, so safe requests may omit it but not send a foreign one.
    def require_extension_origin
      origin = request.origin
      return if origin == Rails.configuration.x.clippy_extension_origin
      return if origin.nil? && (request.get? || request.head?)

      render json: { error: "forbidden_origin" }, status: :forbidden
    end

    def request_authentication
      render json: { error: "unauthenticated" }, status: :unauthorized
    end
end
