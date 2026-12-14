#!/usr/bin/env bats
# lib/anfs/record.sh: the run lock, atomic writes and by: claims. Temp dirs only.
# Run: bats packages/anfs/tests/record.bats

unset ANFS_RECORD_HELD

setup() {
  LIBDIR="$BATS_TEST_DIRNAME/../home/.local/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  # shellcheck source=/dev/null
  source "$LIBDIR/files.sh"
  source "$LIBDIR/record.sh"
  F="$T/state/x.yml"
  mkdir -p "$T/state"
  printf 'version: 0.1.0\nfiles:\n  - "a"\n' > "$F"
}

by() { anfs_record_by "$@" | paste -sd' ' -; }

@test "write: the text whole, its directory made, nothing left beside it" {
  anfs_record_write "$T/new/dir/r.yml" $'a: 1\n'
  [ "$(cat "$T/new/dir/r.yml")" = "a: 1" ]
  [ -z "$(find "$T/new" -name '.*tmp*')" ]
}

@test "by: none is nobody, or what <missing> says (ppm: hand)" {
  [ "$(by "$F")" = "" ]
  [ "$(by "$F" . hand)" = hand ]
  run anfs_record_unclaimed "$F"
  [ "$status" -eq 0 ]
  run anfs_record_unclaimed "$F" . hand
  [ "$status" -eq 1 ]
}

@test "claim: added once, order kept, the rest of the record untouched" {
  anfs_record_claim "$F" stack:core/system
  anfs_record_claim "$F" dep:core/app
  anfs_record_claim "$F" stack:core/system
  [ "$(by "$F")" = "stack:core/system dep:core/app" ]
  [ "$(yq -r '.version + " " + (.files | join(","))' "$F")" = "0.1.0 a" ]
}

@test "claim with <missing>: a record with no by: keeps that asker" {
  anfs_record_claim "$F" stack:core/system . hand
  [ "$(by "$F")" = "hand stack:core/system" ]
}

@test "unclaim: drops one, prints who is left; empty is unclaimed" {
  anfs_record_claim "$F" hand
  anfs_record_claim "$F" stack:a/b
  run anfs_record_unclaim "$F" hand
  [ "$status" -eq 0 ]
  [ "$output" = stack:a/b ]
  anfs_record_unclaim "$F" stack:a/b >/dev/null
  run anfs_record_unclaimed "$F"
  [ "$status" -eq 0 ]
}

@test "a node: one entry of a list, picked with ANFS_RECORD_KEY" {
  printf 'skills:\n  - {address: core/a, by: [hand]}\n  - {address: core/b}\n' > "$F"
  ANFS_RECORD_KEY=core/b anfs_record_claim "$F" stack:core/system '.skills[] | select(.address == strenv(ANFS_RECORD_KEY))'
  [ "$(yq -r '.skills[1].by | join(" ")' "$F")" = stack:core/system ]
  [ "$(yq -r '.skills[0].by | join(" ")' "$F")" = hand ]
}

@test "set_by: the whole list; a bad claim is 64 and changes nothing; a missing file is 1" {
  anfs_record_set_by "$F" . hand dep:x/y
  [ "$(by "$F")" = "hand dep:x/y" ]
  run anfs_record_claim "$F" 'a b'
  [ "$status" -eq 64 ]
  [ "$(by "$F")" = "hand dep:x/y" ]
  run anfs_record_claim "$T/none.yml" hand
  [ "$status" -eq 1 ]
  [ ! -e "$T/none.yml" ]
}

@test "lock: taken, busy is 75 with who holds it, released; a dead holder's is broken" {
  local lock="$T/state/run.lock"
  anfs_record_lock "$lock"
  [ -d "$lock" ]
  run bash -c "unset ANFS_RECORD_HELD; source '$LIBDIR/files.sh'; source '$LIBDIR/record.sh'; anfs_record_lock '$lock' 2 || { rc=\$?; echo \"\$ANFS_LOCK_WHY\"; exit \$rc; }"
  [ "$status" -eq 75 ]
  [[ "$output" == *"held by pid"* ]]
  anfs_record_unlock "$lock"
  [ ! -d "$lock" ]
  mkdir "$lock"; echo 999999 > "$lock/pid"
  anfs_record_lock "$lock" 3
  [ "$(cat "$lock/pid")" != 999999 ]
}

@test "lock: a child of the holder runs under it, and its unlock leaves the holder's lock" {
  local lock="$T/state/run.lock"
  anfs_record_lock "$lock"
  run bash -c "source '$LIBDIR/files.sh'; source '$LIBDIR/record.sh'; anfs_record_lock '$lock' 2 && anfs_record_unlock '$lock'"
  [ "$status" -eq 0 ]
  [ -d "$lock" ]
  anfs_record_unlock "$lock"
}
