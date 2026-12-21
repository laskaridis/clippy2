class Users::RegistrationsController < Devise::RegistrationsController
  include Devise::Controllers::Rememberable

  # The email is fixed at registration, so a stolen session cannot move the account to an address its owner lacks.
  before_action -> { devise_parameter_sanitizer.permit(:account_update, except: [ :email ]) }, only: :update

  # Changing the password ends every remember cookie, this browser's included, so a remembered browser gets a new one.
  def update
    remembered = remember_me_is_active?(current_user)
    super { |user| remember_me(user) if remembered && user.saved_change_to_encrypted_password? }
  end

  # A Google-only user has no password, so the confirmation prompt alone confirms the deletion.
  def destroy
    return super if resource.google_only? || resource.valid_password?(current_password)

    error = resource.errors.add(:current_password, current_password.blank? ? :blank : :invalid)
    redirect_to edit_user_registration_path, alert: error.full_message, status: :see_other
  end

  private
    # New accounts must confirm their email before logging in, and / would only bounce them to the login page and
    # drop the "check your email" message on the way.
    def after_inactive_sign_up_path_for(_resource)
      new_user_session_path
    end

    def current_password
      params.permit(user: :current_password).dig(:user, :current_password)
    end
end
