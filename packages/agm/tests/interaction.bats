#!/usr/bin/env bats
# lib/anfs/tools/agm/interaction.sh: agm interaction create and list (anfs interaction until anfs-x11ls). A
# candidate is one JSON line appended to $XDG_STATE_HOME/anfs/tools/agm/interactions/<YYYY-MM>.jsonl with where it was run from (the space), the
# actor and the session; in a dispatched run (ANFS_RUN) it is printed, not written.
# Run: bats packages/agm/tests/interaction.bats </dev/null

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  LIB="$PKGS/../distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  CFG="$HOME/.config"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.local/share/anfs/sources" "$CFG/anfs" "$CFG/agm" "$T/bin"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  ln -s "$PKGS/../distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$PKGS/agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -s "$PKGS/agm/home/.local/lib/anfs/tools/agm" "$HOME/.local/lib/anfs/tools/agm"
  ln -s "$PKGS/core/home/.config/anfs/anfs.env" "$CFG/anfs/anfs.env"
  ln -s "$PKGS/agm/home/.config/anfs/tools/agm/agm.env" "$CFG/agm/agm.env"
  printf 'organizations: {}\n' > "$CFG/anfs/machine.yml"
  # a space with an id under the spaces root, and one without
  ORGS="$HOME/.local/share/anfs/organizations"  # a space <org>/<rest> at $ORGS/<org>/spaces/<rest> (anfs-384f5)
  mkdir -p "$ORGS/acme/spaces/dev/sub" "$ORGS/noid/spaces"
  printf 'id: abcdefgh23\n' > "$ORGS/acme/spaces/dev/space.yml"
  printf 'name: noid\n' > "$ORGS/noid/spaces/space.yml"
  # nothing of this machine's: bash and yq linked in, then the system's directories
  mkdir -p "$T/sys"; ln -s "$(command -v bash)" "$T/sys/bash"; ln -s "$(command -v yq)" "$T/sys/yq"
  SYSPATH="$T/sys:/usr/bin:/bin"
  STATE="$HOME/.local/state"
  MONTH=$(TZ=UTC date +%Y-%m)
  FILE="$STATE/anfs/tools/agm/interactions/$MONTH.jsonl"
}

# agm in a clean environment (every state path under the test HOME), from directory $CWD (the
# test HOME by default), NAME=value given first
t() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  cd "${CWD:-$HOME}"
  run --separate-stderr env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:$HOME/.local/bin:$SYSPATH" TMPDIR="$T" \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$STATE" \
    XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" \
    ANFS_LOG=off ANFS_EVENT_LOG=off USER=tester "${vars[@]}" agm "$@"
}

# A relay note: NAME=value first (to t), then what, then more options
note() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  t "${vars[@]}" interaction create --kind relay --layers anfs,acme-desktop --what "${1:-the bus design}" "${@:2}"
}

@test "agm interaction alone is the group's help" {
  t interaction
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: agm interaction <COMMAND>"*"new"*"list"* ]]
}

@test "anfs interaction is gone: an unknown command (anfs-x11ls)" {
  run --separate-stderr env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="$ANFS_LIB" HOME="$HOME" PATH="$HOME/.local/bin:$SYSPATH" \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$STATE" XDG_CACHE_HOME="$HOME/.cache" \
    ANFS_LOG=off ANFS_EVENT_LOG=off anfs interaction ls
  [ "$status" -eq 64 ]
}

@test "note: --kind, --layers and --what are required; kind and rot are checked (64)" {
  t interaction create --layers a,b --what x
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--kind is required"* ]]
  t interaction create --kind bug --layers a,b --what x
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--kind is one of: ask dialogue relay workaround other"* ]]
  t interaction create --kind ask --what x
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--layers is required"* ]]
  t interaction create --kind ask --layers a,b
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--what is required"* ]]
  t interaction create --kind ask --layers a,b --what x --rot huge
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--rot is one of: high medium low"* ]]
  t interaction create --kind ask --layers "a,B C" --what x
  [ "$status" -eq 64 ] && [[ "$stderr" == *"'B C' is not a layer name"* ]]
  t interaction create --kind ask --layers " , " --what x
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--layers names no layer"* ]]
  t interaction create --kind ask --layers a --what $'two\nlines'
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--what is one line"* ]]
  t interaction create --kind ask --layers a --what $'a\tb'
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--what has a control character"* ]]
  [ ! -e "$STATE/anfs/tools/agm/interactions" ]
}

@test "note outside a space: one line in the month's file, the machine scope, the fields given" {
  note "the bus design" --why 'a "contract" would pay' --cost "3 relays, 2 days" --rot high \
    --link docs/notes/x.md --link r-20261022-4
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^created\ [0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\ in\ ~/.local/state/anfs/tools/agm/interactions/$MONTH.jsonl$ ]]
  [ "$(wc -l < "$FILE" | tr -d ' ')" = 1 ]
  line=$(cat "$FILE")
  [[ "$line" =~ ^\{\"at\":\"$MONTH-[0-9]{2}T[0-9:]{8}\.[0-9]{3}Z\",\"id\":\"[0-9a-f-]{36}\",\"actor\":\"shell:tester\",\"kind\":\"relay\",\"layers\":\[\"anfs\",\"acme-desktop\"\],\"what\":\"the\ bus\ design\",\"why\":\"a\ \\\"contract\\\"\ would\ pay\",\"cost\":\"3\ relays,\ 2\ days\",\"rot\":\"high\",\"links\":\[\"docs/notes/x.md\",\"r-20261022-4\"\]\}$ ]]
  yq -p json -o json . "$FILE" >/dev/null
}

@test "note in a space: its id and path, the Claude Code session and actor; no role (ANFS_AS retired)" {
  # the actor is its harness package's declaration (meta.actor, lib/anfs/actors.sh), as its cache
  mkdir -p "$STATE/anfs/actors"
  echo 'claude CLAUDECODE CLAUDE_CODE_SESSION_ID first anfs/claude' > "$STATE/anfs/actors/declared"
  CWD="$ORGS/acme/spaces/dev/sub" note ANFS_AS=acme/dev/coordinator CLAUDECODE=1 CLAUDE_CODE_SESSION_ID=0123456789abcdef x
  [ "$status" -eq 0 ]
  line=$(cat "$FILE")
  [[ "$line" == *'"space":"abcdefgh23","spacepath":"acme/dev","actor":"claude:01234567","session":"0123456789abcdef","kind":"relay"'* ]]
}

@test "note: ANFS_SPACE names the space; one naming none, and a space with no id, warn or go without" {
  note ANFS_SPACE=acme/dev x
  [[ "$(cat "$FILE")" == *'"space":"abcdefgh23","spacepath":"acme/dev"'* ]]
  rm "$FILE"
  note ANFS_SPACE=nope x
  [ "$status" -eq 0 ] && [[ "$stderr" == *"ANFS_SPACE=nope names no space: created in the machine scope"* ]]
  [[ "$(cat "$FILE")" != *'"space'* ]]
  rm "$FILE"
  CWD="$ORGS/noid/spaces" note x
  [ "$status" -eq 0 ]
  [[ "$(cat "$FILE")" == *'"spacepath":"noid","actor"'* && "$(cat "$FILE")" != *'"space":'* ]]
}

@test "note in a dispatched run (ANFS_RUN): the line printed, a warning, nothing written, exit 0" {
  note ANFS_RUN=r-1 x
  [ "$status" -eq 0 ]
  [[ "$output" == '{"at":'*'"what":"x"}' ]]
  [[ "$stderr" == *"in a dispatched run (ANFS_RUN): not created"* ]]
  [ ! -e "$STATE/anfs/tools/agm/interactions" ]
}

@test "note: a line over 4096 bytes is refused; --json prints the record" {
  t interaction create --kind other --layers a --what "$(printf 'x%.0s' {1..4100})"
  [ "$status" -ne 0 ] && [[ "$stderr" == *"over 4096: keep it short"* ]]
  [ ! -e "$FILE" ]
  note x --json
  [ "$status" -eq 0 ]
  [ "$output" = "$(cat "$FILE")" ]
}

@test "list: INTERACTION SPACE KIND LAYERS ROT WHAT, newest last; N candidates on a terminal; the list flags" {
  mkdir -p "$STATE/anfs/tools/agm/interactions"
  cat > "$STATE/anfs/tools/agm/interactions/2026-09.jsonl" <<'EOF'
{"at":"2026-09-30T10:00:00.000Z","id":"a","kind":"ask","layers":["anfs","cnfs"],"what":"old one"}
EOF
  cat > "$STATE/anfs/tools/agm/interactions/2026-10.jsonl" <<'EOF'
{"at":"2026-10-22T09:00:00.000Z","id":"b","space":"abcdefgh23","spacepath":"acme/dev","role":"coordinator","kind":"relay","layers":["anfs","acme-desktop"],"what":"the \"bus\" relays","rot":"high"}
not json
{"at":"2026-10-23T09:00:00.000Z","id":"c","space":"abcdefgh23","kind":"workaround","layers":["cnfs"],"what":"a profile","rot":"low"}
EOF
  t _ANFS_TABLE=aligned interaction ls
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "INTERACTION"*"SPACE"*"KIND"*"LAYERS"*"ROT"*"WHAT" ]]
  [[ "${lines[1]}" == "2026-09-30T10:00:00Z"*"machine"*"ask"*"anfs cnfs"*"-"*"old one" ]]
  [[ "${lines[2]}" == "2026-10-22T09:00:00Z"*"acme/dev"*"relay"*"anfs acme-desktop"*"high"*'the "bus" relays' ]]
  [[ "${lines[3]}" == "2026-10-23T09:00:00Z"*"abcdefgh23"*"workaround"*"cnfs"*"low"*"a profile" ]]
  [ "${lines[4]}" = "3 candidates" ]
  t interaction ls
  [ "${#lines[@]}" -eq 3 ] && [[ "$output" != *candidates* ]]
  t _ANFS_TABLE=aligned interaction ls --since 2026-10-01 --layers=cnfs
  [ "${#lines[@]}" -eq 3 ] && [[ "${lines[1]}" == *"a profile" ]] && [ "${lines[2]}" = "1 candidate" ]
  t interaction ls --kind=relay
  [ "${#lines[@]}" -eq 1 ] && [[ "$output" == *"relays"* ]]
  t interaction ls --layers acme
  [ -z "$output" ]
  t _ANFS_TABLE=aligned interaction ls --kind=ask,dialogue,workaround,other --sort=-at
  [[ "${lines[1]}" == *"a profile" ]] && [ "${lines[3]}" = "2 candidates" ]
  # the options of their own are the standard flags now: --layer is the layers key's singular
  # (anfs-2fev4), the same filter
  t interaction ls --layers cnfs
  local by_key="$output"
  t interaction ls --layer cnfs
  [ "$status" -eq 0 ] && [ "$output" = "$by_key" ] && [[ "$output" == *"a profile"* ]]
  t interaction ls --since yesterday
  [ "$status" -eq 64 ]
}

@test "list --json: the records as written, filtered; [] when there are none" {
  t interaction ls --json
  [ "$status" -eq 0 ] && [ "$output" = "[]" ]
  note one --rot low
  note two
  t interaction ls --json
  [ "$(printf '%s' "$output" | yq -p json '.[].what' | tr '\n' ' ')" = "one two " ]
  [ "$(printf '%s' "$output" | yq -p json '.[0].rot')" = low ]
  t interaction ls --json --since 1h --kind=relay --layers=acme-desktop
  [ "$(printf '%s' "$output" | yq -p json 'length')" = 2 ]
}

@test "completion: the kinds after --kind, the rots after --rot" {
  t __complete interaction create --kind ""
  [[ "$output" == *"workaround"* && "$output" == *"relay"* ]]
  t __complete interaction create --rot ""
  [[ "$output" == *"medium"* ]]
}
