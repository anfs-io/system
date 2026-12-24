#!/usr/bin/env bats
# sh/10-lib/anfs-hooks.sh: in-shell hooks (anfs_hook_add, anfs_hook_remove, anfs_hook_run; ADR anfs-001). The
# library is sourced by the bash and the zsh rc, so every case runs a small script under bash
# 5.2+ (Homebrew's when present) and under `zsh -f`, and expects the same output from each.
# Run: bats packages/core/tests/shell-hooks.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  LIB="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/home/.config/sh/10-lib/anfs-hooks.sh"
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

@test "handlers run in the order added, with the args" {
  script <<'SH'
a() { echo "a:$1:$2"; }
b() { echo "b:$#"; }
c() { echo c; }
anfs_hook_add x.done b
anfs_hook_add x.done a
anfs_hook_add x.done c
anfs_hook_run x.done "one two" three
SH
  expect <<'OUT'
b:2
a:one two:three
c
OUT
  both
}

@test "adding twice is once, and keeps the first position" {
  script <<'SH'
a() { echo a; }
b() { echo b; }
anfs_hook_add x.done a
anfs_hook_add x.done b
anfs_hook_add x.done a
anfs_hook_run x.done
anfs_hook_add --list
SH
  expect <<'OUT'
a
b
x.done a
x.done b
OUT
  both
}

@test "anfs_hook_remove removes one handler and leaves the others in order" {
  script <<'SH'
a() { echo a; }
b() { echo b; }
c() { echo c; }
anfs_hook_add x.done a; anfs_hook_add x.done b; anfs_hook_add x.done c
anfs_hook_remove x.done b
anfs_hook_run x.done
anfs_hook_remove x.done nope
anfs_hook_remove x.done a; anfs_hook_remove x.done c
anfs_hook_run x.done
echo "rc=$?"
anfs_hook_add --list x.done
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

@test "a before-hook (…ing) stops at the first failing handler and returns its status" {
  script <<'SH'
a() { echo a; }
b() { echo b; return 3; }
c() { echo c; }
anfs_hook_add x.starting a; anfs_hook_add x.starting b; anfs_hook_add x.starting c
anfs_hook_run x.starting
echo "rc=$?"
anfs_hook_remove x.starting b
anfs_hook_run x.starting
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

@test "an after-hook runs every handler, ignores failures and returns 0" {
  script <<'SH'
a() { echo a; return 1; }
b() { echo b; return 4; }
anfs_hook_add x.started a; anfs_hook_add x.started b
anfs_hook_run x.started
echo "rc=$?"
anfs_hook_add x.loaded a; anfs_hook_add x.loaded b
anfs_hook_run x.loaded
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

@test "a handler changes the locals of the function that ran the hook (the ssh pattern)" {
  script <<'SH'
add_opt() { ssh_opts+=(-o "SetEnv=A=b c"); }
add_env() { ssh_env="$ssh_env X=1"; }
anfs_hook_add ssh.connecting add_opt
anfs_hook_add ssh.connecting add_env
connect() {
  local ssh_opts=(-p 22) ssh_env=base
  anfs_hook_run ssh.connecting "$@" || return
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

@test "--once: a later anfs_hook_add is called at once, with the args, spaces and quotes intact" {
  script <<'SH'
early() { echo "early:$#"; }
late() { printf '<%s>' "$@"; echo; }
anfs_hook_add secrets.loaded early
anfs_hook_run --once secrets.loaded "a b" "it's" 'say "hi"' '$HOME' '' "two
lines"
anfs_hook_add secrets.loaded late
anfs_hook_add secrets.loaded late
anfs_hook_run --once tool.ready
anfs_hook_add tool.ready early
anfs_hook_add tool.never late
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

@test "sourcing the library again keeps the handlers added and --once hooks" {
  script <<'SH'
a() { echo "a:$1"; }
anfs_hook_add x.done a
anfs_hook_run --once x.loaded v1
. "$lib"
anfs_hook_run x.done again
anfs_hook_add x.loaded a
SH
  expect <<'OUT'
a:again
a:v1
OUT
  both
}

@test "an invalid hook name is refused with status 2" {
  script <<'SH'
a() { :; }
for ev in nodot Upper.case a.b.c .x x. x.-y a--b.c a_b.c 'a b.c' 1x.y; do
  anfs_hook_add "$ev" a 2>/dev/null
  printf '%s' "$?"
done
echo
anfs_hook_run bad 2>&1
echo "rc=$?"
anfs_hook_add ok-tool.ok-hook2 a && echo ok
anfs_hook_add x.done 'a b' 2>&1
echo "rc=$?"
SH
  expect <<'OUT'
2222222222
anfs: 'bad' is not a hook name (<tool>.<name>: lowercase, one dot)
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
anfs_hook_add x.done gone
anfs_hook_add x.done b
anfs_hook_add x.starting gone
anfs_hook_run x.done
anfs_hook_run x.done
anfs_hook_run x.starting
echo "rc=$?"
SH
  expect <<'OUT'
anfs: hook handler 'gone' is not a function (skipped)
b
b
rc=0
OUT
  both
}
