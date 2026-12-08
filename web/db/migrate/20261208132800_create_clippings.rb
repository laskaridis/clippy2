class CreateClippings < ActiveRecord::Migration[8.1]
  def change
    create_table :clippings do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.text :text, null: false
      t.text :url, null: false
      t.text :title
      t.string :host, null: false
      t.datetime :clipped_at, null: false

      t.timestamps
    end
    add_index :clippings, %i[ user_id clipped_at ]
  end
end
