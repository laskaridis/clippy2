# Logs each request that reaches a controller as one JSON line with its trace id. The local collector sends only these
# lines to Loki (deploy/local/otelcol-config.yaml), because all others may hold SQL values, emails or tokens. It finds
# them by their shape, so a line that someone deliberately forged, e.g. in a request body, can pass.
module RequestLog
  # Devise refuses a request by throwing past its controller to an app that answers instead, so the controller's event
  # has no status. This holds the event until the answer is known.
  class RefusedRequests
    HELD_EVENT = "clippy.refused_request".freeze

    # A refused login shows the login page again. That is a second event of the same request, so only the first is kept.
    def self.hold?(event)
      payload = event.payload
      env = payload[:request].env
      return false if payload[:exception] || (payload[:status] && !env.key?(HELD_EVENT))

      env[HELD_EVENT] ||= event
      true
    end

    def self.log(event, status)
      event.payload[:status] = status
      Lograge::LogSubscribers::ActionController.new.process_action(event)
    end

    def initialize(app)
      @app = app
    end

    def call(env)
      response = @app.call(env)
      event = env.delete(HELD_EVENT)
      self.class.log(event, response.first) if event
      response
    end
  end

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
  config.middleware.insert_before Warden::Manager, RequestLog::RefusedRequests

  config.lograge.enabled = true
  config.lograge.ignore_custom = RequestLog.method(:ignore?)
  config.lograge.before_format = RequestLog.method(:fields)
  config.lograge.formatter = Lograge::Formatters::Json.new
end
