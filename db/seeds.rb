source_paths = Dir[Rails.root.join("db/source_pdfs/halo/*.pdf")].sort
raise "Missing source PDFs in db/source_pdfs/halo" if source_paths.empty?

halo = Assistant.find_or_initialize_by(name: Assistant::ACTIVE_NAME)
halo.system_prompt = Assistant::DEFAULT_SYSTEM_PROMPT
halo.save!
puts "Saved assistant #{halo.name} with the current system prompt"

source_paths.each do |source_path|
  filename = File.basename(source_path)
  existing = halo.documents.find_by(filename: filename)

  # Unchanged PDFs are skipped, so seeding again costs nothing; a changed one is loaded afresh
  if existing&.stored_file&.data == File.binread(source_path)
    puts "Unchanged #{filename}"
    next
  end

  # One transaction, so a failed reload keeps the old version instead of leaving nothing
  count = ApplicationRecord.transaction do
    existing&.destroy!
    IngestionService.call(halo, source_path, source_name: filename)
  end
  puts "#{existing ? "Reloaded" : "Loaded"} #{filename}: #{count} passages"
end
