class AnswerService
  DEFAULT_MODEL = "gpt-4.1-mini"

  def self.call(assistant, question, entries, conversation_history = [])
    new.call(assistant, question, entries, conversation_history)
  end

  def call(assistant, question, entries, conversation_history = [])
    entries = document_entries(entries)
    return missing_information_response if entries.empty?

    response = client.chat(parameters: chat_parameters(assistant, question, entries, conversation_history))

    raw    = response.dig("choices", 0, "message", "content")
    parsed = JSON.parse(raw)

    { answer: parsed["answer"], used_entries: used_entries(parsed["sources"], entries), parse_error: false, **call_details(response) }
  rescue JSON::ParserError
    { answer: raw, used_entries: [], parse_error: true, **call_details(response) }
  end

  private

  def chat_parameters(assistant, question, entries, conversation_history)
    parameters = {
      model: model,
      response_format: { type: "json_object" },
      messages: [
        { role: "system", content: system_prompt(assistant) },
        { role: "user",   content: user_prompt(question, entries, conversation_history) }
      ]
    }
    # Only for reasoning models; older models reject the parameter
    parameters[:reasoning_effort] = reasoning_effort if reasoning_effort
    # Reasoning models accept only the default temperature once they reason
    parameters[:temperature] = 0.2 if reasoning_effort.nil? || reasoning_effort == "none"
    parameters
  end

  # Overridable so another model can be evaluated without a code change. Unset in production.
  def model
    ENV["ANSWER_MODEL"].presence || DEFAULT_MODEL
  end

  def reasoning_effort
    ENV["ANSWER_REASONING_EFFORT"].presence
  end

  def document_entries(entries)
    Array(entries).select { |entry| entry.document&.pdf&.attached? }
  end

  def missing_information_response
    {
      answer: "I don't have that information in the uploaded documents. Please contact Halo support for help.",
      used_entries: [],
      parse_error: false,
      # No model call is made, so nothing is billed
      model: nil,
      usage: { input_tokens: 0, output_tokens: 0 }
    }
  end

  # The dated snapshot that actually answered, and the tokens it billed.
  # Chat Completions calls them prompt and completion tokens.
  def call_details(response)
    usage = response["usage"] || {}
    {
      model: response["model"] || model,
      usage: { input_tokens: usage["prompt_tokens"], output_tokens: usage["completion_tokens"] }
    }
  end

  def used_entries(source_numbers, entries)
    Array(source_numbers).filter_map do |source_number|
      index = source_number.to_i - 1
      entries[index] if index.between?(0, entries.length - 1)
    end.uniq
  end

  def system_prompt(assistant)
    <<~ENGINE
      #{assistant.system_prompt}

      Respond with a JSON object containing exactly two keys:
      - "answer": your reply to the customer, as a string.
      - "sources": an array of the source numbers you actually used to write the
        answer (for example [1, 3]). If you used none, return an empty array [].
    ENGINE
  end

  def user_prompt(question, entries, conversation_history)
    numbered = entries.each_with_index.map do |e, i|
      "Source #{i + 1}: #{e.title}\n#{e.content}"
    end.join("\n\n")

    <<~PROMPT
      Context:
      #{numbered}

      Recent conversation:
      #{conversation_history_text(conversation_history)}

      Current question: #{question}

      Use the recent conversation only to understand follow-up references. Use the
      provided sources for factual claims.
    PROMPT
  end

  def conversation_history_text(conversation_history)
    Array(conversation_history).last(8).map do |message|
      role = message["role"] || message[:role]
      content = message["content"] || message[:content]
      "#{role}: #{content}"
    end.join("\n").presence || "None"
  end

  def client
    @client ||= OpenAI::Client.new
  end
end
