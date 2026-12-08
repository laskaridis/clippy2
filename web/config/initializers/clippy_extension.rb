# The clip API accepts requests only from the Clippy extension's origin (docs/adrs/2026-11-06-extension-security.md).
# Fail fast at boot when it is not configured, rather than rejecting every clip at runtime.
module ClippyExtension
  class MissingExtensionIdError < StandardError; end

  def self.allowed_origin(env)
    extension_id = env["CLIPPY_EXTENSION_ID"]
    if extension_id.blank?
      raise MissingExtensionIdError, "CLIPPY_EXTENSION_ID must be set to the Clippy Chrome extension ID"
    end

    "chrome-extension://#{extension_id}"
  end
end

Rails.application.config.x.clippy_extension_origin = ClippyExtension.allowed_origin(ENV)
