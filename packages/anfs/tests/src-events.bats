#!/usr/bin/env bats
# `anfs src` publishes source.added, source.removed and source.changed beside source.updated
# (anfs-29jki): the merged view is recorded in $ANFS_STATE_HOME/sources.view, and each difference
# found at the next `src list`, `src update` or editing `src` command is one host-scope event, a
# hand edit of a list too. No record yet: it is made, nothing is published. The real anfs in a temp
# HOME (every XDG directory in it).
# Run: bats packages/anfs/tests/src-events.bats


unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's

bats_require_minimum_version 1.5.0

load not

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  SOURCES="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$tools" "$SOURCES"
  export ANFS_LIB="$(cd "$(cd "$packages/../distro/lib/anfs" && pwd)" && pwd)"
  for t in bash git yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_CONFIG_HOME="$XDG_CONFIG_HOME/anfs" ANFS_DATA_HOME="$XDG_DATA_HOME/anfs"
  export ANFS_CACHE_HOME="$XDG_CACHE_HOME/anfs" ANFS_STATE_HOME="$XDG_STATE_HOME/anfs" ANFS_SOURCES_HOME="$SOURCES"
  export WSM_CONFIG_HOME="$XDG_CONFIG_HOME/wsm" WSM_DATA_HOME="$XDG_DATA_HOME/wsm" WSM_CACHE_HOME="$XDG_CACHE_HOME/wsm"
  export WSM_STATE_HOME="$XDG_STATE_HOME/wsm" WSM_SPACES_HOME="$HOME/spaces" ANFSD_STATE_HOME="$XDG_STATE_HOME/anfsd"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  USER_YML="$HOME/.config/anfs/sources.yml"
  printf 'sources:\n' > "$USER_YML"
  export ANFS_SOURCES_DEFAULT=
}

mkdir_src() { mkdir -p "$T/local/$1"; }
# the events so far, one line each: type subject
evs() { cat "$ANFS_STATE_HOME"/events/host/*.jsonl 2>/dev/null | yq -p json -r '.type + " " + .subject' | grep -v -e '^---$' -e '^ *$' || true; }
evdata() {  # <n> <key>: the nth event's data key
  cat "$ANFS_STATE_HOME"/events/host/*.jsonl | yq -p json -r "select(document_index == $(($1 - 1))) | .data.$2"
}

@test "first run: the view is recorded and nothing is published" {
  mkdir_src a
  printf 'sources:\n  a: {url: %s/local/a}\n' "$T" > "$USER_YML"
  run "$ANFS" src list </dev/null
  [ "$status" -eq 0 ]
  [ -f "$ANFS_STATE_HOME/sources.view" ]
  [ -z "$(evs)" ]
  # and a run with nothing changed is silent too, list and update
  run "$ANFS" src list </dev/null
  run "$ANFS" src update </dev/null
  [ "$status" -eq 0 ]
  [ -z "$(evs)" ]
}

@test "add and remove: source.added and source.removed, with their fields" {
  mkdir_src a; mkdir_src b
  printf 'sources:\n  a: {url: %s/local/a}\n' "$T" > "$USER_YML"
  "$ANFS" src list >/dev/null </dev/null
  run "$ANFS" src add --ref v1 "$T/local/b" b </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs)" = "io.anfs.source.added b" ]
  [ "$(evdata 1 url)" = "$T/local/b" ]
  [ "$(evdata 1 ref)" = v1 ]
  [ "$(evdata 1 resolve)" = auto ]
  [ "$(evdata 1 rank)" = 2 ]
  [ "$(evdata 1 priority)" = "" ]
  [ "$(evdata 1 layer)" = machine ]
  run "$ANFS" src remove --yes b </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs | wc -l | tr -d ' ')" = 2 ]
  [ "$(evs | tail -1)" = "io.anfs.source.removed b" ]
  [ "$(evdata 2 url)" = "$T/local/b" ]
}

@test "the very first add, with no record yet, is still an event" {
  mkdir_src a
  run "$ANFS" src add "$T/local/a" a </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs)" = "io.anfs.source.added a" ]
}

@test "set-url and set-ref: source.changed names the keys, new and old values" {
  mkdir_src a; mkdir_src b
  printf 'sources:\n  a: {url: %s/local/a}\n' "$T" > "$USER_YML"
  "$ANFS" src list >/dev/null </dev/null
  run "$ANFS" src set-url a "$T/local/b" </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs)" = "io.anfs.source.changed a" ]
  [ "$(evdata 1 changed)" = url ]
  [ "$(evdata 1 url)" = "$T/local/b" ]
  [ "$(evdata 1 url_was)" = "$T/local/a" ]
  run "$ANFS" src set-ref a v2 </dev/null
  [ "$status" -eq 0 ]
  [ "$(evdata 2 changed)" = ref ]
  [ "$(evdata 2 ref)" = v2 ]
  [ "$(evdata 2 ref_was)" = "" ]
}

@test "a hand edit is told at the next src list: changed (resolve, ref, rank), added, removed" {
  mkdir_src a; mkdir_src b; mkdir_src c
  printf 'sources:\n  a: {url: %s/local/a}\n  b: {url: %s/local/b}\n' "$T" "$T" > "$USER_YML"
  "$ANFS" src list >/dev/null </dev/null
  printf 'sources:\n  b: {url: %s/local/b, ref: v9, resolve: explicit}\n  a: {url: %s/local/a}\n  c: {url: %s/local/c}\n' "$T" "$T" "$T" > "$USER_YML"
  run "$ANFS" src list </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs | sort)" = "$(printf 'io.anfs.source.added c\nio.anfs.source.changed a\nio.anfs.source.changed b' )" ]
  local n
  n=$(evs | grep -n 'changed b' | cut -d: -f1)
  [ "$(evdata "$n" changed)" = "resolve,ref,rank" ]
  [ "$(evdata "$n" rank)" = 1 ]
  [ "$(evdata "$n" rank_was)" = 2 ]
  [ "$(evdata "$n" resolve)" = explicit ]
  [ "$(evdata "$n" resolve_was)" = auto ]
  [ "$(evdata "$n" ref)" = v9 ]
  # told once
  run "$ANFS" src list </dev/null
  [ "$(evs | wc -l | tr -d ' ')" = 3 ]
  # a source taken out by hand
  printf 'sources:\n  b: {url: %s/local/b, ref: v9, resolve: explicit}\n' "$T" > "$USER_YML"
  run "$ANFS" src update </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs | grep -c 'source.removed')" = 2 ]
}

@test "a source added ahead of the others does not change theirs; ANFS_EVENTS=off publishes nothing" {
  mkdir_src a; mkdir_src b; mkdir_src c
  printf 'sources:\n  a: {url: %s/local/a}\n' "$T" > "$USER_YML"
  "$ANFS" src list >/dev/null </dev/null
  run "$ANFS" src add --top "$T/local/b" b </dev/null
  [ "$(evs)" = "io.anfs.source.added b" ]
  ANFS_EVENTS=off run "$ANFS" src add "$T/local/c" c </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs | wc -l | tr -d ' ')" = 1 ]
}

@test "set-priority, set-resolve, set-ui: source.changed names priority, resolve, ui" {
  mkdir_src a
  printf 'sources:\n  a: {url: %s/local/a}\n' "$T" > "$USER_YML"
  "$ANFS" src list >/dev/null </dev/null
  run "$ANFS" src set-priority a 3 </dev/null
  [ "$status" -eq 0 ]
  [ "$(evdata 1 changed)" = priority ]
  [ "$(evdata 1 priority)" = 3 ]
  [ "$(evdata 1 priority_was)" = "" ]
  run "$ANFS" src set-resolve a explicit </dev/null
  [ "$(evdata 2 changed)" = resolve ]
  [ "$(evdata 2 resolve)" = explicit ]
  run "$ANFS" src set-ui a '{home: true}' </dev/null
  [ "$status" -eq 0 ]
  [ "$(evdata 3 changed)" = ui ]
  [ "$(evdata 3 ui)" = '{"home":true}' ]
  [ "$(evdata 3 ui_was)" = "" ]
  [ "$(evs | wc -l | tr -d ' ')" = 3 ]
}
