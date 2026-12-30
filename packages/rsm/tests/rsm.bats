#!/usr/bin/env bats
# rsm: its help, the report definitions in the sources (core's report-definitions/, a source's
# own, priority), a space's entries, an unknown command. Run: bats packages/rsm/tests/rsm.bats </dev/null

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
  for c in list show "report-type show" "definition list" "definition show" "entry list" "fact list" "activity show" run validate "report validate" "definition validate"; do
    run rsm $c --help
    [ "$status" -eq 0 ]
    (( ${#lines[@]} <= 60 )) && (( $(widest) <= 80 ))
  done
  run rsm help narrative
  [[ "$output" == *"ANFS_RSM_NARRATIVE is a shell command line"* ]]
  (( $(widest) <= 80 ))
  run rsm help reports
  [[ "$output" == *"report-definitions/<name>/report.md"* ]]
  [[ "$output" == *"reports/<id>-<slug>.md"* ]]
  (( $(widest) <= 80 ))
}

@test "an unknown command is a short error with next:" {
  run rsm frobnicate
  [ "$status" -eq 64 ]
  (( ${#lines[@]} <= 3 ))
  [[ "${lines[-1]}" == "next: rsm -h" ]]
}

@test "definition list: core's four definitions; a source's own shadows one of the same name" {
  run rsm definition list
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | paste -sd, -)" = "anfs/digest,anfs/release-notes,anfs/rollup,anfs/weekly-summary" ]
  mkdir -p "$HOME/mine/report-definitions/weekly-summary"
  printf -- '---\ntitle: Mine\ndescription: "Mine, for the week"\nchecks: [trace, percent]\n---\n\nThe body.\n' > "$HOME/mine/report-definitions/weekly-summary/report.md"
  run rsm definition list --json
  [ "$(jf "$output" 'map(select(.definition | endswith("/weekly-summary"))) | map("\(.definition) \(.shadowed)") | join(",")')" = "mine/weekly-summary false,anfs/weekly-summary true" ]
  run rsm definition show weekly-summary --json
  [ "$(jf "$output" '"\(.source) \(.title) \(.checks | join(" ")) \(.audience) \(.waits) \(.shadows | join(" "))"')" = "mine Mine trace percent owner none anfs" ]
  run rsm definition show anfs/weekly-summary
  [[ "$output" == *"Weekly summary"* ]]
  run rsm definition show nothing
  [ "$status" -eq 1 ]
  [[ "$output" == *"next: rsm definition list"* ]]
}

@test "core's definitions name no role, no deliverable, no harness and no stack tool" {
  # the harnesses and stack tools: the layering ratchet's lists (it skips Markdown)
  local names
  names=$(sed -n '/^HARNESSES=(/,/^IGNORE=(/p' "$CORE/tests/layering.sh" | grep -v '^#\|^IGNORE' |
    sed 's/^[A-Z_]*=(//; s/)$//' | tr -s ' \n' '|' | sed 's/^|//; s/|$//')
  [ -n "$names" ]
  for f in "$CORE"/report-definitions/*/report.md; do
    run grep -inwE "CEO|CTO|manager|DELIVERABLE|audience:|$names" "$f"
    [ "$status" -eq 1 ] || { echo "$f: $output"; return 1; }
    run yq --front-matter=extract '.description' "$f"
    [ -n "$output" ] && [ "$output" != null ]
  done
}

@test "entry list: the entries of the space.yml's rsm.reports, with where the last report ended" {
  acme "rsm:\n  reports:\n    - {name: weekly, report: weekly-summary, repos: [app], schedule: \"Mon 09:00\"}\n    - {name: digest}\n"
  run rsm entry list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'weekly\tweekly-summary\towner\tspace\t-' ]
  [ "${lines[1]}" = $'digest\tdigest\towner\tspace\t-' ]
  run rsm entry list --json
  [ "$(jf "$output" '.[0] | "\(.repos | join(",")) \(.schedule)"')" = "app Mon 09:00" ]
  cd "$HOME"
  run rsm entry list --space acme
  [ "${#lines[@]}" -eq 2 ]
  file spaces/acme/space.yml 'repositories: []\ndsm:\n  stores:\n    docs: docs\nrsm:\n  reports: {weekly: x}\n'
  run rsm entry list --space acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"rsm.reports is a list of {name, report, ...}"* ]]
}

@test "completion: <org>/<name> from sources/<org>/<source>/report-definitions, and the name; never the source's label" {
  [[ -s "$HOME/.config/anfs/machine.yml" ]] || { mkdir -p "$HOME/.config/anfs"; echo organizations: > "$HOME/.config/anfs/machine.yml"; }
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/c/extra/report-definitions/cdrep"
  printf 'description: test\n' > "$HOME/.local/share/anfs/sources/c/extra/report-definitions/cdrep/report.md"
  run rsm __complete "definition show" ''
  [ "$status" -eq 0 ]
  [[ $'\n'"$output"$'\n' == *$'\n'cdrep$'\n'c/cdrep$'\n'* ]]
  [[ "$output" != *extra* ]]
}
