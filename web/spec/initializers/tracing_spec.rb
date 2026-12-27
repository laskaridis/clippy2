require "rails_helper"

RSpec.describe Tracing do
  describe ".export?" do
    let(:env) { { "OTEL_EXPORTER_OTLP_ENDPOINT" => "http://localhost:4318" } }

    %w[ development production ].each do |rails_env|
      it "is on in #{rails_env} when an endpoint is set" do
        expect(described_class.export?(env, rails_env)).to be(true)
      end

      it "is off in #{rails_env} when no endpoint is set" do
        expect(described_class.export?({}, rails_env)).to be(false)
      end

      it "is off in #{rails_env} when the endpoint is blank" do
        expect(described_class.export?({ "OTEL_EXPORTER_OTLP_ENDPOINT" => " " }, rails_env)).to be(false)
      end
    end

    it "is on when only the endpoint for traces is set" do
      env = { "OTEL_EXPORTER_OTLP_TRACES_ENDPOINT" => "http://localhost:4318/v1/traces" }

      expect(described_class.export?(env, "production")).to be(true)
    end

    it "is off in tests even when an endpoint is set" do
      expect(described_class.export?(env, "test")).to be(false)
    end
  end
end
