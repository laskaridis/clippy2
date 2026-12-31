# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_30_114500) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "clipping_labels", force: :cascade do |t|
    t.bigint "clipping_id", null: false
    t.bigint "label_id", null: false
    t.index ["clipping_id", "label_id"], name: "index_clipping_labels_on_clipping_id_and_label_id", unique: true
    t.index ["label_id"], name: "index_clipping_labels_on_label_id"
  end

  create_table "clippings", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.text "text", null: false
    t.text "url", null: false
    t.text "title"
    t.string "host", null: false
    t.datetime "clipped_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "clipped_at"], name: "index_clippings_on_user_id_and_clipped_at"
  end

  create_table "labels", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.string "folded_name", null: false, collation: "und-x-icu"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "folded_name"], name: "index_labels_on_user_id_and_folded_name", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.integer "failed_attempts", default: 0, null: false
    t.string "unlock_token"
    t.datetime "locked_at"
    t.string "provider"
    t.string "uid"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["provider", "uid"], name: "index_users_on_provider_and_uid", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
  end

  add_foreign_key "clipping_labels", "clippings", on_delete: :cascade
  add_foreign_key "clipping_labels", "labels", on_delete: :cascade
  add_foreign_key "clippings", "users"
  add_foreign_key "labels", "users"
end
