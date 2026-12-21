# Visitors can log in with Google through an OAuth client configured from env vars
# (docs/adrs/2026-11-06-twelve-factor-app.md). Fail fast at boot in every environment, tests included, rather than
# breaking the Google login at runtime.
module GoogleLogin
  class MissingSettingError < StandardError; end

  def self.client_credentials(env)
    %w[ GOOGLE_CLIENT_ID GOOGLE_CLIENT_SECRET ].map do |name|
      env[name].presence || raise(MissingSettingError, "#{name} must be set to log in with Google")
    end
  end
end

# Devise mounts its OmniAuth strategies after all initializers ran, so this can follow config/initializers/devise.rb.
Devise.setup do |config|
  config.omniauth :google_oauth2, *GoogleLogin.client_credentials(ENV)
end
