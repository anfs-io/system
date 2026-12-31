# frozen_string_literal: true

require "uri"
require "yaml"
# Its model is Anfs::SpaceFilters, at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/space_filters"
# Its page, sidebar and table are the shared ones; a space's skill is a skill's page
require_relative "skills"
# A space's page: Views::SpacePage and its parts
require_relative "space_page"

module Views
  # Spaces (anfs-iaonu): wsm's spaces (`wsm list`, the kind's rows, with the coordinator's lease)
  # as the shared list page (Views::ListPage): the header (the title, the count, Clear; Filters on
  # a phone), the filters beside the list (Anfs::SpaceFilters: the words, the status, the source,
  # what the note says, the coordinator), each pane scrolling on its own, the filters folding away.
  # An organisation's list has no source (anfs-ucuop: the path says it, so no facet, column or param
  # does); Admin's links a row's source to that organisation's list (/<org>/spaces) when the ui has it.
  # A row opens the space's page (its path in its organisation, /admin/spaces/<space> in Admin:
  # Views::SpacePage); its action (Install,
  # Remove) is the kind's (Views::RowAction). The header, the sidebar and the table are one Turbo
  # frame; the page updates refresh the page (a morph) when wsm's list or a command run from
  # here changes.
  class Spaces < Phlex::HTML
    register_element :turbo_frame

    PATH = "#{Anfs::ADMIN}/spaces".freeze
    FRAME = "spaces-page"
    KIND = Anfs::SpaceFilters::KIND

    # snapshot: the store's (nil until the list is first read); jobs: the latest job per subject,
    # nil for a viewer who may not act; query: the page's query string
    # path: the list's (Admin's, or an organisation's: /<org>/spaces, its rows only); org: the
    # organisation whose list it is (nil: Admin's, every organisation's); add: its Add a space's
    # page (an organisation's list: Views::Org::AddSpaces), linked in the header when it offers one
    def initialize(snapshot:, jobs: nil, query: "", path: PATH, org: nil, add: nil) # rubocop:disable Metrics/ParameterLists
      @snapshot = snapshot
      @add = add
      @jobs = jobs
      @query = query.to_s
      @path = path
      @org = org
    end

    # The model: an organisation's has no source (its path says it)
    def self.filters(org) = org ? Anfs::SpaceFilters.except("source") : Anfs::SpaceFilters

    def view_template
      section(id: "spaces", class: "panel") do
        turbo_frame(id: FRAME, target: "_top") do
          next loading if @snapshot.nil?
          next failure(@snapshot.result) unless @snapshot.result.ok?

          filters = self.class.filters(@org).parse(@query, @snapshot.result.rows)
          sidebar = SpaceSidebar.new(filters:, path: @path)
          render ListPage.new(filters:, sidebar:, title: "Spaces", noun: "spaces", name: "spaces", summary: add_link) do
            render SpaceTable.new(filters:, sidebar:, params: Rack::Utils.parse_query(@query), jobs: @jobs)
          end
        end
      end
    end

    private

    def head = header(class: "page-head spaces-head") { h1 { "Spaces" } }

    # Add a space, where it offers one not installed here
    def add_link
      offered = @snapshot.result.rows.count { it.dir.nil? && it.state == "not installed" }
      Org::AddLink.new(href: @add, count: offered) if @add && offered.positive?
    end

    def loading
      head
      render Loading.new(lines: 6, height: "h-4")
    end

    def failure(result)
      head
      render SkillFailure.new(result:, command: KIND.command)
    end
  end

  # Spaces' filters, beside the list: the search, then a facet each (the model's: an
  # organisation's has no source)
  class SpaceSidebar < FilterSidebar
    ID = "space-filters"

    def initialize(filters:, path: Spaces::PATH) = super(filters:, id: ID, path:, frame: Spaces::FRAME)

    private

    def hidden_fields
      not_fields
      order_fields
    end

    def sections
      search(value: filters.query, placeholder: "Search spaces…", label: "Search the spaces (id, directory, note)")
      model = filters.class
      facet_list(model["status"])
      facet_list(model["source"], find: "Find a source…", find_over: 8) if model.key?("source")
      facet_list(model["note"])
      facet_list(model["coordinator"])
    end
  end

  # The spaces as a table: the id (the row's link to its page) over its directory, the source
  # (Admin's: its organisation's list), the coordinator, the note, the status; the action when the
  # viewer may act. Status and Note
  # have the kind's help (what each value means and what to do).
  class SpaceTable < ListTable
    CELL = "px-3 py-1.5 align-middle max-sm:p-0"
    ROW = "relative border-b border-border hover:bg-muted/40 max-sm:flex max-sm:flex-wrap max-sm:items-center " \
          "max-sm:gap-x-2 max-sm:gap-y-0.5 max-sm:px-3 max-sm:py-2"
    VALUE = "rounded-sm hover:underline sm:relative sm:z-10"
    COLUMNS = [Column.new(key: "space", label: "Space"),
               Column.new(key: "source", label: "Source", width: "w-28"),
               Column.new(key: "coordinator", label: "Coordinator", width: "w-56"),
               Column.new(key: "note", label: "Note", width: "w-52"),
               Column.new(key: "status", label: "Status", width: "w-32")].freeze
    ACTION = Column.new(key: "action", label: "", sort: false, width: "w-28")
    HELP = { "status" => "Status", "note" => "Note" }.freeze

    def self.help_id(header) = "help-spaces-#{header.downcase}"

    # jobs: the latest job per subject (the action column), nil for a viewer who may not act
    def initialize(filters:, sidebar:, params:, jobs: nil)
      @jobs = jobs
      @source = filters.class.key?("source")
      columns = @source ? COLUMNS : COLUMNS.reject { it.key == "source" }
      super(filters:, sidebar:, params:, columns: @jobs ? [*columns, ACTION] : columns, name: "spaces",
            noun: "spaces")
    end

    private

    def kind = Spaces::KIND

    # The headers, Status's and Note's with their help
    def headers
      columns.each do |column|
        next th(class: "#{PLAIN_HEAD} #{column.width}".strip) { column.label } unless column.sort

        help = (self.class.help_id(HELP[column.key]) if HELP.key?(column.key))
        render SortHead.new(sort: @filters.sort, key: column.key, href: @filters.sorted(@path, column.key),
                            link: @link, help:, class: "px-3 text-xs #{column.width}".strip)
      end
    end

    # The help popovers, outside the table
    def after(_pager)
      render Help.new(id: self.class.help_id("Status"), title: "Spaces: Status", terms: kind.meanings, badges: true)
      kind.help.each do |header, terms|
        render Help.new(id: self.class.help_id(header), title: "Spaces: #{header}", terms:)
      end
    end

    def row(space)
      status = Anfs::SpaceFilters.status(space)
      tr(class: "space-row #{ROW}", data: { space: space.space }) do
        td(class: "#{CELL} min-w-0 max-sm:order-1 max-sm:basis-full") { name(space) }
        td(class: "#{CELL} truncate text-xs max-sm:order-3") { source(space) } if @source
        td(class: "#{CELL} truncate text-xs max-sm:order-4") { coordinator(space) }
        td(class: "#{CELL} text-xs max-sm:order-5 max-sm:basis-full") { note(space) }
        td(class: "#{CELL} max-sm:order-2") { filter_link("status", status) { render Badge.new(status) } }
        td(class: "#{CELL} text-right max-sm:order-6 max-sm:ml-auto") { action(space) } if @jobs
      end
    end

    # The id, the row's link to the space's page (the whole row), its directory under it; why the
    # last attempt on it failed
    def name(space)
      href = context[:app]&.space_path(space.space, back:) || "#{@path}/#{space.space}"
      a(href:, data: { turbo_frame: "_top" }, title: space.space,
        class: "block min-w-0 truncate font-medium hover:no-underline after:absolute after:inset-0") { space.space }
      dir = space.dir.to_s
      span(class: "block truncate text-xs text-muted-foreground") { SpacePage.home(dir) } unless dir.empty?
      render RowAction::Reason.new(job: @jobs[subject(space)]) if @jobs && subject(space)
    end

    # Its organisation's list where the ui has that organisation (/<org>/spaces: its path, not a
    # param, anfs-ucuop); else only it, a filter of this list
    def source(space)
      org = Anfs::SpaceFilters.source(space)
      return filter_link("source", org) unless (place = Anfs::Organizations.known(context[:app], org))

      a(href: Anfs.place(place, "/spaces"), data: { turbo_frame: "_top" }, class: VALUE,
        title: "#{org}'s spaces") { org }
    end

    def coordinator(space)
      holder = space.holder.to_s
      return span(class: "muted") { "–" } if holder.empty?

      span(title: holder) { holder }
    end

    def note(space)
      text = space.note.to_s
      return span(class: "muted") { "–" } if text.empty?

      span(class: "[overflow-wrap:anywhere]") { text }
    end

    def subject(space) = kind.action[space]&.last

    def action(space)
      component = RowAction.for(kind:, row: space, jobs: @jobs, back: back.to_s.split("?", 2)[1])
      return unless component

      div(class: "relative z-10 inline-flex items-center gap-2") { render component }
    end

    # A value as a link to only it (the other filters kept); none: a dash
    def filter_link(key, value, &block)
      return span(class: "muted") { "–" } if value.to_s.empty?

      a(href: @filters.only(@path, key, value.to_s), data: @link, class: VALUE, title: "Only #{key} #{value}") do
        block ? yield : plain(value.to_s)
      end
    end

    # This list as it is (its filters, order and page), for the space page's way back
    # (Anfs::Back); nil for the plain list
    def back
      return @back if defined?(@back)

      pairs = @filters.pairs
      page = @params["page"].to_s
      pairs += [["page", page]] if page.match?(/\A\d+\z/) && page != "1"
      @back = pairs.empty? ? nil : "#{@path}?#{URI.encode_www_form(pairs)}"
    end
  end
end
