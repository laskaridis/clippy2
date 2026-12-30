class Clipping < ApplicationRecord
  MAXIMUM_TEXT_LENGTH = 50_000
  PREVIEW_LENGTH = 300
  ALLOWED_URL_SCHEMES = %w[ http https ].freeze
  SURROUNDING_WHITESPACE = /\A[[:space:]]+|[[:space:]]+\z/

  belongs_to :user
  has_many :clipping_labels, dependent: :delete_all
  has_many :labels, -> { alphabetical }, through: :clipping_labels

  validates :url, presence: true
  validate :url_must_be_http_with_host, if: -> { url.present? }
  validate :text_must_not_be_blank_or_too_long

  # The page is the URL without its fragment. Both sides are otherwise compared as they are.
  scope :from_page, ->(url) { where("split_part(url, '#', 1) = ?", url.partition("#").first) }

  # Ids grow with the clipped-at time, because it is set on creation. An import with older times would break this.
  scope :newest_first, -> { order(id: :desc) }
  scope :older_than, ->(id) { where(id: ...id) }

  before_validation :derive_host_from_url
  before_create { self.clipped_at = Time.current }

  # Returns the added label. When the name is refused, nothing is added and the returned label has the errors.
  # The lock makes adds to the same clipping wait for each other, and raises RecordNotFound if the clipping was deleted.
  def add_label(name)
    transaction do
      lock!
      user.labels.find_or_create_by_name(name).tap do |label|
        clipping_labels.find_or_create_by!(label:) if label.persisted?
      end
    end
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
