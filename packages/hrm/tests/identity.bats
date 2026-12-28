#!/usr/bin/env bats
# hrm show --identity and whoami: a git email, GitHub or Tailscale login to a person's handle, on the
# made-up organisation in fixtures/acme.
#   timeout 300 bats packages/hrm/tests/identity.bats </dev/null

load helper
setup() { hrm_setup; }

@test "resolve: each kind, typed or bare, case ignored" {
  run hrm show --identity jane@example.com
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "Name: "*jdoe && "$output" == *"Handle: jdoe"* ]] || { echo "$output"; false; }
  [[ "$output" == *"Kind: git"* ]]
  run hrm show --identity --json JANE.DOE@example.org
  [ "$(jq_ '.handle')" = jdoe ]
  [ "$(jq_ '.person')" = acme/jdoe ] || { echo "$output"; false; }
  run hrm show --identity github:janedoe --json
  [ "$(jq_ '.handle')" = jdoe ]
  [ "$(jq_ '.kind')" = github ]
  run hrm show --identity tailscale:jane@example.com --json
  [ "$(jq_ '.kind')" = tailscale ]
  run hrm show --identity kwells-consulting --json
  [ "$(jq_ '.handle')" = kwells ]
  # a handle is itself; human:<handle> too (an actor as dsm writes one)
  run hrm show --identity asmith --json
  [ "$(jq_ '.kind')" = handle ]
  run hrm show --identity human:asmith --json
  [ "$(jq_ '.handle')" = asmith ]
}

@test "resolve: none is exit 1; a kind that does not match is none" {
  run hrm show --identity nobody@example.com
  [ "$status" -eq 1 ]
  [[ "$output" == *"no record has 'nobody@example.com'"* ]]
  run hrm show --identity github:jane@example.com
  [ "$status" -eq 1 ]
}

@test "resolve: an identity two people claim is refused, naming them" {
  person "$ACME" jdoe2 <<< $'name: Someone Else\nidentities:\n  git: jane@example.com'
  run hrm show --identity jane@example.com
  [ "$status" -eq 1 ]
  [[ "$output" == *"more than one person: jdoe jdoe2"* || "$output" == *"more than one person: jdoe2 jdoe"* ]]
  # the same handle shadowed in a lower source is the same person, not two
  run hrm show --identity github:janedoe
  [ "$status" -eq 0 ]
}

@test "whoami: ANFS_HRM_ME, else git's user.email" {
  run hrm show
  [ "$status" -eq 1 ]
  [[ "$output" == *"no identity to go by"* ]]
  git config --global user.email Alex@Example.com
  run hrm show --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '.handle')" = asmith ]
  [ "$(jq_ '.identity')" = alex@example.com ]
  ANFS_HRM_ME=github:janedoe run hrm show --json
  [ "$(jq_ '.handle')" = jdoe ]
  ANFS_HRM_ME=nobody run hrm show
  [ "$status" -eq 1 ]
  [[ "$output" == *"(ANFS_HRM_ME)"* ]]
}
