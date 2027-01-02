# frozen_string_literal: true

module Views
  # A store's records on the generic pages (beret, 1z8u88k7lm, T047; DsmUi::Records): its kinds
  # (/records), a kind's list (/records/<kind>: a list page of the ui's parts, its columns and
  # facets from its schema) and a record's page (/records/<kind>/<id>: its front matter, its body,
  # its links). A plugin's claim of the schema (record_view, record_list) is drawn in their place.
  module Records
    FRAME = "records-page"
    LINK = { turbo_frame: FRAME, turbo_action: "advance" }.freeze
    CELL = "px-3 py-1.5 align-top max-sm:border-0 max-sm:p-0"

    # The links every view builds: at the request's place (DsmUi.at)
    module Paths
      include Views::Docs::Parts

      def records_href(kind = nil, id = nil) = DsmUi.at(paths, ["/records", kind, id].compact.join("/"))

      def crumbs(*trail) = render(Views::Crumbs.new(trail: [["Work", nil], ["Records", records_href], *trail]))
    end

    # The store's kinds, its types' kinds first, each at its list
    class Index < Phlex::HTML
      include Paths

      def initialize(result:, project:)
        @result = result
        @project = project
      end

      def view_template
        crumbs
        return failure(@result) unless @result&.ok?

        section(class: "records-index") do
          h1(class: "m-0 text-xl font-semibold") { "Records" }
          p(class: "m-0 mt-1 text-sm text-muted-foreground") do
            "Every kind of #{@project.label}'s store, from its schemas."
          end
          @result.rows.group_by(&:type).each { |type, kinds| group(type, kinds) }
        end
      end

      private

      def group(type, kinds)
        h2(class: "mt-6 mb-2 text-sm font-medium text-muted-foreground") do
          a(href: records_href(type)) { DsmUi::RecordLists.title(type) }
        end
        ul(class: "records-kinds m-0 grid list-none gap-2 p-0 sm:grid-cols-2 lg:grid-cols-3") do
          kinds.each do |kind|
            li(class: "records-kind rounded-lg border border-border bg-background px-3 py-2 shadow-xs") do
              a(href: records_href(kind.name), class: "font-medium") { kind.label }
              div(class: "text-xs text-muted-foreground") do
                code(class: "font-mono") { kind.addresses.first }
                plain " #{kind.name}" if kind.filter
              end
            end
          end
        end
      end
    end

    class Sidebar < Views::FilterSidebar
      ID = "record-filters"

      def initialize(filters:, path:) = super(filters:, id: ID, path:, frame: FRAME)

      private

      def hidden_fields
        not_fields
        order_fields
      end

      def sections
        search(value: @filters.query, placeholder: "Search…", label: "Search the records")
        @filters.class.facets.each do |facet|
          next unless @filters.known(facet).any? && DsmUi::RecordLists.valued?(@filters, facet)

          facet_list(facet, find: "Find a #{facet.label.downcase}…", find_over: 8)
        end
      end
    end

    class Table < Views::ListTable
      include Paths

      def initialize(kind:, filters:, sidebar:, params: {})
        @kind = kind
        keys = DsmUi::RecordLists.given(filters.class.columns, filters.shown)
        columns = keys.map do |key|
          label = key == "id" ? "Id" : DsmUi::RecordLists.title(key)
          Column.new(key:, label:, width: width(key), main: key == main(keys))
        end
        super(filters:, sidebar:, columns:, params:, name: "records", noun: @kind.name.pluralize)
      end

      private

      # The title's column takes the free width; the id's a fixed one
      def main(keys) = (%w[title name] & keys).first || keys[1]
      def width(key) = key == "id" ? "w-32" : nil

      def records = @filters.sort.apply(@filters.shown)

      def row(record)
        href = records_href(@kind.name, record.id)
        tr(class: "records-row relative border-b border-border text-sm hover:bg-accent max-sm:flex max-sm:flex-wrap " \
                  "max-sm:gap-x-3 max-sm:px-3 max-sm:py-2",
           data: { keys_row: "", href:, id: record.id }) do
          td(class: "#{CELL} font-mono text-xs") { a(href:, class: "after:absolute after:inset-0") { record.id } }
          columns.drop(1).each do |column|
            td(class: "#{CELL} #{"truncate" if column.main}".strip) { plain DsmUi::RecordLists.display(record, column.key) }
          end
        end
      end
    end

    # A kind's list: its frame (the sidebar's form and the pager reload it), the list beside its
    # filters
    class Page < Phlex::HTML
      include Paths

      register_element :turbo_frame

      def initialize(kind:, result:, filters:, params: {})
        @kind = kind
        @result = result
        @filters = filters
        @params = params
      end

      def view_template
        crumbs([@kind.label, nil])
        return failure(@result) unless @result&.ok?

        sidebar = Sidebar.new(filters: @filters, path: records_href(@kind.name))
        section(id: "records", data: { schema: @kind.addresses.first }) do
          turbo_frame(id: FRAME, target: "_top") do
            render(Views::ListPage.new(filters: @filters, sidebar:, noun: @kind.name.pluralize, name: "records",
                                       title: @kind.label)) do
              render Table.new(kind: @kind, filters: @filters, sidebar:, params: @params)
            end
          end
        end
      end
    end

    # A record's page: its kind, id and title, its body, and its front matter beside it (each
    # field its schema has that the record gives), its links (its associations' ids, each at its
    # own page)
    class Show < Phlex::HTML
      include Paths

      # Its keys the heading shows: not again in the front matter
      SHOWN = %w[type id title].freeze

      def initialize(kind:, result:, id:, body: nil)
        @kind = kind
        @result = result
        @id = id
        @body = body
      end

      def view_template
        crumbs([@kind.label, records_href(@kind.name)], [@id, nil])
        return failure(@result) unless @result&.ok?

        @record = @result.rows
        data = { schema: @kind.addresses.first, keys_back: records_href(@kind.name) }
        article(class: "records-record", data:) do
          heading
          div(class: "mt-4 grid gap-6 lg:grid-cols-[minmax(0,1fr)_22rem]") do
            div(class: "records-body min-w-0 max-w-3xl") { body }
            aside(class: "records-front-matter min-w-0", aria_label: "Front matter") do
              front_matter
              links
            end
          end
        end
      end

      private

      def heading
        header do
          p(class: "m-0 flex flex-wrap items-center gap-x-2 text-sm text-muted-foreground") do
            span(class: "font-medium text-foreground") { @record["kind"].to_s }
            state = @record["state"] || @record["status"]
            status(state.to_s) if state
            code(class: "font-mono text-xs") { @record.id }
          end
          h1(class: "m-0 mt-1 text-xl font-semibold leading-snug text-balance") { title }
        end
      end

      def title = (@record["title"] || @record["name"] || @record.id).to_s

      def body
        text = @body.to_s.sub(/\A\s*# [^\n]*\n/, "")
        return p(class: "muted text-sm") { "No body." } if text.strip.empty?

        render Views::Markdown.new(text)
      end

      def front_matter
        h2(class: "m-0 mb-2 text-sm font-medium text-muted-foreground") { "Front matter" }
        dl(class: "records-fields m-0 grid grid-cols-[max-content_1fr] gap-x-4 gap-y-2 text-sm") do
          @kind.fields.each do |field|
            next if SHOWN.include?(field.name) || linked.include?(field.name)

            value = DsmUi::RecordLists.display(@record, field.name)
            fact(field.name) { plain value } unless value.empty?
          end
        end
      end

      # Its associations whose field it holds: [label, field, ids, the target's type]
      def associations
        @associations ||= @record.class.reflect_on_all_associations.filter_map do |reflection|
          next unless reflection.owner_field? && !reflection.external?

          ids = Array(@record[reflection.field.to_s]).compact
          [reflection.name.to_s, reflection.field.to_s, ids, reflection.klass.kind.type] unless ids.empty?
        end
      end

      def linked = associations.map { it[1] }

      def links
        return if associations.empty?

        h2(class: "m-0 mt-6 mb-2 text-sm font-medium text-muted-foreground") { "Links" }
        dl(class: "records-links m-0 grid grid-cols-[max-content_1fr] gap-x-4 gap-y-2 text-sm") do
          associations.each do |label, field, ids, type|
            fact(DsmUi::RecordLists.title(label)) do
              ids.each_with_index do |id, index|
                plain ", " unless index.zero?
                a(href: records_href(type, id), class: "font-mono text-xs", data: { field: }) { id }
              end
            end
          end
        end
      end

      def fact(term, &)
        dt(class: "text-muted-foreground") { term }
        dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]", &)
      end
    end
  end
end
