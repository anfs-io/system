#!/usr/bin/env bats
# agm's headless sessions (lib/anfs/tools/agm/headless.sh: what was agm run, anfs-wro23 Q14 b) and dispatch
# (lib/anfs/tools/agm/dispatch.sh): session ls --headless, show and logs from fixture run directories as anfsd
# leaves them (run.json, event.json, out.log), published as anfsd's keys and kept by agm's watch
# (anfsd-state.bash); session rm and create --event as requests in agm's bucket (a fake bus); route
# ls and check through a stub anfsd; dispatch pause, resume and show on a real NATS.
# A temp HOME; PATH is the stubs, yq, bash and the system's, so no harness is ever found or run.
# Run: bats packages/agm/tests/headless.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

# a real NATS for the pause (anfs/nats's helper: the pinned binaries, never this machine's NATS)
load ../../nats/tests/real

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFS_ANFSD_BIN ANFS_ACTOR
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv STUB="$T/stub"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.config/anfs/tools/anfsd" "$STUB" "$T/bin" "$T/sys"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  mkdir -p "$HOME/.local/lib/anfs.d" && ln -s "$REPO/packages/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  ln -s "$REPO/distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$REPO/packages/agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -s "$REPO/packages/agm/home/.local/lib/anfs/tools/agm" "$HOME/.local/lib/anfs/tools/agm"
  ln -s "$REPO/packages/anfsd/home/.config/anfs/tools/anfsd/anfsd.env" "$HOME/.config/anfs/tools/anfsd/anfsd.env"
  printf '# Your anfs organisations\norganizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  # the anfsd anfs bus would run (ANFS_ANFSD_BIN): rules from $STUB/routes.json, match says its args,
  # render marks each line
  cat > "$T/anfsd" <<'STUB'
#!/bin/sh
case "$1" in
  routes) cat "$STUB/routes.json" ;;
  match) shift; echo "match: $*" ;;
  render) sed "s/^/[$2] /" ;;
  log) shift; echo "log: $*" >> "$STUB/anfsd.log"; f="$HOME/.local/state/anfs/tools/anfsd/runs/$1/out.log"
    case " $* " in *" --raw "*) cat "$f" ;; *) sed "s/^/[acme-agent] /" "$f" ;; esac ;;
  version) echo dev ;;
esac
STUB
  chmod +x "$T/anfsd"
  printf 'ANFS_ANFSD_BIN=%s\n' "$T/anfsd" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  ln -s "$(command -v yq)" "$T/sys/yq"
  ln -s "$(command -v bash)" "$T/sys/bash"
  ln -s "$(command -v perl)" "$T/sys/perl"
  export PATH="$T/bin:$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  RUNS="$HOME/.local/state/anfs/tools/anfsd/runs"
  ST="$HOME/.local/state/anfs/tools/anfsd"
  NOW=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
  OLD=$(date -u -v-3d +%Y-%m-%dT%H:%M:%S.000Z 2>/dev/null || date -u -d '3 days ago' +%Y-%m-%dT%H:%M:%S.000Z)
}

# anfsd's state on the bus as agm's watch keeps it (published), and a fake bus for agm's requests
load anfsd-state

teardown() {
  [[ -z "${GROUP:-}" ]] || kill -KILL -- "-$GROUP" 2>/dev/null || true
  nats_real_down
}

# agm's headless sessions (what was agm run) and dispatch: ag ls is agm session ls --headless (show,
# logs and rm are session's too); status, pause and resume are dispatch's, routes and match route's (show,
# pause, resume; route ls, check); redispatch is session create --event
ag() {
  local -a pre=()
  while [[ "${1:-}" == --* ]]; do pre+=("$1"); shift; done
  local c="$1"; shift
  case "$c" in
    ls) set -- session list --headless "$@" ;;
    show|logs) set -- session "$c" "$@" ;;
    stop) set -- session remove "$@" ;;
    status) set -- dispatch show "$@" ;;
    pause|resume) set -- dispatch "$c" "$@" ;;
    routes) set -- route list "$@" ;;
    match) set -- route check "$@" ;;
    redispatch) local e="$1"; shift; if [[ -n "${1:-}" && "$1" != -* ]]; then set -- session create --event "$e" --route "$@"; else set -- session create --event "$e" "$@"; fi ;;
    *) set -- "$c" "$@" ;;
  esac
  set -- "${pre[@]}" "$@"
  published
  run --separate-stderr "$HOME/.local/bin/agm" "$@" </dev/null
}

# A run directory: <id> <state> [reason] [submitted] [ended] [pid] [pgid] [ps start]
fixture() {
  local id="$1" state="$2" reason="${3:-}" sub="${4:-$NOW}" ended="${5:-}" pid="${6:-0}" pgid="${7:-0}" pss="${8:-}"
  mkdir -p "$RUNS/$id"
  cat > "$RUNS/$id/run.json" <<JSON
{"id":"$id","route":"fix-core-report","space":"anfs-dev","space_id":"abcde23456","space_dir":"/s",
 "event":"01a169de-e9bb-7000-8000-000000000001","event_type":"report.created","subject":"r-1","actor":"shell:t",
 "harness":"acme-agent","model":"opus",
 "job":"fix-r-1","repos":["core"],"cwd":"/w/fix-r-1","concurrency":1,"timeout":"2h0m0s","retries":0,"attempt":1,
 "argv":["acme-agent","-p","--","Fix it.\n\n---\nfooter $(printf 'x%.0s' $(seq 200))"],
 "pid":$pid,"pgid":$pgid,"ps_start":"$pss","state":"$state","reason":"$reason","submitted":"$sub","ended":"$ended",
 "summary":"$( [[ "$state" == completed ]] && echo "Fixed it." )"${EXTRA:+,$EXTRA}}
JSON
  printf '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-000000000001","type":"io.anfs.report.created"}\n' > "$RUNS/$id/event.json"
}

ID1=01a16a00-0000-7000-8000-00000000aaa1
ID2=01a16a00-0000-7000-8000-00000000bbb2
ID3=01a16a00-0000-7000-8000-00000000ccc3
ID4=01a16a00-0000-7000-8000-00000000ddd4

@test "session ls --headless: those not ended and the last day's; --all every one; --space and a pattern (the list flags); --json" {
  fixture "$ID1" working
  fixture "$ID2" failed timeout "$NOW" "$NOW"
  fixture "$ID3" completed "" "$OLD" "$OLD"
  ag ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "0000aaa1	anfs-dev	acme-agent	headless	no	working	"[0-9]s ]] || { echo "$output"; false; }
  [[ "${lines[1]}" == "0000bbb2	anfs-dev	acme-agent	headless	no	failed (timeout)	"* ]]
  ag ls --all
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[2]}" == "0000ccc3	"*"	completed	3d" ]]
  ag ls --space='lgat,lgat/*'
  [ -z "$output" ]
  ag ls --space=anfs-dev --all
  [ "${#lines[@]}" -eq 3 ]
  ag ls '*bbb2'
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == "0000bbb2	"* ]]
  _ANFS_TABLE= ag --json ls
  run yq -p json -o json -I0 '.[1] | [.session, .status, .name, .state, .reason, .route, .job]' <<< "$output"
  [ "$output" = "[\"0000bbb2\",\"failed (timeout)\",\"$ID2\",\"failed\",\"timeout\",\"fix-core-report\",\"fix-r-1\"]" ]
  # no runs at all
  rm -rf "$RUNS"
  ag ls
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "ls, show: SPENT is the run's cost_usd (~ estimated, <0.01 under a cent, - none); show's spent (anfs-f03d)" {
  EXTRA='"cost_usd":0.093' fixture "$ID1" completed "" "$NOW" "$NOW"
  EXTRA='"cost_usd":0.25,"cost_estimated":true' fixture "$ID2" failed exit "$NOW" "$NOW"
  EXTRA='"cost_usd":0.001' fixture "$ID3" completed "" "$NOW" "$NOW"
  fixture "$ID4" working
  ag ls --columns=session,spent
  [ "$status" -eq 0 ]
  [ "$output" = $'0000aaa1\t0.09\n0000bbb2\t~0.25\n0000ccc3\t<0.01\n0000ddd4\t-' ] || { echo "$output"; false; }
  _ANFS_TABLE= ag --json ls
  run yq -p json -o json -I0 '[.[] | [.spent, .spent_usd]]' <<< "$output"
  [ "$output" = '[["0.09","0.093"],["~0.25","0.25"],["<0.01","0.001"],["-",""]]' ] || [ "$output" = '[["0.09","0.093"],["~0.25","0.25"],["<0.01","0.001"],["-",null]]' ]
  ag show 0000aaa1
  [[ "$output" == *$'\nSpent: 0.093 USD\n'* ]]
  ag show 0000bbb2
  [[ "$output" == *$'\nSpent: 0.25 USD (estimated: its whole allowance)\n'* ]]
  ag show 0000ddd4
  [[ "$output" != *Spent* ]]
}

@test "show: by the id or its last 8; the record, the command (the prompt cut), the event" {
  fixture "$ID3" completed "" "$NOW" "$NOW"
  ag show 0000ccc3
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "${lines[0]}" = "Session: 0000ccc3" ]
  [ "${lines[1]}" = "Name: $ID3" ]
  [[ "$output" == *$'\nHost: headless\n'* ]]
  [[ "$output" == *$'\nStatus: completed\n'* ]]
  [[ "$output" == *$'\nRoute: fix-core-report (in anfs-dev, abcde23456)\n'* ]]
  [[ "$output" == *$'\nHarness: acme-agent\nModel: opus\n'* ]]
  [[ "$output" == *$'\nJob: fix-r-1\n'* ]]
  [[ "$output" == *$'\nRepos:\n  - core\n'* ]]
  [[ "$output" == *$'\nSummary:\n  Fixed it.'* ]]
  [[ "$output" == *$'Command:\n  acme-agent\n  -p\n  --\n  Fix it.  --- footer xxx'*'...'* ]]
  [[ "$output" == *$'\nEvent record:\n  {'*'"type":"io.anfs.report.created"'* ]]
  ag show "$ID3"
  [ "$status" -eq 0 ]
  ag --json show 0000ccc3
  run yq -p json -r '.status + " " + .route + " " + .event' <<< "$output"
  [ "$output" = "completed fix-core-report report.created r-1 by shell:t" ]
  ag show 0000dddd
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no headless session 0000dddd"* ]]
  fixture 01a16a00-0000-7000-8000-10000000ccc3 working
  ag show 0000ccc3
  [ "$status" -eq 2 ]
  ag show 'x;rm'
  [ "$status" -eq 1 ]
}

@test "logs: anfsd log (its own command: the run's output rendered); --json is --raw; none yet (anfs-1e99h Q7)" {
  fixture "$ID1" working
  ag logs 0000aaa1
  [ "$status" -eq 0 ]
  [[ "$output" == "no output yet (working)" ]]
  printf '{"type":"result"}\nplain\n' > "$RUNS/$ID1/out.log"
  ag logs 0000aaa1
  [ "${lines[0]}" = '[acme-agent] {"type":"result"}' ]
  [ "${lines[1]}" = "[acme-agent] plain" ]
  ag --json logs 0000aaa1
  [ "${lines[0]}" = '{"type":"result"}' ]
  [ "$(cat "$STUB/anfsd.log")" = "log: $ID1"$'\n'"log: $ID1 --raw" ]
  ag logs -f 0000aaa1
  [ "$(tail -n 1 "$STUB/anfsd.log")" = "log: $ID1 --follow" ]
}

# anfsd answering agm's session.remove requests (as its requests loop does: the same key in its
# bucket, which agm's watch keeps): <said>. Runs in the background until the test ends
answers() {
  SAID="$1" KV="$KV" C="$HOME/.local/state/anfs/tools/agm/anfsd" bash -c '
    for i in $(seq 1 200); do
      for f in "$KV"/agm/session.remove.testhost.*; do
        [[ -f "$f" ]] || continue
        id="${f##*.}"
        printf "{\"at\":\"now\",\"said\":[\"%s\"]}\n" "$SAID" > "$C/session.remove.$id"
        exit 0
      done
      sleep 0.05
    done' &
}

@test "stop: a request in agm's bucket (session.remove.<host>.<id>: by, at), anfsd's answer said; no answer: said; the jobs' notes go (anfs-1e99h Q7)" {
  kv_fake
  fixture "$ID1" working "" "$NOW" "" 4242 4242
  ag stop 0000aaa1
  [ "$status" -eq 77 ]
  [ ! -e "$KV/agm/session.remove.testhost.$ID1" ]
  [[ "$output" == *"0000aaa1"*"remove"*"plan"*"asks anfsd to stop it: TERM to its group 4242, KILL after 30s (its job stays)"* ]] || { echo "$output"; false; }
  # its notes in the jobs it edited in (presence.sh: <harness>:<last 8>), and another session's
  local P="$HOME/.local/state/anfs/tools/agm/presence"
  mkdir -p "$P/fix-r-1" "$P/other"
  printf 'acme-agent:0000aaa1\t%s\t/w\n' "$EPOCHSECONDS" > "$P/fix-r-1/acme-agent_0000aaa1"
  printf 'acme-agent:0000aaa1\t%s\t/w\n' "$EPOCHSECONDS" > "$P/other/acme-agent_0000aaa1"
  printf 'acme-agent:0000bbb2\t%s\t/w\n' "$EPOCHSECONDS" > "$P/fix-r-1/acme-agent_0000bbb2"
  answers "stopping: SIGTERM, SIGKILL after 30s (its job stays)"
  ANFS_ACTOR=shell:person ag stop 0000aaa1 -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"0000aaa1"*"remove"*"done"*"stopping: SIGTERM, SIGKILL after 30s (its job stays)"* ]] || { echo "$output"; false; }
  [ ! -e "$P/fix-r-1/acme-agent_0000aaa1" ] && [ ! -e "$P/other" ] && [ -f "$P/fix-r-1/acme-agent_0000bbb2" ]
  [ "$(yq -p json -oy -r '.by' "$KV/agm/session.remove.testhost.$ID1")" = shell:person ]
  # anfsd down, no answer: asked, it acts at its start
  rm -f "$KV"/agm/session.remove.* "$HOME/.local/state/anfs/tools/agm/anfsd"/session.remove.*
  _AGM_STOP_WAIT=1 ag stop 0000aaa1 -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"0000aaa1"*"done"*"asked anfsd: it is not running, it stops it at its start"* ]] || { echo "$output"; false; }
  [ -f "$KV/agm/session.remove.testhost.$ID1" ]
}

@test "stop --all: those not ended asked, a queued one before it starts; ended ones are left; the bus away is 69" {
  kv_fake
  fixture "$ID1" working "" "$NOW" "" 4242 4242
  fixture "$ID2" submitted
  fixture "$ID3" completed "" "$NOW" "$NOW"
  _AGM_STOP_WAIT=0 ag stop --all -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"0000aaa1"*"done"* ]] || { echo "$output"; false; }
  [[ "$output" == *"0000bbb2"*"done"* ]]
  [[ "$output" != *0000ccc3* ]]
  [ -f "$KV/agm/session.remove.testhost.$ID1" ] && [ -f "$KV/agm/session.remove.testhost.$ID2" ]
  [ ! -e "$KV/agm/session.remove.testhost.$ID3" ]
  ag stop
  [ "$status" -eq 64 ]
  # the bus away: nothing asked, 69
  rm "$HOME/.local/state/anfs/tools/nats/port"
  ag stop 0000aaa1 -y
  [ "$status" -eq 69 ] && [[ "$stderr" == *"the request is not on the bus"* ]] || { echo "$status $stderr"; false; }
}

@test "route ls: anfsd routes --json as ROUTE STATUS SPACE ON HARNESS TOOLS (no AS: roles are retired); --space; --json keeps the reason" {
  cat > "$STUB/routes.json" <<'JSON'
[{"route":"fix-core-report","status":"disabled","space":"anfs-dev","space_id":"abcde23456","on":"report.created package=core/* to=file","harness":"acme-agent","job":"fix-{{subject}}","enabled":false,"reason":"","warnings":[],"file":"/s/space.yml"},
 {"route":"bad","status":"invalid","space":"lgat/web","space_id":"zzzzz23456","on":"","harness":"","job":"","enabled":true,"reason":"on: is required","warnings":[],"file":"/l/space.yml"}]
JSON
  ag routes
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "fix-core-report	disabled	anfs-dev	report.created package=core/* to=file	acme-agent	-" ]
  [ "${lines[1]}" = "bad	invalid	lgat/web	-	-	-" ]
  ag routes --space='lgat/*'
  [ "${#lines[@]}" -eq 1 ]
  _ANFS_TABLE= ag --json routes --space=anfs-dev
  run yq -p json -o json -I0 '.' <<< "$output"
  [ "$output" = '[{"route":"fix-core-report","status":"disabled","space":"anfs-dev","on":"report.created package=core/* to=file","harness":"acme-agent","tools":null,"reason":null,"job":"fix-{{subject}}","space_id":"abcde23456","tools_from":null}]' ]
  _ANFS_TABLE= ag --json routes --space=lgat/web
  [[ "$output" == *'"reason":"on: is required"'* && "$output" != *'"as":'* ]]
}

@test "route apply: each installed space's coordinator and agm.routes onto the bus as routes.<host>.<id>; kept when unchanged, removed when gone; -n writes nothing; 69 without the bus (anfs-1e99h Q5)" {
  # wsm ls --json's rows: a space with routes, one with neither (null), one invalid (none), one gone later
  cat > "$T/bin/wsm" <<'SH'
#!/bin/sh
cat "$STUB/wsm.json"
SH
  chmod +x "$T/bin/wsm"
  cat > "$STUB/wsm.json" <<'JSON'
[{"space":"anfs-dev","status":"ok","dir":"/s","id":"abcde23456","sections":{"agm":{"coordinator":{"harness":"acme-agent"},"routes":[{"name":"fix","on":"report.created","wake":"coordinator"}],"hooks":{"start":"off"}},"anfsd":{"routes":[{"on":"run.failed","notify":"person"}]}}},
 {"space":"plain","status":"ok","dir":"/p","id":"bbbbb23456","sections":{}},
 {"space":"broken","status":"invalid","dir":"/b","id":"ccccc23456","sections":{}}]
JSON
  # without the bus installed here: 69, nothing asked
  ag route apply
  [ "$status" -eq 69 ] || { echo "$output $stderr"; false; }
  _ANFS_TABLE= ag --json installation validate
  [[ "$output" == *'"thing":"projection","rule":"routes","status":"skip","detail":"the bus cannot be asked: NATS is not set up here'* ]] || { echo "$output"; false; }
  nats_real_up
  export ANFS_HOST=hosta
  ag route apply -n
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [[ "$output" == *"anfs-dev"*create*plan*"routes.hosta.abcde23456"* && "$output" == *"plain"*create*plan* && "$output" != *broken* ]] || { echo "$output"; false; }
  run nats_real_as reader kv ls agm
  [[ "$output" != *routes.* ]] || { echo "$output"; false; }
  ag route apply
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(nats_real_as reader kv get agm routes.hosta.abcde23456 --raw | yq -p json -o json -I0 '[.space, .id, .host, .agm]')" = \
    '["anfs-dev","abcde23456","hosta",{"coordinator":{"harness":"acme-agent"},"routes":[{"name":"fix","on":"report.created","wake":"coordinator"}]}]' ]
  [ "$(nats_real_as reader kv get agm routes.hosta.bbbbb23456 --raw | yq -p json -o json -I0 '.agm')" = null ]
  run nats_real_as reader kv get agm routes.hosta.ccccc23456 --raw
  [ "$status" -ne 0 ]
  # again: kept, nothing written (the revision stays)
  local rev
  rev=$(nats_real_as reader kv get agm routes.hosta.abcde23456 | grep -o 'revision: [0-9]*')
  ag route apply
  [ "$status" -eq 0 ] && [[ "$output" == *"anfs-dev"*keep* ]] || { echo "$output"; false; }
  [ -n "$rev" ] && [ "$(nats_real_as reader kv get agm routes.hosta.abcde23456 | grep -o 'revision: [0-9]*')" = "$rev" ]
  # a space changed and one gone: published and removed; another host's key is left alone
  nats_real_as agm kv put agm routes.hostb.zzzzz23456 '{"id":"zzzzz23456"}' >/dev/null
  # installation validate compares the projection with the files (anfs-1e99h Q13): in step, then not
  _ANFS_TABLE= ag --json installation validate
  [[ "$output" == *'"thing":"anfs-dev","rule":"projection","status":"ok"'* ]] || { echo "$output"; false; }
  yq -i -p json -o json 'del(.[1]) | .[0].sections.agm.routes[0].name = "fix-it"' "$STUB/wsm.json"
  _ANFS_TABLE= ag --json installation validate
  [ "$status" -eq 1 ] && [[ "$output" == *'"thing":"anfs-dev","rule":"projection","status":"fail"'*"is not as its space.yml says"* &&
    "$output" == *'"thing":"bbbbb23456","rule":"projection","status":"warn"'* ]] || { echo "$output"; false; }
  ag route apply
  [ "$status" -eq 0 ] && [[ "$output" == *"anfs-dev"*update*done* && "$output" == *"bbbbb23456"*remove*done* ]] || { echo "$output"; false; }
  [ "$(nats_real_as reader kv get agm routes.hosta.abcde23456 --raw | yq -p json -oy -r '.agm.routes[0].name')" = fix-it ]
  run nats_real_as reader kv get agm routes.hosta.bbbbb23456 --raw
  [ "$status" -ne 0 ]
  nats_real_as reader kv get agm routes.hostb.zzzzz23456 --raw >/dev/null
  # __routes (wsm's callback): quiet, 0 even when the bus is away
  run --separate-stderr "$HOME/.local/bin/agm" __routes space.installed anfs-dev </dev/null
  [ "$status" -eq 0 ] && [ -z "$output" ]
  nats_real_down
  ag route apply
  [ "$status" -eq 69 ] && [[ "$stderr" == *"the bus cannot be asked"* ]] || { echo "$stderr"; false; }
  run --separate-stderr "$HOME/.local/bin/agm" __routes space.removed x </dev/null
  [ "$status" -eq 0 ]
}

@test "route check: anfsd match with the line as given (--json passed on), a read; agm dispatch -n is gone; no anfsd is 69" {
  ag match --type report.created --space anfs-dev --data to=file
  [ "$status" -eq 0 ]
  [ "$output" = "match: --type report.created --space anfs-dev --data to=file" ]
  ag --json match --event -
  [ "$output" = "match: --json --event -" ]
  [[ "$("$HOME/.local/bin/agm" __grant route check --type x.y | tr '\0' ' ')" == "read "* ]]
  run --separate-stderr "$HOME/.local/bin/agm" dispatch -n --type x.y </dev/null
  [ "$status" -eq 64 ]
  run --separate-stderr "$HOME/.local/bin/agm" dispatch route list </dev/null
  [ "$status" -eq 64 ]
  printf 'ANFS_ANFSD_BIN=%s\n' "$T/none" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  ag match --type x.y
  [ "$status" -eq 69 ]
}

@test "anfs agent is gone: its commands are agm's (no anfs-agent, no compat)" {
  fixture "$ID1" working
  [ ! -e "$REPO/packages/anfsd/home/.local/bin/anfs-agent" ]
  run --separate-stderr "$HOME/.local/bin/anfs" agent ls </dev/null
  [ "$status" -ne 0 ]
  ag ls
  [ "$status" -eq 0 ]
  [[ "$output" == "0000aaa1	"*"	working	"* ]]
  # nor agm run: a headless session is a session's (anfs-wro23 Q14 b)
  run --separate-stderr "$HOME/.local/bin/agm" run ls </dev/null
  [ "$status" -eq 64 ]
}

@test "ls: a held one is held:rate or held:queue; what no headless session took is a message (unhandled), agm unhandled gone" {
  EXTRA='"held":"rate","held_since":"'"$NOW"'"' fixture "$ID1" submitted
  EXTRA='"held":"queue"' fixture "$ID2" submitted
  # event e1: rejected for its queue only (unhandled); e2: rejected for the rate, then redispatched (handled);
  # e3: rejected stale (handled: final)
  EXTRA='"event":"01a169de-e9bb-7000-8000-0000000000e1","subject":"r-e1"' fixture "$ID3" rejected queue "$NOW" "$NOW"
  EXTRA='"event":"01a169de-e9bb-7000-8000-0000000000e2","subject":"r-e2"' fixture "$ID4" rejected rate "$NOW" "$NOW"
  EXTRA='"event":"01a169de-e9bb-7000-8000-0000000000e2","subject":"r-e2","redispatch_by":"shell:t"' fixture 01a16a00-0000-7000-8000-00000000eee5 completed "" "$NOW" "$NOW"
  EXTRA='"event":"01a169de-e9bb-7000-8000-0000000000e3","subject":"r-e3"' fixture 01a16a00-0000-7000-8000-00000000fff6 rejected stale "$NOW" "$NOW"
  ag ls
  [[ "${lines[0]}" == "0000aaa1	"*"	held:rate	"* ]]
  [[ "${lines[1]}" == "0000bbb2	"*"	held:queue	"* ]]
  [[ "${lines[2]}" == "0000ccc3	"*"	rejected (queue)	"* ]]
  ag unhandled
  [ "$status" -eq 64 ]
  ag message ls --to person --kind=unhandled
  [ "$status" -eq 0 ]
  [[ "$output" == *"0000ccc3	unhandled	"* ]] || { echo "$output"; false; }
  [[ "$output" != *"0000ddd4"* && "$output" != *"0000eee5"* ]]
}

@test "show: held since, redispatched by, its events ingested and refused, and the bytes of its spool not ingested" {
  EXTRA='"held":"queue","held_since":"'"$NOW"'","redispatch_by":"shell:person","events_ingested":3,"events_refused":1' fixture "$ID1" submitted
  mkdir -p "$RUNS/$ID1/events/abcde23456" "$RUNS/$ID1/events/machine"
  printf '%s\n' '{"a":1}' '{"b":2}' > "$RUNS/$ID1/events/abcde23456/2026-10.jsonl"
  printf '%s\n' '{"c":3}' > "$RUNS/$ID1/events/machine/2026-10.jsonl"
  printf '{"abcde23456/2026-10.jsonl":8,"machine/2026-10.jsonl":8,"#ingested":3}\n' > "$RUNS/$ID1/cursors.json"
  ag show 0000aaa1
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nHeld: queue (since '"$NOW)"* ]]
  [[ "$output" == *$'\nRedispatch: by shell:person\n'* ]]
  [[ "$output" == *$'\nEvents: 3 ingested, 1 refused, 8 bytes not ingested\n'* ]]
  printf '{"abcde23456/2026-10.jsonl":16,"machine/2026-10.jsonl":8}\n' > "$RUNS/$ID1/cursors.json"
  ag show 0000aaa1
  [[ "$output" == *$'\nEvents: 3 ingested, 1 refused\n'* ]]
}

@test "route ls: a space whose dispatcher is none shows off" {
  printf '%s\n' '[{"route":"r","status":"off","space":"lgat","on":"report.created","harness":"acme-agent","reason":"dispatcher: none","job":"","space_id":"lgatlgat22","overflow":"delay","hold":20}]' > "$STUB/routes.json"
  ag routes
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "r	off	lgat	report.created	acme-agent	-" ] || { echo "$output"; false; }
}

@test "route ls: TOOLS, each route's tool set: the route's or the coordinator's as declared, (default) after the read-only set (anfs-f03d)" {
  cat > "$STUB/routes.json" <<'JSON'
[{"route":"fix","status":"ok","space":"anfs-dev","space_id":"abcde23456","on":"report.created","harness":"acme-agent","job":"fix-{{subject}}","reason":"","tools":["Read","Edit","Bash(agm job run:*)"],"tools_from":"coordinator","disallowed_tools":[]},
 {"route":"look","status":"ok","space":"anfs-dev","space_id":"abcde23456","on":"x.y","harness":"acme-agent","job":"","reason":"","tools":["Read","Grep","Glob"],"tools_from":"default","disallowed_tools":[]},
 {"route":"oc","status":"unavailable","space":"anfs-dev","space_id":"abcde23456","on":"x.y","harness":"widget-agent","job":"","reason":"tools: widget-agent cannot be held to a tool set","tools":["Read","Grep","Glob"],"tools_from":"default","disallowed_tools":[]}]
JSON
  ag routes
  [ "$status" -eq 0 ]
  [ "$(cut -f1,6 <<< "$output")" = $'fix\tRead Edit Bash(agm job run:*)\nlook\tRead Grep Glob (default)\noc\tRead Grep Glob (default)' ]
  _ANFS_TABLE= ag --json routes
  run yq -p json -r '.[0].tools_from + " " + .[2].reason' <<< "$output"
  [ "$output" = "coordinator tools: widget-agent cannot be held to a tool set" ]
}

# a log of two months with the event in the second, in one of two scopes
redispatch_log() {
  EV="$HOME/.local/state/anfs/events"
  mkdir -p "$EV/abcde23456" "$EV/machine"
  # 01a0a402-8258 is 2026-09-15; 01a169de-e9bb is 2026-10-23
  printf '%s\n' '{"specversion":"1.0","id":"01a0a402-8258-7000-8000-000000000001","source":"/anfs/spaces/abcde23456","type":"io.anfs.report.created","subject":"r-old","time":"2026-09-01T00:00:00.000Z","actor":"shell:t","anfsv":1,"data":{}}' > "$EV/abcde23456/2026-09.jsonl"
  printf '%s\n' '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-000000000002","source":"/anfs/host","type":"io.anfs.source.pulled","subject":"core","time":"2026-10-23T17:46:18.939Z","actor":"shell:t","anfsv":1,"data":{}}' > "$EV/machine/2026-10.jsonl"
  printf '%s\n' '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-000000000003","source":"/anfs/spaces/abcde23456","type":"io.anfs.report.created","subject":"r-9","time":"2026-10-23T17:46:18.939Z","actor":"shell:t","anfsv":1,"data":{"to":"file"}}' > "$EV/abcde23456/2026-10.jsonl"
}

@test "redispatch: the line found by its id, what the rules would do, a request in agm's bucket (session.create.<host>.<uuid7>); anfsd running said (anfs-1e99h Q7)" {
  redispatch_log
  kv_fake
  # anfsd running (its anfsd key, as the watch keeps it)
  sleep 300 </dev/null >/dev/null 2>&1 & local pid=$!
  mkdir -p "$ST" && echo "$pid" > "$ST/anfsd.pid"
  ANFS_ACTOR=shell:person ag redispatch 01a169de-e9bb-7000-8000-000000000003 fix-core-report -y --again
  [ "$status" -eq 0 ]
  [[ "$output" == *"match: --event -"* ]]
  [[ "$stderr$output" == *"asked anfsd (pid $pid)"* ]]
  local req
  req=$(ls "$KV"/agm/session.create.testhost.*)
  [ "$(yq -p json -r '.route + " " + .by + " " + (.again | tostring)' "$req")" = "fix-core-report shell:person true" ]
  [ "$(yq -p json -r '.event' "$req")" = "$(cat "$EV/abcde23456/2026-10.jsonl")" ]
  [[ "$(basename "$req")" =~ ^session\.create\.testhost\.[0-9a-f]{8}-[0-9a-f]{4}-7 ]]
  [ "$(yq -p json -r 'has("note")' "$req")" = false ]
  # --note: in the request, for anfsd to append to the prompt
  rm "$req"
  ANFS_ACTOR=shell:person ag redispatch 01a169de-e9bb-7000-8000-000000000003 fix-core-report -y --again --note $'keep the flag;\nadd a test'
  [ "$status" -eq 0 ]
  req=$(ls "$KV"/agm/session.create.testhost.*)
  [ "$(yq -p json -r '.note' "$req")" = $'keep the flag;\nadd a test' ]
  kill "$pid" 2>/dev/null || true
}

@test "redispatch: asks without -y; no anfsd waits on the bus for its start; an id not in the log, a bad id, a bad rule" {
  redispatch_log
  kv_fake
  ag redispatch 01a0a402-8258-7000-8000-000000000001
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"pass -y to confirm without a terminal"* ]]
  [ ! -d "$KV/agm" ] || [ -z "$(ls "$KV/agm")" ]
  ag redispatch 01a0a402-8258-7000-8000-000000000001 -y
  [ "$status" -eq 0 ]
  [[ "$stderr$output" == *"anfsd is not running: the request waits on the bus for its start (session.create.testhost."* ]]
  [ "$(yq -p json -r '.event' "$KV"/agm/session.create.testhost.*)" = "$(cat "$EV/abcde23456/2026-09.jsonl")" ]
  ag redispatch 01a169de-e9bb-7000-8000-00000000dead -y
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no event 01a169de-e9bb-7000-8000-00000000dead in the log"* ]]
  ag redispatch not-an-id -y
  [ "$status" -eq 64 ]
  ag redispatch 01a169de-e9bb-7000-8000-000000000003 'Bad;rule' -y
  [ "$status" -eq 64 ]
}

@test "landing (04): ls shows the step; show the land: steps and the approvals; stop on a waiting run is the marker and SIGUSR1" {
  EXTRA='"step":"merge","land":["merge","install"],"verify":["agm","job","run","fix-r-1","core","--","packages/core/tests/all"],"approvals":["01a16b00-0000-7000-8000-0000000a0001"],"landed":[]' \
    fixture "$ID1" auth-required
  EXTRA='"step":"verify"' fixture "$ID2" working
  ag ls
  [[ "${lines[0]}" == "0000aaa1	"*"	auth-required (merge)	"* ]]
  [[ "${lines[1]}" == "0000bbb2	"*"	working (verify)	"* ]]
  ag show 0000aaa1
  [ -z "$stderr" ]  # yq 4.48+ warns on -p json of a .json file with no -o (r-20261024-3)
  [[ "$output" == *$'\nLand: merge, install (verify: agm job run fix-r-1 core -- packages/core/tests/all; now: merge)\n'* ]]
  [[ "$output" == *$'\nApprovals:\n  - 01a16b00-0000-7000-8000-0000000a0001  (agm message show 000a0001)'* ]]
  # stop on a waiting run: anfsd cancels it, its approval expires
  kv_fake
  _AGM_STOP_WAIT=0 ANFS_ACTOR=shell:person ag stop 0000aaa1 -y -n
  [[ "$output" == *"0000aaa1"*"plan"*"asks anfsd to cancel it: its approval expires (agm message ls)"* ]] || { echo "$output"; false; }
  answers "canceled: its approval expires (agm message ls); a step being performed finishes first"
  ANFS_ACTOR=shell:person ag stop 0000aaa1 -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"canceled: its approval expires (agm message ls)"* ]]
  [ -f "$KV/agm/session.remove.testhost.$ID1" ]
}

@test "redispatch: refused with ANFS_RUN set (a run never asks for runs), nothing written" {
  redispatch_log
  ANFS_RUN=01a16a00-0000-7000-8000-00000000ffff ag redispatch 01a169de-e9bb-7000-8000-000000000003 -y
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"refused: ANFS_RUN is set"*"it cannot ask for another"* ]]
  [ ! -e "$T/kv/agm" ]
}

@test "pause, status, resume: the bus's dispatch.pause in agm's bucket; none is paused (fail closed); the newest holds, anfsd's breaker's too; no file (anfs-1e99h)" {
  nats_real_up
  # no pause key anywhere: anfsd starts nothing until agm resume
  ag status
  [ "$status" -eq 0 ] && [[ "$output" == *"Status: paused"*"Reason: no dispatch.pause on the bus: anfsd starts no headless session until agm dispatch resume"* ]] || { echo "$output"; false; }
  ANFS_ACTOR=shell:t ag resume
  [ "$status" -eq 0 ] && [[ "$stderr$output" == *resumed* ]]
  [ "$(nats_real_as reader kv get agm dispatch.pause --raw | yq -p json -oy -r '[.paused, .by, (.reason // "-")] | join("|")')" = "false|shell:t|-" ]
  ag status
  [ "$status" -eq 0 ] && [[ "$stderr$output" == *"not paused"* ]]
  ag resume
  [[ "$stderr$output" == *"not paused"* ]]
  ANFS_ACTOR=shell:t ag pause --reason "the spend looks wrong"
  [ "$status" -eq 0 ]
  run nats_real_as reader kv get agm dispatch.pause --raw
  [[ "$(yq -p json -oy -r '[.paused, .by, .reason] | join("|")' <<< "$output")" == "true|shell:t|the spend looks wrong" ]]
  [[ "$(yq -p json -oy -r '.since' <<< "$output")" =~ ^20[0-9-]+T[0-9:]+Z$ ]]
  ag pause
  [ "$status" -eq 0 ] && [[ "$stderr$output" == *"already paused: since"*"by shell:t: the spend looks wrong"* ]]
  ag status
  [ "$status" -eq 0 ] && [[ "$output" == *"Status: paused"*"By: shell:t"*"Reason: the spend looks wrong"* ]] || { echo "$output"; return 1; }
  ag status --json
  [ "$(yq -p json -oy -r '[.status, .paused, .by, .reason, .from] | join("|")' <<< "$output")" = "paused|true|shell:t|the spend looks wrong|agm" ] || { echo "$output"; return 1; }
  # resumed; then anfsd's breaker (anfsd's own bucket), a minute on: paused by it; resume is newer still
  ag resume
  local later
  later=$(date -u -v+1M +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '1 minute' +%Y-%m-%dT%H:%M:%SZ)
  nats_real_as anfsd kv add anfsd --history=1 >/dev/null
  nats_real_as anfsd kv put anfsd dispatch.pause "{\"paused\":true,\"since\":\"$later\",\"by\":\"anfsd\",\"reason\":\"breaker: 3 runs failed in a row\"}" >/dev/null
  ag status --json
  [ "$(yq -p json -oy -r '[.paused, .by, .from, .since] | join("|")' <<< "$output")" = "true|anfsd|anfsd|$later" ] || { echo "$output"; false; }
  ag resume
  [ "$status" -eq 0 ]
  ag status
  [[ "$stderr$output" == *"not paused"* ]] || { echo "$output"; false; }
  ag pause --reason $'two\nlines'
  [ "$status" -eq 64 ]
  # the bus away: paused as anfsd sees it (it cannot read it); nothing can be written
  nats_real_down
  ag status
  [ "$status" -eq 0 ] && [[ "$output" == *"Status: paused"*"anfsd starts no headless session while it cannot read it"* ]] || { echo "$output"; false; }
  ag pause
  [ "$status" -eq 69 ] && [[ "$stderr" == *"the bus cannot be asked"* ]]
  ag resume
  [ "$status" -eq 69 ]
  # no flag file, ever
  [ ! -e "$HOME/.local/state/anfs/tools/anfsd/paused" ]
  # without the bus here: 69, saying so
  rm "$HOME/.local/lib/anfs.d/nats"
  ag pause
  [ "$status" -eq 69 ] && [[ "$stderr" == *"the bus (anfs/nats) is not installed here"*"ppm install anfs/nats"* ]] || { echo "$stderr"; false; }
}

@test "without anfs/anfsd (no copy of its keys: the watch has not run, or no anfsd here): no state to read (no run) (anfs-1e99h Q7)" {
  fixture "$ID1" working
  ag ls
  [ "${#lines[@]}" -eq 1 ]
  rm -r "$RUNS"
  ag ls
  [ "$status" -eq 0 ] && [ -z "$output" ]
  ag show "${ID1: -8}"
  [ "$status" -eq 1 ] && [[ "$stderr" == *"no headless session ${ID1: -8}"* ]]
}

@test "agm names none of anfsd's files: its state from the bus (its keys as agm's watch keeps them), its requests keys in agm's bucket (anfs-1e99h Q7)" {
  run grep -nE 'ANFS_ANFSD_STATE_HOME|state/anfsd|run\.json|event\.json|state\.json|anfsd\.pid|/redispatch/|/paused|lib/anfsd|(^|[^a-z_])_anfsd_|(^|[^a-z_])anfsd_[a-z]' \
    "$REPO/packages/agm/home/.local/bin/agm" "$REPO/packages/agm/home/.local/lib/anfs/tools/agm/"*.sh
  [ "$status" -eq 1 ] && [ -z "$output" ] || { echo "$output"; false; }
}

# <file> exists (or, with !, is gone) within 10 s: a bounded poll
within() {
  local i neg=false
  [[ "$1" != "!" ]] || { neg=true; shift; }
  for i in $(seq 100); do
    if $neg; then [[ ! -e "$1" ]] && return 0; else [[ -e "$1" ]] && return 0; fi
    sleep 0.1
  done
  return 1
}

@test "__mirror: this host's keys of anfsd's bucket kept in agm's state as they change (the host's token out); a copy the bucket lacks goes; an answer takes agm's request away; TERM ends it, its CLI too (anfs-1e99h Q7)" {
  nats_real_up
  export ANFS_HOST=hosta
  local C="$HOME/.local/state/anfs/tools/agm/anfsd" U=01a2bb99-b8dd-7c09-9292-7bf3b3239988
  nats_real_as anfsd kv add anfsd --history=1 >/dev/null
  nats_real_as anfsd kv put anfsd summary.hosta '{"v":1,"total":1,"spaces":{}}' >/dev/null
  nats_real_as anfsd kv put anfsd "run.hosta.$ID1" '{"id":"'"$ID1"'","state":"working"}' >/dev/null
  nats_real_as anfsd kv put anfsd "run.hostb.$ID2" '{"id":"'"$ID2"'"}' >/dev/null
  mkdir -p "$C" && echo '{}' > "$C/run.$ID3"
  # its own process group, ended with the test
  perl -e 'setpgrp(0, 0); exec @ARGV' "$HOME/.local/bin/agm" __mirror </dev/null >/dev/null 2>"$T/mirror.err" &
  GROUP=$!
  within "$C/summary" || { cat "$T/mirror.err"; false; }
  within "$C/run.$ID1"
  [ "$(cat "$C/summary")" = '{"v":1,"total":1,"spaces":{}}' ]
  [ "$(yq -p json -oy -r '.state' "$C/run.$ID1")" = working ]
  [ ! -e "$C/run.$ID2" ] && [ ! -e "$C/run.$ID3" ]
  # a change, then a removal
  nats_real_as anfsd kv put anfsd "run.hosta.$ID1" '{"id":"'"$ID1"'","state":"completed"}' >/dev/null
  for i in $(seq 100); do [[ "$(yq -p json -oy -r '.state' "$C/run.$ID1")" == completed ]] && break; sleep 0.1; done
  [ "$(yq -p json -oy -r '.state' "$C/run.$ID1")" = completed ]
  nats_real_as anfsd kv del anfsd "run.hosta.$ID1" --force >/dev/null
  within ! "$C/run.$ID1"
  # agm's request, then anfsd's answer: kept, and agm's request removed
  nats_real_as agm kv add agm --history=1 >/dev/null
  nats_real_as agm kv put agm "session.create.hosta.$U" '{"event":"{}"}' >/dev/null
  nats_real_as anfsd kv put anfsd "session.create.hosta.$U" '{"at":"now","said":["started 1 run"],"runs":["'"$ID4"'"]}' >/dev/null
  within "$C/session.create.$U"
  for i in $(seq 100); do nats_real_as reader kv get agm "session.create.hosta.$U" >/dev/null 2>&1 || break; sleep 0.1; done
  run nats_real_as reader kv get agm "session.create.hosta.$U"
  [ "$status" -ne 0 ]
  # TERM (the service stopped) ends it and the nats CLI it runs: nothing of its group is left
  kill -TERM "$GROUP"
  for i in $(seq 100); do [[ -z "$(ps -o pid= -g "$GROUP" 2>/dev/null)" ]] && break; sleep 0.1; done
  [ -z "$(ps -o pid= -g "$GROUP" 2>/dev/null)" ] || { ps -o pid,command -g "$GROUP"; false; }
  GROUP=""
}

@test "in a job's sandbox: dispatch pause and resume, route apply, session create --event and a headless session remove refused in one line; -n and reads go on (anfs-1e99h Q11)" {
  kv_fake
  redispatch_log
  fixture "$ID1" working
  export ANFS_AGM_SANDBOX=sb-1 _ANFS_UNIT_USER_HOME="$HOME"
  local c
  for c in "pause" "resume" "route apply" "redispatch 01a169de-e9bb-7000-8000-000000000003 -y" "stop 0000aaa1 -y"; do
    ag $c
    [ "$status" -eq 1 ] || { echo "$c: $status $stderr"; false; }
    [[ "$stderr" == "anfs: agm "*" refused: this shell is in job sb-1's sandbox"* ]] || { echo "$c: $stderr"; false; }
  done
  [ ! -e "$KV/agm" ]
  ag stop 0000aaa1 -n
  [ "$status" -eq 0 ] && [[ "$output" == *"0000aaa1"*plan* ]]
  ag ls
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 1 ]
}
