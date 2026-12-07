class AssistantsController < ApplicationController
  before_action :authenticate_demo_access

  rate_limit to: ENV.fetch("ASK_RATE_LIMIT_MAX", 20).to_i,
    within: ENV.fetch("ASK_RATE_LIMIT_WINDOW_SECONDS", 1.hour.to_i).to_i.seconds,
    only: :ask,
    with: -> { render plain: "Too many questions. Please try again later.", status: :too_many_requests }

  def show
    @used_entries = []
  end

  def ask
    @question = params[:question]
    result = AskHalo.call(question: @question, history: conversation_history)
    show_answer(result.answer, result.used_entries)
  rescue AskHalo::QuestionTooLong
    show_answer("Please keep your question under #{AskHalo::QUESTION_LIMIT.to_fs(:delimited)} characters.")
  rescue Faraday::Error => e
    Rails.logger.warn("Answer failed: #{e.class} - #{e.message}")
    show_answer("Sorry, I can't answer right now. Please try again in a moment.")
  end

  private

  def show_answer(answer, used_entries = [])
    @answer = answer
    @used_entries = used_entries
    render :show
  end

  # The page sends history as a JSON string in a hidden field; AskHalo cleans it
  def conversation_history
    JSON.parse(params[:conversation_history].presence || "[]")
  rescue JSON::ParserError
    []
  end
end
