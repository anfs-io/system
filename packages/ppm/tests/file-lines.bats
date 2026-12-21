#!/usr/bin/env bats
# add_to_file and remove_from_file (lib/ppm/core.sh): a package's hooks add a line to a file and take
# exactly that line away again, whatever it holds (anfs-2tjw: a / ended GNU sed's address, so a line
# such as `Include config.d/*.conf` was never removed on Linux). $HOME in the temp dir.
# Run: bats packages/ppm/tests/file-lines.bats

unset ANFS_WORK ANFS_WORK_SAID
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

teardown() { rm -f "${PPM_MSG_FILE:-}"; }

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  mkdir -p "$HOME"
  export ANFS_LOG=off
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../../anfs/home/.local/lib/anfs/platform.sh"
  source "$BATS_TEST_DIRNAME/../home/.local/lib/ppm/core.sh"
  F="$HOME/.ssh/config"
}

@test "remove_from_file: a line with a / goes, on either platform's code path (anfs-2tjw)" {
  local p
  for p in linux macos; do
    eval "os() { echo $p; }"
    mkdir -p "$HOME/.ssh"
    printf 'Host x\nInclude config.d/*.conf\n  User me\n' > "$F"
    remove_from_file "$F" 'Include config.d/*.conf'
    [ "$(cat "$F")" = $'Host x\n  User me' ] || { echo "$p: $(cat "$F")"; return 1; }
  done
}

@test "remove_from_file: only whole lines equal to the string; regex characters are literal" {
  printf '%s\n' 'a.b' 'axb' '^[x]$ \1 & |' 'keep a.b too' > "$BATS_TEST_TMPDIR/f"
  remove_from_file "$BATS_TEST_TMPDIR/f" 'a.b' '^[x]$ \1 & |'
  [ "$(cat "$BATS_TEST_TMPDIR/f")" = $'axb\nkeep a.b too' ]
}

@test "remove_from_file: the last line leaves an empty file; a missing file or line is no error" {
  echo only > "$BATS_TEST_TMPDIR/f"
  remove_from_file "$BATS_TEST_TMPDIR/f" only
  [ -f "$BATS_TEST_TMPDIR/f" ] && [ ! -s "$BATS_TEST_TMPDIR/f" ]
  remove_from_file "$BATS_TEST_TMPDIR/f" only
  remove_from_file "$BATS_TEST_TMPDIR/none" only
  [ ! -e "$BATS_TEST_TMPDIR/none" ]
}

@test "remove_from_file: a link is written through, its mode kept" {
  printf 'x/y\nz\n' > "$BATS_TEST_TMPDIR/real"
  chmod 600 "$BATS_TEST_TMPDIR/real"
  ln -s real "$BATS_TEST_TMPDIR/link"
  remove_from_file "$BATS_TEST_TMPDIR/link" x/y
  [ -L "$BATS_TEST_TMPDIR/link" ]
  [ "$(cat "$BATS_TEST_TMPDIR/real")" = z ]
  [ "$(stat -c %a "$BATS_TEST_TMPDIR/real" 2>/dev/null || stat -f %Lp "$BATS_TEST_TMPDIR/real")" = 600 ]
}

@test "add_to_file then remove_from_file: back to what was there" {
  mkdir -p "$HOME/.ssh"; printf 'Host x\n' > "$F"
  add_to_file "$F" 'Include config.d/*.conf'
  add_to_file "$F" 'Include config.d/*.conf'
  [ "$(grep -c 'Include' "$F")" = 1 ]
  remove_from_file "$F" 'Include config.d/*.conf'
  [ "$(cat "$F")" = 'Host x' ]
}
