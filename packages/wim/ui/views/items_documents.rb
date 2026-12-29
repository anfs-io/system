# frozen_string_literal: true

module Views
  module Items
    # An item's or a unit's documents (wim show's documents: its typed attachments, the documents
    # that name it, a unit's items' and a unit's own), as a section of its page: type, title and
    # what it concluded, and how it relates. Each opens on dsm's plugin's page of it (/docs/<path>,
    # in its store's place: WimUi.doc_href), as a document is dsm's (anfs-rp3dk).
    class Documents < Phlex::HTML
      include Parts

      STATUS_TONES = { "proposed" => "warn", "draft" => "warn", "superseded" => "mute", "deprecated" => "mute",
                       "rejected" => "mute" }.freeze

      def initialize(record:)
        @docs = WimUi.documents(record)
      end

      def view_template
        return if @docs.empty?

        section(class: "items-section docs-section") do
          h2(class: "items-section-title") { "Documents" }
          ul(class: "m-0 list-none space-y-2 p-0") { @docs.each { entry(it) } }
        end
      end

      private

      def entry(doc)
        li(class: "docs-entry text-sm", data: { type: doc.type, relation: doc.relation }) do
          div(class: "flex flex-wrap items-baseline gap-x-2") do
            span(class: "text-xs font-medium text-muted-foreground") { doc.type.to_s }
            a(href: WimUi.doc_href(paths, doc.path), class: "font-medium") { doc.title || doc.path }
            badge(doc.status, STATUS_TONES.fetch(doc.status, "mute")) if doc.status
            span(class: "text-xs text-muted-foreground tabular-nums") { WimUi.day(doc.created_at) } if doc.created_at
            note(doc)
          end
          div(class: "text-xs text-muted-foreground") { doc.description } if doc.description
        end
      end

      # How it relates, when it is not simply this one's attachment
      def note(doc)
        return if doc.relation == "attached"

        text = WimUi::RELATIONS.fetch(doc.relation, doc.relation.to_s)
        text = "#{text} (#{doc.attached_to})" if doc.relation == "item" && doc.attached_to
        span(class: "text-xs text-muted-foreground") { text }
      end
    end
  end
end
