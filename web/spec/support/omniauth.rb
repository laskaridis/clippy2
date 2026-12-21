# Google is never called in tests. OmniAuth's test mode answers the request phase with a redirect to the callback,
# which then receives the mocked Google account.
OmniAuth.config.test_mode = true
OmniAuth.config.logger = Rails.logger

module GoogleAccountMocks
  def mock_google_account(uid: "google-uid-1", email: "me@example.com")
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2", uid:, info: { email:, unverified_email: email, email_verified: true }
    )
  end

  # Google withholds `info.email` when the address is not verified.
  def mock_unverified_google_account(uid: "google-uid-1", email: "me@example.com")
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2", uid:, info: { unverified_email: email, email_verified: false }
    )
  end

  # A failure such as :access_denied, sent when the visitor cancels on Google's consent screen.
  def mock_google_failure(error)
    OmniAuth.config.mock_auth[:google_oauth2] = error
  end
end

RSpec.configure do |config|
  config.include GoogleAccountMocks
  config.after { OmniAuth.config.mock_auth.delete(:google_oauth2) }
end
