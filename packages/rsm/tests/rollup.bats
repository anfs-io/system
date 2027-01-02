#!/usr/bin/env bats
# rsm run rollup: a parent space's report over the reports of its child spaces, found through dsm
# (the stores whose parent store is the space's), each report's fields read, never the process run
# again; child_report_ids names them, each a store and an id. Run: bats packages/rsm/tests/rollup.bats </dev/null

load helper

setup() {
  rsm_setup
  acme "rsm:\n  reports:\n    - {name: rollup}\n    - {name: eng-only, report: rollup, subspaces: [acme/eng], subspace_report: weekly-summary}\n"
  space acme/eng eng
  space acme/ops ops
  code_repo acme/eng svc
  commit_at spaces/acme/eng/docs -3600 "items" records/eng-a1b2-the-svc.md "$(item eng-a1b2 'The service' plan ready)"
  commit_at spaces/acme/eng/svc 3600 "$(printf 'the svc\n\nDsm-Item: eng-a1b2')" src/svc.rb 'svc\n' README.md 'svc\n'
  commit_at spaces/acme/eng/docs 4000 "$(printf 'done\n\nDsm-Item: eng-a1b2')" records/eng-a1b2-the-svc.md "$(item eng-a1b2 'The service' plan done)"
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
  ( cd "$HOME/spaces/acme/eng/docs" && rsm run weekly-summary --since "2026-12-15 00:00 +08" >/dev/null )
  cd "$HOME/spaces/acme/docs"
}

@test "rollup reads each subspace's reports of the window; one with none is silent; the counts add up" {
  run rsm fact list rollup --json --since "2026-12-15 00:00 +08"
  [ "$status" -eq 0 ]
  eng=$(cd "$HOME/spaces/acme/eng/docs" && dsm record list --type reports --json | jq -r '.[0].id')
  engsid=$(cd "$HOME/spaces/acme/eng/docs" && dsm store show --json | jq -r .id)
  [[ "$eng" =~ ^[0-9a-z]{10}$ ]]   # the store engine's id: it names no store
  [ "$(jf "$output" '.subspaces | map("\(.space):\(.reports | map(.id) | join(","))") | join(" ")')" = "acme/eng:$eng acme/ops:" ]
  [ "$(jf "$output" '.subspaces[0].reports[0] | "\(.report_definition) \(.store_id) \(.fields.claims_count) \(.fields.claim_accuracy)"')" = "anfs/weekly-summary $engsid 1 1" ]
  [[ "$(jf "$output" '.subspaces[0].reports[0].body')" == *"The service"* ]]
  [ "$(jf "$output" '.sources | length')" = 0 ]   # reads: [subspaces]: the space's own repos are not read
  [ "$(jf "$output" '.reconcile.findings | map("\(.check) \(.subject)") | join("|")')" = "silent acme/ops" ]
  [ "$(jf "$output" '.reconcile.counts | "\(.claims) \(.backed) \(.commits)"')" = "1 1 2" ]
  run rsm run rollup --since "2026-12-15 00:00 +08"
  [ "$status" -eq 1 ]
  f=$(dsm record list --type reports --json | jq -r '.[0].path')
  [[ "$f" == */records/*-rollup-2026-12-15.md ]]
  [ "$(yq --front-matter=extract -o=json -I=0 '.child_report_ids' "$f")" = "[{\"store_id\":\"$engsid\",\"record_id\":\"$eng\"}]" ]
  grep -q 'acme/eng: 1 report' "$f"
}

@test "an entry's subspaces: and subspace_report: narrow what it reads" {
  run rsm fact list eng-only --json --since "2026-12-15 00:00 +08"
  [ "$(jf "$output" '.subspaces | map(.space) | join(" ")')" = "acme/eng" ]
  [ "$(jf "$output" '.reconcile.findings | length')" = 0 ]
  file spaces/acme/space.yml 'repositories: []\ndsm:\n  stores:\n    docs: docs\nrsm:\n  reports:\n    - {name: r, report: rollup, subspace_report: digest}\n'
  run rsm fact list r --json --since "2026-12-15 00:00 +08"
  [ "$(jf "$output" '[.subspaces[] | .reports | length] | join(" ")')" = "0 0" ]
}
