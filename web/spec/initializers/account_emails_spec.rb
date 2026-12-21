require "rails_helper"

RSpec.describe AccountEmails do
  let(:mailpit_env) do
    { "SMTP_ADDRESS" => "localhost", "SMTP_PORT" => "1025", "MAILER_FROM" => "Clippy <no-reply@clippy.localhost>" }
  end

  %w[ development production ].each do |rails_env|
    context "when running in #{rails_env}" do
      it "sends through the SMTP server in SMTP_ADDRESS and SMTP_PORT, without authentication" do
        expect(described_class.smtp_settings(mailpit_env, rails_env)).to eq(address: "localhost", port: 1025)
      end

      it "authenticates with SMTP_USERNAME and SMTP_PASSWORD when they are set" do
        env = mailpit_env.merge("SMTP_USERNAME" => "clippy", "SMTP_PASSWORD" => "secret")

        expect(described_class.smtp_settings(env, rails_env))
          .to include(user_name: "clippy", password: "secret", authentication: :plain)
      end

      it "sends from MAILER_FROM" do
        expect(described_class.sender(mailpit_env, rails_env)).to eq("Clippy <no-reply@clippy.localhost>")
      end

      %w[ SMTP_ADDRESS SMTP_PORT ].each do |name|
        it "raises a clear error when #{name} is missing" do
          expect { described_class.smtp_settings(mailpit_env.except(name), rails_env) }
            .to raise_error(AccountEmails::MissingSettingError, /#{name}/)
        end

        it "raises a clear error when #{name} is blank" do
          expect { described_class.smtp_settings(mailpit_env.merge(name => " "), rails_env) }
            .to raise_error(AccountEmails::MissingSettingError, /#{name}/)
        end
      end

      it "raises a clear error when MAILER_FROM is missing" do
        expect { described_class.sender(mailpit_env.except("MAILER_FROM"), rails_env) }
          .to raise_error(AccountEmails::MissingSettingError, /MAILER_FROM/)
      end

      it "raises a clear error when MAILER_FROM is blank" do
        expect { described_class.sender(mailpit_env.merge("MAILER_FROM" => " "), rails_env) }
          .to raise_error(AccountEmails::MissingSettingError, /MAILER_FROM/)
      end

      %w[ abc 0 -1 25.5 ].each do |port|
        it "raises a clear error when SMTP_PORT is #{port.inspect}" do
          expect { described_class.smtp_settings(mailpit_env.merge("SMTP_PORT" => port), rails_env) }
            .to raise_error(AccountEmails::InvalidPortError, /SMTP_PORT/)
        end
      end
    end
  end

  context "when running tests" do
    it "needs no SMTP server, since test emails are never sent" do
      expect(described_class.smtp_settings({}, "test")).to be_nil
    end

    it "sends from a fixed test address when MAILER_FROM is not set" do
      expect(described_class.sender({}, "test")).to eq(AccountEmails::TEST_SENDER)
    end
  end

  it "sends Devise's account emails from the configured sender" do
    expect(Devise.mailer_sender).to eq(described_class.sender(ENV, Rails.env))
  end
end
