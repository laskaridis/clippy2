require "rails_helper"

RSpec.describe ApplicationRecord do
  it "reaches the database" do
    expect(described_class.connection.active?).to be(true)
  end
end
