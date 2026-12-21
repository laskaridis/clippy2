require "rails_helper"

RSpec.describe GoogleLogin do
  let(:google_env) do
    {
      "GOOGLE_CLIENT_ID" => "placeholder-google-client-id",
      "GOOGLE_CLIENT_SECRET" => "placeholder-google-client-secret"
    }
  end

  describe ".client_credentials" do
    it "is the Google OAuth client ID and secret" do
      expect(described_class.client_credentials(google_env))
        .to eq([ "placeholder-google-client-id", "placeholder-google-client-secret" ])
    end

    %w[ GOOGLE_CLIENT_ID GOOGLE_CLIENT_SECRET ].each do |name|
      it "raises a clear error when #{name} is missing" do
        expect { described_class.client_credentials(google_env.except(name)) }
          .to raise_error(GoogleLogin::MissingSettingError, /#{name}/)
      end

      it "raises a clear error when #{name} is blank" do
        expect { described_class.client_credentials(google_env.merge(name => " ")) }
          .to raise_error(GoogleLogin::MissingSettingError, /#{name}/)
      end
    end
  end

  it "configures Devise's Google strategy with the client credentials from the env" do
    expect(Devise.omniauth_configs.fetch(:google_oauth2).args)
      .to eq([ ENV.fetch("GOOGLE_CLIENT_ID"), ENV.fetch("GOOGLE_CLIENT_SECRET") ])
  end
end
