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

  # Adds the labels chosen by id and the one written as name, and returns them. When one is refused, none is added, the
  # result is empty and the errors tell why.
  # The lock makes adds to the same clipping wait for each other, and raises RecordNotFound if the clipping was deleted.
  def add_labels(name, chosen_ids: [])
    errors.clear
    transaction do
      lock!
      find_labels_to_add(name, chosen_ids).each { |label| clipping_labels.find_or_create_by!(label:) }
    end
  end

  private
    # Empty when one is refused. A deleted label is told before a refused name, because the label list shown again no
    # longer has it.
    def find_labels_to_add(name, chosen_ids)
      labels = find_chosen_labels(chosen_ids)
      return [] if errors.any?

      labels |= [ find_or_create_written_label(name) ] if name.present? || labels.empty?
      errors.empty? ? labels : []
    end

    def find_chosen_labels(ids)
      chosen = labels_locked_against_deletion.alphabetical.where(id: ids).to_a
      errors.add(:labels, :deleted) if chosen.size < ids.uniq.size
      chosen
    end

    def find_or_create_written_label(name)
      labels_locked_against_deletion.find_or_create_by_name(name).tap { |label| errors.merge!(label.errors) }
    end

    # A deletion of a label found here waits until the label is added. Adds do not hold up each other with this lock.
    def labels_locked_against_deletion
      user.labels.lock("FOR KEY SHARE")
    end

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
