# Devise replaces the PoC authentication: logins move to the cookie session and users get Devise's columns. PoC
# accounts and their clippings are not carried over (see specs/done/002-devise-authentication).
class ReplaceUsersWithDeviseUsers < ActiveRecord::Migration[8.1]
  def up
    drop_table :sessions
    remove_foreign_key :clippings, :users
    execute "DELETE FROM clippings"
    drop_table :users

    create_table :users do |t|
      ## Database authenticatable
      t.string :email, null: false, default: ""
      t.string :encrypted_password, null: false, default: ""

      ## Recoverable
      t.string :reset_password_token
      t.datetime :reset_password_sent_at

      ## Rememberable
      t.datetime :remember_created_at

      ## Confirmable
      t.string :confirmation_token
      t.datetime :confirmed_at
      t.datetime :confirmation_sent_at
      t.string :unconfirmed_email

      ## Lockable
      t.integer :failed_attempts, default: 0, null: false
      t.string :unlock_token
      t.datetime :locked_at

      ## Google login
      t.string :provider
      t.string :uid

      t.timestamps
    end

    add_index :users, :email, unique: true
    add_index :users, :reset_password_token, unique: true
    add_index :users, :confirmation_token, unique: true
    add_index :users, :unlock_token, unique: true
    add_index :users, %i[ provider uid ], unique: true

    add_foreign_key :clippings, :users
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
