# Active Storage is no longer used: PDFs live in document_files. Its tables only point at files
# on Heroku's disk, which is wiped on every restart. knowledge_entries.category was always "document".
class DropUnusedTablesAndColumns < ActiveRecord::Migration[8.1]
  def up
    drop_table :active_storage_variant_records
    drop_table :active_storage_attachments
    drop_table :active_storage_blobs
    remove_column :knowledge_entries, :category
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
