#!/usr/bin/env bats
# rsm run: the window from the last report, the document in the store (its front matter the
# window, counts, findings, scores), the narrative (a stub: no model is ever called), the checks,
# waits:, misses, rsm output validate and history. Run: bats packages/rsm/tests/run.bats </dev/null

load helper
setup() { rsm_setup; acme; }

SINCE="2026-12-15 00:00 +08"
F="reports/2026-12-15T0600-weekly-summary.md"

fm() { yq --front-matter=extract -o=json -I=0 '.' "$1"; }

@test "no narrative command: rsm writes the counted sections; the front matter for agents; dsm reads it" {
  run rsm run weekly-summary --since "$SINCE"
  [ "$status" -eq 1 ]   # written, with findings
  [[ "$output" == *"$F"*"written"*"2 findings"* ]]
  [ "$(fm "$F" | jq -r '"\(.type) \(.report) \(.entry) \(.space) \(.store) \(.audience) \(.generated.by) \(.created_at)"')" = "report weekly-summary weekly-summary acme acme/docs owner rsm 2026-12-15T06:00:00+08:00" ]
  [ "$(fm "$F" | jq -r '"\(.window.from.at) \(.window.to.at) \(.window.to.commits | keys | join(","))"')" = "2026-12-15T00:00:00+08:00 2026-12-15T06:00:00+08:00 app,docs" ]
  [ "$(fm "$F" | jq -r '"\(.item_ids | join(",")) \(.claims.done | join(",")) \(.findings.blocking) \(.findings.minor) \(.scores.claim_accuracy) \(.scores.coverage)"')" = "acme-d0n1,acme-n0ev acme-d0n1,acme-n0ev 1 1 0.5 0.67" ]
  grep -qx '# Weekly summary' "$F"
  grep -qx '\*\*Period: 15 Dec 2026, 00:00 → 15 Dec 2026, 06:00 (+08)\*\*' "$F"
  # weekly-summary's checks have internals: its counted sections name no id; its appendix the counts
  grep -qx -- '- The API' "$F"
  grep -qx '1 blocking, 1 minor.' "$F"
  run grep -c 'acme-' <(sed '1,/^---$/d' "$F" | sed '1,/^---$/d')
  [ "$output" = 0 ]
  # the store's records read it: a report, its items, validate clean of its fields
  run dsm doc list --type report --json
  [ "$(jf "$output" '.[0] | "\(.path) \(.item_ids | join(","))"')" = "$F acme-d0n1,acme-n0ev" ]
  run dsm validate
  [[ "$output" != *"$F"* ]]
}

@test "the next report starts where the last ended, from the commits it read up to; misses counted" {
  rsm run weekly-summary --since "$SINCE" || true
  export _RSM_NOW=$(( T0 + 9 * 3600 ))
  commit_at spaces/acme/app $(( 8 * 3600 )) "$(printf 'later\n\nDsm-Item: acme-0pen')" src/later.rb 'l\n'
  run rsm run weekly-summary
  f=reports/2026-12-15T0900-weekly-summary.md
  [ -f "$f" ]
  [ "$(fm "$f" | jq -r '.window.from.at')" = "2026-12-15T06:00:00+08:00" ]
  [ "$(fm "$f" | jq -c '.window.from.commits')" = "$(fm "$F" | jq -c '.window.to.commits')" ]
  [ "$(fm "$f" | jq -r '"\(.counts.commits) \(.scores.misses) \(.findings.missed | length)"')" = "1 0 0" ]
  # a finding the last report did not list, found now for its window, is a miss
  yq --front-matter=process -i '.findings.list |= map(select(.check != "untrailered"))' "$F"
  export _RSM_NOW=$(( T0 + 10 * 3600 ))
  commit_at spaces/acme/app $(( 9 * 3600 + 600 )) "$(printf 'more\n\nDsm-Item: acme-0pen')" src/more.rb 'm\n'
  run rsm run weekly-summary
  f=reports/2026-12-15T1000-weekly-summary.md
  [ "$(fm "$f" | jq -r '"\(.scores.misses) \(.findings.missed | join(","))"')" = "0 " ]
  run rsm output list --json
  [ "$(jf "$output" 'map(.report) | join(" ")')" = "2026-12-15T0600-weekly-summary 2026-12-15T0900-weekly-summary 2026-12-15T1000-weekly-summary" ]
  [ "$(jf "$output" '.[0] | "\(.findings) \(.coverage) \(.claim_accuracy)"')" = "1/1 0.67 0.5" ]
}

@test "misses: the last report's window reconciled again finds what it did not list" {
  rsm run weekly-summary --since "$SINCE" || true
  # its list edited down: what it should have caught
  yq --front-matter=process -i '.findings.list |= map(select(.check != "untrailered"))' "$F"
  export _RSM_NOW=$(( T0 + 9 * 3600 ))
  commit_at spaces/acme/app $(( 8 * 3600 )) "$(printf 'later\n\nDsm-Item: acme-0pen')" src/later.rb 'l\n'
  run rsm run weekly-summary
  f=reports/2026-12-15T0900-weekly-summary.md
  [ "$(fm "$f" | jq -r '"\(.scores.misses) \(.findings.missed | join(","))"')" = "1 untrailered:app" ]
}

@test "misses: a window's facts never go to jq as an argument (a release's 500 commits are past ARG_MAX)" {
  rsm run weekly-summary --since "$SINCE" || true
  yq --front-matter=process -i '.findings.list |= map(select(.check != "untrailered"))' "$F"
  export _RSM_NOW=$(( T0 + 9 * 3600 ))
  commit_at spaces/acme/app $(( 8 * 3600 )) "$(printf 'later\n\nDsm-Item: acme-0pen')" src/later.rb 'l\n'
  # a jq that refuses a JSON value over 1000 bytes as an argument, as the kernel refuses one past ARG_MAX
  local real; real=$(command -v jq)
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in [{[]*) (( ${#a} <= 1000 )) || { echo "jq: Argument list too long" >&2; exit 126; } ;; esac; done\nexec %q "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/jq"
  chmod +x "$BATS_TEST_TMPDIR/bin/jq"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run rsm run weekly-summary
  [ "$status" -eq 0 ]
  f=reports/2026-12-15T0900-weekly-summary.md
  [ "$(fm "$f" | jq -r '"\(.scores.misses) \(.findings.missed | join(","))"')" = "1 untrailered:app" ]
}

@test "the narrative: the prompt (rules, the resource, the example, the facts), its environment; checks retried" {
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
  [ "$(fm "$F" | jq -r '[.findings.list[] | select(.check == "narrative") | .subject] | unique | join(",")')" = "commit,internals,item" ]
  # output validate: the same rules, the written report's rows (piped: every row)
  run rsm output validate "$F"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'internals\tfail\tcode: `app`'* ]]
  [[ "$output" == *$'trace.commit\tfail\tabc1234 is no commit of the window'* ]]
  run rsm output validate "$F" --json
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
  [ ! -e "$F" ]
  unset ANFS_RSM_NARRATIVE
  run rsm run weekly-summary --since "$SINCE" -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"would write"*"findings: 1 blocking, 1 minor"*"narrative: none"* ]]
  [ ! -e "$F" ]
  rsm run weekly-summary --since "$SINCE" || true
  run rsm run weekly-summary --since "$SINCE"
  [ "$status" -eq 73 ]
  run rsm run weekly-summary --since "$SINCE" -f
  [ "$status" -eq 1 ]
}

@test "waits: blocking holds the report while a blocking finding is open; nothing done, nothing written" {
  file spaces/acme/space.yml 'repositories: []\ndsm:\n  stores:\n    docs: docs\nrsm:\n  reports:\n    - {name: weekly, report: weekly-summary, waits: blocking}\n'
  run rsm run weekly --since "$SINCE"
  [ "$status" -eq 1 ]
  [[ "$output" == *"held"*"waits: blocking"* ]]
  [[ "$output" == *"blocking claim acme-n0ev"* ]]
  [ ! -e reports/2026-12-15T0600-weekly.md ]
  run rsm run weekly --since "2026-12-15 05:00 +08"
  [ "$status" -eq 0 ]
  [[ "$output" == *"skipped"*"nothing done"* ]]
}

@test "--commit commits the report alone; --json says the file" {
  printf 'x\n' > stray.txt
  run rsm run weekly-summary --since "$SINCE" --commit --json
  [ "$(jq -r 'select(.result) | .result.file' <<< "$output" | sed "s|.*/reports/|reports/|")" = "$F" ]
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
  [[ "$output" == *"reports/2026-12-15T0600-weekly.md"*"written"* ]]
  [[ "$output" != *"never"* ]]
  run rsm run --due -a
  [[ "$output" == *"nothing is due"* ]]
  export _RSM_NOW=$(( _RSM_NOW + 86400 ))
  run rsm run --due -a -n
  [[ "$output" == *"reports/2026-12-16T0600-weekly.md"*"nothing done"* ]]   # due; its window empty
  run rsm run
  [ "$status" -eq 64 ]
  run rsm run weekly -a
  [ "$status" -eq 64 ]
}
