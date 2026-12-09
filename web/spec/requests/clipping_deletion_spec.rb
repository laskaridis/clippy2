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

    context "when deleting my clipping" do
      let!(:clipping) { create_clipping }

      before { delete_clipping(clipping.id) }

      it("permanently removes it") { expect(Clipping.exists?(clipping.id)).to be(false) }
      it("redirects to /") { expect(response).to redirect_to(root_path) }
      it("redirects with 303 See Other") { expect(response).to have_http_status(:see_other) }
    end

    context "when deleting with a Turbo Stream request and other clippings remain" do
      let!(:clipping) { create_clipping }

      before do
        create_clipping
        delete clipping_path(clipping), as: :turbo_stream
      end

      it("responds with a Turbo Stream") { expect(response.media_type).to eq(Mime[:turbo_stream].to_s) }

      it "removes the card in place" do
        expect(response.body).to include(%(<turbo-stream action="remove" target="clipping_#{clipping.id}">))
      end

      it("does not show the empty state") { expect(response.body).not_to include("empty_state") }
    end

    context "when deleting the last clipping with a Turbo Stream request" do
      let!(:clipping) { create_clipping }

      before { delete clipping_path(clipping), as: :turbo_stream }

      it "removes the card in place" do
        expect(response.body).to include(%(<turbo-stream action="remove" target="clipping_#{clipping.id}">))
      end

      it "replaces the list with the empty state" do
        expect(response.body).to match(/<turbo-stream action="replace" target="clippings">.*id="empty_state"/m)
      end
    end

    context "when deleting another user's clipping" do
      let!(:theirs) { create_clipping(user: someone_else) }

      before { delete_clipping(theirs.id) }

      it("returns not found") { expect(response).to have_http_status(:not_found) }
      it("keeps it") { expect(Clipping.exists?(theirs.id)).to be(true) }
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

  context "when logged out" do
    let!(:clipping) { create_clipping }

    before { delete_clipping(clipping.id) }

    it("redirects to login") { expect(response).to redirect_to(new_session_path) }
    it("keeps the clipping") { expect(Clipping.exists?(clipping.id)).to be(true) }
  end

  describe "CSRF protection" do
    # Logging in needs no token, so forgery protection is switched on only around the delete.
    def with_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    context "with a delete without an authenticity token" do
      let!(:clipping) { create_clipping }

      before do
        log_in
        with_forgery_protection { delete_clipping(clipping.id) }
      end

      it("rejects it") { expect(response).to have_http_status(:unprocessable_content) }
      it("keeps the clipping") { expect(Clipping.exists?(clipping.id)).to be(true) }
    end
  end
end
