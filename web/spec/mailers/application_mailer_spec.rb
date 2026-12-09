require "rails_helper"

RSpec.describe ApplicationMailer do
  it "sends from the default address" do
    expect(described_class.default[:from]).to eq("from@example.com")
  end

  it "wraps mails in the mailer layout" do
    expect(described_class._layout).to eq("mailer")
  end
end
