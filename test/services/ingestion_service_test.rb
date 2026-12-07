require "test_helper"
require "tempfile"

class IngestionServiceTest < ActiveSupport::TestCase
  test "saves the document, its PDF and its passages" do
    assistant = assistants(:one)
    embedding = vector
    pdf = Tempfile.new([ "source", ".pdf" ])
    pdf.binmode
    pdf.write("%PDF-1.4\n")
    pdf.rewind

    batches = []

    with_singleton_method(PdfTextService, :call, ->(_path) { "PDF text" }) do
      with_singleton_method(ChunkingService, :call, ->(_text) { [ "First chunk", "Second chunk" ] }) do
        with_singleton_method(EmbeddingService, :batch, ->(chunks) { batches << chunks; chunks.map { embedding } }) do
          assert_equal 2, IngestionService.call(assistant, pdf.path, source_name: "source.pdf")
        end
      end
    end

    assert_equal [ [ "First chunk", "Second chunk" ] ], batches, "all passages embedded in one request"
    document = assistant.documents.find_by!(filename: "source.pdf")
    assert_equal "%PDF-1.4\n", document.stored_file.data, "a lasting copy of the PDF is kept in the database"
    assert_equal [ "source.pdf (part 1)", "source.pdf (part 2)" ],
      document.knowledge_entries.order(:title).pluck(:title)
  ensure
    pdf&.close
    pdf&.unlink
  end

  test "loading a PDF again replaces its file and passages but keeps the document and its id" do
    assistant = assistants(:one)
    assert_equal 3, load_pdf(assistant, "%PDF-1.4 old\n", [ "Old one", "Old two", "Old three" ])
    original_id = assistant.documents.find_by!(filename: "source.pdf").id

    assert_equal 1, load_pdf(assistant, "%PDF-1.4 new\n", [ "New one" ])

    documents = assistant.documents.where(filename: "source.pdf")
    assert_equal [ original_id ], documents.pluck(:id)
    assert_equal "%PDF-1.4 new\n", documents.first.stored_file.data
    assert_equal [ "New one" ], documents.first.knowledge_entries.pluck(:content)
  end

  private

  # Loads a PDF with the given bytes, as if it split into the given passages; returns the passage count
  def load_pdf(assistant, bytes, passages)
    pdf = Tempfile.new([ "source", ".pdf" ])
    pdf.binmode
    pdf.write(bytes)
    pdf.rewind
    embedding = vector

    with_singleton_method(PdfTextService, :call, ->(_path) { "PDF text" }) do
      with_singleton_method(ChunkingService, :call, ->(_text) { passages }) do
        with_singleton_method(EmbeddingService, :batch, ->(chunks) { chunks.map { embedding } }) do
          IngestionService.call(assistant, pdf.path, source_name: "source.pdf")
        end
      end
    end
  ensure
    pdf&.close
    pdf&.unlink
  end

  def vector
    Array.new(1_536, 0.0)
  end

  def with_singleton_method(object, method_name, replacement)
    original = object.method(method_name)
    object.define_singleton_method(method_name, replacement)
    yield
  ensure
    object.define_singleton_method(method_name, original)
  end
end
