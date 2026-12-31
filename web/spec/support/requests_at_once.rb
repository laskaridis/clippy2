# Runs two requests at once, each with its own database connection. Needs examples without a surrounding transaction.
module RequestsAtOnce
  # Ends the first request's transaction only when the database holds up the second request, so the two overlap.
  def run_at_once(first, second)
    held_up_request = ApplicationRecord.transaction do
      first.call
      start_held_up_request(second)
    end
    held_up_request.value
  end

  private
    # Raises when nothing holds up the request.
    def start_held_up_request(request)
      thread = Thread.new { Rails.application.executor.wrap(&request) }
      Timeout.timeout(5) { sleep 0.01 until holding_up_a_request? }
      thread
    end

    def holding_up_a_request?
      ApplicationRecord.uncached do
        ApplicationRecord.connection.select_value(<<~SQL.squish)
          SELECT EXISTS (SELECT 1 FROM pg_locks WHERE NOT granted AND pg_backend_pid() = ANY(pg_blocking_pids(pid)))
        SQL
      end
    end
end

RSpec.configure { |config| config.include RequestsAtOnce }
