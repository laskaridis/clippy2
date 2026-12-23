require "rails_helper"

RSpec.describe "Account email metrics", :aggregate_failures, type: :request do
  def request_password_reset
    post user_password_path, params: { user: { email: "me@example.com" } }
  end

  def expect_counted(sent: 0, failed: 0)
    metrics = Yabeda.clippy
    expect(counted(metrics.account_emails_sent_total).values.sum).to eq(sent)
    expect(counted(metrics.account_emails_failed_total).values.sum).to eq(failed)
  end

  def fail_deliveries
    mail_server = instance_double(Mail::TestMailer, settings: {})
    allow(mail_server).to receive(:deliver!).and_raise(Net::OpenTimeout)
    allow(Mail::TestMailer).to receive(:new).and_return(mail_server)
  end

  before { create_confirmed_user }

  it "count an email once it is sent, not when it is queued" do
    request_password_reset
    expect_counted(sent: 0)

    perform_enqueued_jobs
    expect_counted(sent: 1)
  end

  it "count an email the mail server did not take as failed" do
    fail_deliveries
    request_password_reset
    expect { perform_enqueued_jobs }.to raise_error(/Net::OpenTimeout/)

    expect_counted(failed: 1)
  end

  it "count an email to an account deleted in the meantime as failed" do
    request_password_reset
    User.sole.destroy!
    expect { perform_enqueued_jobs }.to raise_error(/Couldn't find User/)

    expect_counted(failed: 1)
  end
end
