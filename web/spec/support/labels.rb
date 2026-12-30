# What the database holds about labels.
module SavedLabels
  # Reads the clipping again, so nothing is answered from memory.
  def label_names(clipping)
    Clipping.find(clipping.id).labels.map(&:name)
  end

  def saved_labels
    [ Label.count, ClippingLabel.count ]
  end
end

RSpec.configure { |config| config.include SavedLabels }
