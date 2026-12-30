#!/usr/bin/env bats
# lib/anfs/events.sh: space ids, anfs_event_log (one CloudEvent per line, appended to the space's log in
# STATE) and `anfs event ls` (filters, specs through wsm, -f and --once). A temp HOME with core's
# lib/anfs, anfs and wsm linked in; one organisation, acme, its default source a local directory with three spaces (acme,
# acme/tech with ids, acme/bare without), and its tree organizations/acme/spaces with acme's space.yml linked.
# The spec's conformance examples are vendored in fixtures/events-spec (anfs-io/events; VERSION
# names the commit): the reader takes every valid one, and what the emitter writes is the spec's
# canonical form.
# Run: bats packages/core/tests/events.bats

load not

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

UUID7='^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" "$T/out"
  export ANFS_LIB="$(cd "$PKGS/../distro/lib/anfs" && pwd)"
  # core/nats's bus.sh (anfs event validate finds anfsd through it): the bus stack's
  mkdir -p "$HOME/.local/lib/anfs.d"
  ln -s "$PKGS/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  ln -s "$PKGS/../distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$PKGS/wsm/home/.local/bin/wsm" "$HOME/.local/bin/wsm"
  SRC="$T/srcs/acme"
  mkdir -p "$SRC/spaces/tech" "$SRC/spaces/bare"
  printf 'id: acmeroot22\n' > "$SRC/spaces/space.yml"
  printf '# tech\nid: acmetech22\nrepositories: []\n' > "$SRC/spaces/tech/space.yml"
  printf 'repositories: []\n' > "$SRC/spaces/bare/space.yml"
  # the organisation acme, its default source checked out (a link) at sources/acme/anfs
  mkdir -p "$HOME/.local/share/anfs/sources/acme"
  ln -s "$SRC" "$HOME/.local/share/anfs/sources/acme/anfs"
  printf 'organizations:\n  acme:\n    resolve: auto\n    sources:\n      anfs: {origin: "%s"}\n' "$SRC" > "$HOME/.config/anfs/machine.yml"
  # the tree: acme's spaces under its organisation (organizations/acme/spaces), its space.yml linked
  OSP="$HOME/.local/share/anfs/organizations/acme/spaces"
  mkdir -p "$OSP/notes"
  ln -s "$SRC/spaces/space.yml" "$OSP/space.yml"
  EV="$HOME/.local/state/anfs/events"
  SYSPATH="$(dirname "$(command -v yq)"):$(dirname "$(command -v bash)"):/usr/bin:/bin"
  cd "$HOME"
}

# A clean environment: HOME, PATH, USER and NAME=value given first; events on
clean() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$HOME/.local/bin:$SYSPATH" USER=tester TMPDIR="$T" ANFS_LOG=off \
    "${vars[@]}" "$@"
}
# anfs_event_log through the library, in the current directory
emit() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  clean "${vars[@]}" bash -c 'set -euo pipefail
    source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/log.sh"; source "$_ANFS_LIB_DIR/events.sh"
    anfs_event_log "$@"' _ "$@"
}
# yq over JSON Lines: one result per line (yq separates documents with ---)
yqj() { yq -p json -oy "$@" | grep -vx -- '---'; }
# A fake harness's package in acme's source, its meta.actor <the flow map's body>: what ppm lists
# (--all: installed or not) for actors.sh
harness() {
  mkdir -p "$SRC/packages/$1"
  printf 'version: 0.1.0\nauthor: tester\ndescription: %s, a fake harness\nmeta:\n  agent: {%s: Acme Agent}\n  actor: {%s}\n' \
    "$1" "$1" "$2" > "$SRC/packages/$1/package.yml"
}
# Every line of every log file
all_lines() { cat "$EV"/*/*.jsonl 2>/dev/null; }
# One attribute of the last line of a scope's log
attr() { tail -n 1 "$EV/$1"/*.jsonl | yq -p json -oy -r "$2"; }
ev() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  clean "${vars[@]}" anfs event "$@"
}

# --- ids ------------------------------------------------------------------------------------

@test "a new space id is 10 of a-z2-7, and they differ" {
  run clean bash -c 'source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/events.sh"
    for i in $(seq 50); do anfs_space_id_new; echo "$REPLY"; done'
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 50 ]
  for l in "${lines[@]}"; do [[ "$l" =~ ^[a-z2-7]{10}$ ]]; done
  [ "$(printf '%s\n' "${lines[@]}" | sort -u | wc -l | tr -d ' ')" = 50 ]
}

@test "an id is written before the first line that is not a comment; a {} file becomes the id; read back" {
  printf '# head\n\ndepends: [x]\n' > "$T/a.yml"
  printf '{}\n' > "$T/b.yml"
  printf 'id: "notvalid"\n' > "$T/c.yml"
  run clean bash -c 'source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/events.sh"
    anfs_space_id_write "$1/a.yml" abcdefghij && anfs_space_id_write "$1/b.yml" bbbbbbbbbb
    anfs_space_id_read "$1/a.yml"; echo "$? $REPLY"
    anfs_space_id_read "$1/c.yml" || echo "$? $REPLY"
    anfs_space_id_read "$1/none.yml" || echo "$?"' _ "$T"
  [ "$status" -eq 0 ]
  [ "$(cat "$T/a.yml")" = $'# head\n\nid: abcdefghij\ndepends: [x]' ]
  [ "$(cat "$T/b.yml")" = "id: bbbbbbbbbb" ]
  [ "$(yq -r .id "$T/b.yml")" = bbbbbbbbbb ]
  [ "${lines[0]}" = "0 abcdefghij" ]
  [ "${lines[1]}" = "2 notvalid" ]
  [ "${lines[2]}" = "1" ]
}

# --- emit -----------------------------------------------------------------------------------

@test "emit: one CloudEvent in the space around the directory (a source checkout), every attribute of the profile" {
  cd "$SRC/spaces/tech"
  run emit report.created r-20261023-1 package=anfs/pcm 'title=it "broke"' to=file
  [ "$status" -eq 0 ] && [ -z "$output" ]
  f=$(ls "$EV/acmetech22"/*.jsonl)
  [ "$(wc -l < "$f" | tr -d ' ')" = 1 ]
  [[ "${f##*/}" =~ ^[0-9]{4}-[0-9]{2}\.jsonl$ ]]
  run yq -p json -o json -I0 '[.specversion, .source, .type, .subject, .datacontenttype, .actor, .spacepath, .anfsv, .data.package, .data.title, .data.to]' "$f"
  [ "$output" = '["1.0","/anfs/spaces/acmetech22","io.anfs.report.created","r-20261023-1","application/json","shell:tester","acme/tech",1,"anfs/pcm","it \"broke\"","file"]' ]
  [[ "$(attr acmetech22 .id)" =~ $UUID7 ]]
  [[ "$(attr acmetech22 .time)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z$ ]]
  # left out when empty: no actorspace; never an actorrole (retired, spec 0.52.0)
  [ "$(attr acmetech22 'has("actorspace") or has("actorrole")')" = false ]
  # the month file is the event's UTC month
  [ "${f##*/}" = "$(attr acmetech22 .time | cut -c1-7).jsonl" ]
}

@test "emit: the space from the tree (organizations/<org>/spaces/<path>), from ANFS_SPACE, from --at; the machine scope outside any" {
  cd "$OSP/notes"
  emit a.b one
  [ "$(attr acmeroot22 .spacepath)" = acme ]
  cd "$T/out"
  emit ANFS_SPACE=acme/tech a.b two
  [ "$(attr acmetech22 .subject)" = two ]
  emit --at "$SRC/spaces/tech" a.b three
  [ "$(attr acmetech22 .subject)" = three ]
  emit a.b four
  [ "$(attr machine .source)" = /anfs/machine ]
  [ "$(attr machine 'has("spacepath")')" = false ]
  run emit ANFS_SPACE=acme/nope a.b five
  [ "$status" -eq 0 ]
  [[ "$output" == *"ANFS_SPACE=acme/nope names no space: the event goes to the machine scope"* ]]
  [ "$(attr machine .subject)" = five ]
  # --machine wins over the directory
  cd "$SRC/spaces/tech"
  emit --machine a.b six
  [ "$(attr machine .subject)" = six ]
}

@test "emit: a space with no id warns and files in the machine scope with its path" {
  cd "$SRC/spaces/bare"
  run emit a.b x
  [ "$status" -eq 0 ]
  [[ "$output" == *"the space acme/bare has no id (wsm id create acme/bare): the event goes to the machine scope"* ]]
  [ "$(attr machine .spacepath)" = acme/bare ]
  [ "$(attr machine .source)" = /anfs/machine ]
}

@test "emit: the actor (ANFS_ACTOR, a harness's meta.actor, AI_AGENT, shell:\$USER); no role" {
  cd "$T/out"
  harness acme-agent 'env: ACME_AGENT, session: ACME_AGENT_SESSION_ID'
  emit a.b 1
  [ "$(attr machine .actor)" = shell:tester ]
  emit ACME_AGENT=1 ACME_AGENT_SESSION_ID=2e9431a0-1282-4568 a.b 2
  [ "$(attr machine .actor)" = acme-agent:2e9431a0 ]
  emit ACME_AGENT=1 a.b 3
  [ "$(attr machine .actor)" = acme-agent ]
  emit AI_AGENT=acme_1-2_agent a.b 4
  [ "$(attr machine .actor)" = acme ]
  emit ANFS_ACTOR=bot:7 ACME_AGENT=1 a.b 5
  [ "$(attr machine .actor)" = bot:7 ]
  # ANFS_AS is retired (anfs-5biq8): nothing reads it, no actorspace or actorrole is written
  run emit ANFS_AS=acme/tech/maintainer a.b 6
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ "$(attr machine 'has("actorspace") or has("actorrole")')" = false ]
}

@test "emit: the harnesses' actor declarations (meta.actor through ppm, cached; core names none)" {
  cd "$T/out"
  cache="$HOME/.local/state/anfs/actors/declared"
  # none declared: a harness's variable is nobody's
  emit ACME_AGENT=1 a.b 1
  [ "$(attr machine .actor)" = shell:tester ]
  [ -f "$cache" ]
  # the declarations, every source's packages' (none installed): the first set, in ppm's order;
  # kind: names the actor, session_end its id's last 8; a bad declaration is no one's
  harness acme-agent 'env: ACME_AGENT, session: ACME_AGENT_SESSION_ID'
  harness widget-agent 'env: WIDGET, session: WIDGET_SESSION, session_end: true, kind: widget'
  harness zz-bad 'env: "not a name", session: ZZ_SESSION'
  touch -t 203001010000 "$SRC"
  emit WIDGET=true WIDGET_SESSION=ses_0123456789abcdef a.b 2
  [ "$(attr machine .actor)" = widget:89abcdef ]
  emit WIDGET=true WIDGET_SESSION=abc a.b 3
  [ "$(attr machine .actor)" = widget:abc ]
  emit WIDGET=true ACME_AGENT=1 ACME_AGENT_SESSION_ID=2e9431a0-1282 a.b 4
  [ "$(attr machine .actor)" = acme-agent:2e9431a0 ]
  run ! grep -q 'acme/zz-bad$' "$cache"
  grep -qx "#watch $SRC/packages/acme-agent/package.yml" "$cache"
  grep -qx 'widget WIDGET WIDGET_SESSION last acme/widget-agent' "$cache"
  # the cache is read as it is while nothing it watches changed (no ppm run)
  echo 'cached CACHED_X - first acme/cached' >> "$cache"
  emit CACHED_X=1 a.b 6
  [ "$(attr machine .actor)" = cached ]
  # a declaration that changes (a pull) is read again
  harness acme-agent 'env: ACME_RUN'
  touch -t 203101010000 "$SRC/packages/acme-agent/package.yml"
  emit ACME_RUN=1 CACHED_X=1 ACME_AGENT_SESSION_ID=2e9431a0 a.b 7
  [ "$(attr machine .actor)" = acme-agent ]
  run ! grep -q '^cached ' "$cache"
  # no hook: a process with nothing but the libraries (as a run anfsd starts) detects it too
  run clean ACME_RUN=1 bash -c 'source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/log.sh"; source "$_ANFS_LIB_DIR/events.sh"
    _anfs_ev_actor; echo "$REPLY"'
  [ "$output" = acme-agent ]
}

@test "emit: ids are valid UUIDv7s whose time is the event's, and sorting them sorts by time" {
  cd "$T/out"
  for ms in 1792771200500 1792771200001 1792857600000 1792771199999; do emit _ANFS_EVENT_TEST_MS=$ms a.b "$ms"; done
  run yqj -r '.id + " " + .subject + " " + .time' "$EV/machine/"*.jsonl
  [ "${#lines[@]}" -eq 4 ]
  for l in "${lines[@]}"; do
    set -- $l
    [[ "$1" =~ $UUID7 ]]
    # the first 48 bits are the milliseconds
    hex="${1//-/}"; [ "$((16#${hex:0:12}))" = "$2" ]
  done
  [ "$(printf '%s\n' "${lines[@]}" | sort | cut -d' ' -f2 | tr '\n' ' ')" = "1792771199999 1792771200001 1792771200500 1792857600000 " ]
  [[ "$(printf '%s\n' "${lines[@]}" | grep 1792771200500 | cut -d' ' -f3)" == 2026-10-23T16:00:00.500Z ]]
}

@test "emit: over 4 KB is refused with a warning, exit 0, nothing written; a bad type or pair too" {
  cd "$T/out"
  big=$(printf '%04000d' 0)
  run emit a.b x "data=$big"
  [ "$status" -eq 0 ]
  [[ "$output" == *"event a.b not recorded: "*" bytes, over 4096: keep data small"* ]]
  [ -z "$(all_lines)" ]
  run emit Bad x
  [ "$status" -eq 0 ] && [[ "$output" == *"'Bad' is not <noun>.<verb>"* ]]
  run emit a.b x novalue
  [ "$status" -eq 0 ] && [[ "$output" == *"'novalue' is not key=value"* ]]
  [ -z "$(all_lines)" ]
}

@test "emit --strict: 1 and the why in ANFS_EVENT_WHY when not written, no warning; ANFS_EVENT_LOG=off is not written (anfs-1e99h)" {
  cd "$T/out"
  strict() {
    local -a v=()
    while [[ "${1:-}" == *=* ]]; do v+=("$1"); shift; done
    clean "${v[@]}" bash -c 'source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/log.sh"; source "$_ANFS_LIB_DIR/events.sh"
      if anfs_event_log --strict "$@"; then echo written; else echo "why: $ANFS_EVENT_WHY"; fi' _ "$@"
  }
  run strict a.b x "data=$(printf '%04000d' 0)"
  [ "$status" -eq 0 ] && [[ "$output" == "why: "*" bytes, over 4096: keep data small" ]]
  run strict ANFS_EVENT_LOG=off a.b x
  [ "$output" = "why: the event log is off (ANFS_EVENT_LOG=off)" ]
  [ -z "$(all_lines)" ]
  run strict a.b x k=v
  [ "$output" = written ]
  [ "$(attr machine .type)" = io.anfs.a.b ]
}

@test "emit: a bad ANFS_ACTOR warns and the actor is detected; detection never gives a bad one" {
  cd "$T/out"
  harness acme-agent 'env: ACME_AGENT, session: ACME_AGENT_SESSION_ID'
  run emit 'ANFS_ACTOR=has space' a.b 1
  [ "$status" -eq 0 ]
  [[ "$output" == *"ANFS_ACTOR=has\ space is not <kind>[:<name>]: the actor is detected instead"* ]]
  [ "$(attr machine .actor)" = shell:tester ]
  emit ANFS_ACTOR=Bot:1 ACME_AGENT=1 ACME_AGENT_SESSION_ID=2e9431a0 a.b 2
  [ "$(attr machine .actor)" = acme-agent:2e9431a0 ]
  emit "ANFS_ACTOR=x:$(printf 'y%.0s' {1..130})" a.b 3
  [ "$(attr machine .actor)" = shell:tester ]
  # detected, but not valid: the next way, and shell at the end
  emit AI_AGENT=Acme a.b 4
  [ "$(attr machine .actor)" = shell:tester ]
  emit 'USER=a b' a.b 5
  [ "$(attr machine .actor)" = shell ]
  emit ANFS_ACTOR=podman a.b 6
  [ "$(attr machine .actor)" = podman ]
}

@test "emit: an attribute with a control character, DEL or C1 anywhere, and bytes that are not UTF-8 are refused, exit 0" {
  cd "$T/out"
  run emit a.b $'tab\there'
  [ "$status" -eq 0 ] && [[ "$output" == *"event a.b not recorded: subject has a control character"* ]]
  run emit a.b x $'v=del\x7f'
  [ "$status" -eq 0 ] && [[ "$output" == *"not recorded: data.v: has a DEL or C1 control character"* ]]
  run emit a.b $'nel\xc2\x85'
  [[ "$output" == *"not recorded: subject has a DEL or C1 control character"* ]]
  run emit a.b x $'v=\xff\xfe'
  [[ "$output" == *"not recorded: data.v: is not UTF-8"* ]]
  run emit a.b $'trunc\xc3'
  [[ "$output" == *"not recorded: subject is not UTF-8"* ]]
  run emit acme.report.created x
  [[ "$output" == *"'acme.report.created' starts with acme, an organisation's namespace"* ]]
  run emit anfs.report.created x
  [[ "$output" == *"'anfs.report.created' starts with anfs, an organisation's namespace"* ]]
  [ -z "$(all_lines)" ]
  # data keeps C0 controls, escaped; UTF-8 passes everywhere
  emit 'a.b' 'héllo ✓' $'v=a\tb\x01c' 'w=😀'
  [ "$(attr machine .subject)" = 'héllo ✓' ]
  [ "$(attr machine .data.v)" = $'a\tb\x01c' ]
  grep -qF '"v":"a\tb\u0001c","w":"😀"}}' "$EV"/machine/*.jsonl
}

# A tool of acme's package (acme's source, linked at sources/acme/anfs), its command linked into
# ~/.local/bin as ppm links one: it logs through the library
acme_tool() {
  mkdir -p "$SRC/packages/acmetool/home/.local/bin"
  printf '#!/usr/bin/env bash\nsource "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/log.sh"; source "$_ANFS_LIB_DIR/events.sh"\nanfs_event_log "$@"\n' \
    > "$SRC/packages/acmetool/home/.local/bin/acmetool"
  chmod +x "$SRC/packages/acmetool/home/.local/bin/acmetool"
  ln -sf "../share/anfs/sources/acme/anfs/packages/acmetool/home/.local/bin/acmetool" "$HOME/.local/bin/acmetool"
}

@test "emit: a tool of another organisation's package writes its organisation's namespace, io.<org>.* and /<org>/... (anfs-lhj86 Q2)" {
  acme_tool
  cd "$SRC/spaces/tech"
  run clean acmetool thing.made t1 k=v
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ "$(attr acmetech22 .type)" = io.acme.thing.made ]
  [ "$(attr acmetech22 .source)" = /acme/spaces/acmetech22 ]
  clean acmetool --machine thing.made t2
  [ "$(attr machine .type)" = io.acme.thing.made ]
  [ "$(attr machine .source)" = /acme/machine ]
  # the short type is what the reader shows, and what --type takes
  run --separate-stderr ev ls --type 'acme.thing.*'
  [[ "$output" == *acme.thing.made* ]]
  # a type whose first segment is a namespace is refused, its own too
  run clean acmetool acme.thing.made t3
  [[ "$output" == *"'acme.thing.made' starts with acme, an organisation's namespace"* ]]
  # core's library and a file in no source's checkout log anfs's
  emit --machine thing.made t4
  [ "$(attr machine .type)" = io.anfs.thing.made ]
}

@test "emit: the namespaces are the organisations list's, never a list of core's; a package of an organisation that is none is refused (anfs-lhj86 Q2)" {
  run clean bash -c 'source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/events.sh"; anfs_event_namespaces; echo "$REPLY"'
  [ "$output" = " anfs acme " ]
  # cnfs is no organisation here: its name is any type's first segment
  cd "$T/out"
  emit --machine cnfs.thing.made t1
  [ "$(attr machine .type)" = io.anfs.cnfs.thing.made ]
  # a source's checkout of an organisation the list does not have
  mkdir -p "$HOME/.local/share/anfs/sources/ghost/anfs/bin"
  printf '#!/usr/bin/env bash\nsource "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/log.sh"; source "$_ANFS_LIB_DIR/events.sh"\nanfs_event_log "$@"\n' \
    > "$HOME/.local/share/anfs/sources/ghost/anfs/bin/ghosttool"
  chmod +x "$HOME/.local/share/anfs/sources/ghost/anfs/bin/ghosttool"
  run clean "$HOME/.local/share/anfs/sources/ghost/anfs/bin/ghosttool" --machine thing.made t2
  [ "$status" -eq 0 ]
  [[ "$output" == *"event thing.made not recorded: the organisation ghost is no namespace"* ]]
  # a job's worktree: its organisation's
  mkdir -p "$HOME/.local/share/anfs/organizations/acme/jobs/j1/repo"
  cp "$HOME/.local/share/anfs/sources/ghost/anfs/bin/ghosttool" "$HOME/.local/share/anfs/organizations/acme/jobs/j1/repo/jobtool"
  clean "$HOME/.local/share/anfs/organizations/acme/jobs/j1/repo/jobtool" --machine thing.made t3
  [ "$(attr machine .type)" = io.acme.thing.made ]
}

# The spec's canonical form, and its patterns, for one line: compact (no whitespace outside
# strings), data last, "anfsv":1, and the attributes the bash emitter writes
canonical() {
  local l="$1" rest head
  local q='"([^"\\]|\\.)*"'
  rest="$l"
  while [[ "$rest" =~ $q ]]; do rest="${rest/"${BASH_REMATCH[0]}"/S}"; done
  [[ "$rest" != *[[:space:]]* ]] || { echo "not compact: $l"; return 1; }
  head="${l%%,\"data\":*}"
  [[ "$head" != "$l" && "$head" != *'"data"'* && "$l" == *'"anfsv":1,"data":{'*'}}' ]] || { echo "data not last: $l"; return 1; }
  [[ "$l" =~ ^\{\"specversion\":\"1\.0\",\"id\":\"[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\",\"source\":\"/[a-z][a-z0-9-]*/(machine|spaces/[a-z0-9]{10})\",\"type\":\"io\.[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*)+\" ]] ||
    { echo "attributes: $l"; return 1; }
  [[ "$l" =~ \"time\":\"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z\",\"datacontenttype\":\"application/json\",\"actor\":\"[a-z][a-z0-9-]*(:[^\"[:space:]]+)?\" ]] ||
    { echo "time, actor: $l"; return 1; }
}

@test "emit: every line is the spec's canonical form and matches its patterns; the id's milliseconds are its time's" {
  cd "$SRC/spaces/tech"
  emit report.created r-1 package=anfs/pcm 'title=it "broke" \ here' to=file
  emit report.closed r-1 commit=abc $'why=two\nlines'
  emit a.b 'with space'
  cd "$T/out"
  emit --machine source.pulled core from= to=bbb
  emit a.b ''
  run all_lines
  [ "${#lines[@]}" -eq 5 ]
  for l in "${lines[@]}"; do
    canonical "$l"
    id=$(yq -p json -r .id <<< "$l") t=$(yq -p json -r .time <<< "$l")
    hex="${id//-/}"
    [ "$(TZ=UTC date -r $(( 16#${hex:0:12} / 1000 )) +%Y-%m-%dT%H:%M:%S 2>/dev/null || TZ=UTC date -d @$(( 16#${hex:0:12} / 1000 )) +%Y-%m-%dT%H:%M:%S)" = "${t:0:19}" ]
    [ "$(printf '%03d' $(( 16#${hex:0:12} % 1000 )))" = "${t:20:3}" ]
  done
  # the empty subject is left out
  [ "$(tail -n 1 "$EV"/machine/*.jsonl | yq -p json -r 'has("subject")')" = false ]
}

@test "emit: ANFS_EVENT_LOG=off writes nothing; a state it cannot write warns and exits 0" {
  cd "$T/out"
  run emit ANFS_EVENT_LOG=off a.b x
  [ "$status" -eq 0 ] && [ -z "$output" ] && [ ! -d "$EV" ]
  mkdir -p "$HOME/.local/state/anfs"
  chmod 500 "$HOME/.local/state/anfs"
  run emit a.b x
  chmod 700 "$HOME/.local/state/anfs"
  [ "$status" -eq 0 ]
  [[ "$output" == *"event a.b not recorded: cannot make"* ]]
}

@test "emit: ANFS_EVENT_SPOOL_DIR (a run's spool) gets the line, both scopes and --machine; the log gets nothing" {
  SP="$T/run/events"
  cd "$SRC/spaces/tech"
  run emit ANFS_EVENT_SPOOL_DIR="$SP" ANFS_ACTOR=acme-agent:89abcdef report.closed r-1 to=file
  [ "$status" -eq 0 ] && [ -z "$output" ]
  run emit ANFS_EVENT_SPOOL_DIR="$SP/" --machine source.pulled core
  [ "$status" -eq 0 ] && [ -z "$output" ]
  cd "$T/out"
  run emit ANFS_EVENT_SPOOL_DIR="$SP" a.b x
  [ "$status" -eq 0 ]
  [ ! -d "$EV" ]
  [ "$(cat "$SP"/acmetech22/*.jsonl | wc -l | tr -d ' ')" = 1 ]
  [ "$(cat "$SP"/machine/*.jsonl | wc -l | tr -d ' ')" = 2 ]
  f=$(ls "$SP"/acmetech22/*.jsonl)
  [ "${f##*/}" = "$(yq -p json -oy -r .time "$f" | cut -c1-7).jsonl" ]
  [ "$(yq -p json -oy -r '.actor + " " + .source + " " + .type' "$f")" = "acme-agent:89abcdef /anfs/spaces/acmetech22 io.anfs.report.closed" ]
  # off still wins
  run emit ANFS_EVENT_LOG=off ANFS_EVENT_SPOOL_DIR="$SP" a.b y
  [ "$(cat "$SP"/machine/*.jsonl | wc -l | tr -d ' ')" = 2 ]
}

@test "emit: in a run's spool the line keeps 512 bytes for anfsd's stamp: 3700 bytes refused there, accepted in the log" {
  cd "$T/out"
  big=$(printf '%03500d' 0)
  run emit ANFS_EVENT_SPOOL_DIR="$T/sp" a.b x "data=$big"
  [ "$status" -eq 0 ]
  [[ "$output" == *"event a.b not recorded: "*" bytes, over 3584: keep data small"* ]]
  [ ! -e "$T/sp/machine" ] || [ -z "$(cat "$T"/sp/machine/*.jsonl 2>/dev/null)" ]
  run emit a.b x "data=$big"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  n=$(wc -c < "$(ls "$EV"/machine/*.jsonl)" | tr -d ' ')
  (( n > 3584 && n <= 4096 ))
}

@test "emit: 20 at once, each near 4 KB, give 20 whole lines" {
  cd "$T/out"
  big=$(printf '%03800d' 0)
  local pids=()
  for i in $(seq 20); do emit a.b "s$i" "data=$big" & pids+=($!); done
  wait "${pids[@]}"
  [ "$(cat "$EV/machine/"*.jsonl | wc -l | tr -d ' ')" = 20 ]
  [ "$(yqj -r .subject "$EV/machine/"*.jsonl | sort -u | wc -l | tr -d ' ')" = 20 ]
  while IFS= read -r l; do printf '%s\n' "$l" | yq -p json -e '.data.data | length == 3800' >/dev/null; done < <(cat "$EV/machine/"*.jsonl)
}

# --- events ls ------------------------------------------------------------------------------

# Events across scopes and months: tech (Oct and Nov), the root, the machine scope
some_events() {
  cd "$SRC/spaces/tech"
  emit _ANFS_EVENT_TEST_MS=1761464000000 report.closed r-1 commit=abc   # 2025-10-26
  emit _ANFS_EVENT_TEST_MS=1761364000000 report.created r-1               # 2025-10-24
  emit _ANFS_EVENT_TEST_MS=1762064000000 ANFS_ACTOR=acme-agent:1 report.created r-2   # 2025-11-02
  cd "$OSP"
  emit _ANFS_EVENT_TEST_MS=1761414000000 space.made acme
  cd "$T/out"
  emit _ANFS_EVENT_TEST_MS=1761564000000 other.thing h
}

@test "anfs event ls: every scope, the machine's included, oldest first across months and scopes" {
  some_events
  run --separate-stderr ev ls
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' \
    $'2025-10-25T03:46:40Z report.created\tr-1\tacme/tech\tshell:tester' \
    $'2025-10-25T17:40:00Z space.made\tacme\tacme\tshell:tester' \
    $'2025-10-26T07:33:20Z report.closed\tr-1\tacme/tech\tshell:tester' \
    $'2025-10-27T11:20:00Z other.thing\th\tmachine\tshell:tester' \
    $'2025-11-02T06:13:20Z report.created\tr-2\tacme/tech\tacme-agent:1')" ]
  run ev ls --all
  [ "${#lines[@]}" -eq 5 ]
  run ev ls --json
  [ "${#lines[@]}" -eq 5 ]
  printf '%s\n' "${lines[@]}" | yq -p json -e '.specversion == "1.0"' >/dev/null
  run ev _ANFS_TABLE=aligned ls
  [[ "${lines[0]}" == "EVENT"*"SUBJECT"*"SPACE"*"BY" ]]
}

@test "anfs event ls: --type (short or full glob), --subject, --by, --since, a page (--limit, --after); --json and --columns" {
  some_events
  run ev ls --type 'report.*'
  [ "${#lines[@]}" -eq 3 ]
  run ev ls --type 'io.anfs.report.created'
  [ "${#lines[@]}" -eq 2 ]
  run ev ls --subject r-1
  [ "${#lines[@]}" -eq 2 ]
  run ev ls --by 'acme-agent:*'
  [ "${#lines[@]}" -eq 1 ] && [[ "$output" == *r-2* ]]
  run ev ls --actor 'acme-agent:1' --json
  [ "${#lines[@]}" -eq 1 ] && [[ "$output" == '{"specversion":"1.0"'*'"subject":"r-2"'* ]]
  run ev ls '--type=other.*' --subject='?' --columns=subject,type
  [ "$output" = $'h\tother.thing io.anfs.other.thing' ]
  run ev ls --since 2025-10-26
  [ "${#lines[@]}" -eq 3 ]
  run ev ls --since 2025-10-26T07:33:21Z
  [ "${#lines[@]}" -eq 2 ]
  # a duration: the fixtures are a year in the past (fixed dates near today stop working as today passes them)
  emit a.b now
  run ev ls --since 1h
  [ "${#lines[@]}" -eq 1 ] && [[ "$output" == *$'\tnow\t'* ]]
  # pages of 2, by id, until the last: every event once, in id order (anfs-2osq0)
  local got="" cur="" out
  while :; do
    out=$(ev ls --json --limit 2 ${cur:+--after "$cur"})
    got+="$(jq -r '[.rows[].subject] | join(",")' <<< "$out"),"
    cur=$(jq -r '.next_cursor // empty' <<< "$out")
    [[ -n "$cur" ]] || break
  done
  [ "${got%,}" = "$(ev ls --json | jq -rs 'sort_by(.id) | map(.subject) | join(",")')" ]
  run ev ls --after nope
  [ "$status" -eq 64 ]
  # an event id is no cursor
  id=$(yqj -r 'select(.subject == "h") | .id' "$EV/machine/"*.jsonl)
  run ev ls --after "$id"
  [ "$status" -eq 64 ] && [[ "$output" == *"--after: not a cursor of this list"* ]]
  run ev ls --since yesterday
  [ "$status" -eq 64 ]
  run ev ls --once
  [ "$status" -eq 64 ] && [[ "$output" == *"--once goes with -f"* ]]
}

@test "anfs event ls SPEC: wsm resolves it (an id, a prefix), never the machine scope; specs and --all are 64" {
  some_events
  run ev ls acme/tech
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 3 ]
  run ev ls acme/
  [ "${#lines[@]}" -eq 4 ] && [[ "$output" != *host* ]]
  run ev ls acme
  [ "${#lines[@]}" -eq 1 ] && [[ "$output" == *space.made* ]]
  run --separate-stderr ev ls acme/bare
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/bare has no id, so no events (wsm id create acme/bare)"* ]]
  run ev ls acme/zzz
  [ "$status" -eq 1 ]
  run ev ls acme --all
  [ "$status" -eq 64 ]
}

# The vendored examples (fixtures/events-spec): one line each
SPEC_EX="$BATS_TEST_DIRNAME/fixtures/events-spec/examples"

@test "the spec's examples: the reader takes every canonical valid one, any layer's (its scope, short type, subject, actor)" {
  local f n=0
  while IFS=$'\t' read -r f subject rule; do
    line=$(< "$SPEC_EX/$f")
    if [[ "$rule" == noncanonical ]]; then
      # not the canonical form: the bash reader is not required to read it
      continue
    fi
    run clean bash -c 'source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/events.sh"
      _anfs_ev_parse "$1" || { echo "not read"; exit 1; }
      printf "%s|%s|%s|%s|%s|%s\n" "$EV_ID" "$EV_SID" "$EV_TYPE" "$EV_FULLTYPE" "$EV_SUBJECT" "$EV_ACTOR"' _ "$line"
    [ "$status" -eq 0 ] || { echo "$f: $output"; false; }
    # the manifest's subject is anfs.<scope>.<type without io.>
    scope=$(cut -d. -f2 <<< "$subject")
    full=$(yq -p json -r .type <<< "$line")
    short="${full#io.}"; [[ "$full" != io.anfs.* ]] || short="${full#io.anfs.}"
    want="$(yq -p json -r '.id + "|"' <<< "$line")$( [[ "$scope" == machine ]] || echo "$scope")|$short|$full|$(yq -p json -r '(.subject // "") + "|" + .actor' <<< "$line")"
    [ "$output" = "$want" ] || { echo "$f: $output, not $want"; false; }
    n=$(( n + 1 ))
  done < <(yq -p json -r '.examples[] | select(.valid) | [.file, .subject, (.rule // "")] | @tsv' "$SPEC_EX/index.json")
  [ "$n" -eq 35 ]
  [ "$(cat "$BATS_TEST_DIRNAME/fixtures/events-spec/VERSION")" = "anfs-io/events 0.52.0 (not tagged yet: commit 8c71422 of main, anfs-5biq8)" ]
}

# Another layer's events in the log: cnfs's, published to NATS and recorded by anfsd into
# <scope>/<month>.bus.jsonl, beside anfs's own in <month>.jsonl
layers() {
  mkdir -p "$EV/m2vq7cfr4k" "$EV/machine"
  cat "$SPEC_EX/valid/cnfs-partitia-report-filed.jsonl" "$SPEC_EX/valid/traceparent.jsonl" > "$EV/m2vq7cfr4k/2026-10.bus.jsonl"
  cat "$SPEC_EX/valid/cnfs-chatter-message-posted.jsonl" "$SPEC_EX/valid/data-null-value.jsonl" > "$EV/m2vq7cfr4k/2026-10.jsonl"
  cat "$SPEC_EX/valid/cnfs-host.jsonl" > "$EV/machine/2026-10.bus.jsonl"
  cat "$SPEC_EX/valid/source-updated.jsonl" > "$EV/machine/2026-10.jsonl"
}

@test "anfs event ls: another layer's events (--type 'cnfs.*', its space from /cnfs/spaces/<id>/...); a month's two files in id order" {
  layers
  run --separate-stderr ev ls --json
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 6 ]
  # every line once, sorted by id across both files of a month and the scopes
  [ "$(printf '%s\n' "${lines[@]}" | yqj -r .id | tr '\n' ' ')" = "$(cat "$EV"/*/*.jsonl | yqj -r .id | LC_ALL=C sort | tr '\n' ' ')" ]
  run --separate-stderr ev ls --type 'cnfs.*'
  [ "${#lines[@]}" -eq 5 ]
  [[ "$output" == *$'cnfs.partitia.report.filed\t4182\tm2vq7cfr4k\tuser:u7f3a'* ]]
  [[ "$output" == *$'cnfs.appwork.worker.started\t'*$'\tmachine\t'* ]]
  run ev ls --type 'io.cnfs.partitia.*'
  [ "${#lines[@]}" -eq 3 ]
  run ev ls --type 'source.*'
  [ "${#lines[@]}" -eq 1 ]
  # --since's month: the .bus file of an earlier month is left out too
  mkdir -p "$EV/m2vq7cfr4k"
  sed 's/2026-10-24T/2026-09-24T/' "$SPEC_EX/valid/cnfs-host.jsonl" > "$EV/m2vq7cfr4k/2026-09.bus.jsonl"
  run ev ls --since 2026-10-01 --json
  [ "${#lines[@]}" -eq 6 ]
}

@test "follow: the recorder's .bus.jsonl of the month is followed beside the spool's, a new one read from its start" {
  layers
  rm "$EV/machine/2026-10.bus.jsonl"
  bg -f --json --type 'cnfs.*'
  sleep 1.5
  cat "$SPEC_EX/valid/cnfs-host.jsonl" > "$EV/machine/2026-10.bus.jsonl"
  for _ in $(seq 40); do [[ "$(wc -l < "$T/bg")" -ge 5 ]] && break; sleep 0.1; done
  kill "$BG"; wait "$BG" 2>/dev/null || true
  run yqj -r .type "$T/bg"
  [ "${#lines[@]}" -eq 5 ]
  [ "${lines[4]}" = io.cnfs.appwork.worker.started ]
}

# anfs event validate runs ANFS_ANFSD_BIN (the stub keeps its arguments in $T/args, prints STUB_OUT,
# anfsd's FILE:LINE RULE message lines, then its count, and exits STUB_RC)
stub_anfsd() {
  printf '#!/bin/sh
[ "$1" = validate ] || exit 64
shift
: > "%s/args"
for a; do echo "$a" >> "%s/args"; done
[ "$1" != - ] || sed "s/^/stdin: /" >> "%s/args"
[ -z "$STUB_OUT" ] || printf "%%b" "$STUB_OUT"
echo "9 events, 0 invalid, 0 noncanonical (9 files)"
exit ${STUB_RC:-0}
' "$T" "$T" "$T" > "$T/anfsd"
  chmod +x "$T/anfsd"
}
va() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  clean "${vars[@]}" anfs event validate "$@"
}

@test "anfs event validate: every scope's month files (both of a month), specs, files and - through anfsd validate; its lines the group's rows" {
  layers
  some_events
  stub_anfsd
  # every scope: anfsd given each file, each an ok row
  run --separate-stderr va ANFS_ANFSD_BIN="$T/anfsd" --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(sort "$T/args" | tr '\n' ' ')" = "$(ls "$EV"/*/*.jsonl | sort | tr '\n' ' ')" ]
  [ "$(jq -r 'map(select(.status == "ok" and .rule == "events" and .tool == "anfs")) | length' <<< "$output")" -eq "$(ls "$EV"/*/*.jsonl | wc -l)" ]
  [ "$(jq -r '.[0].file' <<< "$output")" = "$(jq -r '.[0].thing | sub("^~"; env.HOME)' <<< "$output")" ]
  # a spec and a file; anfsd's lines: an invalid one fails, noncanonical warns, both with the file and line
  local f1 f2 bad="$SPEC_EX/invalid/time-not-id.jsonl"
  f1=$(ls "$EV"/acmetech22/*.jsonl | head -1) f2=$(ls "$EV"/acmetech22/*.jsonl | tail -1)
  run --separate-stderr va ANFS_ANFSD_BIN="$T/anfsd" STUB_RC=1 STUB_OUT="$bad:1 time.format time is not RFC 3339\n$f1:2 noncanonical valid, but not the spool's canonical form\n" acme/tech "$bad" --json
  [ "$status" -eq 1 ]
  [ "$(cat "$T/args")" = "$f1
$f2
$bad" ]
  [ "$(jq -r '.[] | "\(.rule) \(.status) \(.line) \(.file == "'"$bad"'")"' <<< "$output" | head -1)" = "time.format fail 1 true" ]
  [ "$(jq -r '.[] | select(.file == "'"$f1"'") | "\(.rule) \(.status) \(.line) \(.detail)"' <<< "$output")" = "noncanonical warn 2 valid, but not the spool's canonical form" ]
  [ "$(jq -r '.[] | select(.file == "'"$f2"'") | "\(.rule) \(.status)"' <<< "$output")" = "events ok" ]
  # stdin
  run --separate-stderr bash -c 'printf "{}\n" | env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$1" PATH="$1/.local/bin:$2" USER=tester ANFS_LOG=off ANFS_ANFSD_BIN="$3" anfs event validate - --json' _ "$HOME" "$SYSPATH" "$T/anfsd"
  [ "$status" -eq 0 ] && [ "$(cat "$T/args")" = "-
stdin: {}" ] && [ "$(jq -r '.[] | "\(.thing) \(.status)"' <<< "$output")" = "stdin ok" ] || { echo "$status $output $stderr"; false; }
  # no anfsd: a fail row naming anfs/anfsd, its fix; bash validates nothing itself
  run --separate-stderr va --json
  [ "$status" -eq 1 ]
  [ "$(jq -r '.[] | "\(.rule) \(.status) \(.fix)"' <<< "$output")" = "events.validator fail ppm install anfs/anfsd" ]
  [[ "$(jq -r '.[0].detail' <<< "$output")" == "no anfsd: anfsd validate is the validator, anfs/anfsd ships it" ]]
  # no core/nats either (the base): the same, without its bus.sh
  rm "$HOME/.local/lib/anfs.d/nats"
  run --separate-stderr va ANFS_ANFSD_BIN="$T/anfsd" --json
  [ "$status" -eq 1 ]
  [ "$(jq -r '.[] | "\(.rule) \(.status) \(.fix)"' <<< "$output")" = "events.validator fail ppm install anfs/anfsd" ]
  ln -s "$PKGS/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  # nothing in the log: a skip row, exit 0
  rm -rf "$EV"
  run --separate-stderr va ANFS_ANFSD_BIN="$T/anfsd"
  [ "$status" -eq 0 ] && [[ "$output" == *"events"*"skip"*"no event files"* ]] || { echo "$status $output $stderr"; false; }
  # the old order is gone (anfs validate is the machine's, and takes no subject)
  run --separate-stderr clean anfs validate events
  [ "$status" -eq 64 ]
}

@test "completion: --type offers the log's types, short and full (the list's values); a spec comes from wsm" {
  some_events
  run clean anfs __complete event ls --type ""
  [[ $'\n'"$output" == *$'\nreport.created\n'* && "$output" == *io.anfs.report.closed* && "$output" == *space.made* ]]
  run clean anfs __complete event ls --subject=
  [[ "$output" == *"--subject=r-1"* && "$output" == *"--subject=r-2"* ]]
  run clean anfs __complete event ls --actor=
  [[ "$output" == *"--actor=acme-agent:1"* ]]
  run clean anfs __complete event ls ""
  [[ "$output" == *acme/tech* && "$output" == *"acme/"* ]]
}

# --- follow ---------------------------------------------------------------------------------

# Run `anfs event ls <args>` in the background; its pid in BG, its output in $T/bg
bg() {
  ( exec env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$HOME/.local/bin:$SYSPATH" USER=tester TMPDIR="$T" ANFS_LOG=off \
      "$HOME/.local/bin/anfs" event ls "$@" ) > "$T/bg" 2>&1 3>&- &
  BG=$!
}
# Wait up to <n> seconds for BG to exit; its status in BG_RC (124 when it is still running, then killed)
bg_wait() {
  local i
  for (( i = 0; i < $1 * 10; i++ )); do kill -0 "$BG" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$BG" 2>/dev/null; then kill "$BG"; wait "$BG" 2>/dev/null || true; BG_RC=124; return; fi
  BG_RC=0; wait "$BG" || BG_RC=$?
}

@test "follow --once: exits 0 when another process appends a match, in a few seconds" {
  cd "$T/out"
  emit a.b old
  bg -f --once --subject r-7
  sleep 1.5
  kill -0 "$BG"                      # still waiting: nothing matched yet
  emit a.b r-6                      # not it
  sleep 1.2
  kill -0 "$BG"
  local t0=$SECONDS
  cd "$SRC/spaces/tech"; emit report.closed r-7 commit=abc
  bg_wait 5
  [ "$BG_RC" -eq 0 ]
  (( SECONDS - t0 <= 4 ))
  [ "$(cat "$T/bg")" = "$(grep -o '[0-9T:-]*Z report.closed' "$T/bg")"$'\tr-7\tacme/tech\tshell:tester' ]
}

@test "follow --once: a match already in the log ends it at once" {
  cd "$T/out"
  emit report.closed r-8
  local t0=$SECONDS
  run ev ls -f --once --type report.closed --subject r-8
  [ "$status" -eq 0 ] && [[ "$output" == *r-8* ]]
  (( SECONDS - t0 <= 2 ))
}

# bats test_tags=timing
@test "follow: a new month's file and a scope that did not exist yet are picked up; it does not spin" {
  cd "$T/out"
  emit _ANFS_EVENT_TEST_MS=1792771200000 a.b october
  bg -f --json
  sleep 1.5
  # no busy loop: well under a tenth of a CPU over the wait
  cpu=$(ps -o time= -p "$BG" | tr -d ' ')
  emit _ANFS_EVENT_TEST_MS=1793836800000 a.b november          # machine, 2026-11
  cd "$SRC/spaces/tech"; emit a.b tech-first                   # a scope with no directory before
  for _ in $(seq 40); do [[ "$(wc -l < "$T/bg")" -ge 3 ]] && break; sleep 0.1; done
  kill "$BG"; wait "$BG" 2>/dev/null || true
  run yqj -r .subject "$T/bg"
  [ "${lines[0]}" = october ]
  [[ "$output" == *november* && "$output" == *tech-first* ]]
  [ "${#lines[@]}" -eq 3 ]
  [[ "$cpu" =~ ^0:00\.[0-2] ]]
}

# anfs_event_follow with a predicate, from now: <subject to stop on> <seconds>
follow_from_now() {
  ( exec env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$SYSPATH" TMPDIR="$T" ANFS_LOG=off bash -c '
      source "$1/paths.sh"; source "$1/log.sh"; source "$1/events.sh"
      ANFS_EVENT_DIRS=("$ANFS_EVENT_HOME/machine" "$ANFS_EVENT_HOME/acmetech22")
      stop_on() { _anfs_ev_parse "$1" && echo "saw $EV_SUBJECT" && [[ "$EV_SUBJECT" == "$2" ]]; }
      pred() { stop_on "$1" "$STOP"; }
      anfs_event_follow_init
      echo ready
      STOP="$2" anfs_event_follow pred $(( EPOCHSECONDS + $3 )) && echo stopped || echo "deadline"
    ' _ "$PKGS/../distro/lib/anfs" "$@" ) > "$T/follow" 2>&1 3>&- &
  BG=$!
  for _ in $(seq 30); do grep -q ready "$T/follow" 2>/dev/null && break; sleep 0.1; done
}

# bats test_tags=timing
@test "follow from now: what is there is skipped; a predicate stops it; a deadline ends it with 1, idle" {
  cd "$T/out"
  emit a.b before
  follow_from_now done 30
  emit a.b one
  cd "$SRC/spaces/tech"; emit a.b done
  bg_wait 5
  [ "$BG_RC" -eq 0 ]
  [ "$(cat "$T/follow")" = "ready
saw one
saw done
stopped" ]
  cd "$T/out"
  follow_from_now never 3
  sleep 2
  cpu=$(ps -o time= -p "$BG" | tr -d ' ')
  bg_wait 5
  [ "$(cat "$T/follow")" = "ready
deadline" ]
  [[ "$cpu" =~ ^0:00\.[0-1] ]]
}

# --- cursors (agents/06a) ---------------------------------------------------------------------------

@test "--cursor: a new file starts at the ends; then exactly what came after, and again nothing; 0600" {
  cd "$OSP"
  emit report.created r-old title=old
  run ev ls acme --cursor "$T/c"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(stat -f %Lp "$T/c" 2>/dev/null || stat -c %a "$T/c")" = 600 ]
  size=$(wc -c < "$EV/acmeroot22/$(TZ=UTC printf '%(%Y-%m)T' -1).jsonl" | tr -d ' ')
  grep -q "\"files\":{\"acmeroot22/$(TZ=UTC printf '%(%Y-%m)T' -1).jsonl\":$size}" "$T/c"
  emit report.created r-1 title=héllo
  emit report.created r-2 title=two
  run ev ls acme --cursor "$T/c"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == *r-1* && "${lines[1]}" == *r-2* ]]
  id2=$(tail -n 1 "$EV"/acmeroot22/*.jsonl | sed 's/.*"id":"\([^"]*\)".*/\1/')
  grep -q "\"last\":\"$id2\"" "$T/c"
  run ev ls acme --cursor "$T/c"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q "\"last\":\"$id2\"" "$T/c"
  run ev ls --help
  [[ "$output" == *"ids, not log positions"* ]]
  [[ "$output" == *"--cursor <FILE>"* && "$output" == *"--after=<CURSOR>"* ]]
}

@test "--cursor: two events appended 10:02 then 10:01 (by id) are both delivered after a cursor taken before them" {
  cd "$OSP"
  now=$(( EPOCHSECONDS * 1000 ))
  emit _ANFS_EVENT_TEST_MS=$(( now - 180000 )) report.created r-1000 title=x
  ev ls acme --cursor "$T/c" >/dev/null
  id1=$(tail -n 1 "$EV"/acmeroot22/*.jsonl | sed 's/.*"id":"\([^"]*\)".*/\1/')
  emit _ANFS_EVENT_TEST_MS=$(( now - 60000 )) report.created r-1002 title=x
  emit _ANFS_EVENT_TEST_MS=$(( now - 120000 )) report.created r-1001 title=x
  run ev ls acme --cursor "$T/c"
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == *r-1002* && "${lines[1]}" == *r-1001* ]]
  # and the recorder's file: a late line there too
  ms=$(( now - 240000 ))
  id=$(printf '%012x' "$ms"); id="${id:0:8}-${id:8:4}-7000-8000-000000000002"
  t=$(TZ=UTC printf '%(%Y-%m-%dT%H:%M:%S)T' $(( ms / 1000 ))).$(printf '%03d' $(( ms % 1000 )))Z
  printf '{"specversion":"1.0","id":"%s","source":"/cnfs/spaces/acmeroot22","type":"io.cnfs.app.thing.done","subject":"s","time":"%s","datacontenttype":"application/json","actor":"cnfs:app","anfsv":1,"data":{}}\n' "$id" "$t" >> "$EV/acmeroot22/$(TZ=UTC printf '%(%Y-%m)T' $(( ms / 1000 ))).bus.jsonl"
  run ev ls acme --cursor "$T/c"
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == *cnfs.app.thing.done* ]]
  grep -q '\.bus\.jsonl":' "$T/c"
}

@test "a page is by id (anfs-2osq0): --limit, then --after its next_cursor; a line appended late with an older id is on no later page, --cursor FILE has it; -f takes no --limit" {
  cd "$OSP"
  local now out cur
  now=$(( EPOCHSECONDS * 1000 ))
  emit _ANFS_EVENT_TEST_MS=$(( now - 300000 )) report.created p-1 title=x
  emit _ANFS_EVENT_TEST_MS=$(( now - 200000 )) report.created p-2 title=x
  emit _ANFS_EVENT_TEST_MS=$(( now - 100000 )) report.created p-3 title=x
  ev ls acme --cursor "$T/c" >/dev/null
  out=$(ev ls acme --json --limit 2)
  [ "$(jq -r '[.rows[].subject] | join(",")' <<< "$out")" = p-1,p-2 ]
  cur=$(jq -r .next_cursor <<< "$out")
  # older than p-2, appended now: no later page has it
  emit _ANFS_EVENT_TEST_MS=$(( now - 250000 )) report.created p-late title=x
  run ev ls acme --after "$cur" --columns=subject
  [ "$output" = p-3 ]
  run ev ls acme --cursor "$T/c" --columns=subject
  [ "$output" = p-late ]
  # the table's page: the next page's flag on stderr; the last page has no next_cursor
  run --separate-stderr ev ls acme --limit 1 --columns=subject
  [ "$output" = p-1 ] && [[ "$stderr" == *"next: anfs event list … --after "* ]]
  cur="${stderr##*--after }"
  run --separate-stderr ev ls acme --after "$cur" --limit 2 --columns=subject
  [ "$output" = $'p-late\np-2' ] && [[ "$stderr" == *"next: "* ]]
  [ "$(ev ls acme --json --limit 10 | jq -c '[(.rows | length), has("next_cursor")]')" = '[4,false]' ]
  # by --offset (anfs-gptfs Q18): by id too, the total every event matched, an --after page's too
  [ "$(ev ls acme --json --limit 2 --offset 1 | jq -c '[[.rows[].subject], .total, .offset]')" = '[["p-late","p-2"],4,1]' ]
  [ "$(ev ls acme --json --after "$cur" | jq -c '[[.rows[].subject], .total]')" = '[["p-late","p-2","p-3"],4]' ]
  # a follow resumes after a page (--after), but is no page itself; --cursor FILE takes none
  run ev ls acme -f --limit 1
  [ "$status" -eq 64 ] && [[ "$output" == *"-f takes no --limit"* ]]
  run ev ls acme -f --offset 1
  [ "$status" -eq 64 ] && [[ "$output" == *"-f takes no --limit or --offset"* ]]
  run ev ls acme --cursor "$T/c" --limit 1
  [ "$status" -eq 64 ] && [[ "$output" == *"--cursor FILE takes no --limit, --after or --offset"* ]]
}

@test "--cursor: an offset at a line mid-file resumes at the next line, not the next id; one past the end warns once and reads from 0" {
  cd "$OSP"
  now=$(( EPOCHSECONDS * 1000 ))
  emit _ANFS_EVENT_TEST_MS=$(( now - 1000 )) report.created r-a title=a
  emit _ANFS_EVENT_TEST_MS=$(( now - 3000 )) report.created r-b title=b
  emit _ANFS_EVENT_TEST_MS=$(( now - 2000 )) report.created r-c title=c
  f="$EV/acmeroot22/$(TZ=UTC printf '%(%Y-%m)T' -1).jsonl"
  off=$(head -n 1 "$f" | wc -c | tr -d ' ')
  printf '{"v":1,"files":{"acmeroot22/%s":%s},"last":"","at":"2026-10-24T00:00:00Z"}\n' "${f##*/}" "$off" > "$T/c"
  run ev ls acme --cursor "$T/c"
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == *r-b* && "${lines[1]}" == *r-c* ]]
  printf '{"v":1,"files":{"acmeroot22/%s":999999},"last":"","at":"2026-10-24T00:00:00Z"}\n' "${f##*/}" > "$T/c"
  run --separate-stderr ev ls acme --cursor "$T/c"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [ "$(grep -c 'shorter' <<< "$stderr")" -eq 1 ]
  run --separate-stderr ev ls acme --cursor "$T/c"
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "--cursor -f --once: each run takes the next event, already in the log or appended while it waits" {
  cd "$OSP"
  ev ls acme --cursor "$T/c" >/dev/null
  emit report.created r-1 title=x
  emit report.created r-2 title=x
  run ev ls acme -f --once --cursor "$T/c"
  [ "$status" -eq 0 ]
  [[ "$output" == *r-1* && "$output" != *r-2* ]]
  run ev ls acme -f --once --cursor "$T/c"
  [[ "$output" == *r-2* ]]
  ( ev ls acme -f --once --cursor "$T/c" > "$T/once" 2>&1 3>&- ) 3>&- &
  bg=$!
  sleep 1.5
  emit report.created r-3 title=x
  for _ in $(seq 50); do kill -0 "$bg" 2>/dev/null || break; sleep 0.1; done
  not kill -0 "$bg" 2>/dev/null
  grep -q r-3 "$T/once"
  run ev ls acme --cursor "$T/c"
  [ -z "$output" ]
}

@test "--cursor: older months not in the map are done, a newer month's file is read from its start" {
  cd "$OSP"
  mkdir -p "$EV/acmeroot22"
  emit _ANFS_EVENT_TEST_MS=1790000000000 report.created r-sep title=x   # 2026-09
  printf '{"v":1,"files":{},"last":"","at":"2026-10-01T00:00:00Z"}\n' > "$T/c"
  emit _ANFS_EVENT_TEST_MS=1792000000000 report.created r-oct title=x   # 2026-10
  run ev ls acme --cursor "$T/c"
  [ "${#lines[@]}" -eq 1 ]
  [[ "$output" == *r-oct* ]]
}

@test "--cursor: an offset past 64 KiB is skipped with dd, exactly; anfs_event_cursor_current says whether anything is past it (anfs-860hm)" {
  cd "$OSP"
  mkdir -p "$EV/acmeroot22"
  m=$(TZ=UTC printf '%(%Y-%m)T' -1)
  f="$EV/acmeroot22/$m.jsonl"
  # 2 MiB and a bit of lines: the skip spans more than one dd block, and ends mid-file
  awk 'BEGIN { for (i = 0; i < 9000; i++) printf "{\"id\":\"p%05d\",\"type\":\"io.anfs.x.y\",\"pad\":\"%0200d\"}\n", i, 0 }' > "$f"
  off=$(head -n 8000 "$f" | wc -c | tr -d ' ')
  printf '{"v":1,"files":{"acmeroot22/%s.jsonl":%s},"last":"","at":"2026-10-24T00:00:00Z"}\n' "$m" "$off" > "$T/c"
  cur() { clean bash -c 'source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/log.sh"; source "$_ANFS_LIB_DIR/files.sh"; source "$_ANFS_LIB_DIR/events.sh"
    ANFS_EVENT_DIRS=("$ANFS_EVENT_HOME/acmeroot22"); '"$1" _ "$T/c"; }
  run cur 'n=0; f() { n=$((n + 1)); [[ $n -gt 1 ]] || printf "%s\n" "${1:7:6}"; return 1; }; anfs_event_from "$1" f; echo "$n"; anfs_event_cursor_save "$1"'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = p08000 ]
  [ "${lines[1]}" = 1000 ]
  run cur 'anfs_event_cursor_current "$1" && echo current'
  [ "$output" = current ]
  # a line appended: not current; a newer month's file: not current; the line read, current again
  printf '{"id":"q1","type":"io.anfs.x.y"}\n' >> "$f"
  run cur 'anfs_event_cursor_current "$1" || echo behind'
  [ "$output" = behind ]
  run cur 'anfs_event_cursor_current /dev/stdin < "$1" || echo behind'
  [ "$output" = behind ]
  run cur 'f() { return 1; }; anfs_event_from "$1" f; anfs_event_cursor_save "$1"; anfs_event_cursor_current "$1" && echo current'
  [ "$output" = current ]
  printf '{"id":"q2","type":"io.anfs.x.y"}\n' > "$EV/acmeroot22/2999-01.jsonl"
  run cur 'anfs_event_cursor_current "$1" || echo behind'
  [ "$output" = behind ]
  # no cursor: not current
  rm "$T/c"
  run cur 'anfs_event_cursor_current "$1" || echo behind'
  [ "$output" = behind ]
}

# --- the host (spec 0.50.0) --------------------------------------------------------------------

@test "emit: host is ANFS_HOST (as a short name), else this host's; after spacepath, in the canonical order" {
  cd "$SRC/spaces/tech"
  run emit ANFS_HOST=Mbp2.local report.created r-1 to=file
  [ "$status" -eq 0 ]
  [ "$(attr acmetech22 .host)" = mbp2 ]
  grep -q '"spacepath":"acme/tech","host":"mbp2","severity":"info","anfsv":1,"data":' "$EV/acmetech22"/*.jsonl
  run emit ANFS_HOST='my_host!' report.created r-2 to=file
  [ "$(attr acmetech22 .host)" = my-host ]
  # none set: bash's HOSTNAME, before its first dot, lower-cased
  want=$(bash -c 'h="${HOSTNAME%%.*}"; h="${h,,}"; printf %s "${h//[!a-z0-9-]/-}"')
  run emit report.created r-3 to=file
  [ "$(attr acmetech22 .host)" = "$want" ]
  # the host as the spec's schema wants it, through the library's own name making
  run clean bash -c 'source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/events.sh"
    for h in "Roberts-MacBook-Pro.local" " MINI " "-x-" "..." "$(printf "a%.0s" {1..70})"; do _anfs_ev_hostname "$h"; echo "[$REPLY]"; done'
  [ "${lines[0]}" = "[roberts-macbook-pro]" ] && [ "${lines[1]}" = "[mini]" ] && [ "${lines[2]}" = "[x]" ] && [ "${lines[3]}" = "[]" ]
  [ "${lines[4]}" = "[$(printf 'a%.0s' {1..63})]" ]
}

@test "anfs event ls: a HOST column when the events come from more than one host; --host filters; one host, none" {
  cd "$SRC/spaces/tech"
  emit ANFS_HOST=mini report.created r-1 to=file
  emit ANFS_HOST=mini report.closed r-1 commit=abc1234
  run --separate-stderr ev ANFS_HOST=mini _ANFS_TABLE=tsv ls --all
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 2 ]
  [ "$(awk -F'\t' '{ print NF }' <<< "${lines[0]}")" = 4 ]
  # an event from another host, as a hub's recorder writes it (the .bus.jsonl)
  m=$(ls "$EV/acmetech22"/*.jsonl | head -n 1); m="${m##*/}"; m="${m%.jsonl}"
  emit ANFS_HOST=mbp2 report.created r-1 to=file
  tail -n 1 "$EV/acmetech22/$m.jsonl" > "$T/x" && sed -i.bak '$d' "$EV/acmetech22/$m.jsonl" && cat "$T/x" >> "$EV/acmetech22/$m.bus.jsonl"
  run --separate-stderr ev ANFS_HOST=mini _ANFS_TABLE=tsv ls --all
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 3 ]
  [ "$(cut -f4 <<< "${lines[0]}")" = mini ] && [ "$(cut -f4 <<< "${lines[2]}")" = mbp2 ]
  [ "$(awk -F'\t' '{ print NF }' <<< "${lines[2]}")" = 5 ]
  # on a terminal's form: the header
  run --separate-stderr ev ANFS_HOST=mini _ANFS_TABLE=aligned ls --all
  [[ "${lines[0]}" =~ ^EVENT\ +SUBJECT\ +SPACE\ +HOST\ +BY ]]
  run --separate-stderr ev ANFS_HOST=mini _ANFS_TABLE=tsv ls --all --host=mbp2
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == *report.created* ]]
  # one host left after a filter: no HOST column
  [ "$(awk -F'\t' '{ print NF }' <<< "${lines[0]}")" = 4 ]
  # an event with no host is this host's
  printf '%s\n' "$(sed 's/,"host":"mini"//' "$EV/acmetech22/$m.jsonl" | head -n 1)" > "$EV/acmetech22/$m.jsonl"
  run --separate-stderr ev ANFS_HOST=mini _ANFS_TABLE=tsv ls --all --host=mini
  [ "${#lines[@]}" -eq 1 ]
}

@test "emit: severity is --severity's, else the verb's (failed, refused, denied: error; else info), after host; a bad one is refused" {
  cd "$SRC/spaces/tech"
  emit ANFS_HOST=mini package.failed core/x step=install
  [ "$(attr acmetech22 .severity)" = error ]
  grep -q '"host":"mini","severity":"error","anfsv":1,"data":' "$EV/acmetech22"/*.jsonl
  emit approval.refused r-1
  [ "$(attr acmetech22 .severity)" = error ]
  emit report.created r-1 to=file
  [ "$(attr acmetech22 .severity)" = info ]
  emit --severity warn lease.expired acme/tech
  [ "$(attr acmetech22 .severity)" = warn ]
  run --separate-stderr emit --severity fatal report.created r-2 to=file
  [ "$status" -eq 0 ] && [[ "$stderr" == *"severity 'fatal' is not one of debug info warn error"* ]]
  [ "$(attr acmetech22 .subject)" = acme/tech ]
  canonical "$(tail -n 1 "$EV/acmetech22"/*.jsonl)"
}

@test "anfs event ls: --domain, --severity (warn+ is warn and above; an event with none has its verb's), --source; their columns" {
  cd "$SRC/spaces/tech"
  emit report.created r-1 to=file
  emit package.failed core/x step=install
  emit --severity warn lease.expired acme/tech
  emit --severity debug report.noted r-1
  # written before the severity extension: no severity, a failed verb
  mkdir -p "$EV/machine"
  sed 's/"type":"io.anfs.source.updated"/"type":"io.anfs.tests.failed"/' "$SPEC_EX/valid/source-updated.jsonl" > "$EV/machine/2026-10.jsonl"
  run --separate-stderr ev _ANFS_TABLE=tsv ls --all --severity=warn+ --columns=domain,severity,subject
  [ "$status" -eq 0 ]
  [ "$output" = "tests	error	core
package	error	core/x
lease	warn	acme/tech" ]
  run --separate-stderr ev _ANFS_TABLE=tsv ls --all --severity=error --columns=domain
  [ "$output" = "tests
package" ]
  run --separate-stderr ev _ANFS_TABLE=tsv ls --all --severity=debug --columns=domain,severity
  [ "$output" = "report	debug" ]
  run --separate-stderr ev _ANFS_TABLE=tsv ls --all --domain=report --columns=event
  [ "${#lines[@]}" -eq 2 ]
  run --separate-stderr ev _ANFS_TABLE=tsv ls --all --source=/anfs/host --columns=domain,source
  [ "$output" = "tests	/anfs/host" ]
  run --separate-stderr ev ls --all --severity=bad+
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--severity takes debug, info, warn or error"* ]]
}
