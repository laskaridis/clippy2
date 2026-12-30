require "rails_helper"

RSpec.describe "Database schema", type: :model do
  let(:connection) { ActiveRecord::Base.connection }

  # Columns for database authenticatable, recoverable, rememberable, confirmable, lockable and Google login.
  let(:devise_columns) do
    %w[ email encrypted_password reset_password_token reset_password_sent_at remember_created_at
        confirmation_token confirmed_at confirmation_sent_at unconfirmed_email
        failed_attempts unlock_token locked_at provider uid ]
  end

  it "has no sessions table, as logins live in the cookie session" do
    expect(connection.table_exists?(:sessions)).to be(false)
  end

  it "has the users columns for every Devise module the app will use" do
    expect(connection.columns(:users).map(&:name)).to include(*devise_columns)
  end

  it "keeps emails unique" do
    expect(connection.index_exists?(:users, :email, unique: true)).to be(true)
  end

  it "links a Google account to one user at most" do
    expect(connection.index_exists?(:users, %i[ provider uid ], unique: true)).to be(true)
  end

  it "keeps clippings tied to existing users" do
    expect(connection.foreign_key_exists?(:clippings, :users)).to be(true)
  end

  describe "labels" do
    let(:user) { create_confirmed_user }
    let(:clipping) { create_clippings(user, count: 1).first }
    let(:label) { insert_label }

    # Skips the validations, so only the database can refuse.
    def insert_label(user_id: user.id, folded_name: "ruby")
      Label.new(user_id:, name: "Ruby", folded_name:).tap { |label| label.save!(validate: false) }
    end

    def insert_clipping_label(clipping_id: clipping.id, label_id: label.id)
      ClippingLabel.new(clipping_id:, label_id:).save!(validate: false)
    end

    it "refuses a second label with the same user and folded name" do
      label

      expect { insert_label }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "accepts the same folded name for another user" do
      label

      expect { insert_label(user_id: create_confirmed_user(email: "other@example.com").id) }
        .to change(Label, :count).by(1)
    end

    it "refuses the same label twice on one clipping" do
      insert_clipping_label

      expect { insert_clipping_label }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "refuses a label without an existing user" do
      expect { insert_label(user_id: 0) }.to raise_error(ActiveRecord::InvalidForeignKey)
    end

    it "refuses a clipping label without an existing clipping" do
      expect { insert_clipping_label(clipping_id: 0) }.to raise_error(ActiveRecord::InvalidForeignKey)
    end

    it "refuses a clipping label without an existing label" do
      expect { insert_clipping_label(label_id: 0) }.to raise_error(ActiveRecord::InvalidForeignKey)
    end

    it "takes a deleted label off its clippings and keeps the clippings", :aggregate_failures do
      insert_clipping_label

      Label.where(id: label.id).delete_all

      expect(ClippingLabel.count).to eq(0)
      expect(Clipping.exists?(clipping.id)).to be(true)
    end

    it "takes the labels off a deleted clipping and keeps the labels", :aggregate_failures do
      insert_clipping_label

      Clipping.where(id: clipping.id).delete_all

      expect(ClippingLabel.count).to eq(0)
      expect(Label.exists?(label.id)).to be(true)
    end

    it "sorts folded names by the ICU root collation" do
      expect(connection.columns(:labels).find { |column| column.name == "folded_name" }.collation).to eq("und-x-icu")
    end

    it "finds the clippings of a label by an index" do
      expect(connection.index_exists?(:clipping_labels, :label_id)).to be(true)
    end
  end
end
