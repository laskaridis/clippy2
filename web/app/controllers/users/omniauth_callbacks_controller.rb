class Users::OmniauthCallbacksController < Devise::OmniauthCallbacksController
  # A linked user is found by Google account first, so a changed Google email keeps the link working.
  def google_oauth2
    user = User.find_google_user(google_uid)
    return refuse_login(t(".unverified_email")) unless user || verified_email

    user ||= User.link_or_create_from_google(uid: google_uid, email: verified_email)
    can_log_in?(user) ? remember_and_sign_in(user) : failure
  end

  def failure
    refuse_login(t("devise.omniauth_callbacks.failure"))
  end

  private
    def google_uid
      request.env["omniauth.auth"].uid
    end

    # Google leaves the email out when it has not verified it.
    def verified_email
      request.env["omniauth.auth"].info.email
    end

    # A locked account is refused here, before Devise would refuse it with a message that reveals the lock.
    def can_log_in?(user)
      user && !user.access_locked?
    end

    # Setting remember_me before signing in lets Devise refuse an inactive account before it sets the cookie.
    def remember_and_sign_in(user)
      user.remember_me = true
      sign_in_and_redirect user, event: :authentication
    end

    def refuse_login(message)
      redirect_to new_user_session_path, alert: message
    end
end
