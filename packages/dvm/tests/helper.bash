# Shared setup for dvm's tests.
#
# Several hosts, each a HOME in the per-test temp directory with every XDG_* directory inside it
# (`host <name>` switches to one, making it the first time): dvm, wsm and hrm straight out of
# this checkout, anfs's libraries this checkout's (../../distro/lib/anfs). The
# organisations are the made-up ones in fixtures/ (nobody real), each a bare git remote in the
# temp directory that every host clones as its source: git is the channel between the hosts, as
# it is for real. ANFS_HOST is the host's name on the bus. The nats CLI is a stub that makes
# made-up key pairs (nats_stub), unless a test asks for the real one (real_nats: the pinned
# binaries of anfs/nats, found under the real HOME before the test moves it; skipped when
# absent). The tailnet adapter is a stub that logs (ANFS_DVM_TAILNET); the bus's apply a command that
# logs (ANFS_DVM_BUS_RELOAD). PATH: this machine's tools, bash's, git's, yq's and the system's.

_DVM_REAL_HOME="${_DVM_REAL_HOME:-$HOME}"
# the pinned NATS programs, if this machine has them (never installed by a test)
_DVM_NATS_SERVER=$(ls -d "$_DVM_REAL_HOME"/.local/share/anfs/tools/nats/v2*/nats-server 2>/dev/null | tail -n 1)
_DVM_NATS_CLI=$(ls -d "$_DVM_REAL_HOME"/.local/share/anfs/tools/nats/v0*/nats 2>/dev/null | tail -n 1)

dvm_setup() {
  PKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
  LIB="${ANFS_TEST_LIB:-$PKG/../../distro/lib/anfs}"
  [[ -f "$LIB/bash.sh" && -f "$LIB/resource.sh" ]] || skip "anfs's libraries are not at $LIB"
  LIB=$(cd -P "$LIB" && pwd -P)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  # nothing of the caller's: its settings, its directories, its colour
  unset "${!ANFS_DVM_@}" "${!ANFS_HRM_@}" "${!ANFS_@}" "${!ANFS_WSM_@}" "${!ANFS_PCM_@}" "${!ANFS_DSM_@}" "${!ANFS_NATS_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR
  unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
  unset AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a harness's
  export ANFS_LOG=off COLUMNS=100 GIT_CONFIG_NOSYSTEM=1
  BASEPATH="$(dirname "$(command -v bash)"):$(dirname "$(command -v git)"):$(dirname "$(command -v yq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  mkdir -p "$T/bin" "$T/remotes" "$T/log"
  nats_stub
  # the tailnet adapter: logs its argv, says a node for facts
  cat > "$T/bin/tailnet" <<'STUB'
#!/bin/sh
echo "$ANFS_HOST $*" >> "$DVM_TEST_LOG/tailnet.log"
case "$1" in facts) printf '{"node": "n%sCNTRL", "name": "%s"}\n' "$ANFS_HOST" "$ANFS_HOST" ;; esac
STUB
  # the bus's apply: logs which host applied it
  printf '#!/bin/sh\necho "$ANFS_HOST" >> "$DVM_TEST_LOG/reload.log"\n' > "$T/bin/reload"
  chmod +x "$T/bin/"*
  export DVM_TEST_LOG="$T/log"
  remote acme
  remote globex
}

# A bare remote of fixtures/<org>, one commit
remote() {
  local w="$T/fx-$1"
  cp -R "$PKG/tests/fixtures/$1" "$w"
  git -C "$w" init -q -b main
  git -C "$w" -c user.email=fixture@example.com -c user.name=fixture add -A
  git -C "$w" -c user.email=fixture@example.com -c user.name=fixture commit -qm "$1: the made-up organisation"
  git clone -q --bare "$w" "$T/remotes/$1.git"
  rm -rf "$w"
}

# Switch to host <name> (its HOME, made the first time with clones of <orgs...>, default acme)
host() {
  local name="$1" org
  shift
  # checked before HOME is set (vjrs9p6vf0): a switch stopped here leaves the caller's as they were
  [[ "$T/hosts/$name" != "$_DVM_REAL_HOME" && "$T/hosts/$name" != "$_DVM_REAL_HOME"/* ]] || { echo "HOME is not a temp dir" >&2; return 1; }
  HOME="$T/hosts/$name"
  export HOME XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$HOME/.run"
  export GIT_CONFIG_GLOBAL="$HOME/.gitconfig" ANFS_HOST="$name"
  export ANFS_DVM_TAILNET="$T/bin/tailnet" ANFS_DVM_BUS_RELOAD="${DVM_TEST_APPLY:-$T/bin/reload}" _DVM_NATS="${DVM_TEST_NATS:-$T/bin/nats}"
  export ANFS_DVM_SSH_HOST_KEY="$HOME/ssh_host_ed25519_key.pub" ANFS_DVM_POSTURE=off
  PATH="$HOME/.local/bin:$BASEPATH"
  export PATH
  if [[ ! -d "$HOME" ]]; then
    mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" "$HOME/srcs"
    mkdir -p -m 700 "$XDG_RUNTIME_DIR"
    export ANFS_LIB="$(cd "$LIB" && pwd)"
    local t
    for t in dvm wsm hrm; do ln -s "$PKG/../$t/home/.local/bin/$t" "$HOME/.local/bin/$t"; done
    mkdir -p "$HOME/.config/anfs/tools/dvm" && ln -s "$PKG/home/.config/anfs/tools/dvm/dvm.env" "$HOME/.config/anfs/tools/dvm/dvm.env"
    git config --global user.email "$name@example.com"
    git config --global user.name "$name"
    ssh-keygen -q -t ed25519 -N '' -C "$name" -f "$HOME/ssh_host_ed25519_key" </dev/null
    for org in "${@:-acme}"; do
      git clone -q "$T/remotes/$org.git" "$HOME/srcs/$org"
      mkdir -p "$HOME/.local/share/anfs/sources/$org"
      ln -sfn "$HOME/srcs/$org" "$HOME/.local/share/anfs/sources/$org/anfs"
      { [[ -s "$HOME/.config/anfs/machine.yml" ]] || echo organizations: > "$HOME/.config/anfs/machine.yml"; printf '  %s: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$org" "$HOME/srcs/$org" >> "$HOME/.config/anfs/machine.yml"; }
    done
  fi
  cd "$HOME" || return 1
}

dvm() { "$HOME/.local/bin/dvm" "$@"; }

# The JSON value at <yq path> of $output
jq_() { yq -p json -r "$1" <<< "$output"; }

# A device's record as the current host's clone has it (pulled first): <org> <name> <yq path>
rec() { git -C "$HOME/srcs/$1" pull -q --ff-only >/dev/null 2>&1 || true; yq -r "$3" "$HOME/srcs/$1/devices/$2/device.yml"; }

# What the other hosts pushed: the current host's clones of <orgs...> pulled (anfs source pull's)
pull() { local o; for o in "$@"; do git -C "$HOME/srcs/$o" pull -q --ff-only </dev/null >/dev/null 2>&1; done; }

# The invitation's code from an invite's text output
code_of() { sed -n 's/^  anfs device join //p' <<< "$1"; }

# nats: a stub of the CLI's `auth nkey gen user --output F` and `auth nkey show F` with made-up
# keys (base32 letters; nothing a real server would take)
nats_stub() {
  cat > "$T/bin/nats" <<'STUB'
#!/usr/bin/env bash
case "$1 $2 $3" in
  "auth nkey gen")
    out=""; while [[ $# -gt 0 ]]; do [[ "$1" != --output ]] || out="$2"; shift; done
    k=$(LC_ALL=C tr -dc 'A-Z2-7' < /dev/urandom | head -c 56)
    printf 'SU%s\n' "$k" > "$out" ;;
  "auth nkey show")
    # the public half is made-up too, and shares no run of letters with the seed: a test asserts
    # the seed is in no record, which a public key that contains it would fail
    s=$(< "$4"); printf 'U%s\n' "$(rev <<< "${s:2:55}")" ;;
  *) echo "nats stub: $*" >&2; exit 64 ;;
esac
STUB
  chmod +x "$T/bin/nats"
}

# The real nats CLI for the keys (a test that starts servers needs keys they take)
real_nats() {
  [[ -x "$_DVM_NATS_SERVER" && -x "$_DVM_NATS_CLI" ]] || skip "no pinned nats-server and nats CLI on this machine (~/.local/share/anfs/tools/nats)"
  NATS_SERVER="$_DVM_NATS_SERVER" NATS_CLI="$_DVM_NATS_CLI"
  export DVM_TEST_NATS="$NATS_CLI"
}
