# frozen_string_literal: true

# wim count's answer for the plugin's tests (the ui's rail and Home read it: lib/counts.rb), made
# from the same fixtures the pages read, as wim makes it: what waits on the person in a store, its
# count and first rows (packages/wim/tests/counts.bats holds the shape). A store's version, what
# its list is kept by (lib/lists.rb), is dsm count's (with no rows: packages/dsm/tests/counts.bats).
module CountsSupport
  # The key a read of wim count has in a test's fixtures: the stores asked, three rows each
  def counts_key(*repos) = ["wim.count", { "store" => repos, "limit" => WimUi::Counts::LIMIT.to_s }]

  def counts_for(repo, list:)
    waiting = list.select { it["needs"] == "person" && !%w[done dropped].include?(it["state"]) }
                  .map { row(it) }
    { "repo" => repo, "store" => "anfs", "waiting" => { "count" => waiting.size, "rows" => waiting } }
  end

  # A wim count row from a wim list row (the fixture is the list's wire: wim count's keys are FORMAT 3's)
  def row(item)
    { "id" => item["id"], "title" => item["title"], "created_at" => item["created_at"],
      "priority" => item["priority"], "unit_id" => item["unit_id"] }
  end

  # The key of dsm count's read of a store's version, and its answer
  def version_key(repo) = ["dsm.count", { "store" => [repo], "limit" => "0" }]

  def version_for(repo, version = "v1")
    [{ "repo" => repo, "store" => "anfs", "version" => version, "indexed_at" => "2026-12-22T04:00:00Z",
       "questions" => { "count" => 0, "rows" => [] }, "notices" => { "count" => 0, "rows" => [] } }]
  end
end
