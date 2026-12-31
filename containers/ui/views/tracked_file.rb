# frozen_string_literal: true

require "json"
require "rack/utils"

module Views
  # A tracked file or directory of a source or of a space's repository, read-only (anfs-sgokm):
  # /<org>/sources/<label>/<path> and /<org>/<space path>/repos/<repo>/<path>, what `anfs file show
  # --json` read (anfs.file.show: only what git tracks, its secrets refused with a note). A
  # directory lists its entries, Markdown is rendered (?view=source: its lines), code and text are
  # shown with line numbers, each line an anchor (#L12), an image as it is; the raw link is the
  # file's bytes (TrackedFile.raw). No logic but drawing: what is served, and what is refused, is
  # the command's.
  class TrackedFile < Phlex::HTML
    MARKDOWN = /\.(?:md|markdown)\z/i
    def initialize(result:, clone:, path:, view: nil)
      @result = result
      @base = clone.base
      @label = clone.label
      @trail = clone.trail
      @path = path.to_s
      @view = view
    end

    def view_template
      section(id: "tracked-file", class: "panel tracked-file") do
        render Crumbs.new(trail: crumbs)
        next render(SkillFailure.new(result: @result, command: "anfs file show")) unless @result.ok?

        @file = Tracked.fields(@result.rows)
        heading
        if @file["refused"] then refused
        elsif @file["kind"] == "dir" then entries
        else file
        end
      end
    end

    private

    def segments = @path.split("/").reject(&:empty?)

    def href(rel) = rel.empty? ? @base : "#{@base}/#{Rack::Utils.escape_path(rel)}"

    def crumbs
      links = segments.each_index.map { |i| [segments[i], href(segments[0..i].join("/"))] }
      links.last[1] = nil if links.any?
      [*@trail, [@label, (@base unless links.empty?)], *links]
    end

    def heading
      header(class: "page-head block") do
        div(class: "flex flex-wrap items-center gap-3") do
          h1(class: "m-0 text-xl font-semibold [overflow-wrap:anywhere]") { segments.last || @label }
          facts
        end
        code(class: "mt-1 block text-xs text-muted-foreground [overflow-wrap:anywhere]") do
          "#{@file["repository"]}#{"/#{@path}" unless @path.empty?}"
        end
      end
    end

    def facts
      p(class: "m-0 flex flex-wrap items-center gap-x-3 text-sm text-muted-foreground") do
        span { @file["kind"].to_s }
        span(class: "tabular-nums") { "#{@file["lines"]} lines" } if @file["lines"]
        span(class: "tabular-nums") { bytes(@file["size"]) } if @file["size"]
        raw_link if @file["kind"] == "file" && !@file["refused"]
        source_toggle if markdown?
      end
    end

    def raw_link = a(href: "#{href(@path)}?raw=1", class: "text-primary") { "Raw" }

    def source_toggle
      if @view == "source"
        a(href: href(@path), class: "text-primary") { "Rendered" }
      else
        a(href: "#{href(@path)}?view=source", class: "text-primary") { "Source" }
      end
    end

    def bytes(size)
      size = size.to_i
      return "#{size} bytes" if size < 1024
      return format("%.1f KB", size / 1024.0) if size < 1024 * 1024

      format("%.1f MB", size / 1024.0 / 1024)
    end

    def markdown? = @file["kind"] == "file" && !@file["refused"] && !@file["binary"] && MARKDOWN.match?(@path)

    def refused
      render RubyUI::Alert.new(variant: :warning, class: "mt-4 max-w-3xl") do
        render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { "Not shown" }
        render RubyUI::AlertDescription.new(class: "text-sm") { @file["note"].to_s }
      end
    end

    def entries = render(Entries.new(entries: Array(@file["entries"]), base: @base, segments:))

    def file
      text = (@file["content"].to_s.unpack1("m0") unless @file["binary"])
      if @file["binary"] then binary
      elsif markdown? && @view != "source"
        div(class: "mt-4 min-w-0 max-w-3xl") { render Markdown.new(text.dup.force_encoding(Encoding::UTF_8).scrub) }
      else
        render Lines.new(text)
      end
    end

    def binary
      if @file["type"].to_s.start_with?("image/")
        img(src: "#{href(@path)}?raw=1", alt: segments.last.to_s, class: "mt-4 max-w-full rounded-md border")
      else
        p(class: "muted mt-4") { "A binary file: Raw downloads it." }
      end
    end
  end

  # A text's lines, each in its row, its number an anchor (#L<n>) the browser scrolls to and marks
  # (:target)
  class TrackedFile
    class Lines < Phlex::HTML
      NUMBER = "table-cell w-px select-none whitespace-nowrap border-0 px-3 py-0 text-right align-top " \
               "text-muted-foreground tabular-nums"

      def initialize(text)
        @rows = text.to_s.dup.force_encoding(Encoding::UTF_8).scrub.split("\n", -1)
        @rows.pop if @rows.last == ""
      end

      def view_template
        div(class: "tracked-code mt-4 overflow-x-auto rounded-md border") do
          table(class: "m-0 w-full border-collapse font-mono text-xs leading-5") do
            tbody { @rows.each_with_index { |line, index| row(line, index + 1) } }
          end
        end
      end

      private

      def row(line, number)
        # scroll-mt: a targeted line clears the sticky top bar; table-row and table-cell: a table still
        # on a phone (a panel's rows are its list's cards there)
        tr(id: "L#{number}", class: "table-row scroll-mt-20 border-0 p-0 target:bg-muted") do
          td(class: NUMBER) { a(href: "#L#{number}", class: "text-muted-foreground no-underline") { number.to_s } }
          td(class: "table-cell border-0 px-3 py-0 align-top") do
            pre(class: "m-0 bg-transparent p-0 whitespace-pre") { line }
          end
        end
      end
    end
  end

  # What the tracked pages share: the clone a page is of, a command's answer read, the raw bytes
  module Tracked
    # The raw bytes' headers: nothing in them runs (a sandbox, no script, no sniffing)
    RAW_POLICY = "default-src 'none'; img-src 'self' data:; style-src 'unsafe-inline'; sandbox"

    # The clone a page is of: its repository (a source's id, or a space's repository's), its page
    # (base: /anfs/sources/kernel), its name, the crumbs before it, and whether it is a source
    Clone = Data.define(:repository, :base, :label, :trail, :source) do
      def initialize(repository:, base:, label:, trail:, source: false) = super
    end

    module_function

    # A command's answer as a Hash of strings (an SDK result, typed or not)
    def fields(rows)
      hash = rows.respond_to?(:to_h) ? rows.to_h : {}
      JSON.parse(JSON.generate(hash))
    end

    # The raw response's body, its headers set on response: the bytes as read (text as UTF-8
    # text/plain, an image as its type, anything else a download); nil when there are none
    def raw(response, fields)
      return if fields["refused"] || fields["kind"] != "file" || fields["content"].nil?

      type = fields["type"].to_s
      type = "text/plain; charset=utf-8" if type.empty? || type.start_with?("text/")
      response["content-type"] = type
      response["content-security-policy"] = RAW_POLICY
      response["x-content-type-options"] = "nosniff"
      response["cache-control"] = "private, no-store"
      response["content-disposition"] = "attachment" if type == "application/octet-stream"
      fields["content"].to_s.unpack1("m0")
    end
  end

  class TrackedFile
    # A directory's tracked entries, directories first, each at its page; one whose name is a
    # secret's, a link or a submodule named, never linked
    class Entries < Phlex::HTML
      def initialize(entries:, base:, segments:)
        @entries = entries
        @base = base
        @segments = segments
      end

      def view_template
        return p(class: "muted mt-4") { "Nothing tracked here." } if @entries.empty?

        ul(class: "tracked-entries mt-4 max-w-3xl divide-y rounded-md border p-0 list-none") do
          @entries.each { entry(it) }
        end
      end

      private

      def entry(row)
        name = row["name"].to_s
        li(class: "flex min-h-11 items-center gap-2 px-3 py-1.5") do
          span(class: "w-5 shrink-0 text-muted-foreground", aria_hidden: "true") { row["kind"] == "dir" ? "▸" : "·" }
          if row["secret"] || %w[link submodule].include?(row["kind"])
            span(class: "text-muted-foreground [overflow-wrap:anywhere]") { name }
            span(class: "text-xs text-muted-foreground") { row["secret"] ? "not shown" : row["kind"].to_s }
          else
            href = "#{@base}/#{Rack::Utils.escape_path([*@segments, name].join("/"))}"
            a(href:, class: "[overflow-wrap:anywhere]") { "#{name}#{"/" if row["kind"] == "dir"}" }
          end
        end
      end
    end
  end
end
