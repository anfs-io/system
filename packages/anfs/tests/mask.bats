#!/usr/bin/env bats
# lib/anfs/mask.sh: anfs_mask and anfs_run_masked (anfs-atrus), and anfs_run's record of a masked
# line (log.sh). Fake secrets only. A temp HOME with every XDG directory inside it.
# Run: bats packages/anfs/tests/mask.bats </dev/null

load not  # not <command>: anfs/tests/not.bash

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
# nor a run's (anfsd), nor a harness's
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  LIBDIR="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"
  # shellcheck source=/dev/null
  source "$LIBDIR/mask.sh"
  SECRET='fake-tskey-auth-k1x2.y*z[0]+/&\q'
}

# a command that prints <text> on stdout and <text> on stderr, then exits <code>
both() { printf 'out %s\n' "$1"; printf 'err %s\n' "$1" >&2; return "${2:-0}"; }

@test "a value is replaced by <VAR>, every time on a line, and the rest is kept" {
  run anfs_mask SECRET <<< "key=$SECRET and again $SECRET."
  [ "$status" -eq 0 ]
  [ "$output" = "key=<SECRET> and again <SECRET>." ]
}

@test "regex and glob characters in the secret are matched literally, not as a pattern" {
  local GLOB='fake*****' DOTS='fake.....'
  run anfs_mask GLOB DOTS <<< "fakeXXXXX fake..... fake***** fakeZZZZZ"
  [ "$output" = "fakeXXXXX <DOTS> <GLOB> fakeZZZZZ" ]
  # & in a replacement (patsub_replacement) is not the match either
  run anfs_mask SECRET <<< "$SECRET"
  [ "$output" = "<SECRET>" ]
}

@test "multi-line output; a last line with no newline is written with none" {
  output=$(printf 'one %s\ntwo\n\nthree %s' "$SECRET" "$SECRET" | anfs_mask SECRET; printf '|')
  [ "$output" = $'one <SECRET>\ntwo\n\nthree <SECRET>|' ]
}

@test "a multi-line secret is masked a line at a time" {
  local KEY=$'-----BEGIN FAKE KEY-----\nAAAAfakefakefakefake\nshort\n-----END FAKE KEY-----'
  run anfs_mask KEY <<< "$KEY"
  [ "$output" = $'<KEY>\n<KEY>\nshort\n<KEY>' ]
}

@test "short, empty and unset values are not masked (under 8 characters)" {
  local SHORT=fake123 EMPTY=""
  unset NOPE
  run anfs_mask SHORT EMPTY NOPE <<< "fake123 stays"
  [ "$status" -eq 0 ]
  [ "$output" = "fake123 stays" ]
  local EIGHT=fake1234
  run anfs_mask EIGHT <<< "fake1234 goes"
  [ "$output" = "<EIGHT> goes" ]
}

@test "the longest first: a secret inside another is masked whole" {
  local INNER=fakeinner1 OUTER=fakeinner1-and-more
  run anfs_mask INNER OUTER <<< "fakeinner1-and-more fakeinner1"
  [ "$output" = "<OUTER> <INNER>" ]
}

@test "URL-encoded: upper and lower case hex, a space as %20 or +" {
  local PW='fake pass/word@1'
  run anfs_mask PW <<< "u=fake%20pass%2Fword%401 l=fake%20pass%2fword%401 p=fake+pass%2Fword%401"
  [ "$output" = "u=<PW> l=<PW> p=<PW>" ]
}

@test "base64 only when asked: alone, and inside a longer encoded stream at any offset" {
  local enc
  enc=$(printf '%s' "$SECRET" | base64 | tr -d '\n')
  run anfs_mask SECRET <<< "$enc"
  [ "$output" = "$enc" ]
  run anfs_mask --base64 SECRET <<< "$enc"
  [ "$output" = "<SECRET>" ]
  local p
  for p in "" "u:" "us:" "use:"; do
    enc=$(printf '%s%s' "$p" "$SECRET" | base64 | tr -d '\n')
    run anfs_mask --base64 SECRET <<< "Authorization: Basic $enc"
    [[ "$output" == *"<SECRET>"* ]]
    # what is left of the encoding is at most a group either side: not the secret's
    local rest="${output#Authorization: Basic }"
    rest="${rest//<SECRET>/}"
    [ "${#rest}" -le 8 ]
  done
}

@test "a name that is no variable's is 2, and nothing is printed" {
  run anfs_mask 'not-a-name' <<< "text"
  [ "$status" -eq 2 ]
  [[ "$output" == *"not a variable name: not-a-name"* ]]
  [[ "$output" != *text* ]]
}

@test "anfs_run_masked: stdout and stderr each masked on its own stream" {
  anfs_run_masked SECRET -- both "$SECRET" >"$T/out" 2>"$T/err"
  [ "$(cat "$T/out")" = "out <SECRET>" ]
  [ "$(cat "$T/err")" = "err <SECRET>" ]
}

@test "anfs_run_masked: the command's exit status, with and without pipefail and errexit" {
  run anfs_run_masked SECRET -- both "$SECRET" 7
  [ "$status" -eq 7 ]
  run bash -c 'set -euo pipefail; source "$1"; S="$2"; rc=0; anfs_run_masked S -- sh -c "echo \"\$0\"; exit 5" "$S" || rc=$?; echo "rc=$rc"' _ "$LIBDIR/mask.sh" "$SECRET"
  [ "$status" -eq 0 ]
  [ "$output" = $'<S>\nrc=5' ]
  run bash -c 'source "$1"; S="$2"; anfs_run_masked S -- true; echo "rc=$?"' _ "$LIBDIR/mask.sh" "$SECRET"
  [ "$output" = "rc=0" ]
}

@test "anfs_run_masked: the command keeps stdin and the caller's descriptors (a key on fd 3)" {
  reads() { local k; IFS= read -r k <&3; printf 'got %s\n' "$k"; cat; }
  run anfs_run_masked SECRET -- reads 3< <(printf '%s\n' "$SECRET") <<< "stdin $SECRET"
  [ "$status" -eq 0 ]
  [ "$output" = $'got <SECRET>\nstdin <SECRET>' ]
}

@test "anfs_run_masked: --stderr-copy appends the masked stderr to a file" {
  echo before > "$T/copy"
  anfs_run_masked --stderr-copy "$T/copy" SECRET -- both "$SECRET" 2>"$T/err" >/dev/null
  [ "$(cat "$T/copy")" = $'before\nerr <SECRET>' ]
  [ "$(cat "$T/err")" = "err <SECRET>" ]
}

@test "anfs_run_masked: a usage error or a bad name is 2, and the command never runs" {
  run anfs_run_masked SECRET both "$SECRET"
  [ "$status" -eq 2 ]
  [[ "$output" == *usage* ]]
  run anfs_run_masked 'bad name' -- touch "$T/ran"
  [ "$status" -eq 2 ]
  [ ! -e "$T/ran" ]
  run anfs_run_masked --nope SECRET -- touch "$T/ran"
  [ "$status" -eq 2 ]
  [ ! -e "$T/ran" ]
}

@test "the secret is never in another process's argv (sed, grep, awk, tr, base64, cat, tee stubbed)" {
  local stubs="$T/stubs" n
  mkdir -p "$stubs"
  for n in sed grep awk tr base64 cat tee perl head tail cut; do
    real=$(command -v "$n" || true)
    [ -n "$real" ] || continue
    printf '#!/bin/sh\nprintf "%%s\\n" "$0 $*" >> "%s/argv"\nexec "%s" "$@"\n' "$T" "$real" > "$stubs/$n"
    chmod +x "$stubs/$n"
  done
  : > "$T/argv"
  PATH="$stubs:$PATH" anfs_run_masked --base64 --stderr-copy "$T/copy" SECRET -- both "$SECRET" >"$T/out" 2>"$T/err"
  printf '%s\n' "$SECRET" | PATH="$stubs:$PATH" anfs_mask --base64 SECRET > /dev/null
  # the stubs ran (base64 and tee at least), and none was given the secret
  grep -q base64 "$T/argv"
  grep -q tee "$T/argv"
  not grep -qF "$SECRET" "$T/argv"
  not grep -qF "fake-tskey" "$T/argv"
}

@test "anfs_run: a masked line's output and command line are masked in the run's log and anfs.log" {
  # shellcheck source=/dev/null
  source "$LIBDIR/paths.sh"
  source "$LIBDIR/log.sh"
  CLI_TOOL=masktest
  unset ANFS_LOG ANFS_STATE_HOME ANFS_VERBOSE
  ANFS_RUN_LOG="$T/run.log"
  run anfs_run "join" -- anfs_run_masked SECRET -- both "--auth-key=$SECRET" 3
  [ "$status" -eq 3 ]
  not grep -qF "fake-tskey" "$T/run.log"
  grep -qF -- "--auth-key=<SECRET>" "$T/run.log"
  grep -qF "out --auth-key=<SECRET>" "$T/run.log"
  [[ "$output" != *fake-tskey* ]]
  grep -qF "exited 3" "$XDG_STATE_HOME/anfs/anfs.log"
  not grep -qF "fake-tskey" "$XDG_STATE_HOME/anfs/anfs.log"
}
