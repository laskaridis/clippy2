class Api::V1::ClippingsController < Api::V1::BaseController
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
    def clipping_params
      params.expect(clipping: %i[ text url title ])
    end
end
