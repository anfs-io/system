#!/usr/bin/env bats
# wsm's projection on the bus (anfs-1e99h Q6, Q13): the installed spaces, their blocks and the
# policies merged down them, published in wsm's KV bucket for anfsd, which calls no wsm: each
# space as space.<host>.<id>, then the list, spaces.<host>. A real NATS in the test's HOME
# (nats/tests/real.bash: never this machine's), the bus's library linked as anfs/nats links it.
# Run: bats packages/wsm/tests/projection.bats

bats_require_minimum_version 1.5.0
load helper
load ../../nats/tests/real.bash

setup() {
  wsm_setup
  mksource acme >/dev/null
  space_def acme <<<$'id: acmeroot22\nrepositories: []\nanfsd: {approvals: {merge: person}}'
  space_def acme main/tech <<<$'id: acmetech22\nrepositories: []\nanfsd: {routes: [{on: run.failed, notify: person}]}'
  export ANFS_HOST=hosta
}

teardown() { nats_real_down; }

# the bus's library where anfs/nats links it (~/.local/lib/anfs.d/nats)
bus_lib() {
  mkdir -p "$HOME/.local/lib/anfs.d"
  ln -s "$(cd "$BATS_TEST_DIRNAME/../../nats/home/.local/lib/anfs.d/nats" && pwd)" "$HOME/.local/lib/anfs.d/nats"
}

kvget() { nats_real_as reader kv get wsm "$1" --raw; }

@test "projection apply: each installed space and the list onto the bus; kept when unchanged; removed with the space (on wsm remove, the bus's list first); -n writes nothing; 69 without the bus" {
  wsm install acme acme/main/tech >/dev/null
  # without the bus installed here: 69, and install did not fail for it
  run --separate-stderr wsm projection apply
  [ "$status" -eq 69 ] && [[ "$stderr" == *"the bus (anfs/nats) is not installed here"* ]] || { echo "$output $stderr"; false; }
  bus_lib
  nats_real_up
  run --separate-stderr wsm projection apply -n
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [[ "$output" == *acme*create*plan*space.hosta.acmeroot22* && "$output" == *acme/main/tech*create*plan*space.hosta.acmetech22* &&
     "$output" == *"the list"*create*plan*"spaces.hosta"* && "$output" == *"(0 as they are; 2 spaces)"* ]] || { echo "$output"; false; }
  run nats_real_as reader kv ls wsm
  [[ "$output" != *space* ]] || { echo "$output"; false; }
  run --separate-stderr wsm projection apply
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(kvget spaces.hosta | yq -p json -o json -I0 '[.host, .spaces]')" = '["hosta",[{"space":"acme","id":"acmeroot22"},{"space":"acme/main/tech","id":"acmetech22"}]]' ]
  [ "$(kvget space.hosta.acmetech22 | yq -p json -o json -I0 '[.space, .id, .host, .dir, .sections.anfsd]')" = \
    "[\"acme/main/tech\",\"acmetech22\",\"hosta\",\"$(sp acme/main/tech)\",{\"routes\":[{\"on\":\"run.failed\",\"notify\":\"person\"}]}]" ]
  # its policies: the rows of wsm policy ls for the space, merged down from the root space
  [ "$(kvget space.hosta.acmetech22 | yq -p json -oy -r '.policies[] | select(.field == "anfsd.approvals.merge") | .value + " " + .from')" = "person acme" ]
  # again: kept, nothing written (the revisions stay)
  local rev
  rev=$(nats_real_as reader kv get wsm space.hosta.acmeroot22 | grep -o 'revision: [0-9]*')
  run --separate-stderr wsm projection apply
  [ "$status" -eq 0 ] && [[ "$output" == *acme*keep*done* && "$output" == *"the list"*keep* ]] || { echo "$output"; false; }
  [ -n "$rev" ] && [ "$(nats_real_as reader kv get wsm space.hosta.acmeroot22 | grep -o 'revision: [0-9]*')" = "$rev" ]
  # validate compares the bus with the files (anfs-1e99h Q13): in step, then a file changed
  run --separate-stderr wsm projection validate --json
  [ "$status" -eq 0 ] && [[ "$output" == *'"thing":"acme/main/tech","rule":"projection","status":"ok"'* && "$output" == *'"thing":"the list","rule":"projection","status":"ok"'* ]] || { echo "$output $stderr"; false; }
  printf 'id: acmetech22\nrepositories: []\nanfsd: {routes: [{on: run.failed, notify: person}, {on: run.completed, notify: person}]}\n' > "$BATS_TEST_TMPDIR/srcs/acme/spaces/main/tech/space.yml"
  run --separate-stderr wsm projection validate --json
  [ "$status" -eq 1 ] && [[ "$output" == *'"thing":"acme/main/tech","rule":"projection","status":"fail","detail":"space.hosta.acmetech22 is not as the files say'* ]] || { echo "$output $stderr"; false; }
  wsm projection apply >/dev/null
  [ "$(kvget space.hosta.acmetech22 | yq -p json -oy -r '.sections.anfsd.routes | length')" = 2 ]
  # a space removed: wsm publishes again itself (quietly), the space's key gone, the list without
  # it; another host's keys are left alone
  nats_real_as wsm kv put wsm space.hostb.zzzzz23456 '{"id":"zzzzz23456"}' >/dev/null
  run --separate-stderr wsm remove acme/main/tech -y
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(kvget spaces.hosta | yq -p json -o json -I0 '[.spaces[].id]')" = '["acmeroot22"]' ]
  run kvget space.hosta.acmetech22
  [ "$status" -ne 0 ]
  kvget space.hostb.zzzzz23456 >/dev/null
  # a space installed: published at once
  wsm install acme/main/tech >/dev/null
  [ "$(kvget spaces.hosta | yq -p json -o json -I0 '[.spaces[].id]')" = '["acmeroot22","acmetech22"]' ]
  # the bus away: 69 asked by hand; wsm's own commands do not fail for it
  nats_real_down
  run --separate-stderr wsm projection apply
  [ "$status" -eq 69 ] && [[ "$stderr" == *"the bus cannot be asked"* ]] || { echo "$stderr"; false; }
  run --separate-stderr wsm projection validate --json
  [ "$status" -eq 0 ] && [[ "$output" == *'"rule":"spaces","status":"skip","detail":"the bus cannot be asked'* ]] || { echo "$output $stderr"; false; }
  run --separate-stderr wsm remove acme/main/tech -y
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
}
