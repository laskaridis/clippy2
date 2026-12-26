require "rubocop"
require "rubocop/rspec/cop_helper"
require_relative "../../../../../lib/rubocop/cop/clippy/deliver_later"

RSpec.describe RuboCop::Cop::Clippy::DeliverLater do
  include CopHelper

  subject(:cop) { described_class.new }

  # RuboCop's helper reads code as Ruby 2.7 by default.
  let(:ruby_version) { 3.4 }

  def messages_for(code)
    inspect_source(code).map(&:message)
  end

  it "says what to use instead and why" do
    expect(messages_for("message.deliver_now")).to contain_exactly(
      end_with("Send the email with `deliver_later`. `deliver_now` holds up the request, and the metrics miss the " \
        "email if it fails.")
    )
  end

  %w[ deliver_now deliver_now! ].each do |method|
    [
      "UserMailer.welcome(user).#{method}",
      "UserMailer.with(user:).welcome.#{method}",
      "message.#{method}",
      "message&.#{method}",
      "messages.each(&:#{method})"
    ].each do |code|
      it "flags #{code}" do
        expect(messages_for(code)).to contain_exactly(include("`#{method}` holds up the request"))
      end
    end
  end

  [
    "UserMailer.welcome(user).deliver_later",
    "UserMailer.welcome(user).deliver_later(wait: 1.hour)",
    "messages.each(&:deliver_later)",
    "def each(&) = messages.each(&)",
    "ActionMailer::Base.deliveries",
    "# Never deliver_now",
    'puts "deliver_now"'
  ].each do |code|
    it "accepts #{code}" do
      expect(messages_for(code)).to be_empty
    end
  end
end
