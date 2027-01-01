# frozen_string_literal: true

module Views
  module Items
    # One item (anfs-xhlj S3 B): its id, state and unit, the title, what it needs from you (the whole
    # ask, once), then the body on the left and its properties on the right; on a phone the
    # properties are folded under the title. The commits are folded to a line ("11 commits, all
    # merged"), the Log after them. Above it the breadcrumb, Work › Items › its id (anfs-6vcb), Items
    # going back to the page it was opened from as it was (back: WimUi.back's, else the list);
    # its links to other items carry the same way back.
    class Item < Phlex::HTML
      include Parts

      # item: the item on the models (WimUi::Models.page: its unit, blocked_by, blocks and
      # external_blocked_by preloaded), nil when the store has none of that id, or a failed read's
      # Anfs::Result; record: dsm record show <id>'s result (its body, commits, documents, refs), nil
      # none read
      # questions: dsm question list <id>'s result, its rows Hashes (the answer panel: Answers;
      # WimUi::Questions.hashes), nil none read
      # graph: wim graph show <id>'s result (its Dependencies section), nil none read
      # peek: drawn in the peek (Views::Peek, elk Q7): no breadcrumb, one column, the properties
      # under the heading, not the page's selection (no keys)
      def initialize(item:, record: nil, id: nil, back: "/items", questions: nil, may_act: true, graph: nil,
                     peek: false)
        @peek = peek
        @item = item
        @record = record
        @graph = graph
        @id = id
        @back = back
        @questions = questions
        @may_act = may_act
      end

      def peek? = @peek

      def view_template
        render Views::Crumbs.new(trail: WimUi.trail(@back, @id || @item&.id, paths.items_path)) unless @peek
        return failure(@item) if @item.is_a?(Anfs::Result)
        return missing unless @item

        @shown = @record&.ok? ? @record.rows : nil
        return peeked if @peek

        # The item is the selection (S, P, ⌘. act on it); not drawn as a selected row. On a wide
        # desktop the item and its side panel are panes, each scrolling on its own (the ui-kit's
        # .pane-layout, anfs-0326r); under that the page scrolls as one, the side panel (questions,
        # then properties) under the heading and the ask, above the body.
        side = questions? ? "lg:grid-cols-[minmax(0,1fr)_22rem]" : "lg:grid-cols-[minmax(0,1fr)_17rem]"
        article(class: "items-item pane-layout grid gap-x-6 gap-y-4 #{side}",
                data: { **row_data(@item), item_page: "", keys_back: @back }) do
          div(class: "items-main min-w-0 max-lg:contents") do
            div(class: "max-lg:order-first") do
              heading
              needs
            end
            div(class: "min-w-0 max-w-3xl lg:mt-4") { document }
          end
          # Beside the document: its questions, then its properties
          div(class: "items-side flex min-w-0 flex-col gap-4 *:shrink-0 max-lg:order-first") do
            render Answers.new(result: @questions, id: @item.id, may_act: @may_act) if @questions
            aside(class: "items-properties hidden lg:block", aria_label: "Properties") { properties }
          end
        end
      end

      private

      # The body: its sections, its dependencies, its documents and refs, its timeline
      def document
        if @shown then sections
        elsif @record then failure(@record)
        end
        render Graph.new(result: @graph, id: @item.id, back: @back) if @graph
        if @shown
          render Documents.new(record: @shown)
          render Refs.new(record: @shown, back: @back)
        end
        timeline
      end

      # In the peek: the heading and the ask, its questions, its properties, then the body, one column
      def peeked
        article(class: "items-item items-peek flex min-w-0 flex-col gap-4", data: { id: @item.id }) do
          div do
            heading
            state_buttons if @may_act
            needs
          end
          render Answers.new(result: @questions, id: @item.id, may_act: @may_act) if @questions
          aside(class: "items-properties", aria_label: "Properties") { properties }
          div(class: "min-w-0") { document }
        end
      end

      # The peek's way to change its state (elk Q14: the board is for viewing): each other state of
      # its store's workflow a button, a PATCH of state= (wim update over RPC, as the S menu's), its
      # answer the page's flash; Active is git's, never set here
      def state_buttons
        repo = @item.repo if @item.respond_to?(:repo)
        states = (WimUi::Workflow.for(repo)&.states || WimUi::Workflow.states) - [@item.state.to_s]
        return if states.empty?

        form(method: "patch", action: paths.item_path(@item.id, repo:),
             class: "peek-states mt-3 flex flex-wrap items-center gap-1.5", aria_label: "Set state") do
          span(class: "mr-1 text-xs text-muted-foreground") { "Move to" }
          states.each do |state|
            render RubyUI::Button.new(type: :submit, variant: :outline, size: :sm, name: "state", value: state,
                                      class: "h-7 px-2.5", title: "wim update #{@item.id} state=#{state}") { state }
          end
        end
      end

      # No item of that id in the page's store (a 404)
      def missing
        p(class: "muted items-missing") do
          plain "No item "
          code { @id.to_s }
          plain " in this store."
        end
      end

      def questions? = @questions&.ok? && Array(@questions.rows).any?

      def heading
        header(class: "items-item-head") do
          p(class: "m-0 flex flex-wrap items-center gap-x-2 text-sm text-muted-foreground") do
            state_icon(@item)
            code(class: "font-mono text-xs") { @item.id }
            # its name: the word it is said by (FORMAT.md 2.4)
            if @item.name
              span { "·" }
              span(class: "items-alias font-medium text-foreground", title: "Its name: said or typed for its id") do
                @item.name
              end
            end
            span { "·" }
            span { WimUi::GROUP_LABELS.fetch(WimUi.column(@item), @item.state.to_s) }
            if @item.unit_id
              span { "·" }
              unit_of(@item)
            end
          end
          h1(class: "m-0 mt-1 text-xl font-semibold leading-snug text-balance") { @item.title }
          # the phone's properties: folded under the title
          details(class: "items-properties-fold mt-2 lg:hidden") do
            summary(class: "inline-flex min-h-11 cursor-pointer items-center text-sm text-primary") { "Properties" }
            properties
          end
        end
      end

      def needs
        return unless @item.needs == "person"

        div(class: "items-needs mt-4 rounded-r-md border-l-4 border-warning bg-muted px-4 py-3") do
          p(class: "m-0 mb-1 text-sm font-semibold text-warning") { "Needs you" }
          render Views::Markdown.new(WimUi.ask(@item))
        end
      end

      def properties
        dl(class: "items-facts m-0 grid grid-cols-[max-content_1fr] gap-x-4 gap-y-2 text-sm") do
          fact("State") { plain @item.state.to_s }
          fact("Progress") { progress_badge(@item) } if @item.progress
          fact("Kind") { plain @item.kind.to_s }
          fact("Priority") { plain "P#{@item.priority}" } unless @item.priority.nil?
          fact("Unit") { unit_of(@item) } if @item.unit_id
          fact("Created") do
            closed = @item.closed_at && "closed #{WimUi.day(@item.closed_at)}"
            plain [WimUi.day(@item.created_at), closed].compact.join(", ")
          end
          if @shown && (agent = WimUi.agent(@shown))
            fact("Written by") { plain agent }
          end
          fact("Tags") { plain Array(@item.tags).join(", ") } if Array(@item.tags).any?
          tasks
          links("Blocked by", @item.blocked_by, @item.blocked_by_ids)
          externals
          links("Blocks", @item.blocks)
          reports
          graph_facts
          fact("Branch") { code(class: "text-xs [overflow-wrap:anywhere]") { WimUi.branch(@item) } }
          fact("Branches") { plain @item.branches.join(", ") } if Array(@item.branches).any?
          fact("Repos") { plain Array(@item.repo_names).join(", ") } if Array(@item.repo_names).any?
        end
      end

      def fact(term, &)
        dt(class: "text-muted-foreground") { term }
        dd(class: "m-0 min-w-0", &)
      end

      def tasks
        return unless (text = WimUi.tasks(@item))

        fact("Tasks") do
          progress(value: @item.done_tasks_count.to_i, max: @item.tasks_count.to_i, class: "mr-1 w-16 align-middle")
          plain text
        end
      end

      # The items it names, each its page: a preloaded association's records (their title and state
      # in the tooltip), in the order of ids when given (blocked_by_ids: one the store has no item of
      # still linked, as wim lists it)
      def links(term, records, ids = records.map(&:id))
        return if Array(ids).empty?

        found = records.to_h { [it.id, it] }
        fact(term) do
          ids.each_with_index do |id, index|
            plain ", " if index.positive?
            record = found[id]
            a(href: item_href(id), title: record && "#{record.title} (#{record.state})") { id }
          end
        end
      end

      # What it waits on in other stores (external_blocked_by: GlobalIDs, each located through its
      # store where this machine has it): the record's id and title, its page when its store is one
      # the ui addresses; one whose store is not reachable here said so
      def externals
        located = WimUi::Models.externals(@item)
        return if located.empty?

        fact("Blocked by, elsewhere") do
          ul(class: "m-0 list-none p-0") do
            located.each do |gid, record|
              li(class: "items-external") { external(gid, record) }
            end
          end
        end
      end

      def external(gid, record)
        id = gid.model_id
        unless record
          return span(class: "text-muted-foreground", title: "Store #{gid.app} is not reachable here") { id }
        end

        repo = WimUi.store_of_id(id, paths)
        repo ? a(href: item_href(id, repo), title: record.state.to_s) { id } : plain(id)
        plain " #{record.title}"
      end

      # The reports that name it (item.reports, preloaded: the kind report's item_ids' inverse), the
      # newest first, each its page (rsm's plugin's /reports/<id>) with its name
      def reports
        return unless @item.class.reflect_on_association(:reports)

        list = @item.reports.to_a.sort_by { it.window_to_at.to_s }.reverse
        return if list.empty?

        fact("Reports") do
          ul(class: "items-reports m-0 flex list-none flex-col gap-0.5 p-0") do
            list.each do |report|
              li(class: "min-w-0 truncate") do
                a(href: WimUi.at(context[:app], "/reports/#{report.id}"), title: report.id) { report.name || report.id }
              end
            end
          end
        end
      end

      # Its unit's page, the unit's objective in its tooltip (the preloaded unit, Quire's unit_id)
      def unit_of(item)
        unit = item.unit
        a(href: paths.unit_path(item.unit_id), title: unit&.objective) { item.unit_id }
      end

      # What wim derives from blocked_by_ids (anfs-rbv2c), an open item's
      def graph_facts
        return if @item.depth.nil?

        start = @item.depth.zero? && !WimUi.blocked?(@item)
        fact("Depth") { plain(start ? "0, can start" : @item.depth.to_s) }
        fact("Unblocks") { plain @item.unblocks_count.to_s } if @item.unblocks_count.to_i.positive?
      end

      # The body's sections, its needs paragraph left out (shown above, once)
      def sections
        WimUi.sections(WimUi.without_needs(@shown.body)).each do |title, text|
          next if title == "Log"

          section(class: "items-section") do
            h2(class: "items-section-title") { title } unless title.empty?
            render Views::Markdown.new(text)
          end
        end
      end

      # What git says (commit_log: each commit with its trailer), folded, then the Log as written
      def timeline
        section(class: "items-section items-timeline") do
          h2(class: "items-section-title") { "Timeline" }
          commits
          log = WimUi.sections(@shown&.body).find { |title, _| title == "Log" }
          render Views::Markdown.new(log.last) if log
          p(class: "muted") { "Nothing yet." } if !log && Array(@shown&.commit_log).empty?
        end
      end

      def commits
        log = Array(@shown&.commit_log)
        return if log.empty?

        open = log.reject(&:merged)
        details(class: "items-commits mb-3", open: !open.empty?) do
          summary(class: "inline-flex min-h-9 cursor-pointer items-center text-sm") do
            plain "#{log.size} #{log.size == 1 ? "commit" : "commits"}, "
            plain open.empty? ? "all merged" : "#{open.size} not merged"
          end
          ul(class: "m-0 list-none space-y-1 p-0 text-sm") do
            log.each do |commit|
              li(class: "flex flex-wrap items-baseline gap-x-2") do
                code(class: "text-xs text-muted-foreground") { "#{commit.repo}@#{commit.sha}" }
                badge("not merged", "warn") unless commit.merged
                span(class: "min-w-0") { commit.subject.to_s }
              end
            end
          end
        end
      end
    end

    # A unit's feature catalog (FORMAT.md 2.7; wim list --kind feature --unit <unit> --json): one compact table in
    # build order, the first row built first. A row with an item opens it (Enter, a click); a row
    # without one shows its slug, the id its commits' Dsm-Item: trailer takes. Done and deferred
    # rows are quieter; what each priority means (the store.s priorities) is said under the table.
    class Catalog < Phlex::HTML
      include Parts

      FEATURE_TONES = { "ready" => "good", "deferred" => "warn" }.freeze

      # back: the page it was opened from (WimUi.back's), its breadcrumb's Items; crumbs: false
      # inside the unit's page (a section of it)
      def initialize(unit:, result:, project_detail: nil, back: "/items", crumbs: true)
        @unit = unit
        @result = result
        @detail = project_detail
        @crumb = back
        @crumbs = crumbs
      end

      def view_template
        @back = paths.unit_path(@unit) # an item's way back: the unit's page
        render Views::Crumbs.new(trail: WimUi.trail(@crumb, "#{@unit}: features", paths.items_path)) if @crumbs
        return failure(@result) unless @result&.ok?

        rows = Array(@result.rows)
        section(class: "items-catalog") do
          header(class: "items-catalog-head") do
            h2 do
              plain "#{@unit}: features"
            end
            summary(rows) unless rows.empty?
          end
          rows.empty? ? empty : table_of(rows)
          legend
        end
      end

      private

      def summary(rows)
        c = WimUi.catalog_counts(rows)
        p(class: "muted") do
          plain "#{c["features"]} features, in build order: #{c["done"]} done, #{c["scheduled"]} scheduled as items"
          plain ", #{c["deferred"]} deferred" if c["deferred"].positive?
          plain "."
        end
      end

      def empty
        p(class: "muted items-none") do
          plain "#{@unit} keeps no feature catalog. A unit keeps one as a "
          code { "## Features" }
          plain " section of its file, or as a sibling "
          code { "#{@unit}.features.md" }
          plain ": a table row per feature, in build order (dsm FORMAT.md 2.7)."
        end
      end

      def table_of(rows)
        div(class: "scroll") { catalog_table(rows) }
      end

      def catalog_table(rows)
        table(class: "items-list items-catalog-table") do
          thead do
            tr do
              th(scope: "col", class: "num") { "#" }
              th(scope: "col") { "P" }
              th(scope: "col") { "Feature" }
              th(scope: "col") { "Area" }
              th(scope: "col") { "State" }
              th(scope: "col") { "Item" }
            end
          end
          tbody { rows.each { row(it) } }
        end
      end

      # A row with an item is selectable as the list's rows are (J/K, Enter, S and P act on its item)
      def row_keys(feature)
        return {} unless feature.item_id

        { keys_row: "", href: item_href(feature.item_id), id: feature.item_id, write: paths.item_path(feature.item_id),
          action: "click->items--items#pick" }
      end

      def priority(feature)
        feature.priority.nil? ? "" : span(class: "prio font-semibold") { "P#{feature.priority}" }
      end

      def row(feature)
        tr(class: WimUi.quiet?(feature) ? "quiet" : nil, data: row_keys(feature)) do
          td(class: "num muted") { feature.n.to_s }
          td { priority(feature) }
          td(class: "title") { feature_cell(feature) }
          td(class: "muted") { feature.area.to_s }
          td do
            badge(feature.state, FEATURE_TONES.fetch(feature.state, "mute")) if feature.state
            whitespace
            progress_badge(feature)
          end
          td(class: "id") { feature.item_id ? item_link(feature.item_id) : slug(feature.slug) }
        end
      end

      def feature_cell(feature)
        if feature.item_id
          a(href: item_href(feature.item_id)) { feature.title }
        else
          span { feature.title }
        end
        div(class: "items-what muted") { feature.what } if feature.what
      end

      # A row with no item: its slug, the trailer's value its commits carry
      def slug(slug) = code(title: "Dsm-Item: #{slug}") { slug }

      # What each priority means in this project, when the store says (store show.s priorities)
      def legend
        meanings = @detail&.ok? ? (@detail.rows.priorities || {}) : {}
        return if meanings.empty?

        dl(class: "items-facts items-legend") do
          meanings.sort.each do |n, text|
            dt { "P#{n}" }
            dd { text }
          end
        end
      end
    end

    # The item as the peek's frame answers it (a request with Turbo-Frame: peek): its view alone, in
    # the frame Turbo takes from the response
    class Peeked < Phlex::HTML
      register_element :turbo_frame

      def initialize(item) = @item = item

      def view_template = turbo_frame(id: Views::Peek::FRAME) { render @item }
    end
  end
end
