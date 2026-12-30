# The labels of one clipping.
class Clippings::LabelsController < ApplicationController
  # Runs before the authenticity token check. Logging out in another tab makes the token of an open page invalid, and
  # the user must then get to the login page and not see an error.
  prepend_before_action :authenticate_user!

  before_action :find_clipping

  def new
  end

  def create
    @label = @clipping.add_label(written_name)
    render :refused, status: :unprocessable_content unless @label.persisted?
  end

  private
    def find_clipping
      @clipping = current_user.clippings.find(params.expect(:clipping_id))
    end

    # A forged request can send something other than text, which counts as nothing written.
    def written_name
      name = params[:name]
      name if name.is_a?(String)
    end
end
