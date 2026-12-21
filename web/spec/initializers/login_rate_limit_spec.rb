require "rails_helper"

RSpec.describe LoginRateLimit do
  describe ".attempts_allowed" do
    it "allows 10 login attempts when LOGIN_RATE_LIMIT is not set" do
      expect(described_class.attempts_allowed({})).to eq(10)
    end

    it "allows 10 login attempts when LOGIN_RATE_LIMIT is blank" do
      expect(described_class.attempts_allowed({ "LOGIN_RATE_LIMIT" => " " })).to eq(10)
    end

    it "allows the number of login attempts set in LOGIN_RATE_LIMIT" do
      expect(described_class.attempts_allowed({ "LOGIN_RATE_LIMIT" => "25" })).to eq(25)
    end

    %w[ ten 0 -1 2.5 ].each do |value|
      it "raises a clear error when LOGIN_RATE_LIMIT is #{value.inspect}" do
        expect { described_class.attempts_allowed({ "LOGIN_RATE_LIMIT" => value }) }
          .to raise_error(LoginRateLimit::InvalidLimitError, /LOGIN_RATE_LIMIT/)
      end
    end
  end

  it "exposes the limit through the app configuration" do
    expect(Rails.configuration.x.login_rate_limit).to eq(described_class.attempts_allowed(ENV))
  end
end
