#!/usr/bin/env bats
# sh/10-lib/anfs-events.sh: in-shell events (anfs_on, anfs_off, anfs_emit; ADR anfs-001). The
# library is sourced by the bash and the zsh rc, so every case runs a small script under bash
# 5.2+ (Homebrew's when present) and under `zsh -f`, and expects the same output from each.
# Run: bats packages/anfs/tests/shell-events.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  LIB="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/home/.config/sh/10-lib/anfs-events.sh"
  S="$BATS_TEST_TMPDIR/script"
  E="$BATS_TEST_TMPDIR/expected"
  # Homebrew's bash when there is one, else the PATH's, as a path: a script run under env -i (its
  # PATH /usr/bin:/bin) would find macOS's 3.2 by the bare name. A setup's last command decides
  # its status, so no bare `[ ] &&` here (anfsd's post-merge runs with no HOMEBREW_PREFIX)
  BASH5="$(command -v bash)"
  if [ -x "${HOMEBREW_PREFIX:-/nonexistent}/bin/bash" ]; then BASH5="$HOMEBREW_PREFIX/bin/bash"; fi
}

# The script on stdin, after a line that sources the library ($lib, its path)
script() {
  { printf 'lib=%q; . "$lib"\n' "$LIB"; cat; } > "$S"
}

# The expected output (stdout and stderr) on stdin
expect() {
  cat > "$E"
}

# Run the script under bash and zsh; each one's output must be the expected
both() {
  local sh out
  "$BASH5" -c '[ "${BASH_VERSINFO[0]}${BASH_VERSINFO[1]}" -ge 52 ]' || skip "$BASH5 is older than 5.2"
  command -v zsh >/dev/null || skip "no zsh"
  for sh in bash zsh; do
    if [ "$sh" = bash ]; then
      out=$("$BASH5" --norc --noprofile "$S" 2>&1)
    else
      out=$(zsh -f "$S" 2>&1)
    fi
    if [ "$out" != "$(cat "$E")" ]; then
      echo "under $sh:"
      diff <(printf '%s\n' "$out") "$E"
      return 1
    fi
  done
}

@test "handlers run in registration order, with the args" {
  script <<'SH'
a() { echo "a:$1:$2"; }
b() { echo "b:$#"; }
c() { echo c; }
anfs_on x.done b
anfs_on x.done a
anfs_on x.done c
anfs_emit x.done "one two" three
SH
  expect <<'OUT'
b:2
a:one two:three
c
OUT
  both
}

@test "registering twice is once, and keeps the first position" {
  script <<'SH'
a() { echo a; }
b() { echo b; }
anfs_on x.done a
anfs_on x.done b
anfs_on x.done a
anfs_emit x.done
anfs_on --list
SH
  expect <<'OUT'
a
b
x.done a
x.done b
OUT
  both
}

@test "anfs_off unregisters one handler and leaves the others in order" {
  script <<'SH'
a() { echo a; }
b() { echo b; }
c() { echo c; }
anfs_on x.done a; anfs_on x.done b; anfs_on x.done c
anfs_off x.done b
anfs_emit x.done
anfs_off x.done nope
anfs_off x.done a; anfs_off x.done c
anfs_emit x.done
echo "rc=$?"
anfs_on --list x.done
echo end
SH
  expect <<'OUT'
a
c
rc=0
end
OUT
  both
}

@test "a before-event (…ing) stops at the first failing handler and returns its status" {
  script <<'SH'
a() { echo a; }
b() { echo b; return 3; }
c() { echo c; }
anfs_on x.starting a; anfs_on x.starting b; anfs_on x.starting c
anfs_emit x.starting
echo "rc=$?"
anfs_off x.starting b
anfs_emit x.starting
echo "rc=$?"
SH
  expect <<'OUT'
a
b
rc=3
a
c
rc=0
OUT
  both
}

@test "an after-event runs every handler, ignores failures and returns 0" {
  script <<'SH'
a() { echo a; return 1; }
b() { echo b; return 4; }
anfs_on x.started a; anfs_on x.started b
anfs_emit x.started
echo "rc=$?"
anfs_on x.loaded a; anfs_on x.loaded b
anfs_emit x.loaded
echo "rc=$?"
SH
  expect <<'OUT'
a
b
rc=0
a
b
rc=0
OUT
  both
}

@test "a handler changes the emitting function's locals (the ssh pattern)" {
  script <<'SH'
add_opt() { ssh_opts+=(-o "SetEnv=A=b c"); }
add_env() { ssh_env="$ssh_env X=1"; }
anfs_on ssh.connecting add_opt
anfs_on ssh.connecting add_env
connect() {
  local ssh_opts=(-p 22) ssh_env=base
  anfs_emit ssh.connecting "$@" || return
  printf '<%s>' "${ssh_opts[@]}"
  echo
  echo "$ssh_env"
}
connect host
echo "outside:${ssh_opts[*]-}:${ssh_env-}"
SH
  expect <<'OUT'
<-p><22><-o><SetEnv=A=b c>
base X=1
outside::
OUT
  both
}

@test "--once: a later anfs_on is called at once, with the args, spaces and quotes intact" {
  script <<'SH'
early() { echo "early:$#"; }
late() { printf '<%s>' "$@"; echo; }
anfs_on fnox.loaded early
anfs_emit --once fnox.loaded "a b" "it's" 'say "hi"' '$HOME' '' "two
lines"
anfs_on fnox.loaded late
anfs_on fnox.loaded late
anfs_emit --once tool.ready
anfs_on tool.ready early
anfs_on tool.never late
echo end
SH
  expect <<'OUT'
early:6
<a b><it's><say "hi"><$HOME><><two
lines>
early:0
end
OUT
  both
}

@test "sourcing the library again keeps registrations and --once events" {
  script <<'SH'
a() { echo "a:$1"; }
anfs_on x.done a
anfs_emit --once x.loaded v1
. "$lib"
anfs_emit x.done again
anfs_on x.loaded a
SH
  expect <<'OUT'
a:again
a:v1
OUT
  both
}

@test "an invalid event name is refused with status 2" {
  script <<'SH'
a() { :; }
for ev in nodot Upper.case a.b.c .x x. x.-y a--b.c a_b.c 'a b.c' 1x.y; do
  anfs_on "$ev" a 2>/dev/null
  printf '%s' "$?"
done
echo
anfs_emit bad 2>&1
echo "rc=$?"
anfs_on ok-tool.ok-event2 a && echo ok
anfs_on x.done 'a b' 2>&1
echo "rc=$?"
SH
  expect <<'OUT'
2222222222
anfs: 'bad' is not an event name (<tool>.<event>: lowercase, one dot)
rc=2
ok
anfs: 'a b' is not a function name
rc=2
OUT
  both
}

@test "a handler that is not a function is skipped, with one warning per name" {
  script <<'SH'
b() { echo b; }
anfs_on x.done gone
anfs_on x.done b
anfs_on x.starting gone
anfs_emit x.done
anfs_emit x.done
anfs_emit x.starting
echo "rc=$?"
SH
  expect <<'OUT'
anfs: event handler 'gone' is not a function (skipped)
b
b
rc=0
OUT
  both
}
