#!/usr/bin/env bats
# hrm validate person and validate seat: the records and the seats against their rules, in the
# validate group's rows (THING RULE STATUS DETAIL), on the made-up organisation in fixtures/acme
#   timeout 300 bats packages/hrm/tests/validate.bats </dev/null

load helper
setup() { hrm_setup; }

# The status:rule of each row not ok about <thing>, sorted, comma-separated
rules() { yq -p json -r "[.[] | select(.thing == \"$1\" and .status != \"ok\") | .status + \":\" + .rule] | sort | join(\",\")" <<< "$output"; }

@test "the fixture is clean: exit 0, an ok row a record and a space; lint is gone" {
  run hrm validate --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '[.[] | select(.status != "ok")] | length')" = 0 ]
  [ "$(jq_ '[.[] | .thing] | sort | join(",")')" = "acme/asmith,acme/jdoe,acme/kwells" ]
  [ "$(jq_ '.[0].tool')" = hrm ]
  run hrm validate seat --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '[.[] | select(.status == "ok") | .thing] | sort | join(",")')" = "acme,acme/ops" ]
  run hrm lint
  [ "$status" -eq 64 ]
}

@test "records: no parse, not a map, a bad handle, an unknown level, a secret, unknown keys, no name" {
  person "$ACME" broken <<< $'name: [unclosed'
  person "$ACME" scalar <<< 'just text'
  person "$ACME" Bad_Handle <<< 'name: Bad'
  person "$ACME" lvl <<< $'name: L\nlevel: root'
  person "$ACME" sec <<< $'name: S\nidentities:\n  github: sec\n  api_token: abc\npassword: hunter2'
  person "$ACME" extra <<< $'name: E\nphone: 1\nidentities:\n  slack: e'
  person "$ACME" anon <<< 'level: employee'
  person "$ACME" tz <<< $'name: T\ntimezone: Mars/Olympus'
  run hrm validate person --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/broken)" = fail:record ]
  [ "$(rules acme/scalar)" = fail:record ]
  [ "$(rules acme/Bad_Handle)" = fail:handle ]
  [ "$(rules acme/lvl)" = fail:level ]
  [ "$(rules acme/sec)" = fail:secret,fail:secret ]
  [ "$(rules acme/extra)" = warn:key,warn:key ]
  [ "$(rules acme/anon)" = warn:name ]
  [ "$(rules acme/tz)" = warn:timezone ]
  [ "$(jq_ '[.[] | select(.thing == "acme/lvl")][0].file')" = "$HOME/.local/share/anfs/sources/acme/anfs/people/lvl/person.yml" ]
  [ "$(jq_ '[.[] | select(.thing == "acme/lvl")][0].field')" = level ]
  [ "$(jq_ '[.[] | select(.thing == "acme/extra" and .rule == "key") | .field] | sort | join(",")')" = "identities.slack,phone" ]
  # the secret's value is never in a detail
  [[ "$output" != *hunter2* && "$output" != *abc* ]]
  # warnings alone pass; --strict fails them
  run hrm validate person anon tz
  [ "$status" -eq 0 ]
  run hrm validate person anon --strict
  [ "$status" -eq 1 ]
}

@test "records: an identity two people claim; one named, its own rows only" {
  person "$ACME" twin <<< $'name: Twin\nidentities:\n  github: JANEDOE'
  run hrm validate --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/twin)" = fail:identity ]
  [ "$(rules acme/jdoe)" = fail:identity ]
  run hrm validate person twin --json
  [ "$status" -eq 1 ]
  [ "$(jq_ '[.[] | .thing] | unique | join(",")')" = acme/twin ]
  # a name no source has: a fail row
  run hrm validate person nobody --json
  [ "$status" -eq 1 ]
  [ "$(rules nobody)" = fail:record ]
}

@test "records: a path is the record there; --staged validates what git's index holds" {
  git -C "$ACME" init -q
  git -C "$ACME" add -A
  git -C "$ACME" -c user.email=t@example.com -c user.name=t commit -qm init
  run hrm validate person "$ACME/people/jdoe" --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '.[0].thing')" = acme/jdoe ]
  # staged: a level no one knows and asmith's GitHub login; the work tree has it right again
  printf 'name: Jane\nlevel: root\nidentities:\n  github: asmith\n' > "$ACME/people/jdoe/person.yml"
  git -C "$ACME" add people
  printf 'name: Jane Doe\n' > "$ACME/people/jdoe/person.yml"
  cd "$ACME"
  run hrm validate --staged --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/jdoe)" = fail:identity,fail:level ]
  [ "$(jq_ '[.[] | .thing] | unique | join(",")')" = acme/jdoe ]
  # at the hook: the rows not ok, on stderr; exit 1
  run hrm git check pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/jdoe"*"level"*"fail"* ]]
  # --at: as the commit holds them, clean
  run hrm validate --at HEAD
  [ "$status" -eq 0 ]
}

@test "seats: no record, two owners, no role, no person, not a list, a bad owner, a seat twice" {
  space "$ACME" a <<< $'id: acmeaaa001\nhrm:\n  people:\n    - {role: CEO, person: jdoe, owner: true}\n    - {role: CFO, person: asmith, owner: true}\n    - {role: CTO, person: nobody}'
  space "$ACME" b <<< $'id: acmebbb001\nhrm:\n  people:\n    - {person: jdoe}\n    - {role: EA}\n    - just text\n    - {role: X, person: kwells, owner: "yes"}\n    - {role: X, person: kwells}'
  space "$ACME" c <<< $'id: acmeccc001\nhrm:\n  people: {role: CEO}'
  run hrm validate seat --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/a)" = fail:owners,fail:person ]
  [ "$(rules acme/b)" = fail:owner,fail:seats,fail:seats,fail:seats,warn:seats ]
  [ "$(rules acme/c)" = fail:seats ]
  [ "$(jq_ '[.[] | select(.rule == "person")][0].detail')" = "hrm.people[2] (CTO): 'nobody' has no record" ]
  [ "$(jq_ '[.[] | select(.rule == "person")][0].fix')" = "hrm create nobody" ]
  [[ "$(jq_ '[.[] | select(.rule == "owners")][0].file')" == */spaces/a/space.yml ]]
  # piped, a row per rule and thing; --status filters as every list does
  run hrm validate seat --status=warn
  [ "$status" -eq 1 ]
  [ "$output" = $'acme/b\tseats\twarn\thrm.people[4]: X is kwells twice' ]
  # one space named: its rows alone; one wsm does not name, a fail row
  run hrm validate seat acme/ops --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '[.[] | .thing] | join(",")')" = acme/ops ]
  run hrm validate seat acme/nowhere --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/nowhere)" = fail:seats ]
}

@test "a level HRM_LEVELS does not name fails; the setting changes what validate allows" {
  echo 'HRM_LEVELS="guest staff"' > "$HOME/.config/anfs/tools/hrm/hrm.local.env"
  run hrm validate --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/jdoe)" = fail:level ]
  [ "$(rules acme/kwells)" = "" ]
}
