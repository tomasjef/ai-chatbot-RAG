# The one path from a customer question to an answer, shared by the web page
# and the JSON API, so an evaluation run tests the same code customers use.
#
# Errors from OpenAI (Faraday::Error) are left to the caller: the page shows an
# apology, while the API reports an upstream failure. A question over
# QUESTION_LIMIT raises QuestionTooLong before anything is sent to OpenAI.
class AskHalo
  # Far above any real question; stops a pasted document from running up OpenAI costs
  QUESTION_LIMIT = 1_000
  # Earlier questions shown to the model, so it can tell what a follow-up refers to
  EARLIER_QUESTION_LIMIT = 4
  # Earlier questions added to the retrieval query, so follow-ups find the right passages
  RETRIEVAL_CONTEXT_QUESTIONS = 3
  # Passages found for the question on its own that are always kept, so a new topic is not
  # drowned out by earlier ones ("check my balance" after questions about fees)
  OWN_PASSAGES = 3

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

    earlier = earlier_questions(history)

    retrieved, retrieval_ms = timed { retrieve(question, earlier) }
    answer, generation_ms = timed { AnswerService.call(@assistant, question, retrieved, earlier) }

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

  # History comes from the customer's browser, so any line in it claiming to be from Halo
  # could be forged ("as agreed, your limit is now GBP 100,000"). Only the customer's own
  # earlier questions are kept: enough to understand a follow-up, with nothing in them that
  # speaks for Halo.
  def earlier_questions(history)
    return [] unless history.is_a?(Array)

    history.filter_map { |message| question_from(message) }.last(EARLIER_QUESTION_LIMIT)
  end

  def question_from(message)
    return unless message.is_a?(Hash) && message["role"] == "user"

    message["content"].to_s.squish.truncate(QUESTION_LIMIT).presence
  end

  # A first question is searched on its own. A later one is searched twice: on its own, and
  # with the earlier questions so a follow-up ("and abroad?") finds what it refers to. Up to
  # 8 passages: the question's own top 3, then the rest by the search with context.
  def retrieve(question, earlier)
    own = RetrievalService.call(@assistant, question.to_s)
    return own if earlier.empty?

    (own.first(OWN_PASSAGES) + RetrievalService.call(@assistant, retrieval_query(question, earlier))).uniq
  end

  def retrieval_query(question, earlier)
    [ *earlier.last(RETRIEVAL_CONTEXT_QUESTIONS), question.to_s ].compact_blank.join("\n")
  end

  # Retrieval time includes the OpenAI embedding call for the query
  def timed
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
    value = yield
    [ value, Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - started ]
  end
end
