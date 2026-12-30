require "rails_helper"

RSpec.describe "Deleting a label at once", :aggregate_failures, type: :model do
  # The usual transaction around each example would leave only one database connection.
  self.use_transactional_tests = false

  after { User.destroy_all }

  it "succeeds for both requests that found the label" do
    ruby = create_clippings(create_confirmed_user, count: 1).first.add_labels("Ruby").first
    same_ruby = Label.find(ruby.id)

    expect { run_at_once(-> { ruby.destroy! }, -> { same_ruby.destroy! }) }.not_to raise_error
    expect(saved_labels).to eq([ 0, 0 ])
  end
end
