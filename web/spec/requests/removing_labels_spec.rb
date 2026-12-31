require "rails_helper"

RSpec.describe "Removing a label from a clipping", :aggregate_failures, type: :request do
  let!(:me) { create_confirmed_user }
  let!(:mine) { create_clippings(me, count: 1).first }
  let!(:theirs) { create_clippings(create_confirmed_user(email: "other@example.com"), count: 1).first }
  let!(:ruby) { mine.add_labels("Ruby").first }
  let!(:secret) { theirs.add_labels("Secret").first }

  def remove_label(label_id, clipping_id: mine.id)
    delete clipping_label_path(clipping_id, label_id), headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  # An answer of 404 does not keep the login for the next request.
  def remove_logged_in(label_id, clipping_id)
    sign_in me
    remove_label(label_id, clipping_id:)
  end

  def expect_nothing_changed
    expect([ mine, theirs ].map { |clipping| label_names(clipping) }).to eq([ [ "Ruby" ], [ "Secret" ] ])
  end

  def answer_without_id(label_id)
    remove_label(label_id)
    [ response.status, response.body.gsub("label_#{label_id}_", "label_ID_") ]
  end

  context "when logged in" do
    before { sign_in me }

    it "takes it off that clipping only" do
      mine.add_labels("Work")
      other = create_clippings(me, count: 1).first.tap { |clipping| clipping.add_labels("Ruby") }

      remove_label(ruby.id)

      expect(labels_on_page(mine)).to eq([ "Work" ])
      expect(labels_on_page(other)).to eq([ "Ruby" ])
    end

    it "answers the same when it was already removed, and keeps the label" do
      answers = Array.new(2) { remove_label(ruby.id) && response.body }

      expect(answers.uniq).to contain_exactly(include("Removed Ruby from this clipping."))
      expect(me.labels.pluck(:name)).to eq([ "Ruby" ])
    end

    it "leaves a label that is on no clipping any more in the label list" do
      remove_label(ruby.id)

      open_label_list(mine)

      expect(label_list).to eq([ "Ruby" ])
      expect(answer).to have_unchecked_field("Ruby")
    end

    it "leaves the label in the label list when its only clipping is deleted" do
      other = create_clippings(me, count: 1).first
      delete clipping_path(mine)

      open_label_list(other)

      expect(label_list).to eq([ "Ruby" ])
      expect(answer).to have_unchecked_field("Ruby")
    end

    it "leads back to the clippings list when the page has no JavaScript" do
      delete clipping_label_path(mine, ruby)

      expect(response).to redirect_to(root_path).and have_http_status(:see_other)
      expect(label_names(mine)).to be_empty
    end

    {
      "another user's clipping" => -> { theirs.id },
      "a clipping that does not exist" => -> { 0 }
    }.each do |case_name, clipping_id|
      it "answers not found and changes nothing for #{case_name}" do
        answers = [ secret, ruby ].map { |label| remove_logged_in(label.id, instance_exec(&clipping_id)) }

        expect(answers).to eq([ 404, 404 ])
        expect_nothing_changed
      end
    end

    {
      "another user's label" => -> { secret.id },
      "a label that never existed" => -> { 0 },
      "a label id that is not a number" => -> { "abc" },
      "a label id beyond the database's range" => -> { "9" * 30 }
    }.each do |case_name, label_id|
      it "answers for #{case_name} like for a deleted label and changes nothing" do
        deleted = me.labels.create!(name: "Deleted").destroy!

        answer = answer_without_id(instance_exec(&label_id))

        expect(answer).to eq(answer_without_id(deleted.id)).and match([ 200, include("Removed the label") ])
        expect_nothing_changed
      end
    end
  end

  context "with forgery protection" do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it "rejects a logged-in removal without an authenticity token" do
      sign_in me

      remove_label(ruby.id)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.media_type).not_to eq("text/vnd.turbo-stream.html")
      expect(label_names(mine)).to eq([ "Ruby" ])
    end
  end
end
