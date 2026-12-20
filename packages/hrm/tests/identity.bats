#!/usr/bin/env bats
# hrm resolve and whoami: a git email, GitHub or Tailscale login to a person's handle, on the
# made-up organisation in fixtures/acme.
#   timeout 300 bats packages/hrm/tests/identity.bats </dev/null

load helper
setup() { hrm_setup; }

@test "resolve: each kind, typed or bare, case ignored" {
  run hrm resolve jane@example.com
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: jdoe" ]
  [[ "$output" == *"Kind: git"* ]]
  run hrm resolve --json JANE.DOE@example.org
  [ "$(jq_ '.handle')" = jdoe ]
  [ "$(jq_ '.record')" = acme/jdoe ]
  run hrm resolve github:janedoe --json
  [ "$(jq_ '.handle')" = jdoe ]
  [ "$(jq_ '.kind')" = github ]
  run hrm resolve tailscale:jane@example.com --json
  [ "$(jq_ '.kind')" = tailscale ]
  run hrm resolve kwells-consulting --json
  [ "$(jq_ '.handle')" = kwells ]
  # a handle is itself; human:<handle> too (an actor as dsm writes one)
  run hrm resolve asmith --json
  [ "$(jq_ '.kind')" = handle ]
  run hrm resolve human:asmith --json
  [ "$(jq_ '.handle')" = asmith ]
}

@test "resolve: none is exit 1; a kind that does not match is none" {
  run hrm resolve nobody@example.com
  [ "$status" -eq 1 ]
  [[ "$output" == *"no record has 'nobody@example.com'"* ]]
  run hrm resolve github:jane@example.com
  [ "$status" -eq 1 ]
}

@test "resolve: an identity two people claim is refused, naming them" {
  person "$ACME" jdoe2 <<< $'name: Someone Else\nidentities:\n  git: jane@example.com'
  run hrm resolve jane@example.com
  [ "$status" -eq 1 ]
  [[ "$output" == *"more than one person: jdoe jdoe2"* || "$output" == *"more than one person: jdoe2 jdoe"* ]]
  # the same handle shadowed in a lower source is the same person, not two
  run hrm resolve github:janedoe
  [ "$status" -eq 0 ]
}

@test "whoami: HRM_ME, else git's user.email" {
  run hrm whoami
  [ "$status" -eq 1 ]
  [[ "$output" == *"no identity to go by"* ]]
  git config --global user.email Alex@Example.com
  run hrm whoami --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '.handle')" = asmith ]
  [ "$(jq_ '.identity')" = alex@example.com ]
  HRM_ME=github:janedoe run hrm whoami --json
  [ "$(jq_ '.handle')" = jdoe ]
  HRM_ME=nobody run hrm whoami
  [ "$status" -eq 1 ]
  [[ "$output" == *"(HRM_ME)"* ]]
}
