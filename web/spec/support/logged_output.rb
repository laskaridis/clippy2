# Collects what the app logs, as it would write it to stdout.
module LoggedOutput
  MEMORY = StringIO.new
  Rails.logger.broadcast_to(ActiveSupport::Logger.new(MEMORY, formatter: Rails.logger.broadcasts.first.formatter))

  # The part of the output the local collector sends to Loki. It reads the output line by line.
  COLLECTOR = YAML.load_file(Rails.root.join("../deploy/local/otelcol-config.yaml"))
  REQUEST_LINE = Regexp.new(COLLECTOR.dig("receivers", "file_log", "operators", 0, "regex").gsub("(?P<", "(?<"))

  def logged_output
    MEMORY.string
  end

  def collected_lines
    logged_output.lines(chomp: true).grep(REQUEST_LINE)
  end
end

RSpec.configure do |config|
  config.include LoggedOutput
  config.before { LoggedOutput::MEMORY.reopen(+"") }
end
