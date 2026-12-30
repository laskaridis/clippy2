# Holds the answers to chosen steps, so that a spec decides when the browser gets each one.
class HeldAnswers
  AFTER_WORK = "process_action.action_controller".freeze
  BEFORE_WORK = "start_processing.action_controller".freeze

  def self.hold(moment = AFTER_WORK)
    held = new
    ActiveSupport::Notifications.subscribed(held, moment) { yield held }
  end

  def initialize
    @steps = Queue.new
    @answers = Queue.new
  end

  # Takes each step and waits for the answer to it before the next. Closing an answer sends it.
  def answers_to(*steps)
    steps.map do |step|
      @steps.push(step)
      step.call
      @answers.pop(timeout: 5) || raise("The server got no request")
    end
  end

  # Rails calls this in the thread of the request, before its work starts, or after it is done and before the answer is
  # sent. Only the first request of a step is held.
  def call(*)
    return if @steps.empty?

    @steps.pop
    answer = Queue.new
    @answers.push(answer)
    answer.pop(timeout: 10)
  end
end

module QuickSteps
  # Takes the second step while the first one is not answered yet. The answers then arrive in order, and the block runs
  # between them.
  def in_quick_succession(first_step, second_step)
    HeldAnswers.hold do |held|
      first_answer, second_answer = held.answers_to(first_step, second_step)
      first_answer.close
      yield if block_given?
      second_answer.close
    end
  end

  # Takes the second step before the server starts with the first one. The second one is done and answered first, and
  # the block runs before the first one is done.
  def with_second_step_overtaking(first_step, second_step)
    HeldAnswers.hold(HeldAnswers::BEFORE_WORK) do |held|
      first_answer, second_answer = held.answers_to(first_step, second_step)
      second_answer.close
      yield
      first_answer.close
    end
  end

  # Runs the block while the step is not answered yet, and goes on when the browser has had time to use the late answer.
  def with_late_answer_to(step)
    HeldAnswers.hold do |held|
      answer = held.answers_to(step).first
      yield
      answer.close
      wait_for_late_answer
    end
  end

  private
    # The answer of a later request, and a repaint, come after it.
    def wait_for_late_answer
      page.server.wait_for_pending_requests
      page.evaluate_async_script("fetch('/up').then(() => requestAnimationFrame(() => setTimeout(arguments[0])))")
    end
end

RSpec.configure { |config| config.include QuickSteps, type: :system }
