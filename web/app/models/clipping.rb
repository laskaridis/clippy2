class Clipping < ApplicationRecord
  MAXIMUM_TEXT_LENGTH = 50_000
  PREVIEW_LENGTH = 300
  ALLOWED_URL_SCHEMES = %w[ http https ].freeze
  SURROUNDING_WHITESPACE = /\A[[:space:]]+|[[:space:]]+\z/

  belongs_to :user

  validates :url, presence: true
  validate :url_must_be_http_with_host, if: -> { url.present? }
  validate :text_must_not_be_blank_or_too_long

  # The page is the URL without its fragment. Both sides are otherwise compared as they are.
  scope :from_page, ->(url) { where("split_part(url, '#', 1) = ?", url.partition("#").first) }

  # The id orders clippings with the same clipped-at time.
  scope :newest_first, -> { order(clipped_at: :desc, id: :desc) }

  before_validation :derive_host_from_url
  before_create { self.clipped_at = Time.current }

  # Lists the clippings after the one the cursor was taken from, even if that one was deleted since. Raises
  # ActiveSupport::MessageVerifier::InvalidSignature for a cursor that was not issued by a clipping.
  def self.older_than(cursor)
    clipped_at, id = cursor_verifier.verify(cursor)
    where("(clipped_at, id) < (?, ?)", Time.iso8601(clipped_at), id)
  end

  # Signed, so a cursor from outside always holds a valid position and needs no further checks.
  def self.cursor_verifier
    Rails.application.message_verifier(:clipping_cursor)
  end

  # Marks this clipping's position in the list. The time keeps the microseconds of the database, because rounding it
  # would repeat or skip clippings.
  def cursor
    self.class.cursor_verifier.generate([ clipped_at.iso8601(6), id ])
  end

  private
    def derive_host_from_url
      self.host = parsed_url&.host
    end

    def url_must_be_http_with_host
      errors.add(:url, :invalid) unless ALLOWED_URL_SCHEMES.include?(parsed_url&.scheme&.downcase) && host.present?
    end

    def parsed_url
      URI.parse(url.to_s)
    rescue URI::InvalidURIError
      nil
    end

    # Text is stored as given; only the checks ignore surrounding whitespace.
    def text_must_not_be_blank_or_too_long
      trimmed_text = text.to_s.gsub(SURROUNDING_WHITESPACE, "")

      if trimmed_text.empty?
        errors.add(:text, :blank)
      elsif trimmed_text.length > MAXIMUM_TEXT_LENGTH
        errors.add(:text, :too_long, count: MAXIMUM_TEXT_LENGTH)
      end
    end
end
