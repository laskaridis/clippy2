class Users::SessionsController < Devise::SessionsController
  LOGIN_ATTEMPTS_WINDOW = 3.minutes

  # create is inherited from Devise, so it is matched by name.
  before_action :refuse_excess_login_attempts, if: -> { action_name == "create" }

  private
    # Counts like Rails' rate_limit, but reads the limit on each request instead of once at class load, so it always
    # follows the configured LOGIN_RATE_LIMIT.
    def refuse_excess_login_attempts
      attempts = cache_store.increment("login-attempts:#{request.remote_ip}", 1, expires_in: LOGIN_ATTEMPTS_WINDOW)
      return unless attempts && attempts > Rails.configuration.x.login_rate_limit

      Yabeda.clippy.logins_total.increment({ method: :password, result: :rate_limited })
      redirect_to new_user_session_path, alert: t(".rate_limited"), status: :see_other
    end
end
