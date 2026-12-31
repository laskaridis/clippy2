# The user's label list.
class LabelsController < ApplicationController
  # Runs before the authenticity token check, for the reason given in Clippings::LabelsController.
  prepend_before_action :authenticate_user!

  # Succeeds for every label id. Finding no label means that it was deleted, never existed or is another user's, and the
  # answer does not tell which.
  def destroy
    @label = current_user.labels.find_by(id: params.expect(:id))&.destroy!

    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to root_path, status: :see_other }
    end
  end
end
