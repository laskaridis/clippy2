require "rails_helper"

RSpec.describe "Adding the same label at once", :aggregate_failures, type: :model do
  # The usual transaction around each example would leave only one database connection.
  self.use_transactional_tests = false

  let!(:clippings) { create_clippings(create_confirmed_user) }
  let(:first) { clippings.first }
  let(:second) { clippings.last }

  after { User.destroy_all }

  it "leaves one new label, on both clippings" do
    run_at_once(-> { first.add_label("Ruby") }, -> { second.add_label("Ruby") })

    expect(Label.pluck(:name)).to eq([ "Ruby" ])
    expect([ label_names(first), label_names(second) ]).to all(eq([ "Ruby" ]))
  end

  it "leaves one new label, once on the same clipping" do
    run_at_once(-> { first.add_label("Ruby") }, -> { Clipping.find(first.id).add_label("Ruby") })

    expect(Label.pluck(:name)).to eq([ "Ruby" ])
    expect(label_names(first)).to eq([ "Ruby" ])
  end

  it "leaves one new label for two spellings, the one saved first" do
    run_at_once(-> { first.add_label("Ruby") }, -> { second.add_label("ruby") })

    expect(Label.pluck(:name)).to eq([ "Ruby" ])
    expect([ label_names(first), label_names(second) ]).to all(eq([ "Ruby" ]))
  end
end
