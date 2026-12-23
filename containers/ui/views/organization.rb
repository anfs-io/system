# frozen_string_literal: true

require "uri"
require "yaml"
# Its models, at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/catalog_filters"
require_relative "list_page"
require_relative "row_action"

module Views
  # An organisation's pages (anfs-ky0g6): /<org> its Home, /<org>/<kind> its catalog's lists and
  # /<org>/<kind>/<name> one of them, read only but for a row's action (the kind's, as Admin offers
  # it). Every list is the shared list page (Views::ListPage, Anfs::CatalogFilters); every page has
  # the organisation in its crumbs. Spaces, Events and a plugin's pages (Items) are their own
  # components, given the organisation's rows and paths.
  module Org
    FRAME = "org-catalog"
    MUTED = "text-muted-foreground"
    H2 = "m-0 mb-2 text-base font-semibold"

    # A kind's list in an organisation: the header (the title, the count, Clear; Filters on a
    # phone), the filters beside the list (the words, the status, the kind's tags), the table. One
    # Turbo frame: a filter, a sort or a page reloads it and advances the address.
    class Catalog < Phlex::HTML
      register_element :turbo_frame

      # org: Anfs::Organizations::Organization; key: the kind; rows: its rows in the organisation
      # (Anfs::CatalogFilters.rows); query: the page's; note: a line under the header (a source it
      # could not read), or nil; path: the list's (a sub-space's: /lgat/technical/containers)
      def initialize(org:, key:, rows:, query: "", note: nil, path: nil) # rubocop:disable Metrics/ParameterLists
        @org = org
        @key = key
        @path = path || org.path(key)
        @rows = rows
        @query = query.to_s
        @note = note
      end

      def view_template
        section(id: "org-#{@key}", class: "panel") do
          turbo_frame(id: FRAME, target: "_top") do
            filters = Anfs::CatalogFilters.for(@key).parse(@query, @rows)
            sidebar = CatalogSidebar.new(filters:, path: @path, key: @key)
            label = Anfs::CatalogFilters.label(@key)
            render ListPage.new(filters:, sidebar:, title: label, noun: label.downcase, name: "org-catalog",
                                below: (-> { note } if @note)) do
              render CatalogTable.new(filters:, sidebar:, params: Rack::Utils.parse_query(@query), org: @org, key: @key,
                                      base: @path)
            end
          end
        end
      end

      private

      def note = p(class: "muted org-catalog-note m-0 mb-2 text-xs") { @note }
    end

    # A catalog list's filters: the search, the status, the tags (a category, a provider)
    class CatalogSidebar < FilterSidebar
      ID = "org-catalog-filters"

      def initialize(filters:, path:, key:)
        @key = key
        super(filters:, id: ID, path:, frame: FRAME)
      end

      private

      def hidden_fields
        not_fields
        order_fields
      end

      def sections
        noun = Anfs::CatalogFilters.label(@key).downcase
        search(value: filters.query, placeholder: "Search #{noun}…", label: "Search the #{noun} (name, what it says)")
        facet_list(filters.class["status"])
        return unless filters.class.key?("tag")

        facet_list(filters.class["tag"], find: "Find a #{filters.class["tag"].label.downcase}…", find_over: 8)
      end
    end

    # A catalog list as a table: the name (the row's link to its page) over its address, what it
    # says of itself, its tags, its status
    class CatalogTable < ListTable
      CELL = "px-3 py-1.5 align-middle max-sm:p-0"
      ROW = "relative border-b border-border hover:bg-muted/40 max-sm:flex max-sm:flex-wrap max-sm:items-center " \
            "max-sm:gap-x-2 max-sm:gap-y-0.5 max-sm:px-3 max-sm:py-2"
      VALUE = "rounded-sm hover:underline sm:relative sm:z-10"
      COLUMNS = [Column.new(key: "name", label: "Name", width: "w-64"),
                 Column.new(key: "description", label: "About"),
                 Column.new(key: "tags", label: "Tags", sort: false, width: "w-40"),
                 Column.new(key: "status", label: "Status", width: "w-28")].freeze

      # base: the list's path, its rows' pages under it
      def initialize(filters:, sidebar:, params:, org:, key:, base: nil) # rubocop:disable Metrics/ParameterLists
        @org = org
        @key = key
        @base = base || org.path(key)
        label = Anfs::CatalogFilters.label(key).downcase
        super(filters:, sidebar:, params:, columns: COLUMNS, name: "org-catalog", noun: label)
      end

      private

      def row(record)
        tr(class: "org-catalog-row #{ROW}", data: { address: record.address }) do
          td(class: "#{CELL} min-w-0 max-sm:order-1 max-sm:basis-full") { name(record) }
          td(class: "#{CELL} truncate text-xs #{MUTED} max-sm:order-3 max-sm:basis-full") do
            record.description.to_s.empty? ? span(class: "muted") { "–" } : plain(record.description)
          end
          td(class: "#{CELL} truncate text-xs max-sm:order-4") { tags(record) }
          td(class: "#{CELL} max-sm:order-2") do
            filter_link("status", record.status) { render Badge.new(record.status) }
          end
        end
      end

      def name(record)
        a(href: Anfs::Back.link("#{@base}/#{record.name}", back), data: { turbo_frame: "_top" },
          title: record.address,
          class: "block min-w-0 truncate font-medium hover:no-underline after:absolute after:inset-0") { record.name }
        span(class: "block truncate text-xs #{MUTED}") { record.address }
      end

      def tags(record)
        return span(class: "muted") { "–" } if record.tags.empty?

        record.tags.each_with_index do |tag, index|
          plain ", " if index.positive?
          filter_link("tag", tag)
        end
      end

      def filter_link(key, value, &block)
        return span(class: "muted") { "–" } if value.to_s.empty?
        return block ? yield : plain(value.to_s) unless @filters.class.key?(key)

        a(href: @filters.only(@path, key, value.to_s), data: @link, class: VALUE, title: "Only #{key} #{value}") do
          block ? yield : plain(value.to_s)
        end
      end

      # This list as it is, for a row's page's way back (Anfs::Back); nil for the plain list
      def back
        return @back if defined?(@back)

        pairs = @filters.pairs
        page = @params["page"].to_s
        pairs += [["page", page]] if page.match?(/\A\d+\z/) && page != "1"
        @back = pairs.empty? ? nil : "#{@path}?#{URI.encode_www_form(pairs)}"
      end
    end

    # The crumbs every organisation's page starts with: the organisation, then the trail
    module Trail
      def org_crumbs(org, *trail) = render(Crumbs.new(trail: [[org.name, org.path], *trail]))
    end

    # One row of a polled kind in an organisation (/<org>/containers/postgres): its name, status and
    # action (the kind's, as Admin offers it), what its status means, its columns, and a link to it
    # in Admin's list
    class Resource < Phlex::HTML
      include Trail

      # back: the list as it was (Anfs::Back); action: a Views::RowAction, or nil
      def initialize(org:, key:, row:, back:, action: nil)
        @org = org
        @key = key
        @row = row
        @back = back
        @action = action
        @kind = Anfs::KINDS.fetch(key)
      end

      def view_template
        section(id: "org-resource", class: "panel") do
          org_crumbs(@org, [@kind.label, @back], [@row.name, nil])
          header(class: "page-head flex flex-wrap items-center gap-3") do
            h1(class: "m-0 text-xl font-semibold [overflow-wrap:anywhere]") { @row.name }
            render Badge.new(@row.status)
            render @action if @action
          end
          code(class: "mt-1 block text-xs #{MUTED}") { @row.address }
          meaning
          facts
          p(class: "mt-4 text-sm") do
            a(href: "#{@kind.path}?#{URI.encode_www_form(q: @row.address)}") { "#{@kind.label} in Admin ›" }
          end
        end
      end

      private

      def meaning
        text = @kind.meanings[@row.status]
        p(class: "org-meaning mt-3 max-w-2xl text-sm") { text } if text
      end

      def facts
        dl(class: "org-facts mt-4 grid max-w-3xl grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-2 text-sm") do
          @kind.columns.each do |header, key|
            value = @row.record.public_send(key)
            value = value.join(", ") if value.is_a?(Array)
            next if value.to_s.empty?

            dt(class: MUTED) { header }
            dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]") { value.to_s }
          end
        end
      end
    end

    # One blueprint (/<org>/blueprints/static-site), read only: its contract (blueprint.yml: what
    # it makes, its categories, its inputs and outputs) and its implementations, a folder per
    # provider with its files; where it is
    class Blueprint < Phlex::HTML
      include Trail

      def initialize(org:, resource:, back:)
        @org = org
        @res = resource
        @back = back
      end

      def view_template
        section(id: "blueprint", class: "panel") do
          org_crumbs(@org, ["Blueprints", @back], [@res.name, nil])
          render ResourceHead.new(resource: @res)
          div(class: "mt-4 grid max-w-6xl gap-6 lg:grid-cols-[minmax(0,1fr)_22rem]") do
            div(class: "flex min-w-0 flex-col gap-6") do
              render Fields.new(title: "Inputs", fields: @res.map("inputs"), id: "blueprint-inputs",
                                none: "It takes no inputs.")
              render Fields.new(title: "Outputs", fields: @res.map("outputs"), id: "blueprint-outputs",
                                none: "It gives no outputs.")
            end
            aside(class: "min-w-0", aria_label: "Implementations") { implementations }
          end
        end
      end

      private

      def implementations
        h2(class: H2) { "Implementations" }
        p(class: "muted m-0 mb-2 text-xs") { "One folder per provider; a target's provider picks one." }
        return p(class: "muted text-sm") { "None yet: add a folder per provider." } if @res.implementations.empty?

        ul(class: "blueprint-implementations m-0 flex list-none flex-col gap-2 p-0") do
          @res.implementations.each do |provider, files|
            li(class: "rounded-md border border-border px-3 py-2") do
              strong(class: "text-sm") { provider }
              code(class: "block text-xs #{MUTED} [overflow-wrap:anywhere]") { files.join(", ") }
            end
          end
        end
      end
    end

    # One target (/<org>/targets/cloudflare), read only: where it makes things and how it is
    # reached; its credentials by name alone (references in its file, never shown)
    class Target < Phlex::HTML
      include Trail

      def initialize(org:, resource:, back:)
        @org = org
        @res = resource
        @back = back
      end

      def view_template
        section(id: "target", class: "panel") do
          org_crumbs(@org, ["Targets", @back], [@res.name, nil])
          render ResourceHead.new(resource: @res)
          dl(class: "org-facts mt-4 grid max-w-3xl grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-2 text-sm") do
            fact("Provider", @res.provider)
            fact("Account", @res.spec["account"])
            fact("Config", @res.map("config").keys.join(", "))
            fact("Inputs", @res.map("inputs").keys.join(", "))
            fact("Credentials", @res.map("credentials").keys.join(", "))
          end
          p(class: "muted mt-3 max-w-2xl text-xs") do
            "Credentials are references to the vault, named here only: their values never leave it."
          end
        end
      end

      private

      def fact(term, value)
        return if value.to_s.empty?

        dt(class: MUTED) { term }
        dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]") { value.to_s }
      end
    end

    # One resource of a kind the ui has no page of its own for (/<org>/people/rob: a kind of the
    # kinds register, read in place), read only: its heading, then what its manifest says, a line a
    # key (a mapping's keys only, a list's items or their count: never a nested value), and its implementations
    # (the folders beside its manifest) when it has any
    class CatalogResource < Phlex::HTML
      include Trail

      # Shown in its heading already
      SHOWN = %w[description categories].freeze

      def initialize(org:, resource:, back:)
        @org = org
        @res = resource
        @back = back
      end

      def view_template
        section(id: "catalog-resource", class: "panel") do
          org_crumbs(@org, [Anfs::CatalogFilters.label(@res.kind), @back], [@res.name, nil])
          render ResourceHead.new(resource: @res)
          dl(class: "org-facts mt-4 grid max-w-3xl grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-2 text-sm") do
            @res.spec.each { |key, value| fact(key.to_s, value) unless SHOWN.include?(key.to_s) }
            fact("Implementations", @res.implementations.map(&:first))
          end
        end
      end

      private

      def fact(term, value)
        text = summary(value)
        return if text.empty?

        dt(class: MUTED) { term }
        dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]") { text }
      end

      def summary(value)
        case value
        when Hash then value.keys.join(", ")
        when Array
          value.any? { it.is_a?(Hash) || it.is_a?(Array) } ? "#{value.size} entries" : value.join(", ")
        else value.to_s
        end
      end
    end

    # A catalog resource's heading: its name and status, what it says of itself, its categories,
    # where it is; why it is refused
    class ResourceHead < Phlex::HTML
      def initialize(resource:)
        @res = resource
      end

      def view_template
        header(class: "page-head block") do
          div(class: "flex flex-wrap items-center gap-3") do
            h1(class: "m-0 text-xl font-semibold") { @res.name }
            render Badge.new(@res.status, tone: @res.error ? :bad : :good)
            @res.categories.each { |category| span(class: "rounded-full bg-muted px-2 text-xs") { category } }
          end
          p(class: "m-0 mt-1 max-w-3xl text-sm") { @res.description } unless @res.description.empty?
          code(class: "mt-1 block text-xs #{MUTED} [overflow-wrap:anywhere]") do
            "#{@res.address} · #{@res.source} · #{SpacePage.home(@res.dir)}"
          end
        end
        return unless @res.error

        render RubyUI::Alert.new(variant: :destructive, class: "failure mt-3 max-w-3xl") do
          render(RubyUI::AlertDescription.new(class: "text-sm")) { @res.error }
        end
      end
    end

    # A contract's inputs or outputs as a table: the name, what it is, whether it must be given
    class Fields < Phlex::HTML
      def initialize(title:, fields:, id:, none:)
        @title = title
        @fields = fields
        @id = id
        @none = none
      end

      def view_template
        section(id: @id, class: "min-w-0", aria_label: @title) do
          h2(class: H2) { @title }
          next p(class: "muted text-sm") { @none } if @fields.empty?

          div(class: ListTable::BOX) do
            table(class: "w-full text-sm") do
              thead(class: "bg-muted/40") do
                tr { %w[Name Description Notes].each { |label| th(class: ListTable::PLAIN_HEAD) { label } } }
              end
              tbody { @fields.each { |name, spec| field(name, spec.is_a?(Hash) ? spec : {}) } }
            end
          end
        end
      end

      private

      def field(name, spec)
        tr(class: "border-t border-border") do
          td(class: "px-3 py-1.5 align-top") { code { name.to_s } }
          td(class: "px-3 py-1.5 align-top") { spec["description"].to_s }
          td(class: "px-3 py-1.5 align-top text-xs #{MUTED}") { notes(spec).join(", ") }
        end
      end

      def notes(spec)
        [("required" if spec["required"]), ("a path" if spec["path"]), ("secret" if spec["sensitive"]),
         ("default #{spec["default"]}" if spec.key?("default"))].compact
      end
    end
  end
end
