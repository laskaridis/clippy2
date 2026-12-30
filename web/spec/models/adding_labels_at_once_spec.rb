require "rails_helper"

RSpec.describe "Adding labels at once", :aggregate_failures, type: :model do
  # The usual transaction around each example would leave only one database connection.
  self.use_transactional_tests = false

  let!(:clippings) { create_clippings(create_confirmed_user) }
  let(:first) { clippings.first }
  let(:second) { clippings.last }

  after { User.destroy_all }

  it "leaves one new label, on both clippings" do
    run_at_once(-> { first.add_labels("Ruby") }, -> { second.add_labels("Ruby") })

    expect(Label.pluck(:name)).to eq([ "Ruby" ])
    expect([ label_names(first), label_names(second) ]).to all(eq([ "Ruby" ]))
  end

  it "leaves one new label, once on the same clipping" do
    run_at_once(-> { first.add_labels("Ruby") }, -> { Clipping.find(first.id).add_labels("Ruby") })

    expect(Label.pluck(:name)).to eq([ "Ruby" ])
    expect(label_names(first)).to eq([ "Ruby" ])
  end

  it "leaves one new label for two spellings, the one saved first" do
    run_at_once(-> { first.add_labels("Ruby") }, -> { second.add_labels("ruby") })

    expect(Label.pluck(:name)).to eq([ "Ruby" ])
    expect([ label_names(first), label_names(second) ]).to all(eq([ "Ruby" ]))
  end

  describe "with the deletion of a chosen label" do
    let!(:ideas) { first.user.labels.create!(name: "Ideas") }
    let!(:ruby) { first.user.labels.create!(name: "Ruby") }

    def add_chosen_and_new
      first.add_labels("New", chosen_ids: [ ideas.id, ruby.id ])
    end

    it "adds nothing when the label is deleted first" do
      run_at_once(-> { ruby.destroy! }, -> { add_chosen_and_new })

      expect(first.errors).to be_of_kind(:labels, :deleted)
      expect(label_names(first)).to be_empty
      expect(Label.pluck(:name)).to eq([ "Ideas" ])
    end

    it "takes the label off the clipping again when it is added first" do
      run_at_once(-> { add_chosen_and_new }, -> { ruby.destroy! })

      expect(label_names(first)).to eq(%w[ Ideas New ])
    end
  end

  describe "with the deletion of the label whose name is written" do
    let!(:ruby) { first.user.labels.create!(name: "Ruby") }

    before { second.add_labels("Ruby") }

    it "adds a new label, only to that clipping, when the label is deleted first" do
      run_at_once(-> { ruby.destroy! }, -> { first.add_labels("ruby") })

      expect(Label.pluck(:name)).to eq([ "ruby" ])
      expect([ label_names(first), label_names(second) ]).to eq([ [ "ruby" ], [] ])
    end

    it "takes the label off the clipping again when it is added first" do
      run_at_once(-> { first.add_labels("ruby") }, -> { ruby.destroy! })

      expect(saved_labels).to eq([ 0, 0 ])
    end
  end
end
