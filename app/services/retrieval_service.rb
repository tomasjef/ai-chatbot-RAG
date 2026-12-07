# Finds the passages closest in meaning to the question.
class RetrievalService
  def self.call(assistant, question, limit: 5)
    query_embedding = EmbeddingService.call(question)

    assistant.knowledge_entries
      .includes(:document)
      .nearest_neighbors(:embedding, query_embedding, distance: "cosine")
      .first(limit)
  end
end
