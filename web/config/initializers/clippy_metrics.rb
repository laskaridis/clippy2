# Counts what users do with Clippy. MetricsServer serves the results. Labels take only the values listed in this file
# and in the controllers that count logins, never anything a visitor sends.

Yabeda.configure do
  group :clippy do
    counter :clippings_created_total, comment: "Clippings saved."
    counter :clips_rejected_total, tags: %i[ reason ], comment: "Clips that saved nothing."
    counter :logins_total, tags: %i[ method result ], comment: "Attempts to log in with a password or Google."
    counter :account_emails_sent_total, comment: "Account emails the mail server accepted."
    counter :account_emails_failed_total, comment: "Account emails given up on."
  end
end

# Counts clips by their answer, because many are rejected before they reach the action.
rejection_reasons = {
  400 => :malformed, 401 => :not_logged_in, 403 => :forbidden_origin, 406 => :unsupported_browser, 422 => :invalid
}

Yabeda::Rails.on_controller_action do |_event, labels|
  next unless labels.values_at(:controller, :action) == [ "Api::V1::ClippingsController", "create" ]

  status = labels[:status]
  if status == 201
    Yabeda.clippy.clippings_created_total.increment
  else
    Yabeda.clippy.clips_rejected_total.increment({ reason: rejection_reasons.fetch(status, :error) })
  end
end

# Counts logins with a password. Devise answers the refused ones outside the controller. The controllers count attempts
# over the rate limit and logins with Google.
count_password_login = ->(result) { Yabeda.clippy.logins_total.increment({ method: :password, result: }) }

# False for other ways in, such as a session, a remembered login or a password reset.
password_accepted = lambda do |warden|
  strategy = warden.winning_strategy
  strategy.is_a?(Devise::Strategies::DatabaseAuthenticatable) && strategy.successful?
end

# Devise's own hook runs first and stops an unconfirmed account before this one.
Warden::Manager.after_authentication do |_user, warden, _options|
  count_password_login.call(:success) if password_accepted.call(warden)
end

Warden::Manager.before_failure do |env, options|
  if options[:message] == :unconfirmed && password_accepted.call(env["warden"])
    count_password_login.call(:unconfirmed)
  # Only a refused login shows its page again. The password may not have been checked, e.g. when a field is empty or a
  # remember cookie belongs to a locked account.
  elsif options[:recall]
    count_password_login.call(:refused)
  end
end

# Counts account emails, the only emails Clippy sends.
ActiveSupport::Notifications.subscribe("deliver.action_mailer") do |event|
  Yabeda.clippy.account_emails_sent_total.increment unless event.payload[:exception]
end

ActiveSupport::Notifications.subscribe("perform.active_job") do |event|
  payload = event.payload
  next unless payload[:exception] && payload[:job].is_a?(ActionMailer::MailDeliveryJob)

  Yabeda.clippy.account_emails_failed_total.increment
end
