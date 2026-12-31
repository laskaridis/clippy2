class ApplicationController < ActionController::Base
  PARTS_OF_CLIPPINGS_LIST = "/clippings/".freeze

  before_action :authenticate_user!

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  private
    def after_sign_out_path_for(_scope)
      new_user_session_path
    end

    # Devise goes back to the path that asked for the login. The label popover is only a part of the clippings list,
    # so its path leads to the list.
    def after_sign_in_path_for(_user)
      path = super
      path.start_with?(PARTS_OF_CLIPPINGS_LIST) ? root_path : path
    end
end
