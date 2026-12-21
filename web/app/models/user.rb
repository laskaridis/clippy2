class User < ApplicationRecord
  devise :database_authenticatable, :registerable, :confirmable, :rememberable, :timeoutable, :validatable

  has_many :clippings, dependent: :destroy

  protected

  # Account emails go through a background job so a slow or unreachable SMTP server never holds up the request.
  def send_devise_notification(notification, *)
    devise_mailer.send(notification, self, *).deliver_later
  end
end
