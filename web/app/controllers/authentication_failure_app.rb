# Answers requests that Devise or Warden refuse for lack of a valid login. The extension cannot follow a redirect to
# the login page, so every refused /api/ request gets the API's JSON 401, whatever its Accept header and whether a
# controller or a Warden hook, such as the session timeout, refused it (docs/adrs/2026-11-06-extension-security.md).
class AuthenticationFailureApp < Devise::FailureApp
  def respond
    api_request? ? respond_unauthenticated : super
  end

  private
    # Warden rewrites the request path, so check the path that was refused.
    def api_request?
      attempted_path.to_s.start_with?("/api/")
    end

    def respond_unauthenticated
      self.status = :unauthorized
      self.content_type = "application/json"
      self.response_body = { error: "unauthenticated" }.to_json
    end
end
