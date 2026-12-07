class DocumentsController < ApplicationController
  before_action :authenticate_demo_access

  def show
    document = Document.find(params[:id])
    return head :not_found unless document.stored_file

    send_data document.stored_file.data, filename: document.filename, type: "application/pdf", disposition: "inline"
  end
end
