#!/usr/bin/env bats
# pcm's commands as the toolkit API's methods (core's methods.sh; anfs-lhj86, turret): what
# rpc.discover says of them, from pcm's own __schema, and the argv __argv maps their params to.
# pcm.container.run's settings are a declared param (setting: NAME=VALUE, repeatable), never the
# caller's environment. The pcm command in a temp HOME (every XDG directory in it), podman a stub
# that has nothing: no engine, no network.
# Run: timeout 300 bats packages/pcm/tests/methods.bats </dev/null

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
}

# The method <name>'s object from pcm's __schema, compact
method() { "$PCM" __schema </dev/null | yq -p json -o json -I0 ".methods[] | select(.name == \"$1\")"; }

@test "pcm.container.run: setting is a repeatable string param, said in its description" {
  run method pcm.container.run
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '.params[] | select(.name == "setting") | .schema["x-anfs-repeat"]' <<< "$output")" = true ]
  [ "$(yq -p json -o json -I0 '.params[] | select(.name == "setting") | .["x-anfs-option"]' <<< "$output")" = '"--setting"' ]
  [[ "$(yq -p json -r '.params[] | select(.name == "setting") | .description' <<< "$output")" == *".env.schema declares"* ]]
}

@test "pcm.container.run: __argv maps setting to one --setting each, before the container and its command" {
  run bash -c "printf '%s' '{\"container\":\"ruby-ci\",\"setting\":[\"RUBY_CI_SRC=/src/a b\",\"RUBY_CI_TAG=4.0\"],\"passthrough\":[\"--\",\"ruby-ci\",\"/src\"]}' | '$PCM' __argv container run | tr '\0' '|'"
  [ "$status" -eq 0 ]
  [[ "$output" == 'ok|write||run|--setting=RUBY_CI_SRC=/src/a b|--setting=RUBY_CI_TAG=4.0|ruby-ci|--|ruby-ci|/src|' ]]
  # one setting may be a string
  run bash -c "printf '%s' '{\"container\":\"ruby-ci\",\"setting\":\"RUBY_CI_TAG=4.0\"}' | '$PCM' __argv container run | tr '\0' '|'"
  [[ "$output" == 'ok|write||run|--setting=RUBY_CI_TAG=4.0|ruby-ci|' ]]
}

@test "a start declares its time limit: install, up and bind x-anfs-timeout 600; __argv says it after the grant" {
  local json m
  json=$("$PCM" __schema </dev/null)
  for m in install up bind; do
    [ "$(yq -p json -o json -I0 ".methods[] | select(.name == \"pcm.container.$m\") | .[\"x-anfs-timeout\"]" <<< "$json")" = 600 ]
  done
  # the others none: the default is their most
  [ "$(yq -p json -o json -I0 '.methods[] | select(.name == "pcm.container.list") | has("x-anfs-timeout")' <<< "$json")" = false ]
  run bash -c "printf '%s' '{\"container\":\"postgres\",\"as\":\"cnfs/app\",\"setting\":[\"database=app\"]}' | '$PCM' __argv container bind | tr '\0' '|'"
  [ "$output" = 'ok|write|600|bind|--as=cnfs/app|postgres|database=app|' ]
}

@test "pcm.container.exec, run and shell: a -- before the command whose words start with - (cnfs b178c230)" {
  run bash -c "printf '%s' '{\"container\":\"s\",\"cmd\":[\"wget\",\"-qO-\",\"http://x\"]}' | '$PCM' __argv container exec | tr '\0' '|'"
  [ "$output" = 'ok|write||exec|s|--|wget|-qO-|http://x|' ]
  run bash -c "printf '%s' '{\"container\":\"s\",\"cmd\":[\"ls\",\"-l\"]}' | '$PCM' __argv container run | tr '\0' '|'"
  [ "$output" = 'ok|write||run|s|--|ls|-l|' ]
  run bash -c "printf '%s' '{\"container\":\"s\",\"user\":\"root\",\"cmd\":[\"id\",\"-u\"]}' | '$PCM' __argv container shell | tr '\0' '|'"
  [ "$output" = 'ok|terminal||shell|--user=root|s|--|id|-u|' ]
  run bash -c "printf '%s' '{\"container\":\"s\",\"cmd\":[\"echo\",\"hi\"]}' | '$PCM' __argv container exec | tr '\0' '|'"
  [ "$output" = 'ok|write||exec|s|echo|hi|' ]
}
