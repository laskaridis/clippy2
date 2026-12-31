require "rails_helper"

RSpec.describe "Deleting a label", :aggregate_failures, type: :request do
  let!(:me) { create_confirmed_user }
  let!(:mine) { create_clippings(me, count: 1).first }
  let!(:theirs) { create_clippings(create_confirmed_user(email: "other@example.com"), count: 1).first }
  let!(:ruby) { mine.add_labels("Ruby").first }
  let!(:their_ruby) { theirs.add_labels("Ruby").first }

  before { theirs.add_labels("Secret") }

  def delete_label(label_id)
    delete label_path(label_id), headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def answer_without_id(label_id)
    delete_label(label_id)
    [ response.status, response.body.sub(/data-label-id=[^\]]+/, "data-label-id=ID") ]
  end

  context "when logged in" do
    before { sign_in me }

    it "deletes mine and keeps another user's label with the same name on their clipping" do
      delete_label(ruby.id)

      expect(response).to have_http_status(:ok)
      expect(Label.where(name: "Ruby")).to eq([ their_ruby ])
      expect([ mine, theirs ].map { |clipping| label_names(clipping) }).to eq([ [], %w[ Ruby Secret ] ])
    end

    it "takes it off the clippings of all pages and out of the label list, and keeps every clipping" do
      newest = create_clippings(me, count: 20).last.tap { |clipping| clipping.add_labels("Ruby") }

      expect { delete_label(ruby.id) }.not_to(change(Clipping, :count))

      expect([ labels_on_page(newest), labels_on_page(mine, page: 2) ]).to eq([ [], [] ])
      open_label_list(mine)
      expect(label_list).to be_empty
    end

    it "leads back to the clippings list when the request is not from Turbo" do
      delete label_path(ruby)

      expect(response).to redirect_to(root_path).and have_http_status(:see_other)
      expect(label_names(mine)).to be_empty
    end

    {
      "another user's label" => -> { Label.find_by!(name: "Secret").id },
      "a label that never existed" => -> { 0 },
      "a label id that is not a number" => -> { "abc" },
      "a label id beyond the database's range" => -> { "9" * 30 }
    }.each do |case_name, label_id|
      it "answers for #{case_name} like for a deleted label and changes nothing" do
        deleted = me.labels.create!(name: "Deleted").destroy!

        answer = answer_without_id(instance_exec(&label_id))

        expect(answer).to eq(answer_without_id(deleted.id)).and match([ 200, include("Deleted the label.") ])
        expect([ mine, theirs ].map { |clipping| label_names(clipping) }).to eq([ [ "Ruby" ], %w[ Ruby Secret ] ])
      end
    end
  end

  describe "opening the label list" do
    before { sign_in me }

    # Five labels, each on three clippings.
    def add_many_labels
      create_clippings(me, count: 3).product([ *"A".."E" ]).each { |clipping, name| clipping.add_labels(name) }
    end

    it "takes the same number of queries for many labels as for one" do
      open_label_list(mine)
      queries_for_one = count_queries { open_label_list(mine) }
      add_many_labels

      expect(count_queries { open_label_list(mine) }).to eq(queries_for_one)
      expect(response.body).to include("from 1 clipping.").and include("from 3 clippings.").exactly(5).times
    end
  end

  context "with forgery protection" do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it "rejects a logged-in deletion without an authenticity token" do
      sign_in me

      delete_label(ruby.id)

      expect(response).to have_http_status(:unprocessable_content)
      expect(label_names(mine)).to eq([ "Ruby" ])
    end

    it "leads a logged-out deletion without an authenticity token to the login page" do
      delete_label(ruby.id)

      expect(response).to redirect_to(new_user_session_path)
      expect(label_names(mine)).to eq([ "Ruby" ])
    end
  end
end
