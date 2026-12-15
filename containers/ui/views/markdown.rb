# frozen_string_literal: true

module Views
  # Markdown as HTML (kramdown, pure Ruby), for text a tool hands over: a chorus item's sections.
  # The text is not trusted: raw HTML in it is shown as its text (a tag's content kept, the tag and
  # its attributes dropped; comments dropped), kramdown's raw output ({::nomarkdown}) is text, an
  # on* attribute is dropped, and a link whose address is not http(s), mailto, a path or an anchor
  # loses it. ``` fences are read as kramdown's ~~~. A task line (`- [x] T001`) shows a box.
  # Headings get no ids (the page has its own).
  class Markdown < Phlex::HTML
    UNSAFE = %i[html_element].freeze
    DROPPED = %i[xml_comment xml_pi html_doctype].freeze
    LINK = %r{\A(?:https?://|mailto:|/|#|\.|[^:]*\z)}i
    BOX = /\A\[([ xX])\] /

    def initialize(text, class_name: "markdown")
      @text = text.to_s
      @class = class_name
    end

    def view_template
      div(class: @class) { raw(safe(self.class.html(@text))) }
    end

    FENCE = /^([ \t]*)```+[ \t]*([\w+-]*)[ \t]*$/

    def self.html(text)
      # Here, not at load: a running dev container on an image from before kramdown (its Gemfile
      # changed: pcm down ui, podman rmi localhost/anfs-ui:dev, pcm up ui) still loads views/
      require "kramdown"
      source = text.gsub(FENCE) { "#{Regexp.last_match(1)}~~~ #{Regexp.last_match(2)}".rstrip }
      doc = Kramdown::Document.new(source, input: "kramdown", auto_ids: false, smart_quotes: %w[apos apos quot quot])
      clean(doc.root)
      doc.to_html
    end

    # Each child kept, made text, unwrapped or dropped, all the way down
    def self.clean(element)
      element.children = element.children.flat_map do |child|
        next [] if DROPPED.include?(child.type)
        next [Kramdown::Element.new(:text, child.value.to_s)] if child.type == :raw

        clean(child)
        UNSAFE.include?(child.type) ? child.children : [scrub(child)]
      end
    end

    def self.scrub(child)
      %w[href src].each { |name| child.attr.delete(name) unless LINK.match?(child.attr.fetch(name, "")) }
      child.attr.delete_if { |name, _| name.start_with?("on") }
      box(child) if child.type == :li
      child
    end

    # A task line's [ ] or [x] as a box
    def self.box(item)
      text = item.children.first&.then { it.type == :p ? it.children.first : it }
      return unless text&.type == :text && (match = BOX.match(text.value))

      text.value = "#{match[1] == " " ? "☐" : "☑"} #{match.post_match}"
    end
  end
end
