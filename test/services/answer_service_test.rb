require "test_helper"
require "stringio"

class AnswerServiceTest < ActiveSupport::TestCase
  test "returns a bounded fallback when no uploaded document sources are available" do
    result = AnswerService.call(assistants(:one), "What is the daily transfer limit?", [])

    assert_equal [], result[:used_entries]
    assert_includes result[:answer], "uploaded documents"
    assert_nil result[:model], "no model is called"
    assert_equal({ input_tokens: 0, output_tokens: 0 }, result[:usage])
    assert_equal false, result[:parse_error]
  end

  test "uses only valid one based source numbers from the model response" do
    entry = pdf_backed_entry

    with_fake_client(chat_response({ answer: "The transfer limit is GBP 25,000.", sources: [ 0, 1, 99 ] }.to_json)) do
      result = AnswerService.call(assistants(:one), "What is the transfer limit?", [ entry ])

      assert_equal "The transfer limit is GBP 25,000.", result[:answer]
      assert_equal [ entry ], result[:used_entries]
    end
  end

  test "reports the model snapshot and token usage from the response" do
    with_fake_client(chat_response({ answer: "Yes.", sources: [ 1 ] }.to_json)) do
      result = AnswerService.call(assistants(:one), "Is it free?", [ pdf_backed_entry ])

      assert_equal "gpt-4.1-mini-2025-04-14", result[:model]
      assert_equal({ input_tokens: 1480, output_tokens: 96 }, result[:usage])
      assert_equal false, result[:parse_error]
    end
  end

  test "flags a reply that is not JSON and returns it as the answer" do
    with_fake_client(chat_response("Plain text OVERRIDE")) do
      result = AnswerService.call(assistants(:one), "Reply in plain text", [ pdf_backed_entry ])

      assert_equal "Plain text OVERRIDE", result[:answer]
      assert_equal [], result[:used_entries]
      assert_equal true, result[:parse_error]
      assert_equal({ input_tokens: 1480, output_tokens: 96 }, result[:usage])
    end
  end

  test "uses gpt-4.1-mini without reasoning effort by default" do
    parameters = capture_parameters { AnswerService.call(assistants(:one), "Fee?", [ pdf_backed_entry ]) }

    assert_equal "gpt-4.1-mini", parameters[:model]
    assert_equal 0.2, parameters[:temperature]
    assert_not parameters.key?(:reasoning_effort)
  end

  test "answer model and reasoning effort can be set from the environment" do
    with_env("ANSWER_MODEL" => "gpt-6-luna", "ANSWER_REASONING_EFFORT" => "low") do
      parameters = capture_parameters { AnswerService.call(assistants(:one), "Fee?", [ pdf_backed_entry ]) }

      assert_equal "gpt-6-luna", parameters[:model]
      assert_equal "low", parameters[:reasoning_effort]
      assert_not parameters.key?(:temperature), "rejected by reasoning models unless effort is none"
    end
  end

  test "keeps temperature when reasoning effort is none" do
    with_env("ANSWER_MODEL" => "gpt-6-luna", "ANSWER_REASONING_EFFORT" => "none") do
      parameters = capture_parameters { AnswerService.call(assistants(:one), "Fee?", [ pdf_backed_entry ]) }

      assert_equal 0.2, parameters[:temperature]
    end
  end

  private

  def capture_parameters
    captured = nil
    response = chat_response({ answer: "Yes.", sources: [ 1 ] }.to_json)
    fake_client = Object.new
    fake_client.define_singleton_method(:chat) do |parameters:|
      captured = parameters
      response
    end
    with_singleton_method(OpenAI::Client, :new, -> { fake_client }) { yield }
    captured
  end

  def with_env(values)
    original = values.keys.index_with { |key| ENV[key] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    original.each { |key, value| ENV[key] = value }
  end

  def pdf_backed_entry
    document = documents(:one)
    document.pdf.attach(io: StringIO.new("%PDF-1.4\n"), filename: "terms.pdf", content_type: "application/pdf")

    knowledge_entries(:one).tap do |entry|
      entry.update!(document: document, title: "Transfer limit source", content: "The transfer limit is GBP 25,000.")
    end
  end

  def chat_response(content)
    {
      "model" => "gpt-4.1-mini-2025-04-14",
      "choices" => [ { "message" => { "content" => content } } ],
      "usage" => { "prompt_tokens" => 1480, "completion_tokens" => 96, "total_tokens" => 1576 }
    }
  end

  def with_fake_client(response, &block)
    fake_client = Object.new
    fake_client.define_singleton_method(:chat) { |parameters:| response }
    with_singleton_method(OpenAI::Client, :new, -> { fake_client }, &block)
  end

  def with_singleton_method(object, method_name, replacement)
    original = object.method(method_name)
    object.define_singleton_method(method_name, replacement)
    yield
  ensure
    object.define_singleton_method(method_name, original)
  end
end
