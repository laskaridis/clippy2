# Devise refuses a request by throwing past its controller to an app that answers instead, so the controller's event has
# no status. This holds the event until the answer is known, then publishes it again for the request log and metrics.
class RefusedRequests
  HELD_EVENT = "clippy.refused_request".freeze

  # A refused login shows the login page again. That is a second event of the same request, so only the first is kept.
  def self.refused?(payload)
    return false if payload[:exception]

    !payload[:status] || payload[:request].env.key?(HELD_EVENT)
  end

  def self.hold?(event)
    payload = event.payload
    return false unless refused?(payload)

    payload[:request].env[HELD_EVENT] ||= event
    true
  end

  def self.publish(event, status)
    event.payload[:status] = status
    ActiveSupport::Notifications.publish_event(event)
  end

  def initialize(app)
    @app = app
  end

  def call(env)
    response = @app.call(env)
    event = env.delete(HELD_EVENT)
    self.class.publish(event, response.first) if event
    response
  end
end

Rails.application.config.middleware.insert_before Warden::Manager, RefusedRequests
