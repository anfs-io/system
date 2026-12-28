#!/usr/bin/env bats
# lib/anfs/pins.sh: a pinned release fetched once, checked, and unpacked: one program (bin:) or
# a directory kept whole (dir:). curl is a stub serving $WEB.

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
load not  # not <command>: tests/not.bash


setup() {
  export HOME="$BATS_TEST_TMPDIR/home" XDG_CACHE_HOME="$BATS_TEST_TMPDIR/home/.cache" XDG_DATA_HOME="$BATS_TEST_TMPDIR/home/.local/share"
  mkdir -p "$HOME" "$BATS_TEST_TMPDIR/bin"
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  source "$LIB/paths.sh"
  source "$LIB/pins.sh"
  WEB="$BATS_TEST_TMPDIR/web"
  export WEB
  cat > "$BATS_TEST_TMPDIR/bin/curl" <<'STUB'
#!/usr/bin/env bash
out="" url=""
while [[ $# -gt 0 ]]; do case "$1" in -o) out="$2"; shift 2 ;; -*) shift ;; *) url="$1"; shift ;; esac; done
echo "$url" >> "$WEB/fetched"
f="$WEB/${url#https://github.com/}"
[[ -f "$f" ]] || exit 22
cp "$f" "$out"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  export _ANFS_PIN_PLATFORM=linux-arm64
  # a release: tool-1.2.0/ with a script and a data file, as tool-1.2.0-linux.tar.gz
  mkdir -p "$BATS_TEST_TMPDIR/src/tool-1.2.0/sub" "$WEB/o/tool/releases/download/v1.2.0"
  printf '#!/bin/sh\necho hi\n' > "$BATS_TEST_TMPDIR/src/tool-1.2.0/Tool.sh"
  echo data > "$BATS_TEST_TMPDIR/src/tool-1.2.0/sub/data"
  tar -czf "$WEB/o/tool/releases/download/v1.2.0/tool-1.2.0-linux.tar.gz" -C "$BATS_TEST_TMPDIR/src" tool-1.2.0
  anfs_sha256 "$WEB/o/tool/releases/download/v1.2.0/tool-1.2.0-linux.tar.gz"; SUM="$REPLY"
}

pins() {
  cat > "$BATS_TEST_TMPDIR/pins.yml" <<YML
tool:
  repo: o/tool
  version: v1.2.0
  asset: tool-{version#v}-{os}.tar.gz
  $1
  sha256:
    linux-arm64: ${2:-$SUM}
YML
}

@test "dir: the directory is unpacked whole, once; fetched again only when its download is gone" {
  pins 'dir: tool-{version#v}'
  anfs_pin_fetch "$BATS_TEST_TMPDIR/pins.yml" tool tool
  [ "$REPLY" = "$XDG_DATA_HOME/anfs/tools/tool/v1.2.0/tool-1.2.0" ]
  [ -f "$REPLY/Tool.sh" ] && [ "$(cat "$REPLY/sub/data")" = data ]
  [ -f "$XDG_CACHE_HOME/anfs/tools/tool/v1.2.0/tool-1.2.0-linux.tar.gz" ]
  anfs_pin_fetch "$BATS_TEST_TMPDIR/pins.yml" tool tool
  [ "$(wc -l < "$WEB/fetched")" -eq 1 ]
  rm "$XDG_CACHE_HOME/anfs/tools/tool/v1.2.0/tool-1.2.0-linux.tar.gz"
  anfs_pin_fetch "$BATS_TEST_TMPDIR/pins.yml" tool tool
  [ "$(wc -l < "$WEB/fetched")" -eq 2 ] && [ -f "$REPLY/sub/data" ]
}

@test "bin: the one program, as before" {
  pins 'bin: tool-{version#v}/Tool.sh'
  anfs_pin_fetch "$BATS_TEST_TMPDIR/pins.yml" tool tool
  [ "$REPLY" = "$XDG_DATA_HOME/anfs/tools/tool/v1.2.0/Tool.sh" ] && [ -x "$REPLY" ]
}

@test "a wrong sum, a missing directory, both or neither of bin and dir: nothing in DATA, the error said" {
  pins 'dir: tool-{version#v}' "$(printf '%064d' 0)"
  not anfs_pin_fetch "$BATS_TEST_TMPDIR/pins.yml" tool tool
  [[ "$PIN_ERR" == *"sha256 $SUM, pinned 000"* ]]
  [ ! -e "$XDG_DATA_HOME/anfs/tools/tool/v1.2.0/tool-1.2.0" ]
  pins 'dir: nope'
  not anfs_pin_fetch "$BATS_TEST_TMPDIR/pins.yml" tool tool
  [[ "$PIN_ERR" == *"holds no directory nope"* ]]
  pins 'dir: x
  bin: y'
  not anfs_pin_read "$BATS_TEST_TMPDIR/pins.yml" tool
  [[ "$PIN_ERR" == *"bin or dir (one)"* ]]
  pins ''
  not anfs_pin_read "$BATS_TEST_TMPDIR/pins.yml" tool
  [[ "$PIN_ERR" == *"bin or dir (one)"* ]]
  pins 'dir: ../x'
  not anfs_pin_read "$BATS_TEST_TMPDIR/pins.yml" tool
}
