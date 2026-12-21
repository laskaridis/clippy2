class User < ApplicationRecord
  devise :database_authenticatable, :registerable, :confirmable, :rememberable, :timeoutable, :validatable

  has_many :clippings, dependent: :destroy
end
