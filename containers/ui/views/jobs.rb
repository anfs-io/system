# frozen_string_literal: true

# Its columns are Anfs::Sort's, at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/sort"

module Views
  # Every command run from the dashboard since it started, newest first.
  class JobList < Phlex::HTML
    include Clock

    # What a command started from a kind's rows does, for the empty page. Every kind with an action has one.
    DOES = {
      "sources" => "push a source's unpushed commits",
      "packages" => "install or remove a package",
      "containers" => "start (up) or stop (down) a container",
      "images" => "build a machine image",
      "machines" => "start (up) or stop (down) a machine",
      "spaces" => "install or remove a space",
      "repos" => "clone a space's missing repository",
      "skills" => "install a recorded skill again"
    }.freeze

    HELP = "help-jobs-status"
    # The columns a header sorts by (Anfs::Sort, anfs-6vcb: every command, then paged); none chosen,
    # the newest first
    COLUMNS = [
      Anfs::Sort::Column.new(key: "started", label: "Started", type: "time", value: :started_at.to_proc),
      Anfs::Sort::Column.new(key: "command", label: "Command", value: :title.to_proc),
      Anfs::Sort::Column.new(key: "status", label: "Status", value: :status.to_proc)
    ].freeze

    # may_act: false for a viewer the buttons are not shown to (another machine, without ANFS_UI_REMOTE_ACTIONS).
    # params: the page's query (?page=, ?per=: Anfs::Pager; ?sort=, ?dir=: Anfs::Sort)
    def initialize(jobs:, may_act: true, params: {})
      @jobs = jobs
      @may_act = may_act
      @params = params
    end

    def view_template
      section(id: "jobs", class: "panel") do
        header(class: "page-head") { h1 { "Commands" } }
        p(class: "muted") { "Commands started from this dashboard, newest first; a restart of the ui clears it." }
        next empty if @jobs.empty?

        sort = Anfs::Sort.new(COLUMNS, params: @params)
        pager = Anfs::Pager.new(sort.apply(@jobs), path: "/commands", params: @params)
        div(class: "scroll") do
          render SortSelect.new(sort:, path: "/commands", params: @params, help: [["Status", HELP]])
          table(data: { sort_key: "jobs" }) do
            thead do
              tr do
                COLUMNS.each do |column|
                  render SortHead.new(sort:, key: column.key, href: sort.href("/commands", @params, column.key),
                                      class: "px-3", help: (HELP if column.key == "status"))
                end
              end
            end
            tbody do
              pager.rows.each { |job| job_row(job) }
            end
          end
        end
        render Pager.new(pager:, noun: "commands", label: "Commands pages")
        render Help.new(id: HELP, title: "Commands: Status", terms: Anfs::Jobs::STATUSES.values.reduce({}, :merge),
                        badges: true)
      end
    end
  end

  class JobList
    private

    # This page of the list, as a command's page goes back to it (Anfs::Back)
    def list_path
      @list_path ||= begin
        query = URI.encode_www_form(@params.to_h.slice("page", "per", "sort", "dir"))
        query.empty? ? "/commands" : "/commands?#{query}"
      end
    end

    # What would show here, where to start one, and that a restart clears it.
    def empty
      render RubyUI::Card.new(class: "empty max-w-2xl rounded-lg p-5 shadow-xs") do
        p(class: "mt-0 font-medium") do
          "Nothing yet. Commands you start from this dashboard show here, with their output:"
        end
        ul(class: "space-y-1 pl-5 [&_a]:font-medium [&_a]:underline [&_a]:underline-offset-4") do
          Anfs::KINDS.each_value.select(&:action).each do |kind|
            li do
              a(href: "/#{kind.key}") { kind.label }
              plain ": #{DOES.fetch(kind.key)}"
            end
          end
        end
        p(class: "muted mb-0") { "Commands run in a terminal are not listed." }
        unless @may_act
          p(class: "muted mb-0") do
            plain "This browser sees no buttons: only the machine running the ui does, unless "
            code { "ANFS_UI_REMOTE_ACTIONS=1" }
            plain "."
          end
        end
      end
    end

    # Every cell is a link: on a phone the row is a card, and a tap anywhere
    # on it should open the output.
    def job_row(job)
      href = Anfs::Back.link("/commands/#{job.id}", list_path, plain: "/commands")
      tr do
        td { a(href:) { clock(job.started_at) } }
        td do
          a(href:) { code { job.title } }
          a(href:, class: "reason") { job.output.last } if job.status != "ok" && !job.running? && job.output.any?
        end
        td(class: "status") { a(href:) { render Badge.new(job.status) } }
      end
    end
  end

  # One command and what it has printed so far, under its breadcrumb (Commands › the command),
  # Commands going back to the list as it was (back: its page and order, Anfs::Back)
  class JobPanel < Phlex::HTML
    def initialize(job:, back: nil)
      @job = job
      @back = Anfs::Back.path(back, allowed: ["/commands"], fallback: "/commands")
    end

    def view_template
      section(id: "job-#{@job.id}", class: "panel", data: { keys_back: @back }) do
        render Crumbs.new(trail: [["Commands", @back], [@job.title, nil]])
        header(class: "page-head") do
          h1 { code { @job.title } }
          render Badge.new(@job.status == "failed" && @job.exit_code ? "failed (exit #{@job.exit_code})" : @job.status)
          a(href: @job.back.first, class: "muted") { @job.back.last } if @job.back
        end
        pre(class: "output shadow-xs") { @job.output.join("\n") }
      end
    end
  end
end
