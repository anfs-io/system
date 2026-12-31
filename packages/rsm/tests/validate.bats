#!/usr/bin/env bats
# rsm definition validate (a definition's report.md, what rsm reads of it: static) and rsm
# validate (a written report's narrative against its window's facts), in the validate group's rows.
# Run: bats packages/rsm/tests/validate.bats </dev/null

bats_require_minimum_version 1.5.0

load helper
setup() { rsm_setup; }

# The status:rule of each row not ok about <thing>, sorted, comma-separated
rules() { jq -r --arg t "$1" '[.[] | select(.thing == $t and .status != "ok") | .status + ":" + .rule] | sort | join(",")' <<< "$output"; }

# A report definition in the test's own source: <name>, its report.md from stdin
definition() { mkdir -p "$HOME/mine/report-definitions/$1"; cat > "$HOME/mine/report-definitions/$1/report.md"; }

@test "core's definitions are clean: an ok row each; check is gone" {
  run rsm definition validate --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.[] | select(.status != "ok")] | length' <<< "$output")" = 0 ]
  [ "$(jq -r '[.[] | .thing] | sort | join(",")' <<< "$output")" = "anfs/digest,anfs/release-notes,anfs/rollup,anfs/weekly-summary" ]
  [ "$(jq -r '.[0].tool' <<< "$output")" = rsm ]
  run rsm definition validate weekly-summary --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.[] | .thing + " " + .rule + " " + .status] | join(",")' <<< "$output")" = "anfs/weekly-summary definition ok" ]
  run rsm check x
  [ "$status" -eq 64 ]
}

@test "definition: each setting as rsm reads it; a key it does not read, no description, no body warn" {
  definition bad <<< $'---\nreads: [everything]\nchecks: trace\nwaits: maybe\nappendix: [x]\nseverity: {claim: huge, nope: minor}\nsince: yesterday\nschedule: sometimes\ntitle: [a]\nfoo: 1\n---\n\nThe reader.'
  definition bare <<< $'---\ndescription: "Bare"\n---\n'
  definition broken <<< $'---\nreads: [unclosed\n---\n\nbody'
  run rsm definition validate bad bare broken nowhere --json
  [ "$status" -eq 1 ]
  [ "$(rules mine/bad)" = "fail:appendix,fail:reads,fail:schedule,fail:severity,fail:since,fail:title,fail:waits,warn:description,warn:key,warn:severity" ]
  [ "$(jq -r '[.[] | select(.thing == "mine/bad" and .rule == "key")][0].field' <<< "$output")" = foo ]
  [ "$(jq -r '[.[] | select(.thing == "mine/bad" and .rule == "severity" and .status == "fail")][0].field' <<< "$output")" = severity.claim ]
  [[ "$(jq -r '[.[] | select(.thing == "mine/bad")][0].file' <<< "$output")" == */mine/*report-definitions/bad/report.md ]]
  [ "$(rules mine/bare)" = "warn:body" ]
  [ "$(rules mine/broken)" = "fail:front-matter" ]
  [ "$(rules nowhere)" = "fail:definition" ]
  # warnings alone pass; --strict fails them
  run rsm definition validate bare
  [ "$status" -eq 0 ]
  run rsm definition validate bare --strict
  [ "$status" -eq 1 ]
  # rsm definition show names validate for a definition whose front matter does not parse
  run rsm definition show broken
  [ "$status" -eq 1 ]
  [[ "$output" == *"next: rsm definition validate broken"* ]]
}

@test "definition: a path is the definition there; --staged validates what git's index holds" {
  definition mine-weekly <<< $'---\ndescription: "Mine"\nreads: [space]\n---\n\nThe reader.'
  run rsm definition validate "$HOME/mine/report-definitions/mine-weekly" --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[0].thing' <<< "$output")" = mine/mine-weekly ]
  git -C "$HOME/mine" init -q -b main
  git -C "$HOME/mine" add -A
  git -C "$HOME/mine" -c user.email=t@example.com -c user.name=t commit -qm init
  printf -- '---\ndescription: "Mine"\nwaits: maybe\n---\n\nThe reader.\n' > "$HOME/mine/report-definitions/mine-weekly/report.md"
  git -C "$HOME/mine" add -A
  printf -- '---\ndescription: "Mine"\n---\n\nThe reader.\n' > "$HOME/mine/report-definitions/mine-weekly/report.md"
  cd "$HOME/mine"
  run rsm definition validate --staged --json
  [ "$status" -eq 1 ]
  [ "$(rules mine/mine-weekly)" = fail:waits ]
  [ "$(jq -r '[.[] | .thing] | unique | join(",")' <<< "$output")" = mine/mine-weekly ]
  run rsm git check pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"mine/mine-weekly"*"waits"*"fail"* ]]
  run rsm definition validate --at HEAD
  [ "$status" -eq 0 ]
}

@test "report: a written report against its window's facts, by id or path; one written by hand is a skip, none fails" {
  acme
  rsm run weekly-summary --since "2026-12-15 00:00 +08" || true
  F=$(dsm record list --type reports --json | jq -r '.[0].path')
  id=$(dsm record list --type reports --json | jq -r '.[0].id')
  [ -f "$F" ]
  run rsm validate "$id" --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[0].thing + " " + .[0].rule + " " + .[0].status' <<< "$output")" = "$id report ok" ]
  [ "$(jq -r '.[0].file' <<< "$output")" = "$F" ]
  run rsm report validate "reports/${F##*/}" --json
  [ "$status" -eq 0 ]
  # none named: every report of the store
  run rsm validate --json
  [ "$(jq -r '[.[] | .thing] | join(",")' <<< "$output")" = "$id" ]
  printf -- '---\ntype: document\nkind: report\ntitle: Not one\n---\n\n# Not one\n' > "$BATS_TEST_TMPDIR/other.md"
  dsm record create --type reports --from "$BATS_TEST_TMPDIR/other.md" >/dev/null
  other=$(dsm record list --type reports --json | jq -r --arg id "$id" 'map(select(.id != $id))[0].id')
  run rsm validate "$other" acme-n0ne --json
  [ "$status" -eq 1 ]
  [ "$(jq -r '[.[] | .rule + ":" + .status] | join(",")' <<< "$output")" = "fields:skip,report:fail" ]
}

@test "report: the narrative's checks read an event with no subject (its tool is no name)" {
  # shellcheck source=/dev/null
  source "$_RSM_SELF/home/.local/lib/anfs/tools/rsm/report.sh"
  printf '%s\n' '{"commits":[],"sources":[{"repo":"app"}],"events":{"items":[{"subject":null},{"subject":"anfs/tools/ppm"}]},"host":"h"}' \
    > "$BATS_TEST_TMPDIR/facts.json"
  printf '# Notes\n\nppm moved.\n' > "$BATS_TEST_TMPDIR/body.md"
  RS_EFF='{"checks":["internals"]}'
  run --separate-stderr _rs_output_findings "$BATS_TEST_TMPDIR/body.md" "$BATS_TEST_TMPDIR/facts.json"
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "$output" = $'internals\ttool or host: ppm' ]
}
