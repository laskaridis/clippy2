class Users::OmniauthCallbacksController < Devise::OmniauthCallbacksController
  # A linked user is found by Google account first, so a changed Google email keeps the link working.
  def google_oauth2
    user = User.find_google_user(google_uid)
    return refuse_login(:unverified_email, t(".unverified_email")) unless user || verified_email

    user ||= User.link_or_create_from_google(uid: google_uid, email: verified_email)
    can_log_in?(user) ? remember_and_sign_in(user) : refuse_login(:account_refused)
  end

  # Google sends access_denied when the user cancels. Any other error may be text a visitor made up.
  def failure
    cancelled = request.env["omniauth.error.type"] == :access_denied
    refuse_login(cancelled ? :cancelled : :failed)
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
      count_login(:success)
    end

    def refuse_login(result, message = t("devise.omniauth_callbacks.failure"))
      count_login(result)
      redirect_to new_user_session_path, alert: message
    end

    def count_login(result)
      Yabeda.clippy.logins_total.increment({ method: :google, result: })
    end
end
