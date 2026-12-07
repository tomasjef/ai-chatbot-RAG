require "test_helper"

class RetrievalServiceTest < ActiveSupport::TestCase
  test "returns the passages nearest to the question, closest first" do
    near = knowledge_entries(:one)
    near.update!(document: documents(:one), embedding: vector(1.0, 0.0), title: "Near")
    far = near.dup
    far.update!(embedding: vector(0.0, 1.0), title: "Far")

    query = vector(1.0, 0.1)
    with_singleton_method(EmbeddingService, :call, ->(_question) { query }) do
      assert_equal [ near, far ], RetrievalService.call(assistants(:one), "Question", limit: 5)
      assert_equal [ near ], RetrievalService.call(assistants(:one), "Question", limit: 1)
    end
  end

  private

  def vector(first, second)
    Array.new(1_536, 0.0).tap { |values| values[0], values[1] = first, second }
  end

  def with_singleton_method(object, method_name, replacement)
    original = object.method(method_name)
    object.define_singleton_method(method_name, replacement)
    yield
  ensure
    object.define_singleton_method(method_name, original)
  end
end
