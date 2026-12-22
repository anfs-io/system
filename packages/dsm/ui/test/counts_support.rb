# frozen_string_literal: true

# dsm counts' answer for the plugin's tests (the ui's rail and Home read it: lib/counts.rb), made
# from the same fixtures the pages read, as dsm makes it from the index: what waits on the person,
# the open questions and the owed notices of a store, each its count and first rows, and the
# store's version. Its shape is the one test/counts_shape_test.rb's recorded sample and dsm's own
# tests (packages/dsm/tests/counts.bats) hold.
module CountsSupport
  # The key a read of dsm counts has in a test's fixtures: the stores asked, ten rows each
  def counts_key(*repos) = ["dsm.counts", { "repo" => repos, "limit" => DsmUi::Counts::LIMIT.to_s }]

  def counts_for(repo, list:, questions: [], notices: [], version: "v1")
    waiting = list.select { it["needs"] == "person" && !%w[done dropped].include?(it["state"]) }
                  .map { it.slice("id", "title", "created", "priority", "unit") }
    open = questions.select { it["state"] == "open" }.map { it.slice("item", "id", "prompt", "asked_at", "asked_by") }
    owed = notices.select { it["owed"] }.map { it.slice("id", "title", "asker", "role", "date", "published_at") }
    { "repo" => repo, "store" => "anfs", "version" => version, "indexed_at" => "2026-12-22T04:00:00Z",
      "waiting" => { "count" => waiting.size, "rows" => waiting },
      "questions" => { "count" => open.size, "rows" => open },
      "notices" => { "count" => owed.size, "rows" => owed } }
  end
end
