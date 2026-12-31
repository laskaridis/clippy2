class CreateLabels < ActiveRecord::Migration[8.1]
  def change
    create_table :labels do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :name, null: false
      t.string :folded_name, null: false, collation: "und-x-icu"

      t.timestamps
    end
    add_index :labels, %i[ user_id folded_name ], unique: true

    # Rows are only added and removed, and nothing asks when.
    create_table :clipping_labels do |t| # rubocop:disable Rails/CreateTableWithTimestamps
      t.references :clipping, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :label, null: false, foreign_key: { on_delete: :cascade }
    end
    add_index :clipping_labels, %i[ clipping_id label_id ], unique: true
  end
end
