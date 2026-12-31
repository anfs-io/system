# frozen_string_literal: true

# After organization.rb (its constants: MUTED, H2): app.rb requires both, development loads views/ in order

module Views
  module Org
    # Add a space (hamster, anfs-8ph18): the spaces an organisation's sources offer that are not on
    # this computer (wsm list's not installed rows, each with its space.yml's description), each an
    # Offer with Add; a space just added from here, with the way in (Open). Installing a space
    # installs the spaces above it that are not (anfs-imyze R13), its organisation's own space at
    # least: said when that one is offered with others. On an organisation's Home (a section) and
    # its own page (/<org>/spaces/new, page: true).
    class AddSpaces < Phlex::HTML
      # A space added this long ago still says so (Open), until the ui restarts (Anfs::Jobs is memory)
      RECENT = 30 * 60
      PAGE = "panel mx-auto max-w-3xl"
      BOX = "overflow-hidden rounded-lg border border-border bg-background shadow-xs"
      ADDED = "org-added mb-3 flex flex-wrap items-center gap-3 rounded-lg border border-success/40 " \
              "bg-success/10 px-4 py-3"

      # org: the organisation; offered: its not installed rows (wsm list's), the root's last; added:
      # its spaces installed now, [[row, href]] (those whose latest job is an install that worked
      # lately are said); jobs: the spaces' latest job by space (Anfs::Jobs#latest), nil for a viewer
      # who may not act; page: the whole page (its heading and crumbs), else Home's section; list:
      # the list of spaces its page is under (/<space>/spaces); now: the clock "lately" is read by
      def initialize(org:, offered:, added: [], jobs: nil, page: false, list: nil, now: Time.now) # rubocop:disable Metrics/ParameterLists
        @org = org
        @list = list || org.path("spaces")
        @offered = offered
        @now = now
        @added = added.select { |row, _| recent?(jobs&.dig(row.space)) }
        @jobs = jobs
        @page = page
      end

      def view_template
        return unless @page || @offered.any? || @added.any?

        section(id: "add-space", aria_label: "Add a space", class: @page ? "org-add-space #{PAGE}" : "org-add-space") do
          heading
          @added.each { |row, href| added(row, href) }
          @offered.empty? ? none : offers
        end
      end

      private

      def heading = @page ? page_head : h2(class: H2) { "Add a space" }

      def page_head
        render Crumbs.new(trail: [[@org.name, @org.path], ["Spaces", @list], ["Add a space", nil]])
        header(class: "page-head block") { h1(class: "m-0 text-xl font-semibold") { "Add a space" } }
      end

      def offers
        p(class: "m-0 mb-3 text-sm #{MUTED}") { intro }
        ul(class: "#{BOX} m-0 list-none divide-y divide-border p-0") do
          @offered.each { render Offer.new(org: @org, row: it, job: @jobs&.dig(it.space), may_act: !@jobs.nil?) }
        end
      end

      def intro
        words = "Spaces #{@org.name} offers that are not on this computer yet. Adding one puts its files here " \
                "and copies its repositories, which can take a minute."
        root = @offered.size > 1 && @offered.any? { it.space == @org.name }
        root ? "#{words} Adding any of them adds #{@org.name}'s own space too." : words
      end

      def none
        p(class: "org-add-none m-0 text-sm #{MUTED}") do
          plain "Every space #{@org.name} offers is on this computer. "
          a(href: @list) { "Its spaces" }
        end
      end

      # A space just added: what happened, and the way in
      def added(row, href)
        name = Offer.label(@org, row)
        div(class: ADDED, role: "status") do
          div(class: "min-w-0 flex-1") do
            p(class: "m-0 text-sm font-medium") { "#{name} is added." }
            p(class: "m-0 text-xs #{MUTED}") { "Its files and repositories are on this computer." }
          end
          a(href:, class: "org-open #{RubyUI::Button.new(size: :sm).attrs[:class]} shrink-0 hover:no-underline") do
            "Open #{name}"
          end
        end
      end

      def recent?(job)
        job && job.verb == "install" && job.status == "ok" && job.started_at && (@now - job.started_at) < RECENT
      end
    end

    # One space Add a space offers: its name, its description, and Add (the kind's install,
    # `wsm install <space>`: Views::RowAction, the person's click its consent); while it runs, what
    # it does in plain words and its last line; after it failed, why as wsm says it (no access to a
    # private repository: ask its owner) and Try again
    class Offer < Phlex::HTML
      # What wsm says of a clone that failed: "clone failed: <url>[ at '<ref>']: <why>"
      CLONE_FAILED = /clone failed: (\S+)(?: at '[^']*')?(?:: (.+))?\z/
      # A URL's host part (git@github.com:, https://github.com/), and wsm's way to try again, which here
      # is the button
      HOST = %r{\A(?:[a-z+]+://)?(?:[^@/]+@)?[^/:]+[:/]}
      AGAIN = /, then wsm install \S+ again\z/
      LINK = "mt-1 inline-block underline underline-offset-2"
      SPIN = "size-3 animate-spin rounded-full border-2 border-current border-t-transparent"

      # Its name in its organisation: the path under it, the organisation's own its name
      def self.label(org, row) = row.space == org.name ? org.name : row.space.delete_prefix("#{org.name}/")

      # row: wsm list's; job: its latest (Anfs::Jobs), nil for none; may_act: the viewer may run it
      def initialize(org:, row:, job: nil, may_act: true)
        @org = org
        @row = row
        @job = job
        @may_act = may_act
      end

      def view_template
        li(class: "org-offer flex flex-col gap-2 px-4 py-3 sm:flex-row sm:items-start sm:gap-4",
           data: { space: @row.space }) do
          div(class: "min-w-0 flex-1") do
            p(class: "m-0 flex flex-wrap items-baseline gap-x-2 text-sm") do
              span(class: "font-medium") { label }
              span(class: "font-mono text-xs #{MUTED}") { @row.space } unless root?
            end
            description
            progress if @job&.running?
            failure if Views::RowAction.failed?(@job)
          end
          div(class: "shrink-0") { action }
        end
      end

      private

      def label = self.class.label(@org, @row)
      def root? = @row.space == @org.name

      def description
        text = @row.description.to_s
        text = "#{@org.name}'s own space: what the whole organisation shares." if text.empty? && root?
        return p(class: "m-0 mt-0.5 text-sm #{MUTED} italic") { "No description yet." } if text.empty?

        p(class: "m-0 mt-0.5 text-sm #{MUTED}") { text }
      end

      # Running: what it does in plain words, its last line, its page
      def progress
        div(class: "org-adding mt-2 rounded-md bg-muted px-3 py-2 text-xs", role: "status", aria_live: "polite") do
          p(class: "m-0") { "Putting its files in place and copying its repositories. This can take a minute." }
          last = @job.output.last.to_s.strip
          p(class: "m-0 mt-1 truncate font-mono #{MUTED}") { last } unless last.empty?
          a(href: "/commands/#{@job.id}", class: LINK) { "See what it is doing" }
        end
      end

      # Failed: why, as wsm says it, and its page
      def failure
        div(class: "org-add-failed mt-2 rounded-md border border-destructive/40 bg-destructive/10 px-3 py-2 text-xs",
            role: "alert") do
          p(class: "m-0 font-medium text-destructive") { "#{label} could not be added." }
          reasons.each { |line| p(class: "m-0 mt-1") { line } }
          a(href: "/commands/#{@job.id}", class: LINK) { "What it printed" }
        end
      end

      # Each repository it could not copy (owner/name) and why, in wsm's words (no access: ask its
      # owner), Try again for its command; else the terminal's command, else its last line
      def reasons
        clones = @job.output.filter_map do |line|
          next unless (m = line.match(CLONE_FAILED))

          why = m[2] ? m[2][0].upcase + m[2][1..].sub(AGAIN, ", then Try again.") : "It could not be copied."
          "#{m[1].sub(HOST, "").delete_suffix(".git")}: #{why}"
        end
        return clones.uniq unless clones.empty?
        return ["It needs a terminal: #{@job.output.last}"] if @job.status == Anfs::Jobs::NEEDS_TERMINAL_STATUS

        [@job.output.last.to_s].reject(&:empty?)
      end

      def action
        return busy if @job&.running?
        return unless @may_act

        render Views::RowAction.new(kind: Anfs::KINDS.fetch("spaces"), verb: "install", subject: @row.space,
                                    label: Views::RowAction.failed?(@job) ? "Try again" : "Add", refresh: true)
      end

      def busy
        span(class: "org-busy inline-flex h-7 items-center gap-2 text-sm #{MUTED}") do
          span(class: SPIN, aria_hidden: "true")
          plain "Adding…"
        end
      end
    end

    # Add a space's way in from an organisation's Spaces: a button in the list's header, with how
    # many it offers
    class AddLink < Phlex::HTML
      def initialize(href:, count:)
        @href = href
        @count = count
      end

      def view_template
        button = RubyUI::Button.new(variant: :outline, size: :sm).attrs[:class]
        a(href: @href, class: "org-add-link #{button} h-8 gap-1.5 hover:no-underline") do
          plain "Add a space"
          span(class: "tabular-nums #{MUTED}") { @count.to_s }
        end
      end
    end
  end
end
