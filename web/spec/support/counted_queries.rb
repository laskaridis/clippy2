module CountedQueries
  # How many queries the block sends to the database.
  def count_queries(&)
    queries = 0
    count = ->(event) { queries += 1 unless event.payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(count, "sql.active_record", &)
    queries
  end
end

RSpec.configure { |config| config.include CountedQueries }
