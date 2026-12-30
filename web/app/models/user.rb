class User < ApplicationRecord
  devise :database_authenticatable, :registerable, :confirmable, :recoverable, :rememberable, :timeoutable,
    :validatable, :lockable, :omniauthable, omniauth_providers: [ :google_oauth2 ]

  GOOGLE = "google_oauth2".freeze
  PASSWORD_FIELDS = %i[ password password_confirmation ].freeze

  has_many :clippings, dependent: :destroy
  has_many :labels, dependent: :destroy

  def self.find_google_user(uid)
    find_by(provider: GOOGLE, uid:)
  end

  # Links the user with the Google account's verified email, or creates one. Returns nil when that user is linked to
  # another Google account, so a second Google account cannot take over the link, or when that user is locked, so a
  # locked account is left as it is.
  def self.link_or_create_from_google(uid:, email:)
    user = find_for_authentication(email:) || new(email:)
    return if user.uid.present? || user.access_locked?

    user.link_google_account(uid)
    user
  end

  # Google verified the email, which confirms the account. A password set before confirmation is dropped, since
  # whoever set it never proved they own the email.
  def link_google_account(uid)
    unless confirmed?
      self.encrypted_password = ""
      skip_confirmation!
    end
    update!(provider: GOOGLE, uid:)
  end

  # Logs in only with Google, so has no password to confirm account changes with.
  def google_only?
    encrypted_password.blank?
  end

  # A Google-only user has no current password to give, so their changes need none. Blank password fields leave the
  # password unset, as Devise does for users with a password.
  def update_with_password(params)
    return super unless google_only?

    update(params.except(:current_password, *(PASSWORD_FIELDS if params[:password].blank?)))
  end

  # Devise ties the remember cookie to the password salt, which a Google-only user lacks. Their Google uid stands in,
  # keyed so the signed but readable cookie does not reveal it. Setting a password switches to the salt, which ends
  # the cookies issued before.
  def rememberable_value
    authenticatable_salt.presence || Devise.token_generator.digest(self.class, :uid, uid) || super
  end

  protected

  # A user created from Google has no password, but any password given to them later is validated as usual.
  def password_required?
    new_record? && uid.present? ? [ password, password_confirmation ].any? : super
  end

  # Account emails go through a background job so a slow or unreachable SMTP server never holds up the request.
  def send_devise_notification(notification, *)
    devise_mailer.send(notification, self, *).deliver_later
  end
end
