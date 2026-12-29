# frozen_string_literal: true

# dsm count' answer for the plugin's tests (the ui's rail and Home read it: lib/counts.rb), made
# from the same fixtures the pages read, as dsm makes it from the index: the open questions and
# the owed notices of a store, each its count and first rows, and the store's version. Its shape
# is the one dsm's own tests hold (packages/dsm/tests/counts.bats); the items waiting on the
# person are wim count's (wim's plugin's).
module CountsSupport
  # The key a read of dsm count has in a test's fixtures: the stores asked, three rows each
  def counts_key(*repos) = ["dsm.count", { "store" => repos, "limit" => DsmUi::Counts::LIMIT.to_s }]

  def counts_for(repo, questions: [], notices: [], version: "v1")
    open = questions.select { it["state"] == "open" }
                    .map { it.slice("record_id", "id", "prompt", "asked_at", "asked_by") }
    owed = notices.select { it["owed"] }.map { it.slice("id", "title", "asker", "role", "date", "posted_at") }
    { "repo" => repo, "store" => "anfs", "version" => version, "indexed_at" => "2026-12-22T04:00:00Z",
      "questions" => { "count" => open.size, "rows" => open },
      "notices" => { "count" => owed.size, "rows" => owed } }
  end
end
