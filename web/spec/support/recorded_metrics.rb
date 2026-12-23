require "yabeda/rspec"

# Rails installs these metrics only when it runs as a server.
Yabeda::Rails.install!

# Reads the metrics recorded since the example started.
module RecordedMetrics
  # How often each combination of labels was counted.
  def counted(metric)
    Yabeda::TestAdapter.instance.counters.fetch(metric)
  end

  def counted_requests
    counted(Yabeda.rails.requests_total)
  end

  # The labels of a listing of the clippings, with changes.
  def request_labels(**changes)
    { controller: "ClippingsController", action: "index", status: 200, format: :html, method: "get" }.merge(changes)
  end
end

RSpec.configure { |config| config.include RecordedMetrics }
