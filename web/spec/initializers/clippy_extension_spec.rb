require "rails_helper"

RSpec.describe ClippyExtension do
  describe ".allowed_origin" do
    it "is the chrome-extension origin of the configured extension ID" do
      env = { "CLIPPY_EXTENSION_ID" => "abcdefghijklmnopabcdefghijklmnop" }

      expect(described_class.allowed_origin(env)).to eq("chrome-extension://abcdefghijklmnopabcdefghijklmnop")
    end

    it "raises a clear error when CLIPPY_EXTENSION_ID is missing" do
      expect { described_class.allowed_origin({}) }
        .to raise_error(ClippyExtension::MissingExtensionIdError, /CLIPPY_EXTENSION_ID/)
    end

    it "raises a clear error when CLIPPY_EXTENSION_ID is blank" do
      expect { described_class.allowed_origin({ "CLIPPY_EXTENSION_ID" => " " }) }
        .to raise_error(ClippyExtension::MissingExtensionIdError, /CLIPPY_EXTENSION_ID/)
    end
  end

  it "exposes the allowed origin through the app configuration" do
    expected_origin = "chrome-extension://#{ENV.fetch("CLIPPY_EXTENSION_ID")}"

    expect(Rails.configuration.x.clippy_extension_origin).to eq(expected_origin)
  end
end
