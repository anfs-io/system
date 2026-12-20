# frozen_string_literal: true

require "pathname"
require "uri"

module Anfs
  # The Resource hub (anfs-nqwgb 6): core's consumer documentation (core/docs: README.md, its table
  # of contents; architecture/, concepts/, guides/, reference/), read from the installed core, so it
  # is offline and the installed version's. compose.yml mounts the source's docs/ read-only at
  # ANFS_UI_DOCS_DIR (/core/docs); on the host (bundle exec puma) it is this checkout's own docs/.
  #
  # A document's slug is its path under docs/ without .md (guides/dsm), a directory's README.md
  # the directory's (reference); docs/README.md is the index. A slug is word segments only (no dot,
  # so no ..), and the file it names must be a regular file under the directory's real path (a link
  # out of it is refused): nothing outside docs/ is ever read.
  #
  # The contents (anfs-a4jut): docs/README.md's `##` sections, in its order, are the hub's sections
  # (the rail's children of Resource hub; a section's home page lists its pages). A section's key is
  # the directory its links are in (architecture), else its heading's words (a mixed one); a section
  # none of whose links is a document here (Elsewhere) is not one. unreached: the documents no link
  # from README.md leads to, through the documents it links (the lint: the contents miss none).
  #
  # Links between the documents are the hub's pages (/resources/...); a link out of docs/ (a
  # package's README) and the GitHub link of each page go to the file at the source's origin, from
  # the Sources kind's row (its url and branch: anfs src list), never a URL written here.
  class Resources
    SLUG = %r{[A-Za-z0-9][A-Za-z0-9_-]*(?:/[A-Za-z0-9][A-Za-z0-9_-]*)*}
    # Where docs/ is in its source, and the source it is (the Sources kind's row)
    IN_SOURCE = "docs"
    SOURCE = "core"
    # The prefix of a document's heading ids (Views::Markdown ids:), clear of the page's own ids
    IDS = "doc-"
    PATH = "/resources"
    SECTIONS = { "releases" => "What's new", "architecture" => "Architecture", "concepts" => "Concepts",
                 "guides" => "Guides", "reference" => "Reference" }.freeze

    # A section of the contents: key (its page's slug), heading, its text under the heading (the
    # intro and the list of its pages, as written) and the documents it links (Docs, in its order)
    Section = Data.define(:key, :title, :text, :docs)

    # slug: its page's (nil: the index); file: under docs/ (guides/dsm.md)
    Doc = Data.define(:slug, :file, :title, :text) do
      def section = slug&.include?("/") ? slug.split("/").first : nil
    end

    # A document's page (nil: the index): the one definition (App's resource_path)
    def self.path(slug = nil) = slug ? "#{PATH}/#{slug}" : PATH

    def self.default_dir = ENV.fetch("ANFS_UI_DOCS_DIR") { File.expand_path("../../../../docs", __dir__) }

    # dir: docs/; store: the toolkit's lists (the Sources row: where it is on the web)
    def initialize(dir: self.class.default_dir, store: nil, source: SOURCE)
      @dir = dir
      @store = store
      @source = source
    end

    def available? = !root.nil?

    def dir = @dir.to_s

    # The index (docs/README.md), or nil
    def index = read("README.md", nil)

    # The document a slug names, or nil
    def [](slug)
      return index if slug.to_s.casecmp?("README")
      return unless slug.to_s.match?(/\A#{SLUG}\z/o)

      ["#{slug}.md", "#{slug}/README.md"].each do |file|
        doc = read(file, slug)
        return doc if doc
      end
      nil
    end

    # Every document but the index, by its file
    def all
      return [] unless root

      Dir.glob("**/*.md", base: root.to_s).sort.filter_map do |file|
        next if file == "README.md"

        slug = file.delete_suffix(".md").delete_suffix("/README")
        self[slug] if slug.match?(/\A#{SLUG}\z/o)
      end
    end

    # The sections (architecture, ...) with their documents, in SECTIONS' order, then any other;
    # [label, [docs]]
    def sections
      all.group_by { section_of(it) }.sort_by { |key, _| [SECTIONS.keys.index(key) || SECTIONS.size, key] }
         .map { |key, docs| [section_label(key), docs.sort_by { [it.file.end_with?("README.md") ? 0 : 1, it.file] }] }
    end

    # Its directory under docs/ ("" at the top)
    def section_of(doc) = doc.file.include?("/") ? doc.file.split("/").first : ""

    def section_label(key) = SECTIONS.fetch(key) { key.empty? ? "Other" : key.tr("_-", "  ").capitalize }

    # Where the source is on the web (nil: its row not read yet, or not a remote that has one)
    def origin
      row = @store&.rows("sources")&.find { it["source"] == @source }
      base = Resources.web(row&.dig("url"))
      Origin.new(base:, branch: row["branch"].to_s.empty? ? "HEAD" : row["branch"]) if base
    end

    # A document's file on the web
    def web(doc) = origin&.url("#{IN_SOURCE}/#{doc.file}")

    # A fragment as the page's heading id ("" for none)
    def self.anchor(fragment) = fragment.to_s.empty? ? "" : "##{IDS}#{fragment}"

    # A link in a document (from: its file) as the page's: another document, its page; a file out of
    # docs/ or not a document, the file at the origin (left as it is when there is none); an anchor
    # under the heading ids' prefix. Any other address (https:, mailto:, /) as it is.
    def href(link, from:)
      return link if link.empty? || link.match?(%r{\A(?:[a-z][a-z0-9+.-]*:|/)}i)

      target, fragment = link.split("#", 2)
      return self.class.anchor(fragment) if target.empty?

      resolve(Pathname.new(File.dirname(from)).join(target).cleanpath.to_s, fragment) || link
    end

    private

    # path (under docs/, cleaned) as its page, else the file at the origin; nil: neither
    def resolve(path, fragment)
      page(path, self.class.anchor(fragment)) || outside(Pathname.new(IN_SOURCE).join(path).cleanpath.to_s, fragment)
    end

    # A document's page, for a path under docs/
    def page(path, anchor)
      return if path.start_with?("../") || path == ".."

      # a document, or a directory (its README.md)
      return unless path.end_with?(".md") || File.extname(path).empty?

      slug = path.delete_suffix(".md").delete_suffix("/README")
      return "#{self.class.path}#{anchor}" if %w[README .].include?(slug)

      "#{self.class.path(slug)}#{anchor}" if self[slug]
    end

    def outside(path, fragment)
      return if path.start_with?("../") || !origin

      origin.url(path) + (fragment.to_s.empty? ? "" : "##{fragment}")
    end

    def root
      @root = nil unless @root&.directory?
      @root ||= Pathname.new(dir).realpath if File.directory?(dir)
    rescue SystemCallError
      nil
    end

    # file (under docs/) as a Doc, when it is a regular file under the directory's real path
    def read(file, slug)
      return unless root

      path = root.join(file)
      real = path.realpath
      return unless real.file? && real.to_s.start_with?("#{root}/")

      text = real.read(encoding: "UTF-8")
      title = text[/\A\s*#[ \t]+(.+?)[ \t#]*$/, 1] || File.basename(file, ".md").tr("_-", "  ").capitalize
      Doc.new(slug:, file:, title:, text:)
    rescue SystemCallError
      nil
    end
  end

  # The contents (anfs-a4jut): README.md's sections, and the lint
  class Resources
    # The contents: README.md's sections that link a document here (Sections), read again when
    # README.md changes
    def contents
      return [] unless (stamp = mtime("README.md"))

      @contents = nil unless @contents_at == stamp
      @contents_at = stamp
      @contents ||= parse_contents(index&.text.to_s)
    end

    # The section a key names (contents'), or nil
    def section(key) = contents.find { it.key == key.to_s }

    # The documents (files under docs/, README.md's own aside) no link from README.md reaches
    def unreached
      return [] unless root

      seen = Set["README.md"]
      queue = ["README.md"]
      while (file = queue.shift)
        links_of(file).each { queue << it if seen.add?(it) }
      end
      Dir.glob("**/*.md", base: root.to_s).sort - seen.to_a
    end

    private

    # README.md's text as Sections: each `## heading` to the next
    def parse_contents(text)
      text.split(/^##[ \t]+/).drop(1).filter_map do |part|
        title, body = part.split("\n", 2)
        title = title.strip.sub(/[ \t#]+\z/, "")
        docs = links_of("README.md", body.to_s).filter_map { self[slug_of(it)] }
        Section.new(key: section_key(title, docs), title:, text: body.to_s.strip, docs:) unless docs.empty?
      end
    end

    # The one directory its documents are in, else its heading's words
    def section_key(title, docs)
      dirs = docs.map { section_of(it) }.uniq
      return dirs.first if dirs.size == 1 && !dirs.first.empty?

      title.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")
    end

    # The documents (files under docs/) a document's links lead to, in its order, once each; none
    # in a fenced block
    def links_of(file, text = read(file, nil)&.text)
      text.to_s.gsub(/^(```|~~~).*?^\1/m, "").scan(/\]\(<?([^)\s>]+)>?(?:\s[^)]*)?\)/).flatten
          .filter_map { document_at(file, it) }.uniq
    end

    # The document (its file under docs/) a relative link in file leads to, or nil
    def document_at(file, link)
      return if link.match?(%r{\A(?:[a-z][a-z0-9+.-]*:|/|#)}i)

      path = Pathname.new(File.dirname(file)).join(link.split("#", 2).first).cleanpath.to_s
      return if path.start_with?("../") || path == ".."

      path = File.join(path, "README.md") if File.extname(path).empty?
      path.sub(%r{\A\./}, "") if path.end_with?(".md") && read(path, nil)
    end

    def slug_of(file) = file == "README.md" ? "README" : file.delete_suffix(".md").delete_suffix("/README")

    def mtime(file)
      root&.join(file)&.mtime
    rescue SystemCallError
      nil
    end
  end

  # Where a source's files are on the web
  class Resources
    # Where the source's files are on the web: https://<host>/<owner>/<repo>, and the branch
    Origin = Data.define(:base, :branch) do
      def host = URI(base).host

      def label = host == "github.com" ? "On GitHub" : "On #{host}"

      # The file (or directory: no extension) at path in the source
      def url(path) = "#{base}/#{File.extname(path).empty? ? "tree" : "blob"}/#{branch}/#{path}"
    end

    # A git remote as its web address: git@host:owner/repo(.git), ssh://[user@]host[:port]/owner/repo,
    # https://host/owner/repo(.git); nil for anything else (a path)
    def self.web(url)
      url = url.to_s.strip.delete_suffix("/").delete_suffix(".git")
      host, path = case url
                   when %r{\Ahttps?://(?:[^@/]+@)?([^/]+)/(.+)\z}, %r{\Assh://(?:[^@/]+@)?([^/:]+)(?::\d+)?/(.+)\z},
                        %r{\A[^@/:]+@([^/:]+):(?!/)(.+)\z}
                     [Regexp.last_match(1), Regexp.last_match(2)]
                   end
      "https://#{host}/#{path}" if host
    end
  end
end
