#!/usr/bin/env bats
# rsm run: the window from the last report, the record in the store (Quire's document of kind
# report: its id the store's, its fields the window, counts, findings, scores, flat and in the
# kind's order), the
# narrative (a stub: no model is ever called), the checks, waits:, misses, rsm validate and
# history. Run: bats packages/rsm/tests/run.bats </dev/null

load helper
setup() { rsm_setup; acme; }

SINCE="2026-12-15 00:00 +08"

fm() { yq --front-matter=extract -o=json -I=0 '.' "$1"; }

# The <n>th report of the store (0: the oldest, by its window's end; -1 the latest), its path in
# the store, as dsm lists the records of type reports
report() {
  dsm record list --type reports --json |
    jq -r --argjson n "${1:-0}" 'sort_by(.fields.window_to_at) | .[$n].path // empty' | sed "s|^$PWD/||"
}

@test "no narrative command: rsm writes the counted sections; the fields for agents; dsm reads it" {
  run rsm run weekly-summary --since "$SINCE"
  [ "$status" -eq 1 ]   # written, with findings
  F=$(report)
  # its file: the kind's place, reports/<id>-<slug>, the id the store's, the slug its derived name's
  [[ "$F" =~ ^reports/(acme-[0-9a-z]+)-weekly-summary-2026-12-15\.md$ ]]
  id="${BASH_REMATCH[1]}"
  [[ "$output" == *"$id"*"written"*"2 findings"*"$F"* ]]
  sid=$(dsm store show --json | jq -r .id)
  [ "$(fm "$F" | jq -r '"\(.type) \(.kind) \(.id) \(.report_definition) \(.entry) \(.space_id) \(.store_id) \(.audience) \(.generated.by) \(.created_at)"')" = "document report $id anfs/weekly-summary weekly-summary acme $sid owner rsm 2026-12-15T06:00:00+08:00" ]
  [ "$(fm "$F" | jq -r 'keys_unsorted[0:3] | join(",")')" = "type,kind,id" ]
  [ "$(fm "$F" | jq -r '"\(.window_from_at) \(.window_to_at) \(.window_to_commits | keys | join(","))"')" = "2026-12-15T00:00:00+08:00 2026-12-15T06:00:00+08:00 app,docs" ]
  [ "$(fm "$F" | jq -r '"\(.item_ids | join(",")) \(.done_item_ids | join(",")) \(.blocking_count) \(.minor_count) \(.claim_accuracy) \(.coverage) \(.claims_count) \(.commits_count)"')" = "acme-d0n1,acme-n0ev acme-d0n1,acme-n0ev 1 1 0.5 0.67 2 3" ]
  # flat (no map of rsm's own: OKF's generated only), in Quire's order; every key Quire's kind report's
  [ "$(fm "$F" | jq -r 'to_entries | map(select(.value | type == "object") | .key) | join(",")')" = "generated,window_from_commits,window_to_commits" ]
  order=$(quire show document --kind report --json | jq -c '.fields')
  [ "$(fm "$F" | jq -c --argjson o "$order" 'keys_unsorted | map(. as $k | $o | index($k))')" = "$(fm "$F" | jq -c --argjson o "$order" 'keys_unsorted | map(. as $k | $o | index($k)) | sort')" ]
  [ "$(fm "$F" | jq -c --argjson o "$order" 'keys_unsorted - $o')" = "[]" ]
  grep -qx '# Weekly summary' "$F"
  grep -qx '\*\*Period: 15 Dec 2026, 00:00 → 15 Dec 2026, 06:00 (+08)\*\*' "$F"
  # weekly-summary's checks have internals: its counted sections name no id; its appendix the counts
  grep -qx -- '- The API' "$F"
  grep -qx '1 blocking, 1 minor.' "$F"
  run grep -c 'acme-' <(sed '1,/^---$/d' "$F" | sed '1,/^---$/d')
  [ "$output" = 0 ]
  # the store's records read it: a report, its items its links; no document; validate clean of it
  run dsm record list --type reports --json
  [ "$(jf "$output" '.[0] | "\(.id) \(.type) \(.fields.item_ids | join(","))"')" = "$id reports acme-d0n1,acme-n0ev" ]
  run dsm doc list --kind report --json
  [ "$(jf "$output" 'length')" = 0 ]
  run dsm validate
  [[ "$output" != *"$F"* ]]
}

@test "list and show: the reports written, by id, their name derived; the view's rows as dsm's" {
  rsm run weekly-summary --since "$SINCE" || true
  F=$(report)
  id=$(fm "$F" | jq -r .id)
  run rsm list
  [ "$status" -eq 0 ]
  [ "$output" = "$id"$'\tWeekly summary, 2026-12-15\tweekly-summary\t2\t0.67' ]
  run rsm list --json
  [ "$(jf "$output" '.[0] | "\(.id) \(.report_definition) \(.window_to_at) \(.blocking_count) \(.claim_accuracy) \(.item_ids | join(","))"')" = "$id anfs/weekly-summary 2026-12-15T06:00:00+08:00 1 0.5 acme-d0n1,acme-n0ev" ]
  [ "$(jf "$output" '.[0].path')" = "$PWD/$F" ]
  # when it was written (generated.at) and its window's items done, dropped and added, as written
  [ "$(jf "$output" '.[0].generated_at')" = "$(fm "$F" | jq -r .generated.at)" ]
  [ "$(jf "$output" '.[0] | [.done_item_ids, .dropped_item_ids, .added_item_ids] | map(join(",")) | join(" ")')" = "$(fm "$F" | jq -r '[.done_item_ids, .dropped_item_ids, .added_item_ids] | map(. // [] | join(",")) | join(" ")')" ]
  # the rows are the view's, as dsmd answers dsm.record.list {view: rsm}: the report as written
  # (Quire's fields), what rsm derives, in the list's cells
  local keys='map({id, name, entry, findings_count, coverage, report_definition, blocking_count, claim_accuracy, item_ids, generated_at, path, url, version})'
  [ "$(jq -c "$keys" <<< "$output")" = "$(dsm record list --view rsm --json | jq -c "$keys")" ]
  # Quire's fields of the report, every one a key (trinket, anfs-y3nnh): its findings as written
  [ "$(jf "$output" '.[0].findings | length')" = 2 ]
  [ "$(jf "$output" '.[0] | has("missed_findings") and has("child_report_ids") and has("generated")')" = true ]
  run rsm list nothing
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run rsm show "$id"
  [ "$status" -eq 0 ]
  [[ "$output" == "Report: $id"$'\n'"Name: Weekly summary, 2026-12-15"* ]]
  [[ "$output" == *"Report definition: anfs/weekly-summary"* ]]
  run rsm show "$id" --json
  [ "$(jf "$output" '"\(.name) \(.window_from_at) \(.coverage) \(.findings | map(.check) | join(","))"')" = "Weekly summary, 2026-12-15 2026-12-15T00:00:00+08:00 0.67 claim,untrailered" ]
  [ "$(jf "$output" '.generated_at')" = "$(fm "$F" | jq -r .generated.at)" ]
  run rsm show "$F" --json
  [ "$(jf "$output" '.id')" = "$id" ]
  run rsm show acme-nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"next: rsm list"* ]]
}

@test "report-type show is gone: a report's type is Quire's document (wim type show document)" {
  run rsm report-type show
  [ "$status" -eq 64 ]
}

@test "migrate: a store's reports written type: report move to type: document, kind: report, once" {
  rsm run weekly-summary --since "$SINCE" || true
  F=$(report)
  id=$(fm "$F" | jq -r .id)
  # as written before Quire 3: type: report, no kind
  dsm record update "$id" type=report kind=- >/dev/null
  [ "$(fm "$F" | jq -r '"\(.type) \(.kind)"')" = "report null" ]
  run rsm validate "$id" --json
  [ "$(jq -r 'map(select(.rule == "quire.type")) | .[0] | "\(.status) \(.fix)"' <<< "$output")" = "warn rsm migrate" ]
  run rsm migrate -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"$F"*"update"*"plan"* ]]
  [ "$(fm "$F" | jq -r .type)" = report ]
  run rsm migrate -y --commit --item acme-d0n1
  [ "$status" -eq 0 ]
  [ "$(fm "$F" | jq -r '"\(.type) \(.kind) \(.id) \(.entry)"')" = "document report $id weekly-summary" ]
  [ "$(git log -1 --format=%s)" = "reports: Quire 3 (type: document, kind: report)" ]
  git log -1 --format=%B | grep -qx 'Dsm-Item: acme-d0n1'
  [ -z "$(git status --porcelain -- "$F")" ]
  run rsm validate "$id" --json
  [ "$(jq -r 'map(select(.rule | startswith("quire."))) | length' <<< "$output")" = 0 ]
  run rsm migrate
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to move"* ]]
}

@test "the next report starts where the last ended, from the commits it read up to; misses counted" {
  rsm run weekly-summary --since "$SINCE" || true
  F=$(report)
  export _RSM_NOW=$(( T0 + 9 * 3600 ))
  commit_at spaces/acme/app $(( 8 * 3600 )) "$(printf 'later\n\nDsm-Item: acme-0pen')" src/later.rb 'l\n'
  run rsm run weekly-summary
  f=$(report 1)
  [ -f "$f" ] && [ "$f" != "$F" ]
  [ "$(fm "$f" | jq -r '.window_from_at')" = "2026-12-15T06:00:00+08:00" ]
  [ "$(fm "$f" | jq -c '.window_from_commits')" = "$(fm "$F" | jq -c '.window_to_commits')" ]
  [ "$(fm "$f" | jq -r '"\(.commits_count) \(.misses_count) \(.missed_findings | length)"')" = "1 0 0" ]
  # a finding the last report did not list, found now for its window, is a miss
  yq --front-matter=process -i '.findings |= map(select(.check != "untrailered"))' "$F"
  export _RSM_NOW=$(( T0 + 10 * 3600 ))
  commit_at spaces/acme/app $(( 9 * 3600 + 600 )) "$(printf 'more\n\nDsm-Item: acme-0pen')" src/more.rb 'm\n'
  run rsm run weekly-summary
  f=$(report 2)
  [ "$(fm "$f" | jq -r '"\(.misses_count) \(.missed_findings | join(","))"')" = "0 " ]
  run rsm list --json
  [ "$(jf "$output" 'map(.window_to_at[11:16]) | join(" ")')" = "06:00 09:00 10:00" ]
  [ "$(jf "$output" '.[0] | "\(.findings_count) \(.coverage) \(.claim_accuracy)"')" = "2 0.67 0.5" ]
}

@test "misses: the last report's window reconciled again finds what it did not list" {
  rsm run weekly-summary --since "$SINCE" || true
  F=$(report)
  # its list edited down: what it should have caught
  yq --front-matter=process -i '.findings |= map(select(.check != "untrailered"))' "$F"
  export _RSM_NOW=$(( T0 + 9 * 3600 ))
  commit_at spaces/acme/app $(( 8 * 3600 )) "$(printf 'later\n\nDsm-Item: acme-0pen')" src/later.rb 'l\n'
  run rsm run weekly-summary
  f=$(report 1)
  [ "$(fm "$f" | jq -r '"\(.misses_count) \(.missed_findings | join(","))"')" = "1 untrailered:app" ]
}

@test "misses: a window's facts never go to jq as an argument (a release's 500 commits are past ARG_MAX)" {
  rsm run weekly-summary --since "$SINCE" || true
  F=$(report)
  yq --front-matter=process -i '.findings |= map(select(.check != "untrailered"))' "$F"
  export _RSM_NOW=$(( T0 + 9 * 3600 ))
  commit_at spaces/acme/app $(( 8 * 3600 )) "$(printf 'later\n\nDsm-Item: acme-0pen')" src/later.rb 'l\n'
  # a jq that refuses a JSON value over 1000 bytes as an argument, as the kernel refuses one past ARG_MAX
  local real; real=$(command -v jq)
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in [{[]*) (( ${#a} <= 1000 )) || { echo "jq: Argument list too long" >&2; exit 126; } ;; esac; done\nexec %q "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/jq"
  chmod +x "$BATS_TEST_TMPDIR/bin/jq"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run rsm run weekly-summary
  [ "$status" -eq 0 ]
  f=$(report 1)
  [ "$(fm "$f" | jq -r '"\(.misses_count) \(.missed_findings | join(","))"')" = "1 untrailered:app" ]
}

@test "the narrative: the prompt (rules, the definition, the example, the facts), its environment; checks retried" {
  narrator
  run rsm run weekly-summary --since "$SINCE"
  [ "$status" -eq 1 ]
  p=$(cat "$BATS_TEST_TMPDIR/prompt-1")
  [[ "$p" == *"State nothing the facts do not support"* ]]
  [[ "$p" == *"## This report: Weekly summary"* ]]
  [[ "$p" == *"Its reader: the space's owner."* ]]
  [[ "$p" == *"## Highlights"* ]]
  [[ "$p" == *'"subject": "a fix with no item"'* || "$p" == *'"subject":"a fix with no item"'* ]]
  [[ "$(cat "$BATS_TEST_TMPDIR/narrate-pwd")" != "$HOME"* ]]
  [ "$(cat "$BATS_TEST_TMPDIR/narrate-env")" = "$(printf 'RSM_AUDIENCE=owner\nRSM_ENTRY=weekly-summary\nRSM_REPORT=weekly-summary')" ]
  F=$(report)
  grep -qx -- '- \*\*The interface is in.\*\*' "$F"
  # the next one has the last as its example
  export _RSM_NOW=$(( T0 + 9 * 3600 ))
  commit_at spaces/acme/app $(( 8 * 3600 )) "$(printf 'later\n\nDsm-Item: acme-0pen')" src/later.rb 'l\n'
  rsm run weekly-summary || true
  [[ "$(cat "$BATS_TEST_TMPDIR/prompt-2")" == *"<example>"*"The interface is in."*"</example>"* ]]
}

@test "the checks: internals and trace refused, asked again with the findings; what is left is a finding" {
  narrator
  export ANFS_RSM_RETRIES=1
  narrative '## Highlights\n\n- The `app` tool shipped (acme-zz99, abc1234).\n'
  run rsm run weekly-summary --since "$SINCE"
  [ "$status" -eq 1 ]
  [[ "$(cat "$BATS_TEST_TMPDIR/prompt-2")" == *"Your previous draft failed these checks"*"code: \`app\`"* ]]
  F=$(report)
  id=$(fm "$F" | jq -r .id)
  [ "$(fm "$F" | jq -r '[.findings[] | select(.check == "narrative") | .subject] | unique | join(",")')" = "commit,internals,item" ]
  # rsm validate: the same rules, the written report's rows (piped: every row), by its id or path
  run rsm validate "$id"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'internals\tfail\tcode: `app`'* ]]
  [[ "$output" == *$'trace.commit\tfail\tabc1234 is no commit of the window'* ]]
  run rsm report validate "$F" --json
  [ "$(jq -r '[.[] | .rule] | unique | join(",")' <<< "$output")" = "internals,trace.commit,trace.item" ]
  [ "$(jq -r '.[0].fix' <<< "$output")" = "rsm run weekly-summary -f" ]
  run rsm check "$F"
  [ "$status" -eq 64 ]
}

@test "a failing or silent narrative command writes nothing; -n says what it would do; an existing end is 73" {
  export ANFS_RSM_NARRATIVE=false
  run rsm run weekly-summary --since "$SINCE"
  [ "$status" -eq 1 ]
  [[ "$output" == *"the narrative command exited 1"* ]]
  [ -z "$(report)" ]
  unset ANFS_RSM_NARRATIVE
  run rsm run weekly-summary --since "$SINCE" -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"would write"*"findings: 1 blocking, 1 minor"*"narrative: none"* ]]
  [ -z "$(report)" ]
  rsm run weekly-summary --since "$SINCE" || true
  F=$(report) id=$(fm "$(report)" | jq -r .id)
  run rsm run weekly-summary --since "$SINCE"
  [ "$status" -eq 73 ]
  [[ "$output" == *"$id"*"the same end"* ]]
  # -f: replaced in place, its id and file kept
  run rsm run weekly-summary --since "$SINCE" -f
  [ "$status" -eq 1 ]
  [ "$(report)" = "$F" ] && [ "$(report -1)" = "$F" ]
  [ "$(fm "$F" | jq -r .id)" = "$id" ]
}

@test "waits: blocking holds the report while a blocking finding is open; nothing done, nothing written" {
  file spaces/acme/space.yml 'repositories: []\ndsm:\n  stores:\n    docs: docs\nrsm:\n  reports:\n    - {name: weekly, report: weekly-summary, waits: blocking}\n'
  run rsm run weekly --since "$SINCE"
  [ "$status" -eq 1 ]
  [[ "$output" == *"held"*"waits: blocking"* ]]
  [[ "$output" == *"blocking claim acme-n0ev"* ]]
  [ -z "$(report)" ]
  run rsm run weekly --since "2026-12-15 05:00 +08"
  [ "$status" -eq 0 ]
  [[ "$output" == *"skipped"*"nothing done"* ]]
}

@test "--commit commits the report alone; --json says its id, name and path" {
  printf 'x\n' > stray.txt
  run rsm run weekly-summary --since "$SINCE" --commit --json
  F=$(report)
  [ "$(jq -r 'select(.result) | .result.path' <<< "$output" | sed "s|^$PWD/||")" = "$F" ]
  [ "$(jq -r 'select(.result) | "\(.result.id) \(.result.name)"' <<< "$output")" = "$(fm "$F" | jq -r .id) Weekly summary, 2026-12-15" ]
  [ "$(git log -1 --format=%s)" = "report: weekly-summary, 15 Dec 2026, 00:00 → 15 Dec 2026, 06:00 (+08)" ]
  [ "$(git show --name-only --format= HEAD)" = "$F" ]
  [ "$(git status --porcelain)" = "?? stray.txt" ]
}

@test "run --due: the entries whose schedule: is due, once (anfsd runs it); -a every store; a wrong schedule warned" {
  printf 'rsm:\n  reports:\n    - {name: weekly, report: weekly-summary, schedule: "daily 06:00", since: 6h}\n    - {name: never, report: weekly-summary}\n    - {name: odd, report: weekly-summary, schedule: hourly}\n' >> "$HOME/spaces/acme/space.yml"
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
  run rsm run --due
  [ "$status" -eq 1 ]   # odd's schedule
  [[ "$output" == *"odd: schedule: hourly"* ]]
  [[ "$output" == *"written"*"reports/acme-"*"-weekly-summary-2026-12-15.md"* ]]
  [[ "$output" != *"never"* ]]
  run rsm run --due -a
  [[ "$output" == *"nothing is due"* ]]
  export _RSM_NOW=$(( _RSM_NOW + 86400 ))
  run rsm run --due -a -n
  [[ "$output" == *"skipped"*"nothing done"* ]]   # due; its window empty
  run rsm run
  [ "$status" -eq 64 ]
  run rsm run weekly -a
  [ "$status" -eq 64 ]
}
