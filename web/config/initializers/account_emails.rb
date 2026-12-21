# Account emails (such as confirmation instructions) go out over SMTP configured from env vars
# (docs/adrs/2026-11-06-twelve-factor-app.md). Fail fast at boot when they are missing, rather than losing emails at
# runtime. Tests never send emails, so they need none of these vars.
module AccountEmails
  class MissingSettingError < StandardError; end
  class InvalidPortError < StandardError; end

  TEST_SENDER = "Clippy <no-reply@example.com>".freeze

  def self.smtp_settings(env, rails_env)
    return if test?(rails_env)

    settings = { address: required(env, "SMTP_ADDRESS"), port: port(env) }
    username = env["SMTP_USERNAME"]
    return settings if username.blank?

    settings.merge(user_name: username, password: env["SMTP_PASSWORD"], authentication: :plain)
  end

  def self.sender(env, rails_env)
    return env["MAILER_FROM"].presence || TEST_SENDER if test?(rails_env)

    required(env, "MAILER_FROM")
  end

  def self.test?(rails_env)
    rails_env.to_s == "test"
  end

  def self.required(env, name)
    env[name].presence || raise(MissingSettingError, "#{name} must be set to send account emails")
  end

  def self.port(env)
    port = Integer(required(env, "SMTP_PORT"), exception: false)
    raise InvalidPortError, "SMTP_PORT must be a positive whole number" unless port&.positive?

    port
  end

  private_class_method :test?, :required, :port
end

Rails.application.config.x.mailer_from = AccountEmails.sender(ENV, Rails.env)
smtp_settings = AccountEmails.smtp_settings(ENV, Rails.env)
Rails.application.config.action_mailer.smtp_settings = smtp_settings if smtp_settings
