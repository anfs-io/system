#!/usr/bin/env bats
# The store engine's new ids (FORMAT.md 2.4; thistle Q1, anfs-mdzl4): ten random base36
# characters, drawn again until they hold a digit and a letter, so an id written bare in prose is
# never a word. The draw is format.sh's _fmt_draw_id, read alone from the file.
# Run: bats packages/dsm/tests/ids.bats </dev/null

load helper

setup() {
  dsm_setup
}

@test "a new id: ten of base36, a digit and a letter in every one" {
  local lib="$PKG/home/.local/lib/anfs/tools/dsm/format/format.sh"
  run bash -c 'FMT_ALPHABET=0123456789abcdefghijklmnopqrstuvwxyz DSM_ID_LEN=10
    eval "$(sed -n "/^_fmt_draw_id() {/,/^}/p" "$1")"
    for (( i = 0; i < 3000; i++ )); do _fmt_draw_id; printf "%s\n" "$REPLY"; done' _ "$lib"
  [ "$status" -eq 0 ]
  [ "$(wc -l <<< "$output")" -eq 3000 ]
  not grep -qvE '^[0-9a-z]{10}$' <<< "$output"
  not grep -qvE '[0-9]' <<< "$output"
  not grep -qvE '[a-z]' <<< "$output"
  # a short alphabet of digits and one letter: the rule still holds, drawn again as often as it takes
  run bash -c 'FMT_ALPHABET=0123456789abcdefghijklmnopqrstuvwxyz DSM_ID_LEN=2
    eval "$(sed -n "/^_fmt_draw_id() {/,/^}/p" "$1")"
    for (( i = 0; i < 500; i++ )); do _fmt_draw_id; printf "%s\n" "$REPLY"; done' _ "$lib"
  [ "$status" -eq 0 ]
  not grep -qvE '^([0-9][a-z]|[a-z][0-9])$' <<< "$output"
}

@test "dsm record create: the id it gives has a digit and a letter" {
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml 'prefix: acme\nformat: "3.2"\n'
  mkdir -p "$HOME/docs/items"
  cd "$HOME/docs" && git add -A && git commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  for n in 1 2 3; do
    _DSM_ALIAS_TRY=falcon run dsm record create --type items --json --from - <<DOC
---
type: item
title: One $n
kind: idea
state: draft
---

# One $n
DOC
    [ "$status" -eq 0 ]
    id=$(jf "$output" .result.id)
    [[ "$id" =~ ^[0-9a-z]{10}$ && "$id" == *[0-9]* && "$id" == *[a-z]* ]]
  done
}
