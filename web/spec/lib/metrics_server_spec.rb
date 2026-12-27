require "rails_helper"

RSpec.describe MetricsServer, :aggregate_failures do
  let(:port) { TCPServer.open("127.0.0.1", 0) { |socket| socket.addr[1] } }
  let(:env) { { "PROMETHEUS_EXPORTER_PORT" => port.to_s } }

  it "serves the metrics to this machine only" do
    server = described_class.start(env)

    expect(Net::HTTP.get(URI("http://127.0.0.1:#{port}/metrics"))).to include("# TYPE rails_requests_total counter")
    expect(server.binder.ios.map { |socket| socket.addr[3] }).to eq([ "127.0.0.1" ])
  ensure
    server&.stop(true)
  end

  it "lets the app run without metrics when another server has the port" do
    TCPServer.open("127.0.0.1", port) do
      expect { described_class.start(env) }.not_to raise_error
    end

    expect(logged_output).to include("Metrics are not served", "Address already in use")
  end

  it "lets the app run without metrics when the host name does not resolve" do
    unresolvable = env.merge("PROMETHEUS_EXPORTER_BIND" => "no-such-host.invalid")

    expect { described_class.start(unresolvable) }.not_to raise_error

    expect(logged_output).to include("Metrics are not served", "getaddrinfo")
  end
end
