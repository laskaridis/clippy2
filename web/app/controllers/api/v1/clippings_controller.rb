class Api::V1::ClippingsController < Api::V1::BaseController
  PER_PAGE = 20
  CLIPPING_FIELDS = %i[ id text url title host clipped_at ].freeze

  rescue_from ActionController::ParameterMissing do
    render json: { error: "bad_request" }, status: :bad_request
  end

  def index
    # One extra row tells whether older clippings exist without a separate count query.
    found = requested_clippings.preload(:labels).limit(PER_PAGE + 1).to_a
    listed = found.first(PER_PAGE)
    next_cursor = listed.last.id.to_s if found.size > PER_PAGE

    render json: { clippings: listed.map { |clipping| build_listed_clipping(clipping) }, next_cursor: }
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
    def build_listed_clipping(clipping)
      { **clipping.as_json(only: CLIPPING_FIELDS), labels: clipping.labels.map(&:name) }
    end

    def requested_clippings
      clippings = current_user.clippings.from_page(require_text(:url)).newest_first
      params.key?(:cursor) ? clippings.older_than(require_text(:cursor)) : clippings
    end

    def require_text(name)
      value = params[name]
      return value if value.is_a?(String) && searchable_text?(value)

      raise ActionController::ParameterMissing.new(name)
    end

    # PostgreSQL cannot take a NUL byte, so it is refused here instead of failing the query.
    def searchable_text?(text)
      text.present? && text.exclude?("\0")
    end

    def clipping_params
      params.expect(clipping: %i[ text url title ])
    end
end
