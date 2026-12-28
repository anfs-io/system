#!/usr/bin/env bats
# wsm exec [SPACE] [-- CMD...] (anfs-7lsa5): entering a space completes it as its wsm.on_enter says,
# then runs CMD in the space's directory, ANFS_SPACE its id, with CMD's exit status. auto does what
# wsm ls calls incomplete or stale, said; ask links silently, asks at a terminal before a clone or
# the coordinator's setup, names them with none; off does nothing. on_enter is a setting: wsm's
# default (ask), the machine's default (ANFS_WSM_ON_ENTER), the root space, each space down, the
# machine's override (ANFS_WSM_ON_ENTER_OVERRIDE). wsm cd runs it once there; each completion that did
# something is an event, space.completed.
# Run: bats packages/wsm/tests/run.bats

load helper
bats_require_minimum_version 1.5.0

setup() {
  wsm_setup
  unset ANFS_WSM_ON_ENTER ANFS_WSM_ON_ENTER_OVERRIDE _ANFS_TEST_TERMINAL _ANFS_TEST_GUM
  mksource acme >/dev/null
  BARE=$(mkbare app)
  SP="$ORGS/acme/spaces"
  EVF="$XDG_STATE_HOME/anfs/events/acmeroot22"
}

# acme with a file and a repository, installed, then a file and the clone gone; on_enter <mode>
# (none: not stated)
incomplete() {
  local body=$'id: acmeroot22\nrepositories:\n  - {url: "file://'"$BARE"'", path: app}'
  [[ -z "${1:-}" ]] || body+=$'\nwsm: {on_enter: '"$1"'}'
  space_def acme <<< "$body"
  space_file acme a.md
  space_file acme b.md
  wsm install acme >/dev/null
  rm "$SP/a.md"
  rm -rf "$SP/app"
  [ "$(ls_field acme state)" = incomplete ]
}

# The space.completed events' data, one a line
completed() { cat "$EVF"/*.jsonl 2>/dev/null | grep '"type":"io.anfs.space.completed"' | sed 's/.*"data":\(.*\)}$/\1/'; }

@test "auto: links and clones, says what it did, logs space.completed" {
  incomplete auto
  export ANFS_EVENT_LOG=on
  cd "$SP"
  run wsm exec </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "wsm: acme: linked 1 file, cloned app" ] || { echo "$output"; false; }
  [ -L "$SP/a.md" ] && [ -d "$SP/app/.git" ]
  [ "$(ls_field acme state)" = ok ]
  run completed
  [ "$output" = '{"on_enter":"auto","did":"linked 1 file, cloned app"}' ] || { echo "$output"; false; }
  # complete: nothing to do, nothing said, no event
  run wsm exec </dev/null
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ "$(completed | wc -l | tr -d ' ')" = 1 ]
}

@test "ask (the default), no terminal: the links silently, the clone named, not done" {
  incomplete
  export ANFS_EVENT_LOG=on
  cd "$SP"
  run wsm exec </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[0]}" = "wsm: acme: linked 1 file" ] || { echo "$output"; false; }
  [ "${lines[1]}" = "wsm: acme: not done (on_enter ask, no terminal): clone app; wsm install acme does it" ] || { echo "$output"; false; }
  [ -L "$SP/a.md" ] && [ ! -e "$SP/app" ]
  run completed
  [ "$output" = '{"on_enter":"ask","did":"linked 1 file","left":"clone app"}' ] || { echo "$output"; false; }
}

@test "ask at a terminal: shows the clone and asks; yes clones, no leaves it" {
  incomplete ask
  cd "$SP"
  run --separate-stderr env _ANFS_TEST_TERMINAL=1 "$WSM" exec <<< n
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"acme is incomplete (wsm ls): clone app"* && "$stderr" == *"Complete acme? [y/N]"* ]] || { echo "$stderr"; false; }
  [ "${lines[0]}" = "wsm: acme: linked 1 file" ] || { echo "$output"; false; }
  [ ! -e "$SP/app" ]
  run --separate-stderr env _ANFS_TEST_TERMINAL=1 "$WSM" exec <<< y
  [ "$status" -eq 0 ]
  [ "$output" = "wsm: acme: cloned app" ] || { echo "$output"; false; }
  [ -d "$SP/app/.git" ]
  [ "$(ls_field acme state)" = ok ]
}

@test "ask: the coordinator's setup changed (stale) is asked about, named with no terminal" {
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: none}}'
  [ "$(ls_field acme state)" = stale ]
  cd "$SP"
  run wsm exec </dev/null
  [ "$output" = "wsm: acme: not done (on_enter ask, no terminal): record the coordinator's setup (none); wsm install acme does it" ] || { echo "$output"; false; }
  [ "$(ls_field acme state)" = stale ]
  ANFS_WSM_ON_ENTER=auto run wsm exec </dev/null
  [ "$output" = "wsm: acme: recorded the coordinator's setup" ] || { echo "$output"; false; }
  [ "$(ls_field acme state)" = ok ]
}

@test "off: nothing at all; wsm ls still says what is missing" {
  incomplete off
  export ANFS_EVENT_LOG=on
  cd "$SP"
  run wsm exec </dev/null
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ ! -e "$SP/a.md" ] && [ ! -e "$SP/app" ]
  [ "$(ls_field acme state)" = incomplete ]
  [ -z "$(completed)" ]
  run wsm exec -n
  [ "$output" = "acme: on_enter off (acme): nothing (wsm ls says what is missing)" ] || { echo "$output"; false; }
}

@test "in the way is never moved; -n says the plan and changes nothing" {
  incomplete auto
  echo mine > "$SP/b.md.tmp" && rm "$SP/b.md" && mv "$SP/b.md.tmp" "$SP/b.md"
  cd "$SP"
  run wsm exec -n
  [ "${lines[0]}" = "acme: on_enter auto (acme)" ] || { echo "$output"; false; }
  [ "${lines[1]}" = "  would: clone app" ] || { echo "$output"; false; }
  [ "${lines[2]}" = "  never: 1 in the way (wsm install -f acme moves it aside)" ] || { echo "$output"; false; }
  run wsm exec -n --json
  [ "$(yq -p json -r '[.space, .on_enter, .from, .state, .dry_run, (.rest | join(",")), (.never | length), (.did | length)] | join("|")' <<< "$output")" = "acme|auto|acme|incomplete|true|clone app|1|0" ] || { echo "$output"; false; }
  [ ! -e "$SP/app" ]
  run wsm exec </dev/null
  [ "${lines[0]}" = "wsm: acme: cloned app" ] || { echo "$output"; false; }
  [ "${lines[1]}" = "wsm: acme: never on entering: 1 in the way (wsm install -f acme moves it aside)" ] || { echo "$output"; false; }
  [ "$(cat "$SP/b.md")" = mine ]
}

@test "the cascade: the root space's on_enter reaches a subspace; a subspace states its own" {
  space_def acme <<<$'id: acmeroot22\nwsm: {on_enter: auto}'
  space_def acme team <<<'id: acmeteam22'
  space_def acme team/web <<<$'id: acmeweb222\nwsm: {on_enter: off}'
  space_file acme team/t.md
  space_file acme team/web/w.md
  wsm install acme acme/team acme/team/web >/dev/null
  rm "$SP/team/t.md" "$SP/team/web/w.md"
  cd "$SP/team"
  run wsm exec -n
  [ "${lines[0]}" = "acme/team: on_enter auto (acme)" ] || { echo "$output"; false; }
  run wsm exec </dev/null
  [ "$output" = "wsm: acme/team: linked 1 file" ] || { echo "$output"; false; }
  cd web
  run wsm exec </dev/null
  [ -z "$output" ] && [ ! -e "$SP/team/web/w.md" ]
  # wsm show: each value with its layer
  run wsm show acme/team/web --json
  [ "$(yq -p json -r '.settings.values.wsm.on_enter + " " + .settings.provenance[".wsm.on_enter"]' <<< "$output")" = "off acme/team/web" ] || { echo "$output"; false; }
  run wsm show acme/team
  [[ "$output" == *"on_enter: auto  # acme"* ]] || { echo "$output"; false; }
}

@test "the machine: ANFS_WSM_ON_ENTER under every space, ANFS_WSM_ON_ENTER_OVERRIDE over them" {
  incomplete
  cd "$SP"
  ANFS_WSM_ON_ENTER=auto run wsm exec -n
  [ "${lines[0]}" = "acme: on_enter auto (machine)" ] || { echo "$output"; false; }
  echo 'wsm: {on_enter: ask}' >> "$BATS_TEST_TMPDIR/srcs/acme/spaces/space.yml"
  ANFS_WSM_ON_ENTER=auto run wsm exec -n
  [ "${lines[0]}" = "acme: on_enter ask (acme)" ] || { echo "$output"; false; }
  ANFS_WSM_ON_ENTER_OVERRIDE=off run wsm exec </dev/null
  [ -z "$output" ] && [ ! -e "$SP/a.md" ]
  run wsm show acme
  [[ "$output" == *"on_enter: ask  # acme"* ]] || { echo "$output"; false; }
  ANFS_WSM_ON_ENTER_OVERRIDE=off run wsm show acme
  [[ "$output" == *"on_enter: \"off\"  # ANFS_WSM_ON_ENTER_OVERRIDE (the environment)"* ]] || { echo "$output"; false; }
  # a value that is no choice: warned about, left out (the layer below stands)
  ANFS_WSM_ON_ENTER_OVERRIDE=sometimes run wsm exec -n
  [[ "$output" == *"wsm.on_enter: sometimes is not one of auto, ask, off"* && "$output" == *"acme: on_enter ask (acme)"* ]] || { echo "$output"; false; }
}

@test "outside every installed space, nothing; a SPACE names one; validate knows wsm:" {
  incomplete auto
  run wsm exec </dev/null
  [ "$status" -eq 0 ] && [ -z "$output" ]
  run wsm exec acme </dev/null
  [ "$output" = "wsm: acme: linked 1 file, cloned app" ] || { echo "$output"; false; }
  run wsm exec acme/nope
  [ "$status" -eq 1 ]
  space_def acme <<<$'id: acmeroot22\nwsm: {on_enter: sometimes, other: 1}'
  run wsm validate acme
  [[ "$output" == *$'\twsm.on_enter\tsometimes is not one of auto, ask, off'* && "$output" == *$'\twsm\thas no key other'* ]] || { echo "$output"; false; }
}

@test "wsm cd enters the space once there; -s (the source's directory) does not" {
  incomplete auto
  cd "$HOME"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  ln -s "$WSM" "$BATS_TEST_TMPDIR/bin/wsm"
  local core="$BATS_TEST_DIRNAME/../../core/home/.config/sh/10-lib/anfs.sh"
  run bash --norc --noprofile -c '
    PATH="$1:$PATH"; anfs_complete() { :; }
    . "$2"; . "$3"
    wsm cd -s acme </dev/null && pwd
    wsm cd acme </dev/null && pwd' _ "$BATS_TEST_TMPDIR/bin" "$core" "$BATS_TEST_DIRNAME/../home/.config/sh/20-tools/wsm.sh"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[1]}" = "wsm: acme: linked 1 file, cloned app" ] || { echo "$output"; false; }
  [ "${lines[2]}" = "$SP" ] || { echo "$output"; false; }
  [ -d "$SP/app/.git" ]
}

@test "run -- CMD: from elsewhere, SPACE completed (said on stderr), CMD in its directory, CMD's exit status" {
  incomplete auto
  cd "$HOME"
  run --separate-stderr wsm exec acme -- sh -c 'pwd -P; echo "$ANFS_SPACE"; exit 7' </dev/null
  [ "$status" -eq 7 ] || { echo "$output $stderr"; false; }
  [ "${lines[0]}" = "$(cd "$SP" && pwd -P)" ] && [ "${lines[1]}" = acme ] || { echo "$output"; false; }
  [ "$stderr" = "wsm: acme: linked 1 file, cloned app" ] || { echo "$stderr"; false; }
  [ -d "$SP/app/.git" ]
  run wsm exec acme -- true </dev/null
  [ "$status" -eq 0 ] && [ -z "$output" ] || { echo "$output"; false; }
}

@test "run -- CMD: no SPACE is the space at . (from a directory inside it); outside every one, 1" {
  incomplete off
  mkdir -p "$SP/sub/dir"
  cd "$SP/sub/dir"
  run --separate-stderr wsm exec -- pwd -P </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$(cd "$SP" && pwd -P)" ] || { echo "$output $stderr"; false; }
  [ -z "$stderr" ] || { echo "$stderr"; false; }
  cd "$HOME"
  run wsm exec -- pwd </dev/null
  [ "$status" -eq 1 ] && [[ "$output" == *"not inside an installed space"* ]] || { echo "$output"; false; }
  run wsm exec -- </dev/null
  [ "$status" -eq 64 ] || { echo "$output"; false; }
  run wsm exec -n acme -- true </dev/null
  [ "$status" -eq 64 ] || { echo "$output"; false; }
  run wsm exec acme acme -- true </dev/null
  [ "$status" -eq 64 ] || { echo "$output"; false; }
  run wsm enter </dev/null
  [ "$status" -eq 64 ] || { echo "$output"; false; }
}
