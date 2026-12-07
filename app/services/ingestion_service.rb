# Reads a PDF, splits it into passages, embeds them and saves them under the document with
# that filename. Loading a PDF again replaces its file and passages but keeps the document,
# so links to it (/documents/:id) keep working, including ones in chats saved in a browser.
# Everything is saved in one transaction, so a failed load leaves the old version in place.
class IngestionService
  def self.call(assistant, file_path, source_name:)
    new.call(assistant, file_path, source_name: source_name)
  end

  def call(assistant, file_path, source_name:)
    chunks = ChunkingService.call(PdfTextService.call(file_path))
    embeddings = EmbeddingService.batch(chunks)

    ApplicationRecord.transaction do
      document = assistant.documents.find_or_create_by!(filename: source_name)
      document.knowledge_entries.delete_all
      document.stored_file&.delete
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
