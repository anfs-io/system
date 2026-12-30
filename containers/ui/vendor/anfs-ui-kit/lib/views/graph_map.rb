# frozen_string_literal: true

module Views
  # The item graph's map (elk, anfs-m8uj0, Q4-Q6; Backlog.md's Flow, as a design): what can start
  # now and what each thing unlocks, in one map. The open items as columns of distance (Now, 1 step
  # away, ...), each chain in a band of its own, placed by Anfs::GraphLayout; the cards are buttons
  # over the edges, all in one SVG (each card in a foreignObject: the page's CSP has no inline
  # style, and an attribute places it). Under it the independent items (no edge either way) as a
  # dense list, then the unresolved; at its foot, stuck to the pane's bottom, the selection's bar:
  # its link (the peek, data-peek), why it is where it is, and Show blocker. Under 38rem of its own
  # width (a container query) the map is a stacked list instead, each card saying what blocks it in
  # words, so nothing is lost with the lines.
  #
  # The graph controller (public/controllers/graph_controller.js) selects a card on a click or
  # Enter, lights its path (the ids each card carries: data-up, data-down) and rewrites the bar from
  # the card's data, and keeps ?at=<id> in the address: no round trip. The server draws the first
  # selection (at:, else the recommended item, else the first card) lit, so the page reads before
  # the script runs.
  #
  # A subclass draws a card's mark (mark: its state's shape) and badges (badges: a priority, what
  # waits on a person); Card is the plugin's data, its item its own record for those.
  class GraphMap < Phlex::HTML
    # status: ready (can start: tinted), active (work on it), waiting (anything else); outside: a
    # prerequisite pulled in that the filters do not show; reasons: the bar's words; peek: its link
    # opens the peek (a path the page answers in its frame)
    Card = Data.define(:id, :step, :blockers, :title, :href, :status, :outside, :reasons, :item) do
      def initialize(id:, title:, href:, step: nil, blockers: [], status: "waiting", outside: false, reasons: [],
                     item: nil)
        super(id: id.to_s, step:, blockers: Array(blockers).map(&:to_s), title: title.to_s, href:, status:,
              outside:, reasons: Array(reasons), item:)
      end
    end
    L = Anfs::GraphLayout

    # cards: every card (the map's, the independent and the unresolved); at: the selection asked;
    # recommended: the recommended card's id; legend: [[status, label], ...], counted from cards;
    # empty: the Empty to show when there are no cards ({title:, description:}); and a block for
    # the Empty's action
    def initialize(cards:, at: nil, recommended: nil, legend: nil, empty: nil, label: "The item graph") # rubocop:disable Metrics/ParameterLists
      @cards = cards
      @by_id = cards.to_h { [it.id, it] }
      @recommended = recommended&.to_s
      @layout = L.new(cards.map { L::Node.new(id: it.id, step: it.step, blockers: it.blockers) }, recommended:)
      @selected = first_selection(at&.to_s)
      @path = @selected ? @layout.path(@selected) : Set.new
      @legend = legend || [%w[ready Ready], %w[active Active], %w[waiting Waiting]]
      @empty = empty || { title: "No open item", description: nil }
      @label = label
    end

    def view_template(&)
      section(class: "graph-map", aria_label: @label, data: { controller: "graph", graph_at_value: @selected }) do
        next render(Views::Empty.new(**@empty), &) if @cards.empty?

        legend
        unless @layout.positions.empty?
          map
          stacked
        end
        independent
        unresolved
        bar
      end
    end

    private

    def first_selection(at) = [at, @recommended].find { @by_id.key?(it) } || @cards.first&.id

    # A card's mark: a dot by its status (a subclass draws its state's shape)
    def mark(card) = span(class: "graph-dot", data: { status: card.status }, aria_hidden: "true")

    # What a card says beside its id (a subclass's: a priority, what waits on a person)
    def badges(_card) = nil

    def legend
      counts = @cards.group_by(&:status).transform_values(&:size)
      div(class: "graph-legend caption flex flex-wrap items-center gap-x-4 gap-y-1", aria_live: "polite") do
        @legend.each do |status, text|
          span(class: "inline-flex items-center gap-1.5") do
            span(class: "graph-dot", data: { status: }, aria_hidden: "true")
            plain "#{counts.fetch(status, 0)} #{text}"
          end
        end
      end
    end

    # The map: the column heads, the edges, the cards, in one SVG the layout sizes
    def map
      div(class: "graph-scroll") do
        svg(class: "graph-canvas", width: @layout.width + 4, height: @layout.height, role: "group",
            aria_label: "#{@layout.positions.size} items by distance") do |s|
          s.g(class: "graph-edges", aria_hidden: "true") { @layout.links.each { edge(s, it) } }
          heads(s)
          @layout.positions.each do |id, at|
            s.foreignObject(x: at.x, y: at.y, width: L::CARD_WIDTH, height: L::CARD_HEIGHT) { card(@by_id.fetch(id)) }
          end
        end
      end
    end

    def edge(svg, link)
      lit = @path.include?(link.from) && @path.include?(link.to)
      svg.g(class: "graph-edge", data: { graph_target: "edge", from: link.from, to: link.to, lit: lit.to_s }) do
        svg.path(d: link.line, fill: "none")
        svg.circle(cx: link.x, cy: link.y, r: 2.5)
      end
    end

    def heads(svg)
      columns = @layout.columns
      (0..@layout.steps.max).each do |step|
        svg.foreignObject(x: step * L::COLUMN, y: 0, width: L::CARD_WIDTH, height: L::HEADER - 4) do
          head(step, columns.fetch(step, []).size)
        end
      end
    end

    def head(step, count)
      h3(class: "graph-head caption flex h-8 items-center gap-2") do
        plain column_name(step)
        span(class: "chip") { count.to_s }
      end
    end

    def column_name(step) = step.zero? ? "Now" : "#{step} step#{"s" unless step == 1} away"

    # Under 38rem of the map's width: the columns stacked, the same cards, each saying its blockers
    def stacked
      div(class: "graph-stacked") do
        @layout.columns.each do |step, ids|
          section(class: "graph-stacked-column") do
            head(step, ids.size)
            div(class: "graph-cards") { ids.each { card(@by_id.fetch(it), narrow: true) } }
          end
        end
      end
    end

    # The items with no edge either way: a dense list, each opening its peek
    def independent
      ids = @layout.independent
      return if ids.empty?

      section(class: "graph-independent") do
        h3(class: "graph-head caption flex h-8 items-center gap-2") do
          plain(@layout.positions.empty? ? "Now" : "Independent")
          span(class: "chip") { ids.size.to_s }
        end
        ul(class: "graph-rows") { ids.each { row(@by_id.fetch(it)) } }
      end
    end

    def row(card)
      li do
        a(href: card.href, class: "graph-row", data: { peek: card.id }, title: card.title) do
          mark(card)
          span(class: "graph-id") { card.id }
          span(class: "graph-row-title") { card.title }
          badges(card)
          span(class: "graph-outside") { "Outside the filter" } if card.outside
        end
      end
    end

    # A cycle, or a step whose blocker is not on the map (another store's): cards, selectable
    def unresolved
      ids = @layout.stalled
      return if ids.empty?

      section(class: "graph-unresolved") do
        h3(class: "graph-head caption flex h-8 items-center gap-2") do
          plain "Unresolved"
          span(class: "chip") { ids.size.to_s }
        end
        div(class: "graph-cards") { ids.each { card(@by_id.fetch(it), narrow: true) } }
      end
    end

    def card(card, narrow: false)
      button(type: "button", class: "graph-card", title: card.title,
             aria_pressed: (card.id == @selected).to_s,
             data: { graph_target: "card", action: "graph#select", id: card.id, status: card.status,
                     path: @path.include?(card.id).to_s, href: card.href, title: card.title,
                     up: @layout.ancestors(card.id).to_a.join(" "), down: @layout.descendants(card.id).to_a.join(" "),
                     reasons: reasons(card), blocker: blocker(card) }) do
        span(class: "graph-card-head") do
          mark(card)
          span(class: "graph-id") { card.id }
          badges(card)
        end
        span(class: "graph-card-title") { card.title }
        span(class: "graph-outside") { "Outside the filter" } if card.outside
        span(class: "graph-needs") { "Blocked by #{card.blockers.join(", ")}" } if narrow && card.blockers.any?
      end
    end

    def reasons(card) = [*("Recommended" if card.id == @recommended), *card.reasons].join(" · ")

    # The first blocker on the map: Show blocker selects it
    def blocker(card) = card.blockers.find { @by_id.key?(it) }

    # The selection's bar: its link (the peek), its reasons, Show blocker
    def bar
      card = @by_id[@selected]
      return unless card

      div(class: "graph-bar", data: { graph_target: "bar" }) do
        div(class: "min-w-0 flex-1", aria_live: "polite") do
          a(href: card.href, class: "graph-bar-link", data: { peek: card.id, graph_target: "link" }) do
            "#{card.id} · #{card.title} ↗"
          end
          p(class: "graph-reasons", data: { graph_target: "reasons" }) { reasons(card) }
        end
        render RubyUI::Button.new(variant: :outline, size: :sm, type: :button, hidden: blocker(card).nil?,
                                  data: { graph_target: "blocker", action: "graph#showBlocker",
                                          id: blocker(card).to_s }) { "Show blocker" }
      end
    end
  end
end
