# Logs each request that reaches a controller as one JSON line with its trace id. The local collector sends only these
# lines to Loki (deploy/local/otelcol-config.yaml), because all others may hold SQL values, emails or tokens. It finds
# them by their shape, so a line that someone deliberately forged, e.g. in a request body, can pass.
module RequestLog
  # Exception messages and the names of unexpected parameters can hold anything a user sent.
  def self.fields(data, payload)
    data.except(:unpermitted_params).merge(
      error: payload[:exception]&.first,
      trace_id: OpenTelemetry::Trace.current_span.context.hex_trace_id
    ).compact
  end

  # Action Cable events hold unfiltered parameters.
  def self.ignore?(event)
    event.name != "process_action.action_controller" || RefusedRequests.hold?(event)
  end
end

Rails.application.configure do
  config.lograge.enabled = true
  config.lograge.ignore_custom = RequestLog.method(:ignore?)
  config.lograge.before_format = RequestLog.method(:fields)
  config.lograge.formatter = Lograge::Formatters::Json.new
end
