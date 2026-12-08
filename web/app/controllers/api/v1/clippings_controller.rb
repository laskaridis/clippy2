# The Clippy extension authenticates with the web app's session cookie. Instead of authenticity tokens, CSRF is
# prevented by accepting only the extension's Origin (docs/adrs/2026-11-06-extension-security.md).
class Api::V1::ClippingsController < ApplicationController
  skip_forgery_protection
  prepend_before_action :require_extension_origin

  rescue_from ActionController::ParameterMissing do
    render json: { error: "bad_request" }, status: :bad_request
  end

  def create
    clipping = Current.user.clippings.new(clipping_params)

    if clipping.save
      render json: clipping.as_json(only: %i[ id text url title host clipped_at ]), status: :created
    else
      render json: { errors: clipping.errors.details }, status: :unprocessable_content
    end
  end

  private
    def require_extension_origin
      unless request.origin == Rails.configuration.x.clippy_extension_origin
        render json: { error: "forbidden_origin" }, status: :forbidden
      end
    end

    def request_authentication
      render json: { error: "unauthenticated" }, status: :unauthorized
    end

    def clipping_params
      params.expect(clipping: %i[ text url title ])
    end
end
