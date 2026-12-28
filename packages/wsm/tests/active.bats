#!/usr/bin/env bats
# The active space (anfs-0zvi6, pigeon; lib/anfs/scope.sh's anfs_active_space): --space, then
# ANFS_SPACE, then the current directory's. wsm space use SPACE sets ANFS_SPACE in the shell (the
# wsm shell function, through wsm __use), - clears it; none: the binary says the active space and
# where it comes from; space path with no QUERY, ls's scope and wsm exec follow it.
# Run: bats packages/wsm/tests/active.bats </dev/null

bats_require_minimum_version 1.5.0
load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  NOID=1 space_def acme <<<'{}'
  space_def acme tech <<<'id: techtech01'
  space_def acme web <<<'{}'
  wsm install acme acme/tech acme/web >/dev/null
}

@test "space use: none says the active space and where from; the binary refuses to set one; __use resolves a path, an id, a bare name" {
  cd "$(sp acme/tech)"
  run wsm space use --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.space + " " + .from + " " + .id' <<< "$output")" = "acme/tech directory techtech01" ] || { echo "$output"; false; }
  ANFS_SPACE=acme/web run wsm space use --json
  [ "$(yq -p json -r '.space + " " + .from' <<< "$output")" = "acme/web environment" ] || { echo "$output"; false; }
  cd "$HOME"
  run wsm space use
  [ "$status" -eq 0 ] && [[ "$output" == *"no active space"* ]]
  run wsm space use acme/tech
  [ "$status" -eq 1 ] && [[ "$output" == *"needs the wsm shell function"* ]]
  run wsm __use techtech01
  [ "$status" -eq 0 ] && [ "$output" = acme/tech ]
  run wsm __use acme/tech
  [ "$output" = acme/tech ]
  run wsm __use acme/nope
  [ "$status" -ne 0 ]
  cd "$(sp acme)"
  run wsm __use web
  [ "$status" -eq 0 ] && [ "$output" = acme/web ]
}

@test "space use in the shell: sets ANFS_SPACE, which space path and ls follow from anywhere; - clears it" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  ln -s "$WSM" "$BATS_TEST_TMPDIR/bin/wsm"
  local core="$BATS_TEST_DIRNAME/../../core/home/.config/sh/10-lib/anfs.sh"
  run bash --norc --noprofile -c '
    PATH="$1:$PATH"; anfs_complete() { :; }
    . "$2"; . "$3"
    cd "$HOME"
    wsm space use techtech01 </dev/null || exit 9
    echo "env=$ANFS_SPACE"
    wsm space path </dev/null
    ANFS_SCOPE=directory wsm ls 2>&1 >/dev/null </dev/null
    wsm space use - </dev/null
    echo "env=${ANFS_SPACE-unset}"
    wsm space use acme/nope </dev/null 2>/dev/null || echo refused
    echo "env=${ANFS_SPACE-unset}"' _ "$BATS_TEST_TMPDIR/bin" "$core" "$BATS_TEST_DIRNAME/../home/.config/sh/20-tools/wsm.sh"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[0]}" = "wsm: acme/tech is the active space (ANFS_SPACE)" ] || { echo "$output"; false; }
  [ "${lines[1]}" = "env=acme/tech" ]
  [ "${lines[2]}" = "$(sp acme/tech)" ]
  [ "${lines[3]}" = "acme/tech and below (from ANFS_SPACE); --space all for every space" ] || { echo "$output"; false; }
  [ "${lines[5]}" = "env=unset" ]
  [ "${lines[6]}" = refused ] && [ "${lines[7]}" = "env=unset" ]
}

@test "ANFS_SPACE wins over the directory, said once on stderr; one that names no space is refused" {
  cd "$(sp acme/web)"
  ANFS_SPACE=acme/tech run --separate-stderr wsm space path
  [ "$status" -eq 0 ] && [ "$output" = "$(sp acme/tech)" ]
  [[ "$stderr" == *"acme/tech (from ANFS_SPACE; the directory is acme/web's)"* ]] || { echo "$stderr"; false; }
  ANFS_SPACE=acme/nope run wsm space path
  [ "$status" -ne 0 ]
}
