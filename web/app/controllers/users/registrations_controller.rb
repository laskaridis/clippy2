class Users::RegistrationsController < Devise::RegistrationsController
  private
    # New accounts must confirm their email before logging in, and / would only bounce them to the login page and
    # drop the "check your email" message on the way.
    def after_inactive_sign_up_path_for(_resource)
      new_user_session_path
    end
end
