# Logins are limited per IP address to slow down password guessing. Tests that log in many times, such as the
# extension's end-to-end tests, raise the limit with LOGIN_RATE_LIMIT. Fail fast at boot on a value that would
# silently disable the limit.
module LoginRateLimit
  class InvalidLimitError < StandardError; end

  DEFAULT_ATTEMPTS = 10

  def self.attempts_allowed(env)
    value = env["LOGIN_RATE_LIMIT"]
    return DEFAULT_ATTEMPTS if value.blank?

    attempts = Integer(value, exception: false)
    raise InvalidLimitError, "LOGIN_RATE_LIMIT must be a positive whole number" unless attempts&.positive?

    attempts
  end
end

Rails.application.config.x.login_rate_limit = LoginRateLimit.attempts_allowed(ENV)
