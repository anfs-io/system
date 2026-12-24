#!/usr/bin/env bats
# rsm validate report (a resource's report.md, what rsm reads of it: static) and validate output
# (a written report's narrative against its window's facts), in the validate group's rows.
# Run: bats packages/rsm/tests/validate.bats </dev/null

load helper
setup() { rsm_setup; }

# The status:rule of each row not ok about <thing>, sorted, comma-separated
rules() { jq -r --arg t "$1" '[.[] | select(.thing == $t and .status != "ok") | .status + ":" + .rule] | sort | join(",")' <<< "$output"; }

# A report resource in the test's own source: <name>, its report.md from stdin
report() { mkdir -p "$HOME/mine/reports/$1"; cat > "$HOME/mine/reports/$1/report.md"; }

@test "core's reports are clean: an ok row each, report the default; check is gone" {
  run rsm validate --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.[] | select(.status != "ok")] | length' <<< "$output")" = 0 ]
  [ "$(jq -r '[.[] | .thing] | sort | join(",")' <<< "$output")" = "anfs/digest,anfs/release-notes,anfs/rollup,anfs/weekly-summary" ]
  [ "$(jq -r '.[0].tool' <<< "$output")" = rsm ]
  run rsm validate report weekly-summary --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.[] | .thing + " " + .rule + " " + .status] | join(",")' <<< "$output")" = "anfs/weekly-summary report ok" ]
  run rsm check x
  [ "$status" -eq 64 ]
}

@test "report: each setting as rsm reads it; a key it does not read, no description, no body warn" {
  report bad <<< $'---\nreads: [everything]\nchecks: trace\nwaits: maybe\nappendix: [x]\nseverity: {claim: huge, nope: minor}\nsince: yesterday\nschedule: sometimes\ntitle: [a]\nfoo: 1\n---\n\nThe reader.'
  report bare <<< $'---\ndescription: "Bare"\n---\n'
  report broken <<< $'---\nreads: [unclosed\n---\n\nbody'
  run rsm validate report bad bare broken nowhere --json
  [ "$status" -eq 1 ]
  [ "$(rules mine/bad)" = "fail:appendix,fail:reads,fail:schedule,fail:severity,fail:since,fail:title,fail:waits,warn:description,warn:key,warn:severity" ]
  [ "$(jq -r '[.[] | select(.thing == "mine/bad" and .rule == "key")][0].field' <<< "$output")" = foo ]
  [ "$(jq -r '[.[] | select(.thing == "mine/bad" and .rule == "severity" and .status == "fail")][0].field' <<< "$output")" = severity.claim ]
  [[ "$(jq -r '[.[] | select(.thing == "mine/bad")][0].file' <<< "$output")" == */mine/*reports/bad/report.md ]]
  [ "$(rules mine/bare)" = "warn:body" ]
  [ "$(rules mine/broken)" = "fail:front-matter" ]
  [ "$(rules nowhere)" = "fail:report" ]
  # warnings alone pass; --strict fails them
  run rsm validate report bare
  [ "$status" -eq 0 ]
  run rsm validate report bare --strict
  [ "$status" -eq 1 ]
  # rsm show names validate for a resource whose front matter does not parse
  run rsm show broken
  [ "$status" -eq 1 ]
  [[ "$output" == *"next: rsm validate report broken"* ]]
}

@test "report: a path is the resource there; --staged validates what git's index holds" {
  report mine-weekly <<< $'---\ndescription: "Mine"\nreads: [space]\n---\n\nThe reader.'
  run rsm validate report "$HOME/mine/reports/mine-weekly" --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[0].thing' <<< "$output")" = mine/mine-weekly ]
  git -C "$HOME/mine" init -q -b main
  git -C "$HOME/mine" add -A
  git -C "$HOME/mine" -c user.email=t@example.com -c user.name=t commit -qm init
  printf -- '---\ndescription: "Mine"\nwaits: maybe\n---\n\nThe reader.\n' > "$HOME/mine/reports/mine-weekly/report.md"
  git -C "$HOME/mine" add -A
  printf -- '---\ndescription: "Mine"\n---\n\nThe reader.\n' > "$HOME/mine/reports/mine-weekly/report.md"
  cd "$HOME/mine"
  run rsm validate --staged --json
  [ "$status" -eq 1 ]
  [ "$(rules mine/mine-weekly)" = fail:waits ]
  [ "$(jq -r '[.[] | .thing] | unique | join(",")' <<< "$output")" = mine/mine-weekly ]
  run rsm git check pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"mine/mine-weekly"*"waits"*"fail"* ]]
  run rsm validate --at HEAD
  [ "$status" -eq 0 ]
}

@test "output: a written report against its window's facts; a file rsm did not write, or none, fails" {
  acme
  rsm run weekly-summary --since "2026-12-15 00:00 +08" || true
  F="reports/2026-12-15T0600-weekly-summary.md"
  [ -f "$F" ]
  run rsm validate output "$F" --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[0].rule + " " + .[0].status' <<< "$output")" = "output ok" ]
  [ "$(jq -r '.[0].file' <<< "$output")" = "$(cd -P reports && pwd -P)/${F##*/}" ]
  printf -- '---\ntype: report\n---\n\n# Not one\n' > reports/other.md
  run rsm validate output reports/other.md missing.md --json
  [ "$status" -eq 1 ]
  [ "$(jq -r '[.[] | .rule + ":" + .status] | join(",")' <<< "$output")" = "front-matter:fail,output:fail" ]
  run rsm validate output
  [ "$status" -eq 64 ]
}
