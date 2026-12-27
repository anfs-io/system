# frozen_string_literal: true

require_relative "harnesses"

module Views
  # This host's jobs (agm job list; one: agm job show): one piece of work each, in its own git
  # worktrees on one branch, its scratch and test VMs beside them, in its organisation
  # (organizations/<org>/jobs/<job>: the paths register, anfs-61j5z, anfs-384f5).
  # Admin's: a job is this machine's. Read only: a job is made, merged and removed at a terminal
  # (agm job create, merge, remove), shown as the commands.
  module Jobs
    FRAME = "jobs-page"

    # The jobs: their status, repos and number
    class List < Phlex::HTML
      include Harnesses::Parts

      def initialize(result:, filters:, params: {})
        @result = result
        @filters = filters
        @params = params
      end

      def view_template
        path = paths.jobs_path
        sidebar = Harnesses::Sidebar.new(filters: @filters, id: "job-filters", path:, frame: FRAME,
                                         placeholder: "Search jobs…")
        render Harnesses::ListFrame.new(
          result: @result, filters: @filters, frame: FRAME, sidebar:, noun: "jobs", title: "Jobs",
          table: ->(filters, side) { JobTable.new(filters:, sidebar: side, params: @params) }
        )
      end
    end

    class JobTable < Harnesses::Table
      COLUMNS = [
        Column.new(key: "job", label: "Job", width: "w-56"),
        Column.new(key: "status", label: "Status", width: "w-28"),
        Column.new(key: "repos", label: "Repos", sort: false),
        Column.new(key: "number", label: "Number", width: "w-24 max-sm:hidden")
      ].freeze

      def initialize(**) = super(columns: COLUMNS, name: "jobs", noun: "jobs", **)

      private

      def none_text = @filters.any? ? "No job matches. " : "No job on this machine (agm job create <job> <repo>...). "

      def row(job)
        href = paths.job_path(job.job)
        tr(class: "jobs-row #{Harnesses::ROW}", data: { id: job.job, keys_row: "", href: }) do
          td(class: Harnesses::CELL) do
            a(href:, class: "font-medium") { job.job }
            other = job.branch && job.branch != job.job
            span(class: "ml-2 text-xs #{Harnesses::TERM}") { "branch #{job.branch}" } if other
          end
          td(class: Harnesses::CELL) { badge(job.status) }
          td(class: "#{Harnesses::CELL} #{Harnesses::TERM}") { job.repo_names.join(", ") }
          td(class: "#{Harnesses::CELL} tabular-nums max-sm:hidden") { job.number.to_s }
        end
      end
    end

    # One job: its repos' worktrees, its scratch and test VMs, its variables, what lands and ends it
    class Show < Phlex::HTML
      include Harnesses::Parts

      def initialize(result:, name:)
        @result = result
        @name = name
      end

      def view_template
        render Views::Crumbs.new(trail: [["Jobs", paths.jobs_path], [@name, nil]])
        return failure(@result) unless @result&.ok?

        job = AgmUi.detail(@result)
        article(class: "jobs-job", data: { id: job["job"] }) do
          header(class: "flex flex-wrap items-center gap-x-3 gap-y-1") do
            h1(class: "m-0 text-lg font-semibold") { job["job"].to_s }
            badge(job["status"])
          end
          div(class: "mt-4 grid gap-6 lg:grid-cols-2") do
            properties([["Number", job["number"]], ["Directory", job["dir"]], ["Scratch", job["scratch"]],
                        ["Created", job["created"]]])
            div(class: "flex min-w-0 flex-col gap-3") do
              command("agm job merge #{job["job"]}", "Land it (each repo's main, fast-forward)")
              command("agm job remove #{job["job"]}", "End it (its worktrees, merged branches and scratch)")
            end
          end
          repos(Array(job["repos"]))
          vms(Array(job["vms"]))
        end
      end

      private

      def machines(project) = project["machines"].to_s.empty? ? "none" : project["machines"]

      def entries(list) = list.map { it.respond_to?(:to_h) ? it.to_h.transform_keys(&:to_s) : {} }

      def repos(list)
        section(class: "jobs-repos mt-6") do
          h2(class: "mb-2 text-sm font-semibold") { "Repos" }
          table(class: "w-full text-sm") do
            entries(list).each do |repo|
              tr(class: "jobs-repo #{Harnesses::ROW}", data: { name: repo["name"] }) do
                td(class: "#{Harnesses::CELL} font-medium") { repo["name"] }
                td(class: Harnesses::CELL) { badge(repo["state"]) }
                td(class: "#{Harnesses::CELL} #{Harnesses::TERM}") { "#{repo["ahead"]} ahead of #{repo["main"]}" }
                td(class: "#{Harnesses::CELL} font-mono text-xs max-md:hidden") { repo["path"] }
              end
            end
          end
        end
      end

      # Its test VMs' pmm projects (machines/<name>/pmm.yml in the job), the machines each names
      def vms(list)
        section(class: "jobs-vms mt-6") do
          h2(class: "mb-2 text-sm font-semibold") { "Test VMs" }
          next p(class: "m-0 text-sm #{Harnesses::TERM}") { "None (agm job path #{@name} vms)." } if list.empty?

          properties(entries(list).map { [it["name"], "#{it["path"]} (machines: #{machines(it)})"] })
        end
      end
    end
  end
end
