# Collects the spans as the collector would receive them. Nothing leaves the process.
module ExportedSpans
  MEMORY = OpenTelemetry::SDK::Trace::Export::InMemorySpanExporter.new
  OpenTelemetry.tracer_provider.add_span_processor(
    OpenTelemetry::SDK::Trace::Export::SimpleSpanProcessor.new(Tracing::RedactingExporter.new(MEMORY))
  )

  def exported_spans
    MEMORY.finished_spans
  end

  def request_span
    exported_spans.reverse.find { |span| span.kind == :server }
  end

  # Everything a span carries that could hold a sensitive value.
  def exported_text
    exported_spans.map { |span| span.to_h.slice(:name, :status, :attributes, :events) }.inspect
  end
end

RSpec.configure do |config|
  config.include ExportedSpans
  config.before { ExportedSpans::MEMORY.reset }
end
