# Serves the metrics to Prometheus on a port of their own, so that they are not part of the app's public routes.
module MetricsServer
  # Only this machine can reach the default address. On Linux containers cannot, so there it has to be Docker's bridge.
  def self.start(env = ENV)
    server = Puma::Server.new(Yabeda::Prometheus::Exporter.rack_app(path: "/metrics"))
    server.add_tcp_listener(env.fetch("PROMETHEUS_EXPORTER_BIND", "127.0.0.1"),
      env.fetch("PROMETHEUS_EXPORTER_PORT", 9394))
    server.tap(&:run)
  rescue SystemCallError, SocketError => error
    # The app must also run next to another one that has the port, or without Docker's network or DNS.
    Rails.logger.warn("Metrics are not served: #{error.message}")
  end
end
