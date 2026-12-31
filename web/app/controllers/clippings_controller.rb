class ClippingsController < ApplicationController
  PER_PAGE = 20
  # Far beyond any real list, and keeps the query offset within the database's integer range.
  MAXIMUM_PAGE = 1_000_000

  helper_method :any_clippings?, :labels_of_deleted_clipping

  def index
    @page = requested_page

    # One extra row tells us whether an older page exists without a separate count query.
    clippings = user_clippings.preload(:labels).order(clipped_at: :desc, id: :desc)
      .offset((@page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    @older_clippings = clippings.size > PER_PAGE
    @clippings = clippings.first(PER_PAGE)
  end

  def destroy
    @clipping = find_clipping_with_labels.destroy!

    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to root_path, status: :see_other }
    end
  end

  private
    def user_clippings
      current_user.clippings
    end

    def any_clippings?
      user_clippings.exists?
    end

    # The labels are loaded before the deletion, because the answer needs them after it.
    def find_clipping_with_labels
      user_clippings.find(params.expect(:id)).tap { |clipping| clipping.labels.load }
    end

    def labels_of_deleted_clipping
      current_user.labels.with_clipping_count.where(id: @clipping.label_ids)
    end

    def requested_page
      params[:page].to_i.clamp(1, MAXIMUM_PAGE)
    end
end
