# frozen_string_literal: true

module WimUi
  # A paged read's rows (wim list --limit N: the SDK's Page, anfs-2osq0, anfs-gptfs Q18), typed as
  # an unpaged read's; an unpaged read's as they are
  def self.page_rows(rows) = rows.is_a?(Anfs::SDK::Page) ? rows.rows : rows

  # The rows of a read up the tree (wim list --up: each row's store, its label), each of a store
  # other than the page's given that store's repo (its own pages, and its writes, are there); a
  # store the ui cannot address keeps the page's
  def self.with_repos(rows, project, projects)
    repos = store_repos.merge(projects.to_h { [it.name, it.repo] }) # a store above in another organisation too
    rows.map do |row|
      repo = repos[row.store]
      with_repo(row, (repo if repo && (project.nil? || repo != project.repo)))
    end
  end

  # wim list's rows with the repo of the store they are from beside the SDK's fields: nil when it
  # is the page's (the typed rows of the SDK, and the ui's own field)
  Item = Anfs::SDK::Result.define(**Anfs::SDK::Tools::Wim::Item::ListResult.specs, repo: nil)
  WITH_REPO = { Anfs::SDK::Tools::Wim::Item::ListResult => Item }.freeze

  # A row of wim list as the plugin's (Item), in this store (a repo id) or the page's (nil)
  def self.with_repo(row, repo = nil)
    return row if row.respond_to?(:repo) && repo.nil?

    WITH_REPO.fetch(row.class) { row.class }.from(row.to_h.merge(repo:))
  end
end
