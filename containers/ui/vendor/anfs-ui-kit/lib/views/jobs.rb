# frozen_string_literal: true

module Views
  # One command run from here and what it has printed so far, under its breadcrumb (Events › the
  # command: the list of commands is gone, anfs-pl69r), with the way back to the page it was run
  # from (its owner's, Job#back); Esc goes there too.
  class JobPanel < Phlex::HTML
    # The list a command's page is under: anfs's ui's Events (Views::Events::PATH), else the app's
    # top; an app sets it (Views::JobPanel.list = ["Events", "/admin/events"])
    class << self
      attr_writer :list

      def list = @list || ["Home", Anfs::UIKit.top.empty? ? "/" : Anfs::UIKit.top]
    end

    def initialize(job:)
      @job = job
    end

    def view_template
      section(id: "job-#{@job.id}", class: "panel", data: { keys_back: @job.back&.first || self.class.list.last }) do
        render Crumbs.new(trail: [self.class.list, [@job.title, nil]])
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
