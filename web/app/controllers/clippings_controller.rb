class ClippingsController < ApplicationController
  PER_PAGE = 20
  # Far beyond any real list, and keeps the query offset within the database's integer range.
  MAXIMUM_PAGE = 1_000_000

  def index
    @page = requested_page
    @any_clippings = Current.user.clippings.exists?

    # One extra row tells us whether an older page exists without a separate count query.
    clippings = Current.user.clippings.order(clipped_at: :desc, id: :desc)
      .offset((@page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    @older_clippings = clippings.size > PER_PAGE
    @clippings = clippings.first(PER_PAGE)
  end

  private
    def requested_page
      params[:page].to_i.clamp(1, MAXIMUM_PAGE)
    end
end
