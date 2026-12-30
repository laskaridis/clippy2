require "rails_helper"

RSpec.describe "Deleting an account", :aggregate_failures, type: :request do
  let(:deleted) { "Your account and all your clippings have been deleted." }
  let!(:other_user) { create_confirmed_user(email: "other@example.com").tap { |user| create_labels(user) } }

  # Two clippings, one with a label, and a label on no clipping.
  def create_labels(user)
    create_clippings(user).first.add_labels("Ruby")
    user.labels.create!(name: "Ideas")
  end

  def log_in(browser = self, email: "me@example.com", password: "password")
    browser.post user_session_path, params: { user: { email:, password: } }
  end

  def log_in_with_google(browser = self, uid: "google-uid-1", email: "me@example.com")
    mock_google_account(uid:, email:)
    browser.post user_google_oauth2_omniauth_authorize_path
    browser.follow_redirect!
  end

  # Without a current password the form sends no user fields at all.
  def delete_account(**user)
    delete user_registration_path, params: { user: }
  end

  def logged_in_user_email(browser = self)
    browser.get root_path
    browser.response.parsed_body.at_css("#current_user_email")&.text
  end

  def expect_login_required(browser = self)
    browser.get root_path
    expect(browser.response.location).to eq(new_user_session_url)
  end

  def expect_deleted_and_logged_out
    expect(response).to redirect_to(new_user_session_path)
    expect(flash[:notice]).to eq(deleted)
    expect_login_required
  end

  def expect_refused_with(message)
    expect(response).to redirect_to(edit_user_registration_path)
    expect(flash[:alert]).to eq(message)
  end

  describe "a user with a password" do
    let!(:user) { create_confirmed_user.tap { |user| create_labels(user) } }

    before { log_in }

    context "with the correct password" do
      it "removes the user and all their clippings" do
        expect { delete_account(current_password: "password") }
          .to change(User, :count).by(-1).and change(Clipping, :count).by(-2)
        expect(User.exists?(user.id)).to be(false)
        expect(Clipping.where(user_id: user.id)).not_to exist
      end

      it "removes all their labels, on clippings or on none" do
        expect { delete_account(current_password: "password") }.to change(Label, :count).by(-2)
        expect(Label.where(user_id: user.id)).not_to exist
      end

      it "leaves other users, their clippings and their labels untouched" do
        delete_account(current_password: "password")

        expect(other_user.reload.clippings.count).to eq(2)
        expect(other_user.clippings.first.labels.map(&:name)).to eq([ "Ruby" ])
        expect(other_user.labels.count).to eq(2)
      end

      it "logs out and lands on the login page with a message" do
        delete_account(current_password: "password")

        expect_deleted_and_logged_out
      end

      it "makes the old email and password give the generic login error" do
        delete_account(current_password: "password")

        log_in
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Invalid email or password.")
      end

      it "logs out another browser logged in to the account on its next request" do
        other_browser = open_session { |browser| log_in(browser) }

        delete_account(current_password: "password")

        expect_login_required(other_browser)
      end
    end

    {
      "a wrong password" => [ { current_password: "wrong-password" }, "Current password is invalid" ],
      "an empty password" => [ { current_password: "" }, "Current password can't be blank" ],
      "no password" => [ {}, "Current password can't be blank" ]
    }.each do |case_name, (password_fields, message)|
      context "with #{case_name}" do
        it "deletes nothing" do
          expect { delete_account(**password_fields) }
            .not_to(change { [ User, Clipping, Label, ClippingLabel ].map(&:count) })
        end

        it "returns to the account page with an error and stays logged in" do
          delete_account(**password_fields)

          expect_refused_with(message)
          expect(logged_in_user_email).to eq("me@example.com")
        end
      end
    end

    it "deletes nothing and returns to the account page when the password is not sent as a user field" do
      expect { delete user_registration_path, params: { user: "password" } }.not_to change(User, :count)

      expect(response).to have_http_status(:see_other)
      expect_refused_with("Current password can't be blank")
    end

    context "without a valid CSRF token" do
      around do |example|
        ActionController::Base.allow_forgery_protection = true
        example.run
      ensure
        ActionController::Base.allow_forgery_protection = false
      end

      it "deletes nothing" do
        expect { delete_account(current_password: "password") }.not_to change(User, :count)
      end
    end
  end

  describe "a user linked to Google who also has a password" do
    before do
      create_confirmed_user.tap { |user| user.update!(provider: "google_oauth2", uid: "google-uid-1") }
      log_in_with_google
    end

    it "needs the correct password" do
      expect { delete_account }.not_to change(User, :count)
      expect_refused_with("Current password can't be blank")

      expect { delete_account(current_password: "password") }.to change(User, :count).by(-1)
    end
  end

  describe "a Google-only user" do
    let!(:user) { create_google_user.tap { |user| create_labels(user) } }

    before do
      log_in_with_google
      delete_account
    end

    it "removes the user and all their clippings and labels without a password" do
      expect(User.exists?(user.id)).to be(false)
      expect(Clipping.where(user_id: user.id)).not_to exist
      expect(Label.where(user_id: user.id)).not_to exist
      expect(other_user.reload.clippings.count).to eq(2)
      expect(other_user.labels.count).to eq(2)
    end

    it("logs out and lands on the login page with a message") { expect_deleted_and_logged_out }

    it "creates a new account with no clippings on the next Google login" do
      expect { log_in_with_google }.to change(User, :count).by(1)

      expect(logged_in_user_email).to eq("me@example.com")
      expect(User.find_by(email: "me@example.com").clippings).to be_empty
    end
  end
end
