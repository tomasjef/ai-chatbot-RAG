module ApplicationHelper
  # The cited passages as { title:, url: }, for the page and for the chat history kept in the browser
  def source_payload(entries)
    entries.map { |entry| { title: entry.title, url: document_path(entry.document) } }
  end

  def source_button(source)
    content = safe_join([ document_icon, tag.span(source[:title], class: "source-button__label") ])
    link_to(content, source[:url], class: "source-button", target: "_blank", rel: "noopener",
      aria: { label: "Open source document: #{source[:title]}" })
  end

  private

  def document_icon
    tag.svg(
      tag.path(d: "M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z") +
        tag.path(d: "M14 2v6h6") +
        tag.path(d: "M8 13h8") +
        tag.path(d: "M8 17h6"),
      class: "source-button__icon",
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      stroke_width: 2,
      stroke_linecap: "round",
      stroke_linejoin: "round",
      aria: { hidden: true }
    )
  end
end
