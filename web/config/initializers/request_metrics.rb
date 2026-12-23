# Counts and times requests with yabeda-rails. MetricsServer serves the results.
module RequestMetrics
  # RequestLog holds these until their status is known. The gem can only ignore an event by the name of its action.
  module IgnoringRefusedRequests
    REFUSED = "refused".freeze

    def controller_action
      RefusedRequests.refused?(payload) ? REFUSED : super
    end
  end
end

Yabeda::Rails::Event.prepend(RequestMetrics::IgnoringRefusedRequests)
# The class name. By default the gem reads the name from the parameters, where visitors can write any text.
Yabeda::Rails.config.controller_name_case = :camel
Yabeda::Rails.config.ignore_actions = [
  "Rails::HealthController#show", RequestMetrics::IgnoringRefusedRequests::REFUSED
]
