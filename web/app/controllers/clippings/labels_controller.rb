# The labels of one clipping.
class Clippings::LabelsController < ApplicationController
  # Runs before the authenticity token check. Logging out in another tab makes the token of an open page invalid, and
  # the user must then get to the login page and not see an error.
  prepend_before_action :authenticate_user!

  before_action :find_clipping

  helper_method :find_label, :added_labels_with_clipping_count

  def new
    @label_list = find_label_list
  end

  def create
    @chosen_ids = chosen_label_ids
    @added_labels = @clipping.add_labels(written_name, chosen_ids: @chosen_ids)
    return if @added_labels.any?

    @label_list = find_label_list
    render :refused, status: :unprocessable_content
  end

  # Succeeds for every label id. Finding no label means that it was deleted, never existed or is another user's, and the
  # answer does not tell which.
  def destroy
    @clipping.clipping_labels.delete_by(label_id: params.expect(:id))

    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to root_path, status: :see_other }
    end
  end

  private
    def find_clipping
      @clipping = current_user.clippings.find(params.expect(:clipping_id))
    end

    def find_label
      current_user.labels.with_clipping_count.find_by(id: params.expect(:id))
    end

    def added_labels_with_clipping_count
      current_user.labels.with_clipping_count.where(id: @added_labels)
    end

    def find_label_list
      current_user.labels.alphabetical.with_clipping_count.to_a
    end

    # A forged request can send something other than a list of ids. As text it is refused like the id of a deleted
    # label, unless it starts with the id of one of the user's own labels, because "11abc" is read as 11.
    def chosen_label_ids
      Array.wrap(params[:label_ids]).map(&:to_s)
    end

    # A forged request can send something other than text, which counts as nothing written.
    def written_name
      name = params[:name]
      name if name.is_a?(String)
    end
end
