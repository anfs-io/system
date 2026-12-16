# frozen_string_literal: true

module Views
  # Every command run from the dashboard since it started, newest first.
  class JobList < Phlex::HTML
    include Sortable
    include Clock
    include ActivityTabs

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

    # may_act: false for a viewer the buttons are not shown to (another machine, without ANFS_UI_REMOTE_ACTIONS).
    # params: the page's query (?page=, ?per=: Anfs::Pager)
    def initialize(jobs:, may_act: true, params: {})
      @jobs = jobs
      @may_act = may_act
      @params = params
    end

    def view_template
      section(id: "jobs", class: "panel") do
        activity_head("/jobs")
        p(class: "muted") { "Commands started from this dashboard, newest first; a restart of the ui clears it." }
        next empty if @jobs.empty?

        pager = Anfs::Pager.new(@jobs, path: "/jobs", params: @params)
        div(class: "scroll") do
          sortable_table("jobs") do
            thead do
              tr do
                sort_header("Started", type: "time")
                sort_header("Command")
                sort_header("Status", help: HELP)
              end
            end
            tbody do
              pager.rows.each { |job| job_row(job) }
            end
          end
        end
        render Pager.new(pager:, noun: "commands", label: "Commands pages")
        render Help.new(id: HELP, title: "Activity: Status", terms: Anfs::Jobs::STATUSES.values.reduce({}, :merge),
                        badges: true)
      end
    end
  end

  class JobList
    private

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
      href = "/jobs/#{job.id}"
      tr do
        td(data: { sort_value: sort_value(job.started_at) }) { a(href:) { clock(job.started_at) } }
        td(data: { sort_value: job.title }) do
          a(href:) { code { job.title } }
          a(href:, class: "reason") { job.output.last } if job.status != "ok" && !job.running? && job.output.any?
        end
        td(class: "status") { a(href:) { render Badge.new(job.status) } }
      end
    end
  end

  # One command and what it has printed so far.
  class JobPanel < Phlex::HTML
    def initialize(job:)
      @job = job
    end

    def view_template
      section(id: "job-#{@job.id}", class: "panel") do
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
