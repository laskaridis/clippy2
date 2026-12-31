require "rails_helper"

RSpec.describe "Adding labels to a clipping", :aggregate_failures, type: :request do
  let!(:me) { create_confirmed_user }
  let!(:someone_else) { create_confirmed_user(email: "other@example.com") }
  let!(:mine) { create_clippings(me, count: 1).first }
  let!(:theirs) { create_clippings(someone_else, count: 1).first }

  def open_popover(clipping_id = mine.id)
    get new_clipping_label_path(clipping_id), as: :turbo_stream
  end

  def add_label(name, clipping_id: mine.id, label_ids: nil)
    post clipping_labels_path(clipping_id), params: { name:, label_ids: }.compact,
      headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  context "when logged in" do
    before { sign_in me }

    it "answers a refused label with 422 and saves nothing" do
      [ "a" * 51, "", "   " ].each do |name|
        expect { add_label(name) }.not_to(change { saved_labels })
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    it "adds chosen labels to that clipping only, also when only spaces are written" do
      ids = %w[ Ideas Ruby Work ].map { |name| me.labels.create!(name:).id }
      other = create_clippings(me, count: 1).first

      expect { add_label("   ", label_ids: ids.first(2)) }.not_to(change(Label, :count))

      expect(labels_on_page(mine)).to eq(%w[ Ideas Ruby ])
      expect(labels_on_page(other)).to be_empty
    end

    it "answers with the new label, without extra spaces, in its alphabetical place" do
      %w[ Ideas Zebra ].each { |name| mine.add_labels(name) }

      add_label("  read   later ")

      expect(answer.all("ul[aria-label='Labels'] li > span").map(&:text)).to eq([ "Ideas", "read later", "Zebra" ])
    end

    it "adds a new label to that clipping only" do
      other = create_clippings(me, count: 1).first

      add_label("Ruby")

      expect(labels_on_page(mine)).to eq([ "Ruby" ])
      expect(labels_on_page(other)).to be_empty
    end

    it "adds and announces a label I already have as first written" do
      create_clippings(me, count: 1).first.add_labels("Ruby")

      add_label("ruby")

      expect(answer).to have_text("Added Ruby.")
      expect(labels_on_page(mine)).to eq([ "Ruby" ])
    end

    it "keeps a label once on a clipping that has it, without an error" do
      mine.add_labels("Ruby")

      add_label("ruby")

      expect(response).to have_http_status(:ok)
      expect(labels_on_page(mine)).to eq([ "Ruby" ])
    end

    {
      "a" * 51 => "A label can have up to 50 characters.",
      "   " => "Choose a label or write a new one.",
      "" => "Choose a label or write a new one."
    }.each do |written, error|
      it "answers #{written.inspect} with an error that describes the text field, and the text" do
        add_label(written)

        alert = answer.find("[role=alert]", text: error, exact_text: true)
        field = answer.find_field("New label", with: written)
        expect([ field["aria-invalid"], field["aria-describedby"] ]).to eq([ "true", alert[:id] ])
      end
    end

    it "shows the label list again when nothing is chosen or written" do
      mine.add_labels("Ruby")
      me.labels.create!(name: "Ideas")

      add_label("")

      expect(label_list).to eq([ "Ideas", "Ruby Added" ])
    end

    it "shows the right numbers in the confirmations again after a refused label" do
      [ mine, *create_clippings(me, count: 1) ].each { |clipping| clipping.add_labels("Ruby") }
      me.labels.create!(name: "Work")

      add_label("a" * 51)

      expect(confirmation_of_deleting("Ruby")).to include("It will also be removed from 2 clippings.")
      expect(confirmation_of_deleting("Work")).to include("No clippings have it.")
    end

    it "shows no labels when the only one was chosen and deleted" do
      deleted = me.labels.create!(name: "Ruby").destroy!

      add_label("", label_ids: [ deleted.id ])

      expect(answer).to have_css("[role=alert]", text: "A label you chose no longer exists.")
      expect(label_list).to be_empty
    end

    it "refuses a name that is missing or not text" do
      [ nil, { a: "b" }, [ "Ruby" ] ].each do |name|
        expect { add_label(name) }.not_to(change { saved_labels })
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    it "refuses a label with NUL characters that is too long without them" do
      add_label("a\0" * 51)

      expect(response).to have_http_status(:unprocessable_content)
    end

    describe "with chosen labels" do
      let(:secret) { theirs.add_labels("Secret").first }

      it "answers another user's label id like the id of a deleted label" do
        deleted = me.labels.create!(name: "Deleted").destroy!

        answers = [ secret, deleted ].map { |label| add_label("New", label_ids: [ label.id ]) && response.body }

        expect(answers.uniq).to contain_exactly(include("A label you chose no longer exists."))
        expect(response).to have_http_status(:unprocessable_content)
      end

      [ "New", "a" * 51, "" ].each do |name|
        it "saves nothing when one of them is another user's and #{name.inspect} is written" do
          label_ids = [ secret, me.labels.create!(name: "Ideas") ].map(&:id)

          expect { add_label(name, label_ids:) }.not_to(change { saved_labels })

          expect(response).to have_http_status(:unprocessable_content)
          expect(label_names(theirs)).to eq([ "Secret" ])
        end
      end
    end

    {
      "text" => "abc", "a hash" => { a: "1" }, "a list with text" => [ "abc" ], "a list with nothing" => [ "" ],
      "a list with a hash" => [ { a: "1" } ], "a number beyond the database's range" => [ "9" * 30 ]
    }.each do |case_name, label_ids|
      it "refuses label ids that are #{case_name} and saves nothing" do
        expect { add_label("New", label_ids:) }.not_to(change { saved_labels })
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    it "gives two users their own label with the same name" do
      theirs.add_labels("Ruby")

      expect { add_label("Ruby") }.to change(me.labels, :count).by(1)

      expect(response).to have_http_status(:ok)
      expect(label_names(mine)).to eq([ "Ruby" ])
      expect(someone_else.labels.pluck(:name)).to eq([ "Ruby" ])
    end

    {
      "another user's clipping" => -> { theirs.id },
      "a clipping that does not exist" => -> { 0 }
    }.each do |case_name, clipping_id|
      it "answers not found when opening the popover for #{case_name}" do
        open_popover(instance_exec(&clipping_id))

        expect(response).to have_http_status(:not_found)
      end

      it "answers not found and saves nothing when adding to #{case_name}" do
        theirs.add_labels("Theirs")

        expect { add_label("Ruby", clipping_id: instance_exec(&clipping_id)) }.not_to(change { saved_labels })

        expect(response).to have_http_status(:not_found)
        expect(label_names(theirs)).to eq([ "Theirs" ])
      end
    end
  end

  context "when the clipping is deleted after it was found" do
    # The usual transaction around each example would leave only one database connection.
    self.use_transactional_tests = false

    before { sign_in me }

    after { User.destroy_all }

    it "answers not found and saves nothing" do
      run_at_once(-> { mine.destroy! }, -> { add_label("Ruby") })

      expect(response).to have_http_status(:not_found)
      expect(saved_labels).to eq([ 0, 0 ])
    end
  end

  context "with forgery protection" do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it "rejects a logged-in add without an authenticity token" do
      sign_in me

      expect { add_label("Ruby") }.not_to(change { saved_labels })
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.media_type).not_to eq("text/vnd.turbo-stream.html")
    end

    it "leads a logged-out add without an authenticity token to the login page" do
      expect { add_label("Ruby") }.not_to(change { saved_labels })
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  describe "logging in after opening the popover while logged out" do
    it "leads to the clippings list" do
      open_popover
      expect(response).to redirect_to(new_user_session_path)

      post user_session_path, params: { user: { email: "me@example.com", password: "password" } }

      expect(response).to redirect_to(root_path)
    end

    it "leads to the clippings list with Google too" do
      get new_clipping_label_path(mine)
      mock_google_account
      post user_google_oauth2_omniauth_authorize_path
      follow_redirect!

      expect(response).to redirect_to(root_path)
    end
  end
end
