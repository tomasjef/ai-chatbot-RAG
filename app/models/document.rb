class Document < ApplicationRecord
  belongs_to :assistant
  has_many :knowledge_entries, dependent: :destroy
  # The PDF itself, kept in the database because Heroku's disk is wiped on every restart
  has_one :stored_file, class_name: "DocumentFile", dependent: :delete
end
