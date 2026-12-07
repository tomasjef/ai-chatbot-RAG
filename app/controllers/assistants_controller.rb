class AssistantsController < ApplicationController
  before_action :authenticate_demo_access
  before_action :set_assistant

  rate_limit to: ENV.fetch("ASK_RATE_LIMIT_MAX", 20).to_i,
    within: ENV.fetch("ASK_RATE_LIMIT_WINDOW_SECONDS", 1.hour.to_i).to_i.seconds,
    only: :ask,
    with: -> { render plain: "Too many questions. Please try again later.", status: :too_many_requests }

  def show
  end

  def ask
    @question     = params[:question]
    result        = AskHalo.call(assistant: @assistant, question: @question, history: conversation_history)
    @answer       = result.answer
    @used_entries = result.used_entries
    render :show
  rescue AskHalo::QuestionTooLong
    @answer = "Please keep your question under #{AskHalo::QUESTION_LIMIT.to_fs(:delimited)} characters."
    @used_entries = []
    render :show
  rescue Faraday::Error => e
    Rails.logger.warn("Answer failed: #{e.class} - #{e.message}")
    @answer = "Sorry, I can't answer right now. Please try again in a moment."
    @used_entries = []
    render :show
  end

  private

  def set_assistant
    @assistant = Assistant.active
  end

  # The page sends history as a JSON string in a hidden field; AskHalo cleans it
  def conversation_history
    JSON.parse(params[:conversation_history].presence || "[]")
  rescue JSON::ParserError
    []
  end
end
