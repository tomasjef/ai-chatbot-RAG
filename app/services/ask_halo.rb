# The one path from a customer question to an answer, shared by the web page
# and the JSON API, so an evaluation run tests the same code customers use.
#
# Errors from OpenAI (Faraday::Error) are left to the caller: the page shows an
# apology, while the API reports an upstream failure. A question over
# QUESTION_LIMIT raises QuestionTooLong before anything is sent to OpenAI.
class AskHalo
  HISTORY_LIMIT = 8
  MESSAGE_LIMIT = 1_000
  # Far above any real question; stops a pasted document from running up OpenAI costs
  QUESTION_LIMIT = 1_000
  ROLES = %w[user assistant].freeze
  # Earlier user questions added to the retrieval query, so follow-ups find the right passages
  RETRIEVAL_CONTEXT_QUESTIONS = 3

  class QuestionTooLong < StandardError; end

  Result = Data.define(:answer, :used_entries, :retrieved, :model, :usage, :parse_error, :timings_ms)

  def self.call(question:, history: [], assistant: Assistant.active)
    new(assistant).call(question: question, history: history)
  end

  def initialize(assistant)
    @assistant = assistant
  end

  def call(question:, history:)
    # Checked before any OpenAI call
    raise QuestionTooLong, "question is over #{QUESTION_LIMIT} characters" if question.to_s.length > QUESTION_LIMIT

    history = clean_history(history)

    retrieved, retrieval_ms = timed { RetrievalService.call(@assistant, retrieval_query(question, history)) }
    answer, generation_ms = timed { AnswerService.call(@assistant, question, retrieved, history) }

    Result.new(
      answer: answer[:answer],
      used_entries: answer[:used_entries],
      retrieved: retrieved,
      model: answer[:model],
      usage: answer[:usage],
      parse_error: answer[:parse_error],
      timings_ms: { retrieval: retrieval_ms, generation: generation_ms }
    )
  end

  private

  # History comes from the client, so keep only well formed user and assistant turns
  def clean_history(history)
    return [] unless history.is_a?(Array)

    history.filter_map { |message| clean_message(message) }.last(HISTORY_LIMIT)
  end

  def clean_message(message)
    return unless message.is_a?(Hash)

    role = message["role"].to_s
    content = message["content"].to_s.squish
    return unless ROLES.include?(role) && content.present?

    { "role" => role, "content" => content.truncate(MESSAGE_LIMIT) }
  end

  def retrieval_query(question, history)
    previous_user_questions = history
      .select { |message| message["role"] == "user" }
      .last(RETRIEVAL_CONTEXT_QUESTIONS)
      .map { |message| message["content"] }

    [ *previous_user_questions, question.to_s ].compact_blank.join("\n")
  end

  # Retrieval time includes the OpenAI embedding call for the query
  def timed
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
    value = yield
    [ value, Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - started ]
  end
end
