require "rails_helper"

RSpec.describe "database" do
  it "is reachable" do
    expect(ActiveRecord::Base.connection.active?).to be(true)
  end
end
