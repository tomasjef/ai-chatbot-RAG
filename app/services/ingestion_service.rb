# Reads a PDF, splits it into passages, embeds them and saves the document with its passages.
# Everything is saved in one transaction, so a failed upload leaves nothing half-indexed.
class IngestionService
  def self.call(assistant, file_path, source_name:)
    new.call(assistant, file_path, source_name: source_name)
  end

  def call(assistant, file_path, source_name:)
    chunks = ChunkingService.call(PdfTextService.call(file_path))
    embeddings = EmbeddingService.batch(chunks)

    ApplicationRecord.transaction do
      document = assistant.documents.create!(filename: source_name)
      document.create_stored_file!(data: File.binread(file_path))

      chunks.zip(embeddings).each.with_index(1) do |(chunk, embedding), index|
        assistant.knowledge_entries.create!(
          document: document,
          title: "#{source_name} (part #{index})",
          content: chunk,
          category: "document",
          embedding: embedding
        )
      end
    end

    chunks.size
  end
end
