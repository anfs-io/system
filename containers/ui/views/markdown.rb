# frozen_string_literal: true

module Views
  # Markdown as HTML: GitHub-flavoured (kramdown with kramdown-parser-gfm, pure Ruby), for text a
  # tool hands over (a chorus item's sections). Items are hard-wrapped at about 100 columns, so GFM's
  # rules are the ones that read them right: a list may follow a line with no blank line, a code span
  # may cross a line break, a line break is a space (hard_wrap: false), ``` fences and tables are
  # GFM's; no smart typography (`--` stays two hyphens, quotes stay straight). A table is put in its
  # own scroll box (.markdown-table), so a wide one never widens the page on a phone.
  #
  # The text is not trusted: raw HTML in it is shown as its text (a tag's content kept, the tag and
  # its attributes dropped; comments dropped), kramdown's raw output ({::nomarkdown}) is text, an
  # on* attribute is dropped, and a link whose address is not http(s), mailto, a path or an anchor
  # loses it. A task line (`- [x] T001`) shows a box. Headings get no ids (the page has its own),
  # unless ids: gives them GitHub's, under that prefix (a document's: the Resource hub's "doc-"), so
  # its own #anchors work. links: a block each link's address goes through after the check, for a
  # page that knows where its relative links lead (the Resource hub's, anfs-nqwgb 6).
  #
  # A ```mermaid fence is a diagram (anfs-zc5w2): its code block in a .diagram box with the diagram
  # controller (public/controllers/diagram_controller.js), which draws it with the vendored mermaid,
  # loaded only on a page that has one. Until it is drawn, and if it cannot be, the source shows.
  class Markdown < Phlex::HTML
    UNSAFE = %i[html_element].freeze
    DROPPED = %i[xml_comment xml_pi html_doctype].freeze
    LINK = %r{\A(?:https?://|mailto:|/|#|\.|[^:]*\z)}i
    BOX = /\A\[([ xX])\] /
    OPTIONS = { input: "GFM", hard_wrap: false, auto_ids: false, gfm_quirks: %i[paragraph_end no_auto_typographic],
                smart_quotes: %w[apos apos quot quot] }.freeze

    def initialize(text, class_name: "markdown", ids: nil, links: nil)
      @text = text.to_s
      @class = class_name
      @ids = ids
      @links = links
    end

    def view_template
      div(class: @class) { raw(safe(self.class.html(@text, ids: @ids, links: @links))) }
    end

    def self.html(text, ids: nil, links: nil)
      # Here, not at load: a running dev container on an image from before these gems (its Gemfile
      # changed: pcm build ui && pcm up ui) still loads views/
      require "kramdown"
      require "kramdown-parser-gfm"
      options = ids ? OPTIONS.merge(auto_ids: true, auto_id_prefix: ids) : OPTIONS
      doc = Kramdown::Document.new(text, **options)
      clean(doc.root, links)
      doc.to_html
    end

    # Each child kept, made text, unwrapped or dropped, all the way down
    def self.clean(element, links = nil)
      element.children = element.children.flat_map do |child|
        next [] if DROPPED.include?(child.type)
        next [text(child)] if child.type == :raw || checkbox?(child)

        clean(child, links)
        next child.children if UNSAFE.include?(child.type)

        [enclose(scrub(child, links))]
      end
    end

    # A table in its scroll box, a diagram in its own, anything else as it is
    def self.enclose(child)
      return table(child) if child.type == :table
      return diagram(child) if diagram?(child)

      child
    end

    # A link's address as the page's block makes it (links: nil, as it is), checked again after (scrub)
    def self.link(child, links)
      return unless links && child.type == :a && LINK.match?(href = child.attr["href"].to_s)

      child.attr["href"] = links.call(href).to_s
    end

    # Raw output as its text; GFM's task box as ours
    def self.text(child)
      return Kramdown::Element.new(:text, child.value.to_s) if child.type == :raw

      Kramdown::Element.new(:text, child.attr.key?("checked") ? "☑ " : "☐ ")
    end

    def self.scrub(child, links = nil)
      link(child, links)
      %w[href src].each { |name| child.attr.delete(name) unless LINK.match?(child.attr.fetch(name, "")) }
      child.attr.delete_if { |name, _| name.start_with?("on") }
      box(child) if child.type == :li
      # a code span across a hard wrap: the break is a space (GFM)
      child.value = child.value.gsub(/[ \t]*\n[ \t]*/, " ") if child.type == :codespan
      child
    end

    # GFM's task-list box (an <input> it writes into the text), which the cleaning would drop
    def self.checkbox?(child)
      child.type == :html_element && child.value == "input" &&
        child.attr["class"].to_s.include?("task-list-item-checkbox")
    end

    # A table in its own scroll box: a wide one scrolls inside the page, not the page
    def self.table(child)
      box = Kramdown::Element.new(:html_element, "div", { "class" => "markdown-table" }, category: :block)
      box.children << child
      box
    end

    def self.diagram?(child) = child.type == :codeblock && child.options[:lang].to_s.casecmp?("mermaid")

    # A diagram's source in its box, the controller's to draw
    def self.diagram(child)
      attrs = { "class" => "diagram", "data-controller" => "diagram" }
      box = Kramdown::Element.new(:html_element, "div", attrs, category: :block)
      box.children << child
      box
    end

    # A task line's [ ] or [x] as a box (kramdown's input; GFM's is checkbox?)
    def self.box(item)
      text = item.children.first&.then { it.type == :p ? it.children.first : it }
      return unless text&.type == :text && (match = BOX.match(text.value))

      text.value = "#{match[1] == " " ? "☐" : "☑"} #{match.post_match}"
    end
  end
end
