require "rails_helper"

RSpec.describe "Email metrics", :aggregate_failures, type: :request do
  let(:reset_email) { { mailer: "Devise::Mailer", action: "reset_password_instructions" } }
  let(:digest_email) { { mailer: "DigestMailer", action: "weekly" } }

  # The app has only account emails, so other mailers exist only here.
  let(:digest_mailer) do
    stub_const("DigestMailer", Class.new(ApplicationMailer) do
      def weekly = mail(to: "someone@example.com", body: "News")
    end)
  end

  def request_password_reset
    post user_password_path, params: { user: { email: "me@example.com" } }
  end

  # Compares all labels, so an unexpected one fails too.
  def expect_counted(sent: {}, failed: {})
    metrics = Yabeda.clippy
    expect(counted(metrics.emails_sent_total)).to eq(sent)
    expect(counted(metrics.emails_failed_total)).to eq(failed)
  end

  def fail_deliveries
    mail_server = instance_double(Mail::TestMailer, settings: {})
    allow(mail_server).to receive(:deliver!).and_raise(Net::OpenTimeout)
    allow(Mail::TestMailer).to receive(:new).and_return(mail_server)
  end

  def retry_deliveries_once(mailer)
    mailer.delivery_job = stub_const("RetriedDeliveryJob", Class.new(ActionMailer::MailDeliveryJob) do
      retry_on Net::OpenTimeout, attempts: 2
    end)
  end

  def expect_failing_job(error)
    expect { perform_enqueued_jobs }.to raise_error(error)
  end

  describe "account emails" do
    it "count the confirmation email of a sign up" do
      perform_enqueued_jobs do
        post user_registration_path,
          params: { user: { email: "me@example.com", password: "password", password_confirmation: "password" } }
      end

      expect_counted(sent: { { mailer: "Devise::Mailer", action: "confirmation_instructions" } => 1 })
    end

    it "count the unlock email of a locked account" do
      create_confirmed_user
      perform_enqueued_jobs do
        5.times { post user_session_path, params: { user: { email: "me@example.com", password: "wrong" } } }
      end

      expect_counted(sent: { { mailer: "Devise::Mailer", action: "unlock_instructions" } => 1 })
    end

    it "count a password reset once it is sent, not when it is queued" do
      create_confirmed_user
      request_password_reset
      expect_counted

      perform_enqueued_jobs
      expect_counted(sent: { reset_email => 1 })
    end
  end

  describe "failed emails" do
    before { create_confirmed_user }

    it "count an email the mail server did not take" do
      fail_deliveries
      request_password_reset
      expect_failing_job(/Net::OpenTimeout/)

      expect_counted(failed: { reset_email => 1 })
    end

    it "count an email to an account deleted in the meantime" do
      request_password_reset
      User.sole.destroy!
      expect_failing_job(/Couldn't find User/)

      expect_counted(failed: { reset_email => 1 })
    end

    it "count an email that cannot be built" do
      stub_const("DigestMailer", Class.new(ApplicationMailer) { def weekly = raise("No news") })
      DigestMailer.weekly.deliver_later
      expect_failing_job("No news")

      expect_counted(failed: { digest_email => 1 })
    end
  end

  describe "emails of another mailer" do
    it "count a sent one under its own mailer and action" do
      digest_mailer.weekly.deliver_later
      perform_enqueued_jobs

      expect_counted(sent: { digest_email => 1 })
    end

    it "count one sent with deliver_later!" do
      digest_mailer.weekly.deliver_later!
      perform_enqueued_jobs

      expect_counted(sent: { digest_email => 1 })
    end

    it "count a failed one under its own mailer and action" do
      fail_deliveries
      digest_mailer.weekly.deliver_later
      expect_failing_job(/Net::OpenTimeout/)

      expect_counted(failed: { digest_email => 1 })
    end
  end

  it "leave out a refused email whose mailer handles the error" do
    fail_deliveries
    digest_mailer.rescue_from(Net::OpenTimeout) { }
    digest_mailer.weekly.deliver_later
    perform_enqueued_jobs

    expect_counted
  end

  describe "retried emails" do
    before do
      fail_deliveries
      retry_deliveries_once(digest_mailer)
      digest_mailer.weekly.deliver_later
      perform_enqueued_jobs
    end

    it "are not counted while a retry is due" do
      expect_counted
    end

    it "count as failed once they are given up on" do
      expect_failing_job(/Net::OpenTimeout/)

      expect_counted(failed: { digest_email => 1 })
    end
  end

  it "ignore jobs that are not emails" do
    stub_const("ImportJob", Class.new(ApplicationJob) { def perform(number) = Integer(number) })
    [ "1", "one" ].each { |number| ImportJob.perform_later(number) }
    expect_failing_job(/invalid value for Integer/)

    expect_counted
  end
end
