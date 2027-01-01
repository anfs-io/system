#!/usr/bin/env bats
# lib/anfs/secrets.sh, anfs secret (sardine anfs-ftkl4 Q4): the secrets contract. Which command
# answers (ANFS_SECRETS_CMD, else the one ~/.local/lib/anfs.d/<package>/secret; none or two: 69),
# its exit codes as the contract's (0 1 64 69 77; a timeout 77, any other 69), never a prompt
# (stdin closed), never a hang (the adapter and what it started stopped after
# ANFS_SECRETS_TIMEOUT), exec's variables, set's value through stdin and never argv, the toolkit
# API refusing them (--grant terminal), and anfs_secret_get for a tool. A fake adapter, made here;
# no secrets manager, key or store.
# Run: bats packages/core/tests/secret.bats

load not  # not <command>: core/tests/not.bash

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR "${!ANFS_SECRETS@}" AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # every run is env -i besides

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  LIB="$PKGS/../distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  CFG="$HOME/.config"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib/anfs.d" "$HOME/.local/share/anfs/sources" "$CFG/anfs" "$T/bin" "$T/run"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  ln -s "$PKGS/../distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$PKGS/core/home/.config/anfs/anfs.env" "$CFG/anfs/anfs.env"
  printf 'organizations: {}\n' > "$CFG/anfs/machine.yml"
  SYS="$T/sys"
  mkdir -p "$SYS"
  for c in bash env sh cat date mkdir mktemp dirname basename readlink awk sed grep tr head tail wc sort cut uname yq ln rm mv sleep kill ps; do
    p=$(command -v "$c" 2>/dev/null) && ln -sf "$p" "$SYS/$c"
  done
  CALLS="$T/calls"
  : > "$CALLS"
  VALUE='v4lue-of-the-SECRET-0123456789'
}

# The fake adapter of package <pkg> (default fake): get answers x/one and own-one, a name's exit
# from its name (exit-<n>), slow hangs with a child holding stdout; set reads stdin; every call's
# argv and what it read on stdin go to $CALLS
adapter() {
  local pkg="${1:-fake}"
  mkdir -p "$HOME/.local/lib/anfs.d/$pkg"
  cat > "$HOME/.local/lib/anfs.d/$pkg/secret" <<EOF
#!/usr/bin/env bash
printf 'argv: %s\n' "\$*" >> "$CALLS"
case "\$1" in
  get)
    if read -r -t 1 line; then echo "stdin: open" >> "$CALLS"; else echo "stdin: closed" >> "$CALLS"; fi
    case "\$2" in
      x/one|own-one) printf '%s\n' "$VALUE"; exit 0 ;;
      slow) sleep 60 & echo "\$!" > "$T/child.pid"; sleep 60 ;;
      exit-*) echo "fake: exit \${2#exit-}" >&2; exit "\${2#exit-}" ;;
    esac
    echo "fake: no \$2" >&2; exit 1 ;;
  set) v=\$(cat); printf 'set %s: %s bytes\n' "\$2" "\${#v}" >> "$CALLS"; exit 0 ;;
  export)
    if read -r -t 1 line; then echo "stdin: open" >> "$CALLS"; else echo "stdin: closed" >> "$CALLS"; fi
    shift 2
    n=0
    for x in "\$@"; do
      case "\$x" in
        ONE) printf '%s=%s\0' "\$x" "$VALUE"; n=\$((n + 1)) ;;
        TWO) printf '%s=%s\n%s\0' "\$x" "$VALUE" "line two"; n=\$((n + 1)) ;;
        EXIT_*) echo "fake: exit \${x#EXIT_}" >&2; exit "\${x#EXIT_}" ;;
      esac
    done
    (( n )) && exit 0
    exit 1 ;;
  reader) printf 'reader: %s\n' "\$*"; exit 0 ;;
  init) printf 'init: %s\n' "\$*"; exit 0 ;;
esac
exit 64
EOF
  chmod +x "$HOME/.local/lib/anfs.d/$pkg/secret"
}

t() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  cd "$HOME"
  run --separate-stderr env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:$HOME/.local/bin:$SYS" TMPDIR="$T" \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" \
    XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" ANFS_EVENT_LOG=off USER=tester \
    "${vars[@]}" anfs "$@"
}

@test "no secrets manager: 69, saying none ships an adapter and ANFS_SECRETS_CMD is unset" {
  t secret get x/one </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no secrets manager"* ]]
  [[ "$stderr" == *ANFS_SECRETS_CMD* ]]
}

@test "the one adapter answers: the value alone on stdout, the name alone in its argv, stdin closed" {
  adapter
  t secret get x/one <<< "something on stdin"
  [ "$status" -eq 0 ]
  [ "$output" = "$VALUE" ]
  grep -qx 'argv: get x/one' "$CALLS"
  grep -qx 'stdin: closed' "$CALLS"
}

@test "two adapters and no setting: 69 naming both; ANFS_SECRETS_CMD picks one" {
  adapter fake
  adapter other
  t secret get x/one </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"anfs.d/fake/secret"* && "$stderr" == *"anfs.d/other/secret"* ]]
  t ANFS_SECRETS_CMD="$HOME/.local/lib/anfs.d/other/secret" secret get x/one </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "$VALUE" ]
  t ANFS_SECRETS_CMD=nosuch-manager secret get x/one </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"nosuch-manager is not installed"* ]]
}

@test "the contract's exits pass through; any other is 69; a bad name is 64 before any call" {
  adapter
  for c in 1 64 69 77; do
    t secret get "exit-$c" </dev/null
    [ "$status" -eq "$c" ]
  done
  t secret get exit-3 </dev/null
  [ "$status" -eq 69 ]
  t secret get exit-2 </dev/null
  [ "$status" -eq 69 ]
  : > "$CALLS"
  t secret get 'x/two words' </dev/null
  [ "$status" -eq 64 ]
  t secret get 'X/upper' </dev/null
  [ "$status" -eq 64 ]
  [ ! -s "$CALLS" ]
}

@test "never a hang: after ANFS_SECRETS_TIMEOUT the adapter and its children are stopped, 77" {
  adapter
  SECONDS=0
  t ANFS_SECRETS_TIMEOUT=1 secret get slow </dev/null
  [ "$status" -eq 77 ]
  (( SECONDS < 10 ))
  [[ "$stderr" == *"did not answer in 1s"* ]]
  sleep 0.5
  not kill -0 "$(cat "$T/child.pid")" 2>/dev/null
}

@test "exec: each secret in its variable (name upper-cased, - as _; or VAR=); the exit is the command's" {
  adapter
  cat > "$T/bin/probe" <<'EOF'
#!/usr/bin/env bash
[ "$ONE" = "$OWN_ONE" ] && [ "$MINE" = "$ONE" ] && echo "len ${#ONE}"
exit 7
EOF
  chmod +x "$T/bin/probe"
  t secret exec x/one own-one MINE=x/one -- probe </dev/null
  [ "$status" -eq 7 ]
  [ "$output" = "len ${#VALUE}" ]
  not grep -qF -- "$VALUE" "$CALLS"
}

@test "exec: a secret it cannot read stops it before the command, with get's exit" {
  adapter
  t secret exec x/one exit-77 -- sh -c 'echo ran' </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" != *ran* ]]
  t secret exec x/one -- </dev/null
  [ "$status" -eq 64 ]
  t secret exec -- sh -c 'echo ran' </dev/null
  [ "$status" -eq 64 ]
  t secret exec BAD-VAR=x/one -- sh -c 'echo ran' </dev/null
  [ "$status" -eq 64 ]
}

@test "set: the value through the adapter's stdin, never its argv; --commit passed on" {
  adapter
  t secret set x/thing --commit <<< "$VALUE"
  [ "$status" -eq 0 ]
  grep -qx 'argv: set x/thing --commit' "$CALLS"
  grep -qx "set x/thing: ${#VALUE} bytes" "$CALLS"
  not grep -qF -- "$VALUE" "$CALLS"
  t secret update x/thing <<< "$VALUE"
  [ "$status" -eq 0 ]
  grep -qx 'argv: set x/thing' "$CALLS"
}

@test "reader list|add|remove: the adapter's reader words, the arguments as given" {
  adapter
  t secret reader add rws age1abc --name sapphire --commit </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'argv: reader add rws age1abc --name sapphire --commit' "$CALLS"
  t secret reader rm rws sapphire </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'argv: reader remove rws sapphire' "$CALLS"
  t secret reader ls rws </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'argv: reader list rws' "$CALLS"
  t secret reader add 'Not An Org' </dev/null
  [ "$status" -eq 64 ]
}

# t's environment, stdout raw into $T/out with each NUL as |, the exit in $status
traw() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  cd "$HOME"
  run --separate-stderr bash -c 'o=$1; shift; "$@" > "$o.bin"; rc=$?; tr "\\0" "|" < "$o.bin" > "$o"; rm -f "$o.bin"; exit "$rc"' _ "$OUT" \
    env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:$HOME/.local/bin:$SYS" TMPDIR="$T" \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" \
    XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" ANFS_EVENT_LOG=off USER=tester \
    "${vars[@]}" anfs "$@"
}

@test "export: the adapter's NAME=value records as they are, NUL after each; the organisation from --organization or ANFS_SPACE" {
  adapter
  mkdir -p "$HOME/.local/share/anfs/sources/rws"
  OUT="$T/out"
  traw secret export ONE NOPE TWO --organization rws <<< "something on stdin"
  [ "$status" -eq 0 ]
  [ "$(cat "$OUT")" = "ONE=$VALUE|TWO=$VALUE
line two|" ]
  grep -qx 'argv: export rws ONE NOPE TWO' "$CALLS"
  grep -qx 'stdin: closed' "$CALLS"
  : > "$CALLS"
  # the session's organisation: ANFS_SPACE (an organisation's path here)
  traw ANFS_SPACE=rws secret export ONE </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$OUT")" = "ONE=$VALUE|" ]
  grep -qx 'argv: export rws ONE' "$CALLS"
  # none of them here: 1, nothing on stdout
  traw ANFS_SPACE=rws secret export NOPE </dev/null
  [ "$status" -eq 1 ]
  [ ! -s "$OUT" ]
  not grep -qF -- "$VALUE" "$CALLS"
}

@test "export: the contract's exits pass through; a bad name or no organisation is 64 before any call" {
  adapter
  mkdir -p "$HOME/.local/share/anfs/sources/rws"
  for c in 64 69 77; do
    t ANFS_SPACE=rws secret export "EXIT_$c" </dev/null
    [ "$status" -eq "$c" ]
  done
  t ANFS_SPACE=rws secret export EXIT_3 </dev/null
  [ "$status" -eq 69 ]
  : > "$CALLS"
  t ANFS_SPACE=rws secret export 'two words' </dev/null
  [ "$status" -eq 64 ]
  t ANFS_SPACE=rws secret export rws/ONE </dev/null
  [ "$status" -eq 64 ]
  t secret export ONE </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"which organisation"* ]]
  t ANFS_SPACE=nosuch/space secret export ONE </dev/null
  [ "$status" -eq 64 ]
  t secret export ONE --organization nosuch </dev/null
  [ "$status" -eq 64 ]
  [ ! -s "$CALLS" ]
}

@test "export: never a hang: a store that does not answer is stopped after ANFS_SECRETS_TIMEOUT, 77" {
  adapter
  mkdir -p "$HOME/.local/share/anfs/sources/rws"
  # the fake's export hangs on SLOW
  sed -i.bak 's/^    for x in "\$@"; do$/    for x in "$@"; do [ "$x" != SLOW ] || sleep 60;/' "$HOME/.local/lib/anfs.d/fake/secret"
  SECONDS=0
  t ANFS_SECRETS_TIMEOUT=1 ANFS_SPACE=rws secret export SLOW </dev/null
  [ "$status" -eq 77 ]
  (( SECONDS < 10 ))
}

@test "setup: the adapter's init, for a host's first setup and its join; --commit passed on" {
  adapter
  t secret setup acme --commit </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'argv: init acme --commit' "$CALLS"
  t secret setup acme </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'argv: init acme' "$CALLS"
  t secret setup 'Not An Org' </dev/null
  [ "$status" -eq 64 ]
  [ "$(grep -c '^argv: init' "$CALLS")" -eq 2 ]
  # no secrets manager: 69, as every command of the contract
  rm -rf "$HOME/.local/lib/anfs.d/fake"
  t secret setup acme </dev/null
  [ "$status" -eq 69 ]
}

@test "the toolkit API never runs them: each is --grant terminal" {
  run env -i HOME="$HOME" PATH="$HOME/.local/bin:$SYS" ANFS_LIB="$ANFS_LIB" XDG_CONFIG_HOME="$HOME/.config" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_DATA_HOME="$HOME/.local/share" XDG_CACHE_HOME="$HOME/.cache" \
    ANFS_EVENT_LOG=off anfs __schema
  [ "$status" -eq 0 ]
  local c g
  for c in "secret get" "secret exec" "secret export" "secret update" "secret setup" "secret reader list" "secret reader add" "secret reader remove"; do
    g=$(C="$c" yq -p json -r '.methods[] | select(.["x-anfs-command"] == strenv(C)) | .["x-anfs-grant"]' <<< "$output")
    [ "$g" = terminal ] || { echo "$c: grant '$g'"; return 1; }
  done
}

@test "anfs_secret_get, a tool's: REPLY the value, the adapter's stderr never relayed, WHY a line" {
  adapter
  run env -i HOME="$HOME" PATH="$HOME/.local/bin:$SYS" bash -c '
    source "$1/paths.sh"; source "$1/log.sh"; source "$1/secrets.sh"
    anfs_secret_get x/one && printf "got %s\n" "${#REPLY}"
    anfs_secret_get exit-77; echo "rc $? $ANFS_SECRETS_WHY"
    anfs_secret_get nosuch; echo "rc $? [$REPLY]"' _ "$ANFS_LIB"
  [ "$status" -eq 0 ]
  [[ "$output" == *"got ${#VALUE}"* ]]
  [[ "$output" == *"rc 77 exit-77 is locked"* ]]
  [[ "$output" == *"rc 1 []"* ]]
  [[ "$output" != *"fake:"* ]]
}
