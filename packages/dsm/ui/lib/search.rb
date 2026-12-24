# frozen_string_literal: true

module DsmUi
  # What dsm search finds (anfs-yntw1, anfs-hw0r8): the words in the stores a reader sees, the
  # page's store and each above it, nearest first, read by dsm from their indexes (FTS5) through
  # the toolkit API; the ui never opens them. The types it finds, in the order the facet lists them
  SEARCH_TYPES = %w[item unit doc qa commit event].freeze
  # How many dsm returns for a page: the facets' counts are over these
  SEARCH_LIMIT = 200

  # A paged read's rows (dsm list|search --limit N: {rows, next_cursor}, anfs-2osq0), typed as the
  # SDK types an unpaged read's (<klass>'s rows); an unpaged read's as they are
  def self.page_rows(rows, klass = Anfs::SDK::Tools::Dsm::SearchResult)
    return rows unless rows.is_a?(Hash) && (rows.key?("rows") || rows.key?(:rows))

    klass.many(Array(rows["rows"] || rows[:rows]))
  end

  # The rows of a read up the tree (dsm list|search --up: each row's store, its label), each of a
  # store other than the page's given that store's repo (its own pages, and its writes, are there);
  # a store the ui cannot address keeps the page's
  def self.with_repos(rows, project, projects)
    repos = store_repos.merge(projects.to_h { [it.name, it.repo] }) # a store above in another organisation too
    rows.map do |row|
      repo = repos[row.store]
      with_repo(row, (repo if repo && (project.nil? || repo != project.repo)))
    end
  end

  # dsm list's rows and dsm search's with the repo of the store they are from beside the SDK's
  # fields: nil when it is the page's (the typed rows of the SDK, and the ui's own field)
  Item = Anfs::SDK::Result.define(**Anfs::SDK::Tools::Dsm::ListResult.specs, repo: nil)
  Found = Anfs::SDK::Result.define(**Anfs::SDK::Tools::Dsm::SearchResult.specs, repo: nil)
  WITH_REPO = { Anfs::SDK::Tools::Dsm::ListResult => Item, Anfs::SDK::Tools::Dsm::SearchResult => Found }.freeze

  # A row of dsm list or search as the plugin's (Item, Found), in this store (a repo id) or the page's (nil)
  def self.with_repo(row, repo = nil)
    return row if row.respond_to?(:repo) && repo.nil?

    WITH_REPO.fetch(row.class) { row.class }.from(row.to_h.merge(repo:))
  end

  # The words of a search as dsm takes them: what was typed, split; none that starts with -
  # (an option's form: every word goes to dsm as an argument, never a flag)
  def self.search_words(query) = query.to_s.split.reject { it.start_with?("-") }.first(20)

  # A result's page in the ui, nil when it has none (a commit, an event): an item's, a unit's, a
  # document's, a question's (its item's, at the question), in the row's store (DsmUi.with_repos)
  def self.result_href(paths, row)
    repo = row.repo
    ref = row.ref.to_s
    case row.type
    when "item" then paths.item_path(ref, repo:) if ID.match?(ref)
    when "unit" then paths.unit_path(ref, repo:)
    when "doc" then doc_href(paths, ref, repo)
    when "qa"
      item, qid = ref.split("#", 2)
      "#{paths.item_path(item, repo:)}#qa-#{qid}" if ID.match?(item.to_s)
    end
  end

  # A document's page: an item's own file is the item's
  def self.doc_href(paths, path, repo)
    return paths.item_path(Regexp.last_match(1), repo:) if path =~ ITEM_FILE

    paths.doc_path(path, repo:)
  end

  # A snippet as [text, marked?] parts: dsm marks what matched with « and »
  def self.snippet_parts(snippet)
    parts = []
    snippet.to_s.split(/(«[^«»]*»)/).each do |part|
      next if part.empty?

      parts << (part.start_with?("«") && part.end_with?("»") ? [part[1..-2], true] : [part, false])
    end
    parts
  end

  # The search page's model: anfs/ui's Anfs::Facets over what dsm found. q is the words dsm
  # looked for, not a filter here (every row matched them); the facets narrow what it found: type,
  # store (when there are two), kind, state, unit. Clear keeps the words.
  class SearchFilters < Anfs::Facets
    facet "type", "Type", fixed: SEARCH_TYPES
    facet "store", "Store"
    facet "kind", "Kind"
    facet "state", "State"
    facet "unit", "Unit"

    def self.link_order = %i[query facets per]

    # The facets in use (the words are the search, not a filter)
    def in_use = active.size

    # Every facet cleared; the words kept
    def cleared(path, **) = href(path, selected: {}, **)

    # A type's choice only when a row has it
    def known(facet)
      values = super
      facet.key == "type" ? values.select { |type| records.any? { it.type == type } } : values
    end

    private

    # dsm matched the words: every row is admitted by them
    def admitted?(_row) = true
  end
end
