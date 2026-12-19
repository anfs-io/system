# frozen_string_literal: true

module Views
  # The Resource hub (anfs-nqwgb 6, after Tailscale's console): core's consumer documentation, from
  # the installed core (Anfs::Resources). Its index is docs/README.md (the table of contents) and
  # every document by section; a document's page is it rendered (Views::Markdown, its links the hub's
  # pages), under crumbs, with a link to the file at the source's origin. A mermaid diagram shows as
  # its source (the ui draws none).
  module Resources
    TITLE = "Resource hub"
    # A document's own text, without the heading the page shows as its title
    def self.body(doc) = doc.text.sub(/\A\s*#[ \t]+.+\n/, "")

    def self.markdown(resources, doc)
      Markdown.new(body(doc), class_name: "markdown resource-doc", ids: Anfs::Resources::IDS,
                              links: ->(href) { resources.href(href, from: doc.file) })
    end

    # The file at the origin (On GitHub), when the source's row says where that is
    class OnWeb < Phlex::HTML
      def initialize(url:, label:)
        @url = url
        @label = label
      end

      def view_template
        return unless @url

        a(href: @url, class: "resource-web text-sm", target: "_blank", rel: "noopener noreferrer") do
          plain @label
          svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
              stroke_linejoin: "round", class: "ml-1 inline size-3.5 align-[-2px]", aria_hidden: "true") do |s|
            s.path(d: "M15 3h6v6")
            s.path(d: "M10 14 21 3")
            s.path(d: "M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6")
          end
        end
      end
    end

    # The hub on System: the rail's foot on a desktop; on a phone, here (the System tab)
    # and its sections (hub: Anfs::Resources#contents), as the rail has them
    class Entry < Phlex::HTML
      def initialize(hub: [])
        @hub = hub
      end

      def view_template
        section(id: "resources-link", class: "mb-7", aria_labelledby: "resources-link-h") do
          h2(id: "resources-link-h", class: "mb-2 text-sm font-semibold") { TITLE }
          p(class: "m-0 text-sm") do
            a(href: Anfs::Resources.path) { "core's documentation" }
            plain ": how anfs works, its concepts, guides and the reference, as installed."
          end
          sections
        end
      end

      private

      def sections
        return if @hub.empty?

        ul(class: "resource-sections m-0 mt-2 flex list-none flex-wrap gap-x-4 gap-y-1 p-0 text-sm") do
          @hub.each { |section| li { a(href: Anfs::Resources.path(section.key), class: "pointer-coarse:py-2.5") { section.title } } }
        end
      end
    end

    # /resources: the table of contents, then every document by section
    class Index < Phlex::HTML
      def initialize(resources:)
        @resources = resources
      end

      def view_template
        section(id: "resources", class: "resources mx-auto max-w-3xl") do
          header(class: "page-head") do
            h1 { TITLE }
            origin = @resources.origin
            render OnWeb.new(url: origin&.url(Anfs::Resources::IN_SOURCE), label: origin&.label)
          end
          (doc = @resources.index) ? contents(doc) : missing
        end
      end

      private

      def contents(doc)
        p(class: "text-sm text-muted-foreground") do
          plain "core's documentation, as installed on this machine: #{doc.title}."
        end
        render Resources.markdown(@resources, doc)
        all
      end

      def all
        sections = @resources.sections
        return if sections.empty?

        nav(aria_label: "Every document", class: "resource-all mt-8 border-t border-border pt-4") do
          h2(class: "mb-3 text-sm font-semibold") { "Every document" }
          div(class: "grid gap-4 sm:grid-cols-2") do
            sections.each do |label, docs|
              div do
                h3(class: "mb-1 text-xs font-semibold tracking-wide text-muted-foreground uppercase") { label }
                ul(class: "m-0 list-none p-0 text-sm") do
                  docs.each { |d| li(class: "py-0.5") { a(href: Anfs::Resources.path(d.slug)) { d.title } } }
                end
              end
            end
          end
        end
      end

      def missing
        p(class: "tone-bad") do
          plain "core's docs are not where the ui reads them ("
          code { @resources.dir }
          plain "): compose.yml mounts the installed core's docs/ there (pcm down ui && pcm up ui)."
        end
      end
    end

    # /resources/<section>: a section of the contents (anfs-a4jut) whose directory has no README.md
    # of its own: its heading, and its text in README.md (the intro, its pages with what each is)
    class SectionPage < Phlex::HTML
      def initialize(resources:, section:)
        @resources = resources
        @section = section
      end

      def view_template
        article(id: "resource", class: "resources mx-auto max-w-3xl") do
          render Crumbs.new(trail: [[TITLE, Anfs::Resources.path], [@section.title, nil]])
          header(class: "page-head") do
            h1 { @section.title }
            origin = @resources.origin
            render OnWeb.new(url: origin&.url("#{Anfs::Resources::IN_SOURCE}/README.md"), label: origin&.label)
          end
          render Markdown.new(@section.text, class_name: "markdown resource-doc resource-section",
                                             links: ->(href) { @resources.href(href, from: "README.md") })
        end
      end
    end

    # /resources/<slug>: one document
    class Page < Phlex::HTML
      def initialize(resources:, doc:)
        @resources = resources
        @doc = doc
      end

      def view_template
        article(id: "resource", class: "resources mx-auto max-w-3xl") do
          render Crumbs.new(trail:)
          header(class: "page-head") do
            h1 { @doc.title }
            render OnWeb.new(url: @resources.web(@doc), label: @resources.origin&.label)
          end
          render Resources.markdown(@resources, @doc)
        end
      end

      private

      # Resource hub › its section (the contents' that links it, else its directory's README's page,
      # when it has one) › the document
      def trail
        trail = [[TITLE, Anfs::Resources.path]]
        listed = @resources.contents.find { |s| s.docs.any? { it.file == @doc.file } }
        if listed
          trail << [listed.title, Anfs::Resources.path(listed.key)] unless listed.key == @doc.slug
        elsif (key = @doc.section)
          readme = @resources[key]
          trail << [@resources.section_label(key), (Anfs::Resources.path(key) if readme)]
        end
        trail << [@doc.title, nil]
      end
    end
  end
end
