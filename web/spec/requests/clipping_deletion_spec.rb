require "rails_helper"

RSpec.describe "Deleting a clipping", type: :request do
  let!(:me) { User.create!(email_address: "me@example.com", password: "password") }
  let(:someone_else) { User.create!(email_address: "other@example.com", password: "password") }

  def create_clipping(user: me)
    user.clippings.create!(text: "Some clipped text", url: "https://example.com/page")
  end

  def log_in
    post session_path, params: { email_address: "me@example.com", password: "password" }
  end

  def delete_clipping(id)
    delete clipping_path(id)
  end

  context "when logged in" do
    before { log_in }

    it "permanently removes my clipping" do
      clipping = create_clipping

      expect { delete_clipping(clipping.id) }.to change(Clipping, :count).by(-1)
      expect(Clipping.exists?(clipping.id)).to be(false)
      expect(response).to redirect_to(root_path)
      expect(response).to have_http_status(:see_other)
    end

    it "removes the card in place when other clippings remain" do
      create_clipping
      clipping = create_clipping

      delete clipping_path(clipping), as: :turbo_stream

      expect(response.media_type).to eq(Mime[:turbo_stream].to_s)
      expect(response.body).to include(%(<turbo-stream action="remove" target="clipping_#{clipping.id}">))
      expect(response.body).not_to include("empty_state")
    end

    it "replaces the list with the empty state when the last clipping is deleted" do
      clipping = create_clipping

      delete clipping_path(clipping), as: :turbo_stream

      expect(response.body).to include(%(<turbo-stream action="remove" target="clipping_#{clipping.id}">))
      expect(response.body).to match(/<turbo-stream action="replace" target="clippings">.*id="empty_state"/m)
    end

    it "returns not found for another user's clipping and keeps it" do
      theirs = create_clipping(user: someone_else)

      expect { delete_clipping(theirs.id) }.not_to change(Clipping, :count)
      expect(response).to have_http_status(:not_found)
    end

    it "returns not found for a clipping that does not exist" do
      delete_clipping(0)

      expect(response).to have_http_status(:not_found)
    end

    it "returns not found for a clipping that was already deleted" do
      clipping = create_clipping
      delete_clipping(clipping.id)

      delete_clipping(clipping.id)

      expect(response).to have_http_status(:not_found)
    end
  end

  it "redirects to login and keeps the clipping when logged out" do
    clipping = create_clipping

    expect { delete_clipping(clipping.id) }.not_to change(Clipping, :count)
    expect(response).to redirect_to(new_session_path)
  end

  describe "CSRF protection" do
    # Logging in needs no token, so forgery protection is switched on only around the delete.
    def with_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it "rejects a delete without an authenticity token and keeps the clipping" do
      log_in
      clipping = create_clipping

      expect { with_forgery_protection { delete_clipping(clipping.id) } }.not_to change(Clipping, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
