#!/usr/bin/env bats
# pcm ls follows the directory (anfs-xt1ee, lib/anfs/scope.sh): with ANFS_SCOPE=directory, inside
# an organisation's folder only the containers of its sources (the stand-in until containers are
# scoped to organisations, anfs-4s9vo), one line on stderr; -a is every one's. The pcm command in a
# temp HOME (every XDG directory in it), podman a stub that has nothing: no engine, no network.
# Run: timeout 300 bats packages/pcm/tests/scope.bats </dev/null

bats_require_minimum_version 1.5.0

setup() {
  unset ANFS_JOB _ANFS_JOB_SAID ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_SCOPE ANFS_SCOPE_RUN
  unset $(for _p in PCM_ ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME _ANFS_SOURCES_DIR ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share"
  export XDG_STATE_HOME="$T/home/.local/state" XDG_CACHE_HOME="$T/home/.cache"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  export ANFS_LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  export ANFS_PCM_LIB_HOME="$(cd "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/tools/pcm" && pwd)"
  PCM="$BATS_TEST_DIRNAME/../home/.local/bin/pcm"
  mkdir -p "$T/bin" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources"
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/podman"
  chmod +x "$T/bin/podman"
  export PATH="$T/bin:$PATH"
  org acme
  org beta
  define acme pg
  define acme web
  define beta cache
  mkdir -p "$HOME/.config/anfs/tools/pcm/containers/mine"
  printf 'services:\n  app:\n    image: docker.io/library/alpine:3\n' > "$HOME/.config/anfs/tools/pcm/containers/mine/compose.yml"
}

# An organisation <org> (resolve: auto), its default source at $T/srcs/<org>, linked where anfs keeps it
org() {
  mkdir -p "$T/srcs/$1/containers" "$HOME/.local/share/anfs/sources/$1"
  ln -sfn "$T/srcs/$1" "$HOME/.local/share/anfs/sources/$1/anfs"
  [[ -s "$HOME/.config/anfs/machine.yml" ]] || echo organizations: > "$HOME/.config/anfs/machine.yml"
  printf '  %s: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$1" "$T/srcs/$1" >> "$HOME/.config/anfs/machine.yml"
}
define() {
  mkdir -p "$T/srcs/$1/containers/$2"
  printf 'services:\n  app:\n    image: docker.io/library/alpine:3\n' > "$T/srcs/$1/containers/$2/compose.yml"
}
ids() { cut -f1 <<< "$output" | sort | xargs; }

@test "ls: inside an organisation's folder, its sources' containers; -a and outside, every one" {
  export ANFS_SCOPE=directory
  mkdir -p "$HOME/.local/share/anfs/spaces/acme/tech"
  cd "$HOME/.local/share/anfs/spaces/acme/tech"
  run --separate-stderr timeout 60 "$PCM" ls
  [ "$status" -eq 0 ]
  [ "$(ids)" = "acme/pg acme/web" ]
  [ "$stderr" = "acme (from the current directory); --all for every organisation" ]
  run --separate-stderr timeout 60 "$PCM" ls --json
  [ "$(yq -p json -r '.[].container' <<< "$output" | sort | xargs)" = "acme/pg acme/web" ]
  [ -z "$stderr" ]
  run --separate-stderr timeout 60 "$PCM" ls -a
  [ "$(ids)" = "acme/pg acme/web beta/cache local/mine" ]
  [ -z "$stderr" ]
  cd "$T/srcs/beta/containers"
  run --separate-stderr timeout 60 "$PCM" ls
  [ "$(ids)" = "beta/cache" ]
  cd "$HOME"
  run --separate-stderr timeout 60 "$PCM" ls
  [ "$(ids)" = "acme/pg acme/web beta/cache local/mine" ]
  [ -z "$stderr" ]
}

@test "ls: ANFS_SCOPE=all (the default) and a pcm another tool runs list every one" {
  mkdir -p "$HOME/.local/share/anfs/spaces/acme"
  cd "$HOME/.local/share/anfs/spaces/acme"
  run --separate-stderr timeout 60 "$PCM" ls
  [ "$(ids)" = "acme/pg acme/web beta/cache local/mine" ]
  ANFS_SCOPE=directory ANFS_SCOPE_RUN=1 run --separate-stderr timeout 60 "$PCM" ls
  [ "$(ids)" = "acme/pg acme/web beta/cache local/mine" ]
  [ -z "$stderr" ]
}
