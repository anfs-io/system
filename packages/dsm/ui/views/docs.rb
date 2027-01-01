# frozen_string_literal: true

module Views
  # The project's documents (dsm format 2.1, FORMAT.md 2.9; anfs-v19zc): Documents (/docs: dsm
  # docs, every document but those kept as written (logs), filtered by kind, status, unit, tag and month, each
  # row its title and, under it, what it concluded), Decisions (/docs/decisions: dsm decision list
  # and wim list --kind decision, every ADR and every unit's decision as one log, newest first), a
  # document's page (/docs/<path>: dsm show <path>, its relations both ways beside its text) and
  # Search (/docs/search: views/docs_search.rb). The plugin's parts every page uses are here
  # (Parts), as this file loads first (a plugin's views load in their files' order).
  module Docs
    STATUS_TONES = { "proposed" => "warn", "draft" => "warn", "superseded" => "mute", "deprecated" => "mute",
                     "rejected" => "mute" }.freeze
    FRAME = "docs-page"
    LINK = { turbo_frame: FRAME, turbo_action: "advance" }.freeze

    # What every page here uses (Documents, Decisions, a document, Search, Questions, the Register,
    # the Docs store section): the plugin's paths, badges, a link to a path in the source, which
    # store the page reads, a failed read
    module Parts
      # The plugin's paths (plugin.rb's path: Roda's path plugin), on the app the view is rendered in
      # (its context): docs_path, decisions_path, doc_path, search_path, questions_path,
      # register_path, notice_path, responses_path
      def paths = context.fetch(:app)

      # A status: the ui's Badge (quiet text unless it needs attention)
      def badge(text, tone = "mute", title: nil) = render(Views::Badge.new(text, tone:, title:))

      def status(value) = value ? badge(value, STATUS_TONES.fetch(value, "mute")) : nil

      # An item's page and a unit's: wim's plugin's (anfs-rp3dk), by their paths (DsmUi.item_href)
      def item_href(id, repo = nil) = DsmUi.item_href(paths, id, repo)
      def unit_href(unit, repo = nil) = DsmUi.unit_href(paths, unit, repo)
      def unit_link(unit) = a(href: unit_href(unit)) { unit }

      # A path in the source (dsm's relations: items/<id>-<slug>.md, units/<unit>.md#d2,
      # notes/x.md) as the page that shows it: an item's, a unit's (its anchor kept), else the
      # document's; repo: its store's, when not the page's (Admin's rows)
      def source_href(ref, repo = nil)
        path, anchor = ref.to_s.split("#", 2)
        record = DsmUi.record_of(path, repo)
        href = if DsmUi.item?(record, repo) then item_href(record.id, repo)
               elsif record&.kind == "units" then unit_href(record.id, repo) # wim's kind, its /units pages
               else paths.doc_path(path, repo:)
               end
        anchor ? "#{href}##{anchor}" : href
      end

      def source_link(ref, text = ref) = a(href: source_href(ref)) { text }

      def doc_link(row)
        a(href: doc_href(row), class: "font-medium") { row.title || row.path }
      end

      # A document's page, in its store's space (Admin's rows: DsmUi::Admin::Row; else the page's)
      def doc_href(row) = paths.doc_path(row.path, repo: DsmUi.field(row, :repo))

      # Which store the page reads (its space's: the path says it; Admin: every store's), and that
      # this device only reads, when it may not act
      def project_setting
        div(class: "ml-auto flex items-center gap-3 text-sm text-muted-foreground") do
          span(class: "items-readonly", title: "Writes are for the machine running the ui " \
                                               "(or ANFS_UI_REMOTE_ACTIONS=1)") { "Read-only here" } unless @may_act
          span(class: "items-project") { @project.label } if @project
        end
      end

      def no_project
        return failure(@failed) if @failed

        p(class: "muted") do
          plain "No docs store whose repository wsm knows. "
          code { "dsm store list" }
          plain " lists the stores (a space's repository of role docs); "
          code { "wsm repo list" }
          plain " and "
          code { "wsm ls --json" }
          plain " the repositories and the sources the spaces work on (the store's must be one)."
        end
      end

      def failure(result)
        render RubyUI::Alert.new(variant: :destructive, class: "failure") do
          render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { failure_title(result) }
          render RubyUI::AlertDescription.new do
            pre(class: "m-0 whitespace-pre-wrap") { result.error.to_s }
            if result.needs_terminal?
              pre(class: "m-0 whitespace-pre-wrap") { "Run this in a terminal: #{Array(result.command).join(" ")}" }
            end
          end
        end
      end

      # A command the installed dsm does not have yet (it is older than this page): what to do,
      # not the toolkit API's words
      def failure_title(result)
        return "dsm did not answer" unless result.error.to_s.include?("dsm has no command")

        "The installed dsm is older than this page: ppm upgrade anfs/dsm, then reload"
      end
    end

    # The frame: the two views as tabs and the project; one Turbo frame, which the filter form and
    # the pager reload, so the URL is the view
    class Page < Phlex::HTML
      include Parts

      register_element :turbo_frame

      TABS = [["Documents", :docs_path], ["Decisions", :decisions_path], ["Search", :search_path]].freeze

      def initialize(project:, projects:, failed:, view:, here:, may_act: true)
        @project = project
        @projects = projects
        @failed = failed
        @view = view
        @here = here
        @may_act = may_act
      end

      def view_template
        section(id: "docs") do
          turbo_frame(id: FRAME, target: "_top") do
            header(class: "items-head mb-3 flex flex-wrap items-center gap-x-4 gap-y-2") do
              h1(class: "sr-only") { "Documents" }
              render Views::PageTabs.new(tabs:, current: tabs.map(&:last).find { here?(it) }, label: "Documents")
              project_setting
            end
            next no_project unless @project

            render @view
          end
        end
      end

      private

      # Its views (plugin.rb's paths: the project when the page named one)
      def tabs = TABS.map { |label, path| [label, paths.public_send(path)] }

      def here?(href) = href.split("?").first == @here.split("?").first
    end

    # The filters: a select per filter (its choices the rows'), the search, Apply (sent on change
    # with JS: the Items filter controller's auto-submit is not needed for a form this small)
    class FilterForm < Phlex::HTML
      def initialize(filters:, path:, noun:)
        @filters = filters
        @path = path
        @noun = noun
      end

      def view_template
        form(method: "get", action: @path, class: "docs-filters mb-3 flex flex-wrap items-end gap-2",
             data: { turbo_frame: FRAME, turbo_action: "advance" }) do
          @filters.declared.each { select_for(it) }
          label(class: "flex flex-col gap-1 text-xs text-muted-foreground") do
            span { "Search" }
            # The shared × inside it (Views::SearchClear, anfs-2zvbq), while it has words
            render Views::SearchClear.new(value: @filters.query, class: "w-56 max-sm:w-full") do
              render RubyUI::Input.new(type: :search, name: "q", value: @filters.query, autocomplete: "off",
                                       placeholder: "Title, description or path…", aria_label: "Search",
                                       maxlength: DsmUi::DocFilters::QUERY_MAX, data: { keys_filter: "" },
                                       class: "h-8 w-full pr-8 pointer-coarse:h-11 pointer-coarse:pr-11")
            end
          end
          render RubyUI::Button.new(type: :submit, variant: :secondary, size: :sm) { "Apply" }
          a(href: @filters.cleared(@path), class: "self-center text-sm", data: LINK) { "Clear" } if @filters.any?
          span(class: "docs-count self-center text-xs text-muted-foreground tabular-nums") { count }
        end
      end

      private

      def select_for(filter)
        choices = @filters.choices(filter)
        return if choices.empty?

        label(class: "flex flex-col gap-1 text-xs text-muted-foreground") do
          span { filter.label }
          render RubyUI::NativeSelect.new(name: filter.key, class: "h-8 bg-background pointer-coarse:h-11") do
            option(value: "") { "Any" }
            choices.each { |value| option(value:, selected: @filters.selected[filter.key] == value) { value } }
          end
        end
      end

      def count
        shown = @filters.apply.size
        total = @filters.rows.size
        shown == total ? "#{total} #{@noun}" : "#{shown} of #{total} #{@noun}"
      end
    end

    # Documents: one row each, its title and under it its description (what it concluded); its
    # kind, date, status and unit. Newest first, paged.
    class List < Phlex::HTML
      include Parts

      CELL = "px-3 py-1.5 align-top max-sm:border-0 max-sm:p-0"

      def initialize(result:, filters:, params: {})
        @result = result
        @filters = filters
        @params = params
      end

      def view_template
        return failure(@result) unless @result&.ok?

        render FilterForm.new(filters: @filters, path: DsmUi.at(paths, "/docs"), noun: "documents")
        rows = DsmUi.docs_ordered(@filters.apply)
        return p(class: "muted items-none") { "No document matches." } if rows.empty?

        pager = Anfs::Pager.of(rows, path: DsmUi.at(paths, "/docs"), params: @params)
        div(class: "items-list overflow-hidden rounded-lg border border-border bg-background shadow-xs") do
          render RubyUI::Table.new(class: "docs-table table-fixed max-sm:block") do
            render RubyUI::TableHeader.new(class: "bg-muted/40 max-sm:hidden") do
              render RubyUI::TableRow.new(class: "hover:bg-transparent") do
                %w[Document Kind Date Status Unit].zip(["", "w-24", "w-28", "w-28", "w-36 max-md:hidden"])
                                                  .each do |text, width|
                  render RubyUI::TableHead.new(class: "px-3 text-xs #{width}") { text }
                end
              end
            end
            render(RubyUI::TableBody.new(class: "max-sm:block")) { pager.rows.each { row(it) } }
          end
        end
        render Views::Pager.new(pager:, noun: "documents", label: "Documents pages", link: LINK)
      end

      private

      def row(doc)
        tr(class: "docs-row relative border-b border-border text-sm hover:bg-accent max-sm:flex max-sm:flex-wrap " \
                  "max-sm:gap-x-3 max-sm:px-3 max-sm:py-2",
           data: { keys_row: "", href: doc_href(doc) }) do
          td(class: "#{CELL} max-sm:order-last max-sm:block max-sm:w-full") do
            a(href: doc_href(doc), title: doc.path,
              class: "block truncate font-medium hover:no-underline after:absolute after:inset-0") do
              doc.title || doc.path
            end
            div(class: "docs-description line-clamp-2 text-xs text-muted-foreground") do
              plain doc.description || attachment(doc)
            end
          end
          td(class: "#{CELL} text-xs") { doc.kind.to_s }
          td(class: "#{CELL} text-xs text-muted-foreground tabular-nums") { doc.date.to_s }
          td(class: CELL) { status(doc.status) }
          td(class: "#{CELL} truncate text-xs text-muted-foreground max-md:hidden") { doc.unit_id.to_s }
        end
      end

      # No description yet: what it belongs to, else its path
      def attachment(doc)
        doc.attached_to ? "#{doc.kind} of #{doc.attached_to}" : doc.path
      end
    end

    # The decisions log: every ADR and every unit's decision, newest first; a decision opens where it
    # is written (an ADR's page, the unit's page at its heading)
    class Decisions < Phlex::HTML
      include Parts

      CELL = List::CELL

      def initialize(result:, filters:, params: {})
        @result = result
        @filters = filters
        @params = params
      end

      def view_template
        return failure(@result) unless @result&.ok?

        render FilterForm.new(filters: @filters, path: DsmUi.at(paths, "/docs/decisions"), noun: "decisions")
        rows = @filters.apply
        return p(class: "muted items-none") { "No decision matches." } if rows.empty?

        pager = Anfs::Pager.of(rows, path: DsmUi.at(paths, "/docs/decisions"), params: @params)
        div(class: "items-list overflow-hidden rounded-lg border border-border bg-background shadow-xs") do
          render RubyUI::Table.new(class: "decisions-table table-fixed max-sm:block") do
            render RubyUI::TableHeader.new(class: "bg-muted/40 max-sm:hidden") do
              render RubyUI::TableRow.new(class: "hover:bg-transparent") do
                [%w[Date w-28], %w[Decision w-32], %w[Status w-28], ["Unit", "w-36 max-md:hidden"], ["Title", ""]]
                  .each { |text, width| render RubyUI::TableHead.new(class: "px-3 text-xs #{width}") { text } }
              end
            end
            render(RubyUI::TableBody.new(class: "max-sm:block")) { pager.rows.each { row(it) } }
          end
        end
        render Views::Pager.new(pager:, noun: "decisions", label: "Decisions pages", link: LINK)
      end

      private

      def row(decision)
        href = source_href(decision.ref, DsmUi.field(decision, :repo))
        tr(class: "decision-row relative border-b border-border text-sm hover:bg-accent max-sm:flex max-sm:flex-wrap " \
                  "max-sm:gap-x-3 max-sm:px-3 max-sm:py-2",
           data: { keys_row: "", href:, kind: decision.kind }) do
          td(class: "#{CELL} text-xs text-muted-foreground tabular-nums") { decision.date.to_s }
          td(class: "#{CELL} truncate font-mono text-xs") { label(decision) }
          td(class: CELL) { status(decision.status) }
          td(class: "#{CELL} truncate text-xs text-muted-foreground max-md:hidden") { decision.unit_id.to_s }
          td(class: "#{CELL} max-sm:block max-sm:w-full") do
            a(href:, class: "block font-medium hover:no-underline after:absolute after:inset-0") { decision.title }
            superseded(decision)
          end
        end
      end

      def label(decision) = decision.kind == "decision" ? "#{decision.unit_id} #{decision.id}" : "ADR"

      def superseded(decision)
        by = Array(decision.superseded_by)
        div(class: "text-xs text-muted-foreground") { "superseded by #{by.join(", ")}" } unless by.empty?
      end
    end

    # A document (dsm show <path>: dsm.record.show): its kind, status and date, the title, what it concluded, then
    # its text on the left and its relations on the right, both ways (what it names and what names
    # it: the items, the decisions it records, the standards they justify, what supersedes it, what
    # links to it); on a phone the relations are folded under the title
    class Document < Phlex::HTML
      include Parts

      def initialize(result:, path:)
        @result = result
        @path = path
      end

      def view_template
        render Views::Crumbs.new(trail: [["Work", nil], ["Documents", paths.docs_path], [title, nil]])
        return failure(@result) unless @result&.ok?

        @doc = @result.rows
        article(class: "docs-document", data: { keys_back: paths.docs_path }) do
          heading
          div(class: "mt-4 grid gap-6 lg:grid-cols-[minmax(0,1fr)_19rem]") do
            div(class: "min-w-0 max-w-3xl") { render Views::Markdown.new(body) }
            aside(class: "items-properties hidden lg:block", aria_label: "Relations") { relations }
          end
        end
      end

      private

      def title = @result&.ok? ? (@result.rows.title || @path) : @path

      def heading
        header do
          p(class: "m-0 flex flex-wrap items-center gap-x-2 text-sm text-muted-foreground") do
            span(class: "font-medium text-foreground") { @doc.kind.to_s }
            status(@doc.status)
            span(class: "tabular-nums") { @doc.created_at.to_s[0, 10] } if @doc.created_at
            code(class: "font-mono text-xs") { @doc.id }
          end
          h1(class: "m-0 mt-1 text-xl font-semibold leading-snug text-balance") { title }
          p(class: "docs-lead m-0 mt-1 text-muted-foreground") { @doc.description } if @doc.description
          superseded
          details(class: "items-properties-fold mt-2 lg:hidden") do
            summary(class: "inline-flex min-h-11 cursor-pointer items-center text-sm text-primary") { "Relations" }
            relations
          end
        end
      end

      def superseded
        by = Array(@doc.superseded_by)
        return if by.empty?

        div(class: "mt-3 rounded-r-md border-l-4 border-warning bg-muted px-4 py-2 text-sm") do
          plain "Superseded by "
          list(by)
        end
      end

      # Its text, the title line left out (shown above)
      def body = @doc.body.to_s.sub(/\A\s*# [^\n]*\n/, "")

      def relations
        dl(class: "items-facts m-0 grid grid-cols-[max-content_1fr] gap-x-4 gap-y-2 text-sm") do
          fact("Unit") { unit_link(@doc.unit_id) } if @doc.unit_id
          fact("Attached to") { a(href: attached_href) { @doc.attached_to } } if @doc.attached_to
          fact("Updated") { plain @doc.updated.to_s } if @doc.updated
          fact("Decided by") { plain @doc.decision_makers.to_s } if @doc.decision_makers
          fact("Written by") { plain @doc.generated.to_s } if @doc.generated
          fact("Verified") { plain @doc.verified.to_s } if @doc.verified
          fact("Tags") { plain Array(@doc.tags).join(", ") } if Array(@doc.tags).any?
          refs("Items", Array(@doc.item_ids).map { item_href(it) }, Array(@doc.item_ids))
          sources("Decisions", @doc.decision_ids)
          sources("Justifies", @doc.justifies)
          sources("Supersedes", @doc.superseded_ids)
          sources("Superseded by", @doc.superseded_by)
          sources("Linked from", @doc.linked_from)
          sources("Links to", @doc.links_to)
        end
      end

      # The record it is attached to: an item's id, a unit's name
      def attached_href
        id = @doc.attached_to
        DsmUi.ref?(id) ? item_href(id) : unit_href(id)
      end

      def fact(term, &)
        dt(class: "text-muted-foreground") { term }
        dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]", &)
      end

      def sources(term, refs)
        refs = Array(refs)
        return if refs.empty?

        fact(term) { list(refs) }
      end

      def refs(term, hrefs, texts)
        return if hrefs.empty?

        fact(term) do
          hrefs.zip(texts).each_with_index do |(href, text), index|
            plain ", " if index.positive?
            a(href:) { text }
          end
        end
      end

      def list(refs)
        ul(class: "m-0 list-none space-y-0.5 p-0") { refs.each { |ref| li { source_link(ref) } } }
      end
    end
  end
end
