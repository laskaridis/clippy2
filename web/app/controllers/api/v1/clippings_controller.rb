class Api::V1::ClippingsController < Api::V1::BaseController
  PER_PAGE = 20
  CLIPPING_FIELDS = %i[ id text url title host clipped_at ].freeze

  # Rails would refuse invalid UTF-8 itself, but in HTML and with the page URL in the log. As bytes it gets this far.
  param_encoding :index, :url, Encoding::BINARY
  param_encoding :index, :cursor, Encoding::BINARY

  # Devise answers a refused request in the requested format. Any other than JSON gets a redirect to the login, which
  # stores the requested path, including the page URL, in the session.
  prepend_before_action(only: :index) { request.format = :json }

  rescue_from ActionController::ParameterMissing, ActiveSupport::MessageVerifier::InvalidSignature do
    render json: { error: "bad_request" }, status: :bad_request
  end

  def index
    # One extra row tells whether older clippings exist without a separate count query.
    found = requested_clippings.limit(PER_PAGE + 1).to_a
    listed = found.first(PER_PAGE)
    next_cursor = listed.last.cursor if found.size > PER_PAGE

    render json: { clippings: listed.as_json(only: CLIPPING_FIELDS), next_cursor: }
  end

  def create
    clipping = current_user.clippings.new(clipping_params)

    if clipping.save
      render json: clipping.as_json(only: CLIPPING_FIELDS), status: :created
    else
      render json: { errors: clipping.errors.details }, status: :unprocessable_content
    end
  end

  private
    def requested_clippings
      clippings = current_user.clippings.from_page(require_text(:url)).newest_first
      params.key?(:cursor) ? clippings.older_than(require_text(:cursor)) : clippings
    end

    def require_text(name)
      value = params[name]
      return value if value.is_a?(String) && searchable_text?(value.force_encoding(Encoding::UTF_8))

      raise ActionController::ParameterMissing.new(name)
    end

    # PostgreSQL cannot take invalid UTF-8 or a NUL byte, so both are refused here instead of failing the query.
    def searchable_text?(text)
      text.valid_encoding? && text.present? && text.exclude?("\0")
    end

    def clipping_params
      params.expect(clipping: %i[ text url title ])
    end
end
