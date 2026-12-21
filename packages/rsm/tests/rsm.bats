#!/usr/bin/env bats
# rsm: its help, the definitions in the sources (core's reports/, a source's own, priority), a
# space's entries, an unknown command. Run: bats packages/rsm/tests/rsm.bats </dev/null

load helper
setup() { rsm_setup; }

# The widest line of $output
widest() { local l w=0; while IFS= read -r l; do (( ${#l} <= w )) || w=${#l}; done <<< "$output"; echo "$w"; }

@test "help: bare, -h and --help differ, within their sizes and 80 columns; the topics" {
  run rsm
  [ "$status" -eq 0 ]
  local bare="$output"
  (( ${#lines[@]} <= 15 ))
  run rsm -h
  [ "$status" -eq 0 ]
  local short="$output"
  (( ${#lines[@]} <= 40 )) && (( $(widest) <= 80 ))
  run rsm --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 80 )) && (( $(widest) <= 80 ))
  [ "$bare" != "$short" ] && [ "$short" != "$output" ]
  for c in list show space facts run check history; do
    run rsm "$c" --help
    [ "$status" -eq 0 ]
    (( ${#lines[@]} <= 60 )) && (( $(widest) <= 80 ))
  done
  run rsm help narrative
  [[ "$output" == *"RSM_NARRATIVE is a shell command line"* ]]
  (( $(widest) <= 80 ))
  run rsm help reports
  [[ "$output" == *"reports/<name>/report.md"* ]]
  (( $(widest) <= 80 ))
}

@test "an unknown command is a short error with next:" {
  run rsm frobnicate
  [ "$status" -eq 64 ]
  (( ${#lines[@]} <= 3 ))
  [[ "${lines[-1]}" == "next: rsm -h" ]]
}

@test "list: core's four definitions; a source's own shadows one of the same name" {
  run rsm list
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | paste -sd, -)" = "core/digest,core/release-notes,core/rollup,core/weekly-summary" ]
  mkdir -p "$HOME/mine/reports/weekly-summary"
  printf -- '---\ntitle: Mine\ndescription: "Mine, for the week"\nchecks: [trace, percent]\n---\n\nThe body.\n' > "$HOME/mine/reports/weekly-summary/report.md"
  run rsm list --json
  [ "$(jf "$output" 'map(select(.report | endswith("/weekly-summary"))) | map("\(.report) \(.shadowed)") | join(",")')" = "mine/weekly-summary false,core/weekly-summary true" ]
  run rsm show weekly-summary --json
  [ "$(jf "$output" '"\(.source) \(.title) \(.checks | join(" ")) \(.audience) \(.waits) \(.shadows | join(" "))"')" = "mine Mine trace percent owner none core" ]
  run rsm show core/weekly-summary
  [[ "$output" == *"Weekly summary"* ]]
  run rsm show nothing
  [ "$status" -eq 1 ]
  [[ "$output" == *"next: rsm list"* ]]
}

@test "core's definitions name no role, no deliverable, no harness and no stack tool" {
  # the harnesses and stack tools: the layering ratchet's lists (it skips Markdown)
  local names
  names=$(sed -n '/^HARNESSES=(/,/^IGNORE=(/p' "$CORE/tests/layering.sh" | grep -v '^#\|^IGNORE' |
    sed 's/^[A-Z_]*=(//; s/)$//' | tr -s ' \n' '|' | sed 's/^|//; s/|$//')
  [ -n "$names" ]
  for f in "$CORE"/reports/*/report.md; do
    run grep -inwE "CEO|CTO|manager|DELIVERABLE|audience:|$names" "$f"
    [ "$status" -eq 1 ] || { echo "$f: $output"; return 1; }
    run yq --front-matter=extract '.description' "$f"
    [ -n "$output" ] && [ "$output" != null ]
  done
}

@test "space: the entries of the space.yml's reports:, with where the last report ended" {
  acme "reports:\n  - {name: weekly, report: weekly-summary, repos: [app], schedule: \"Mon 09:00\"}\n  - {name: digest}\n"
  run rsm space
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'weekly\tweekly-summary\towner\tspace\t-' ]
  [ "${lines[1]}" = $'digest\tdigest\towner\tspace\t-' ]
  run rsm space --json
  [ "$(jf "$output" '.[0] | "\(.repos | join(",")) \(.schedule)"')" = "app Mon 09:00" ]
  cd "$HOME"
  run rsm space --space acme
  [ "${#lines[@]}" -eq 2 ]
  file spaces/acme/space.yml 'repositories: []\nstores:\n  docs: docs\nreports: {weekly: x}\n'
  run rsm space --space acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"reports: is a list of {name, report, ...}"* ]]
}
