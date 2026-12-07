require "digest"

# JSON access to Halo for the evaluation harness. It runs the same AskHalo
# path as the web page, but reports OpenAI failures as errors (502) instead
# of an apology, so an outage is never scored as a refusal.
module Api
  module V1
    class AnswersController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods

      # Read once at boot, like the web limit
      RATE_LIMIT = ENV.fetch("API_RATE_LIMIT_MAX", 120).to_i

      # Requests are flat JSON; do not also copy them under params[:answer]
      wrap_parameters false

      # Checked before the token, so failed token guesses are limited too
      rate_limit to: RATE_LIMIT, within: 1.hour, only: :create,
        with: -> { render_error("rate_limited", :too_many_requests) }
      before_action :authenticate

      def create
        question = answer_params[:question]
        unless question.is_a?(String) && question.present?
          return render_error("question_required", :unprocessable_entity)
        end

        result = AskHalo.call(question: question, history: answer_params[:history])
        render json: payload(result)
      rescue AskHalo::QuestionTooLong
        render_error("question_too_long", :unprocessable_entity)
      rescue Faraday::Error => e
        Rails.logger.warn("API answer failed: #{e.class} - #{e.message}")
        render_error("upstream_failed", :bad_gateway)
      end

      private

      # No default token: without one configured the API stays closed
      def authenticate
        expected = ENV["HALO_API_TOKEN"].presence
        return render_error("api_not_configured", :service_unavailable) unless expected

        return if authenticate_with_http_token { |token, _options| tokens_match?(token, expected) }

        headers["WWW-Authenticate"] = %(Bearer realm="Halo API")
        render_error("unauthorized", :unauthorized)
      end

      # Hashing first gives equal-length strings, so the comparison does not reveal the token length
      def tokens_match?(given, expected)
        ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest(given), Digest::SHA256.hexdigest(expected))
      end

      def answer_params
        @answer_params ||= params.permit(:question, history: [ :role, :content ]).to_h
      end

      def payload(result)
        {
          answer: result.answer,
          sources: Array(result.used_entries).map { |entry| source(entry) },
          retrieved: Array(result.retrieved).each.with_index(1).map do |entry, rank|
            { rank: rank, document: entry.document&.filename, passage: entry.title }
          end,
          model: result.model,
          usage: result.usage,
          timings_ms: result.timings_ms,
          parse_error: result.parse_error
        }
      end

      # Unlike the web page, a citation whose PDF is missing is kept, with no
      # url, so the harness still sees what the model cited
      def source(entry)
        document = entry.document
        {
          document: document&.filename,
          passage: entry.title,
          url: (document_path(document) if document&.source_available?)
        }
      end

      def render_error(code, status)
        render json: { error: code }, status: status
      end
    end
  end
end
