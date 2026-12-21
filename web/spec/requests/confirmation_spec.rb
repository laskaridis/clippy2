require "rails_helper"

RSpec.describe "Email confirmation", type: :request do
  let(:unconfirmed_user) do
    perform_enqueued_jobs { User.create!(email: "new@example.com", password: "password") }
  end
  let(:confirmation_link_path) do
    ActionMailer::Base.deliveries.last.body.to_s[%r{/users/confirmation\?confirmation_token=[^"]+}]
  end

  def log_in(email:)
    post user_session_path, params: { user: { email:, password: "password" } }
  end

  def resend_confirmation(email)
    post user_confirmation_path, params: { user: { email: } }
  end

  describe "following the link from the confirmation email" do
    before do
      unconfirmed_user
      get confirmation_link_path
    end

    it("confirms the account") { expect(unconfirmed_user.reload).to be_confirmed }

    it "lets the user log in" do
      log_in(email: "new@example.com")

      expect(response).to redirect_to(root_path)
    end
  end

  describe "following a link with an invalid token" do
    before do
      unconfirmed_user
      get user_confirmation_path(confirmation_token: "not-a-token")
    end

    it("does not confirm anyone") { expect(unconfirmed_user.reload).not_to be_confirmed }
    it("explains the token is invalid") { expect(response.body).to include("Confirmation token is invalid") }
  end

  describe "resending the confirmation instructions" do
    let(:outcomes) do
      emails.index_with do |email|
        ActionMailer::Base.deliveries.clear
        perform_enqueued_jobs { resend_confirmation(email) }
        { status: response.status, location: response.location, notice: flash[:notice],
          emails_sent_to: ActionMailer::Base.deliveries.flat_map(&:to) }
      end
    end
    let(:emails) { %w[ nobody@example.com me@example.com new@example.com ] }

    before do
      create_confirmed_user(email: "me@example.com")
      unconfirmed_user
    end

    it "responds the same way whether or not an unconfirmed account exists" do
      expect(outcomes.values.map { |outcome| outcome.except(:emails_sent_to) }.uniq.size).to eq(1)
    end

    it "says an email is on its way if the account exists" do
      expect(outcomes["nobody@example.com"][:notice]).to match(/if your email address exists/i)
    end

    it "enqueues the instructions as a background job instead of sending them now", :aggregate_failures do
      unconfirmed_user
      ActionMailer::Base.deliveries.clear

      expect { resend_confirmation("new@example.com") }
        .to have_enqueued_mail(Devise::Mailer, :confirmation_instructions)
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "sends an email only to the unconfirmed account" do
      expect(outcomes.transform_values { |outcome| outcome[:emails_sent_to] })
        .to eq("nobody@example.com" => [], "me@example.com" => [], "new@example.com" => [ "new@example.com" ])
    end
  end
end
