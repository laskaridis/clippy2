class Label < ApplicationRecord
  MAXIMUM_NAME_LENGTH = 50

  belongs_to :user

  # PostgreSQL cannot store NUL characters.
  normalizes :name, with: ->(name) { name.delete("\0").unicode_normalize(:nfc).gsub(/[[:space:]]+/, " ").strip }

  validates :name, presence: true, length: { maximum: MAXIMUM_NAME_LENGTH }

  before_validation :derive_folded_name

  scope :alphabetical, -> { order(:folded_name) }

  # Gives each label a clipping_count, all in one query.
  scope :with_clipping_count, -> do
    select("labels.*", "(SELECT COUNT(*) FROM clipping_labels WHERE label_id = labels.id) AS clipping_count")
  end

  # Returns the label the name was written for before, in upper or lower case, or a new one. A refused name gives a
  # label that is not saved and has errors. When two requests create the same label at once, both get the same one.
  def self.find_or_create_by_name(name)
    written = new(name:)
    return written if written.invalid?

    find_or_create_by!(folded_name: written.folded_name) { |label| label.name = written.name }
  end

  private
    # Folding can take a composed letter apart, so the result is composed again.
    def derive_folded_name
      self.folded_name = name&.downcase(:fold)&.unicode_normalize(:nfc)
    end
end
