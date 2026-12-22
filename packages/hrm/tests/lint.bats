#!/usr/bin/env bats
# hrm lint: the records and the seats checked, on the made-up organisation in fixtures/acme
#   timeout 300 bats packages/hrm/tests/lint.bats </dev/null

load helper
setup() { hrm_setup; }

# The rule of each finding about <what>, sorted, comma-separated
rules() { yq -p json -r "[.[] | select(.what == \"$1\") | .level + \":\" + .rule] | sort | join(\",\")" <<< "$output"; }

@test "the fixture is clean: exit 0, no rows, [] in JSON" {
  run hrm lint
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run hrm lint --json
  [ "$output" = "[]" ]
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
  run hrm lint --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/broken)" = error:record ]
  [ "$(rules acme/scalar)" = error:record ]
  [ "$(rules acme/Bad_Handle)" = error:handle ]
  [ "$(rules acme/lvl)" = error:level ]
  [ "$(rules acme/sec)" = error:secret,error:secret ]
  [ "$(rules acme/extra)" = warning:key,warning:key ]
  [ "$(rules acme/anon)" = warning:name ]
  [ "$(rules acme/tz)" = warning:timezone ]
  [ "$(jq_ '[.[] | select(.what == "acme/sec")][0].kind')" = person ]
  [ "$(jq_ '[.[] | select(.what == "acme/lvl")][0].file')" = "$HOME/.local/share/anfs/sources/acme/anfs/people/lvl/person.yml" ]
  # the secret's value is never in a message
  [[ "$output" != *hunter2* && "$output" != *abc* ]]
}

@test "records: an identity two people claim" {
  person "$ACME" twin <<< $'name: Twin\nidentities:\n  github: JANEDOE'
  run hrm lint --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/twin)" = error:identity ]
  [ "$(rules acme/jdoe)" = error:identity ]
}

@test "seats: no record, two owners, no role, no person, not a list, a bad owner, a seat twice" {
  space "$ACME" a <<< $'id: acmeaaa001\npeople:\n  - {role: CEO, person: jdoe, owner: true}\n  - {role: CFO, person: asmith, owner: true}\n  - {role: CTO, person: nobody}'
  space "$ACME" b <<< $'id: acmebbb001\npeople:\n  - {person: jdoe}\n  - {role: EA}\n  - just text\n  - {role: X, person: kwells, owner: "yes"}\n  - {role: X, person: kwells}'
  space "$ACME" c <<< $'id: acmeccc001\npeople: {role: CEO}'
  run hrm lint --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/a)" = error:owners,error:person ]
  [ "$(rules acme/b)" = error:owner,error:seats,error:seats,error:seats,warning:seats ]
  [ "$(rules acme/c)" = error:seats ]
  [ "$(jq_ '[.[] | select(.rule == "person")][0].message')" = "people[2] (CTO): 'nobody' has no record (hrm add nobody)" ]
  [ "$(jq_ '[.[] | select(.rule == "owners")][0].kind')" = space ]
  # piped, a row per finding; --level filters as every list does
  run hrm lint --level=warning
  [ "$status" -eq 1 ]
  [ "$output" = $'acme/b\twarning\tseats\tpeople[4]: X is kwells twice' ]
}

@test "a level HRM_LEVELS does not name is an error; the setting changes what lint allows" {
  echo 'HRM_LEVELS="guest staff"' > "$HOME/.config/hrm/hrm.local.env"
  run hrm lint --json
  [ "$status" -eq 1 ]
  [ "$(rules acme/jdoe)" = error:level ]
  [ "$(rules acme/kwells)" = "" ]
}
