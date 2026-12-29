#!/usr/bin/env bats
# sh/10-lib/anfs-shell.sh: anfs_complete, os and load_conf, the helpers every package's snippet may
# call as it loads (shell-frameworks/02-portable). Each case runs a script under bash 5.2+
# (Homebrew's when present) and under `zsh -f`, in a temp HOME with every XDG_* inside it, with
# ANFS_CLI_SHELL set as the rc sets it.
# Run: bats packages/core/tests/shell-lib.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  LIB="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/home/.config/sh/10-lib/anfs-shell.sh"
  T="$BATS_TEST_TMPDIR"
  H="$T/home"
  BIN="$T/bin"
  LOG="$T/calls"
  mkdir -p "$H/.local/bin" "$H/.local/lib" "$BIN"
  : > "$LOG"
  # Homebrew's bash when there is one, else the PATH's, as a path: a script run under env -i (its
  # PATH /usr/bin:/bin) would find macOS's 3.2 by the bare name. A setup's last command decides
  # its status, so no bare `[ ] &&` here (anfsd's post-merge runs with no HOMEBREW_PREFIX)
  BASH5="$(command -v bash)"
  if [ -x "${HOMEBREW_PREFIX:-/nonexistent}/bin/bash" ]; then BASH5="$HOMEBREW_PREFIX/bin/bash"; fi
  "$BASH5" -c '[ "${BASH_VERSINFO[0]}${BASH_VERSINFO[1]}" -ge 52 ]' || skip "$BASH5 is older than 5.2"
  command -v zsh >/dev/null || skip "no zsh"
}

# stub <dir> <name>: a tool that logs its arguments and prints a completion for the shell it is
# asked for (its last argument): zsh's a #compdef file, bash's a `complete -F`
stub() {
  cat > "$1/$2" <<STUB
#!/bin/sh
echo "$2 \$*" >> "$LOG"
for last; do :; done
case "\$last" in
  zsh) printf '#compdef $2\n_$2() { compadd one two; }\n' ;;
  bash) printf '_$2_c() { COMPREPLY=(one two); }\ncomplete -F _$2_c $2\necho "sourced $2" >&2\n' ;;
esac
STUB
  chmod +x "$1/$2"
}

# sh_in <shell> <script>: the script after the library, in the temp HOME; stdout and stderr together
sh_in() {
  local sh=$1 s="$T/script.$1"
  { printf '. %q\n' "$LIB"; printf '%s\n' "$2"; } > "$s"
  local -a run=("$BASH5" --norc --noprofile)
  [ "$sh" = bash ] || run=(zsh -f)
  env -i HOME="$H" PATH="$BIN:$H/.local/bin:/usr/bin:/bin" ANFS_CLI_SHELL="$sh" _ANFS_SHELL_LIB="$H/.local/lib/anfs" \
    XDG_CONFIG_HOME="$H/.config" XDG_DATA_HOME="$H/.local/share" XDG_STATE_HOME="$H/.local/state" \
    XDG_CACHE_HOME="$H/.cache" _PPM_FPATH="$H/.local/share/zsh/completions" \
    "${run[@]}" "$s" 2>&1
}

cache() { # <shell> <cmd>: where anfs_complete keeps it
  if [ "$1" = zsh ]; then echo "$H/.local/share/zsh/completions/_$2"; else echo "$H/.cache/bash/completions/$2"; fi
}

@test "anfs_complete: the first start writes the cache, the second neither runs the tool nor rewrites it" {
  stub "$BIN" mytool
  for sh in zsh bash; do
    : > "$LOG"
    out=$(sh_in $sh 'anfs_complete mytool')
    [ "$(cat "$LOG")" = "mytool completion $sh" ] || { echo "$sh: $(cat "$LOG")"; false; }
    [ -s "$(cache $sh mytool)" ]
    touch -t 202001010000 "$BIN/mytool"
    out=$(sh_in $sh 'anfs_complete mytool')
    [ "$(wc -l < "$LOG")" -eq 1 ] || { echo "$sh ran again: $(cat "$LOG")"; false; }
  done
}

@test "anfs_complete: regenerated when the tool is newer than the cache" {
  stub "$BIN" mytool
  for sh in zsh bash; do
    sh_in $sh 'anfs_complete mytool' >/dev/null
    touch -t 202001010000 "$(cache $sh mytool)"
    : > "$LOG"
    sh_in $sh 'anfs_complete mytool' >/dev/null
    [ "$(cat "$LOG")" = "mytool completion $sh" ] || { echo "$sh: $(cat "$LOG")"; false; }
    [ ! "$(cache $sh mytool)" -ot "$BIN/mytool" ]
  done
}

@test "anfs_complete: an anfs tool is regenerated when lib/anfs/cli.sh or its own completion.sh is newer" {
  stub "$H/.local/bin" atool
  mkdir -p "$H/.local/lib/anfs" "$H/.local/lib/atool"
  : > "$H/.local/lib/anfs/cli.sh"
  : > "$H/.local/lib/atool/completion.sh"
  touch -t 202001010000 "$H/.local/bin/atool" "$H/.local/lib/anfs/cli.sh" "$H/.local/lib/atool/completion.sh"
  for sh in zsh bash; do
    sh_in $sh 'anfs_complete atool' >/dev/null
    : > "$LOG"
    sh_in $sh 'anfs_complete atool' >/dev/null
    [ ! -s "$LOG" ]
    touch "$H/.local/lib/anfs/cli.sh"
    sh_in $sh 'anfs_complete atool' >/dev/null
    # the cd cache too (anfs-glxb9): the cds are read from the tool's __schema
    [ "$(cat "$LOG")" = "atool __schema"$'\n'"atool completion $sh" ] || { echo "$sh cli: $(cat "$LOG")"; false; }
    touch -t 202001010000 "$H/.local/lib/anfs/cli.sh"
    : > "$LOG"
    touch "$H/.local/lib/atool/completion.sh"
    sh_in $sh 'anfs_complete atool' >/dev/null
    [ "$(cat "$LOG")" = "atool completion $sh" ] || { echo "$sh lib: $(cat "$LOG")"; false; }
    touch -t 202001010000 "$H/.local/lib/atool/completion.sh"
  done
  # a tool elsewhere on PATH is not regenerated for cli.sh
  stub "$BIN" other
  touch -t 202001010000 "$BIN/other"
  sh_in zsh 'anfs_complete other' >/dev/null
  touch "$H/.local/lib/anfs/cli.sh"
  : > "$LOG"
  sh_in zsh 'anfs_complete other' >/dev/null
  [ ! -s "$LOG" ]
}

@test "anfs_complete: the tool's own arguments come before the shell" {
  stub "$BIN" vl
  for sh in zsh bash; do
    : > "$LOG"
    sh_in $sh 'anfs_complete vl complete' >/dev/null
    [ "$(cat "$LOG")" = "vl complete $sh" ] || { echo "$sh: $(cat "$LOG")"; false; }
    : > "$LOG"
    rm -f "$(cache $sh vl)"
    sh_in $sh 'anfs_complete vl completion --shell' >/dev/null
    [ "$(cat "$LOG")" = "vl completion --shell $sh" ]
  done
}

@test "anfs_complete in zsh: _mytool in \$_PPM_FPATH, and completable after compinit" {
  stub "$BIN" mytool
  run sh_in zsh 'anfs_complete mytool
fpath=($_PPM_FPATH $fpath)
autoload -Uz compinit && compinit -D -d $XDG_CACHE_HOME/zcompdump
print -r -- "comp=$_comps[mytool]"'
  [ "$status" -eq 0 ]
  [ "$output" = "comp=_mytool" ]
  [ "$(head -1 "$H/.local/share/zsh/completions/_mytool")" = "#compdef mytool" ]
  [ ! -e "$H/.cache/bash" ]
}

@test "anfs_complete in bash: sourced, complete -p is set; once set, not sourced again" {
  stub "$BIN" mytool
  run sh_in bash 'anfs_complete mytool
complete -p mytool
anfs_complete mytool
echo end'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "sourced mytool" ]
  [ "${lines[1]}" = "complete -F _mytool_c mytool" ]
  [ "${lines[2]}" = "end" ]
  # the second start: from the cache, sourced
  : > "$LOG"
  run sh_in bash 'anfs_complete mytool; complete -p mytool'
  [ "${lines[0]}" = "sourced mytool" ]
  [ ! -s "$LOG" ]
  [ ! -e "$H/.local/share/zsh" ]
}

@test "anfs_complete: an absent tool, a function of the name, or no ANFS_CLI_SHELL do nothing, silently" {
  for sh in zsh bash; do
    run sh_in $sh 'anfs_complete nosuchtool; echo "rc=$?"'
    [ "$output" = "rc=0" ] || { echo "$sh: $output"; false; }
    run sh_in $sh 'fn() { echo called; }; anfs_complete fn; echo "rc=$?"'
    [ "$output" = "rc=0" ]
    run sh_in $sh 'anfs_complete; echo "rc=$?"'
    [ "$output" = "rc=0" ]
  done
  [ ! -e "$H/.cache/bash" ]
  [ ! -e "$H/.local/share/zsh" ]
  stub "$BIN" mytool
  run sh_in zsh 'unset ANFS_CLI_SHELL; anfs_complete mytool; echo "rc=$?"'
  [ "$output" = "rc=0" ]
  [ ! -s "$LOG" ]
  # a tool that fails, or prints nothing, leaves no file behind
  printf '#!/bin/sh\nexit 1\n' > "$BIN/broken"
  printf '#!/bin/sh\n' > "$BIN/silent"
  chmod +x "$BIN/broken" "$BIN/silent"
  for sh in zsh bash; do
    run sh_in $sh 'anfs_complete broken; anfs_complete silent; echo "rc=$?"'
    [ "$output" = "rc=0" ]
    [ ! -e "$(cache $sh broken)" ] && [ ! -e "$(cache $sh broken).tmp" ] && [ ! -e "$(cache $sh silent)" ]
  done
}

@test "os: macos or linux, as uname says" {
  local want=unknown
  case "$(uname)" in Darwin) want=macos ;; Linux) want=linux ;; esac
  for sh in zsh bash; do
    [ "$(sh_in $sh 'os')" = "$want" ]
  done
}

@test "load_conf: pwd, ls, rm, bat, cd and edit, through a caller's locals" {
  local d="$H/.config/x"
  mkdir -p "$d/sub"
  : > "$d/a.conf"; : > "$d/b.conf"; : > "$d/sub/c.conf"
  printf '#!/bin/sh\necho "edit $PWD $*"\n' > "$BIN/ed"
  printf '#!/bin/sh\necho "bat $*"\n' > "$BIN/bat"
  chmod +x "$BIN/ed" "$BIN/bat"
  for sh in zsh bash; do
    run sh_in $sh "xconf() { local dir='$d' file='x.conf' ext='conf'; load_conf \"\$@\"; }
EDITOR=ed
xconf pwd
xconf ls
xconf ls sub
xconf
xconf a
xconf sub
xconf bat a
xconf bat nope
xconf rm b
xconf rm nope
xconf cd; pwd"
    [ "$status" -eq 0 ] || { echo "$sh: $output"; false; }
    local want
    want="$d
a.conf
b.conf
sub
c.conf
edit $d x.conf
edit $d a.conf
edit $d sub
bat $d/a.conf
Invalid file $d/nope.conf
Invalid file $d/nope.conf
$d"
    [ "$output" = "$want" ] || { echo "under $sh:"; diff <(echo "$output") <(echo "$want"); false; }
    [ ! -e "$d/b.conf" ]
    : > "$d/b.conf"
  done
}

@test "load_conf: editing runs no cd hook (zsh's chpwd_functions, a bash cd wrapper); xconf cd does" {
  local d="$H/.config/x"
  mkdir -p "$d"
  printf '#!/bin/sh\necho "edit $PWD $*"\n' > "$BIN/ed"
  chmod +x "$BIN/ed"
  run sh_in zsh "xconf() { local dir='$d' file='x.conf' ext='conf'; load_conf \"\$@\"; }
hook() { echo hook; }
chpwd_functions=(hook)
EDITOR=ed
xconf
xconf cd"
  [ "$status" -eq 0 ] && [ "$output" = "edit $d x.conf
hook" ] || { echo "zsh: $output"; false; }
  run sh_in bash "xconf() { local dir='$d' file='x.conf' ext='conf'; load_conf \"\$@\"; }
cd() { builtin cd \"\$@\" && echo hook; }
EDITOR=ed
xconf
xconf cd"
  [ "$status" -eq 0 ] && [ "$output" = "edit $d x.conf
hook" ] || { echo "bash: $output"; false; }
}
