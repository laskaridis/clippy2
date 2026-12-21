require "rails_helper"

RSpec.describe "Account lockout", :aggregate_failures, type: :request do
  let!(:user) { create_confirmed_user }

  let(:unlock_link_path) do
    ActionMailer::Base.deliveries.last.body.to_s[%r{/users/unlock\?unlock_token=[^"]+}]
  end

  def log_in(email: "me@example.com", password: "password")
    post user_session_path, params: { user: { email:, password: } }
  end

  def fail_logins(count)
    count.times { log_in(password: "wrong-password") }
  end

  def lock_account
    perform_enqueued_jobs { fail_logins(5) }
  end

  def expect_generic_login_error
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Invalid email or password.")
  end

  def expect_login_required
    get root_path
    expect(response).to redirect_to(new_user_session_path)
  end

  def resend_unlock_instructions(email)
    post user_unlock_path, params: { user: { email: } }
  end

  describe "failed logins" do
    it "leave the account unlocked after 4 in a row, without an unlock email" do
      expect { fail_logins(4) }.not_to have_enqueued_mail

      expect(user.reload).not_to be_access_locked
    end

    it "lock the account on the 5th in a row" do
      fail_logins(5)

      expect(user.reload).to be_access_locked
    end

    it "send one unlock email to the account owner on the 5th in a row" do
      lock_account

      expect(ActionMailer::Base.deliveries.map { |mail| [ mail.to, mail.subject ] })
        .to eq([ [ [ "me@example.com" ], "Unlock instructions" ] ])
    end

    it "answer the 5th with the generic login error, without warning about the lock" do
      fail_logins(5)

      expect_generic_login_error
      expect(response.body).not_to match(/locked|attempt/i)
    end

    it "send no further unlock email once the account is locked" do
      lock_account

      expect { log_in(password: "wrong-password") }.not_to have_enqueued_mail
      expect { log_in }.not_to have_enqueued_mail
    end

    it "must be in a row, as a successful login starts the count again" do
      fail_logins(4)
      log_in
      delete destroy_user_session_path
      fail_logins(4)

      expect(user.reload).not_to be_access_locked
    end
  end

  it "resets the failure count on a successful login" do
    fail_logins(4)

    expect { log_in }.to change { user.reload.failed_attempts }.from(4).to(0)
  end

  describe "a locked account with the correct password" do
    before { lock_account }

    it "is not logged in and gets the same error as a wrong password" do
      log_in

      expect_generic_login_error
      expect(response.body).not_to match(/locked/i)
      expect_login_required
    end

    it "is still refused 59 minutes after locking" do
      travel 59.minutes
      log_in

      expect_generic_login_error
    end

    it "logs in more than 1 hour after locking, without the unlock link" do
      travel 1.hour + 1.minute
      log_in

      expect(response).to redirect_to(root_path)
    end
  end

  describe "following the unlock link from the email" do
    before do
      lock_account
      get unlock_link_path
    end

    it("unlocks the account") { expect(user.reload).not_to be_access_locked }

    it "lets the correct password log in" do
      log_in

      expect(response).to redirect_to(root_path)
    end
  end

  it "keeps the account locked when following a link with an invalid token" do
    lock_account

    get user_unlock_path(unlock_token: "not-a-token")

    expect(response.body).to include("Unlock token is invalid")
    expect(user.reload).to be_access_locked
  end

  describe "resending the unlock instructions" do
    let(:outcomes) do
      emails.index_with do |email|
        ActionMailer::Base.deliveries.clear
        perform_enqueued_jobs { resend_unlock_instructions(email) }
        { status: response.status, location: response.location, notice: flash[:notice],
          emails_sent_to: ActionMailer::Base.deliveries.flat_map(&:to) }
      end
    end
    let(:emails) { %w[ nobody@example.com unlocked@example.com me@example.com ] }

    before do
      create_confirmed_user(email: "unlocked@example.com")
      lock_account
    end

    it "responds the same way whether the account is unknown, unlocked or locked" do
      expect(outcomes.values.map { |outcome| outcome.except(:emails_sent_to) }.uniq.size).to eq(1)
      expect(outcomes["nobody@example.com"][:notice]).to match(/if your account exists/i)
    end

    it "sends an email only to the locked account" do
      expect(outcomes.transform_values { |outcome| outcome[:emails_sent_to] })
        .to eq("nobody@example.com" => [], "unlocked@example.com" => [], "me@example.com" => [ "me@example.com" ])
    end
  end

  it "is linked from the login page as a way to resend the unlock instructions" do
    get new_user_session_path

    expect(response.parsed_body.at_css("a[href='#{new_user_unlock_path}']")&.text)
      .to eq("Didn't receive unlock instructions?")
  end
end
