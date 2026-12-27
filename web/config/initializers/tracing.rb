# Traces requests, jobs and queries with OpenTelemetry (docs/adrs/2026-12-23-use-opentelemetry-for-traces-only.md). The
# SDK reads its settings from the standard OTEL_* env vars. Spans are always created, but leave the app only when
# OTEL_EXPORTER_OTLP_ENDPOINT or OTEL_EXPORTER_OTLP_TRACES_ENDPOINT is set, and never in tests.
module Tracing
  ENDPOINTS = %w[ OTEL_EXPORTER_OTLP_ENDPOINT OTEL_EXPORTER_OTLP_TRACES_ENDPOINT ].freeze

  # Removes sensitive values the instrumentation records.
  module Redaction
    QUERY = "url.query".freeze
    EXCEPTION_TYPE = "exception.type".freeze

    def self.span(span)
      span => { attributes:, events: }
      span.class.new(**span.to_h, attributes: filter_query(attributes),
        events: events&.map { |event| hide_message(event) })
    end

    # Rails filters the query only of requests that reach a controller, so the others need it here.
    def self.filter_query(attributes)
      query = attributes&.fetch(QUERY, nil)
      return attributes unless query

      request = ActionDispatch::Request.new(
        "PATH_INFO" => "", "QUERY_STRING" => query,
        "action_dispatch.parameter_filter" => Rails.application.config.filter_parameters
      )
      attributes.merge(QUERY => request.filtered_path.delete_prefix("?"))
    end

    # Messages and stack traces can quote emails, SQL values or request bodies, so only the type is kept.
    def self.hide_message(event)
      return event unless event.name == "exception"

      event.dup.tap { |copy| copy.attributes = event.attributes.slice(EXCEPTION_TYPE) }
    end
  end

  # Redacts spans just before the exporter it wraps sends them.
  class RedactingExporter < SimpleDelegator
    def export(spans, timeout: nil)
      super(spans.map { |span| Redaction.span(span) }, timeout:)
    end
  end

  def self.export?(env, rails_env)
    env.values_at(*ENDPOINTS).any?(&:present?) && rails_env.to_s != "test"
  end

  def self.span_processor
    exporter = RedactingExporter.new(OpenTelemetry::Exporter::OTLP::Exporter.new)
    OpenTelemetry::SDK::Trace::Export::BatchSpanProcessor.new(exporter)
  end
end

# Without this the SDK adds its own exporter, which sends to localhost when no endpoint is set and does not redact.
ENV["OTEL_TRACES_EXPORTER"] = "none"
# The list of installed instrumentations would show in the output of every Rails command.
ENV["OTEL_LOG_LEVEL"] ||= "warn"

OpenTelemetry::SDK.configure do |config|
  config.logger = Rails.logger
  config.add_span_processor(Tracing.span_processor) if Tracing.export?(ENV, Rails.env)
  # Mailer arguments include account tokens.
  config.use_all("OpenTelemetry::Instrumentation::ActionMailer" => { disallowed_process_payload_keys: [ :args ] })
end
