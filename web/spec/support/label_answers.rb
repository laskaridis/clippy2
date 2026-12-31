# Reads labels from what the server answers, without a browser.
module LabelAnswers
  TURBO_STREAM = { "Accept" => "text/vnd.turbo-stream.html" }.freeze

  # Capybara ignores what is inside a template, which is where a Turbo Stream has its content.
  def answer
    Capybara.string(response.body.gsub(%r{</?template>}, ""))
  end

  def open_label_list(clipping)
    get new_clipping_label_path(clipping), headers: TURBO_STREAM
  end

  # The label list in the answer, with "Added" after the labels that are already on the clipping.
  def label_list
    answer.all("form[aria-label='Add labels'] li").map { |row| row.text.squish }
  end

  def confirmation_of_deleting(name)
    answer.find_button("Delete the label #{name}")["data-turbo-confirm"]
  end

  # The labels of the clipping after a page load.
  def labels_on_page(clipping, page: 1)
    get root_path(page:)
    answer.all("#clipping_#{clipping.id} ul[aria-label='Labels'] li > span").map(&:text)
  end
end

RSpec.configure { |config| config.include LabelAnswers, type: :request }
