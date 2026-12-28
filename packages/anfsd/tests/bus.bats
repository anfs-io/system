#!/usr/bin/env bats
# anfs bus (anfs/anfsd's anfs-bus): status from NATS's monitoring port (a stub curl serving fixture
# answers), the services (stub launchctl and systemctl) and anfsd's files (a fixture spool and
# cursors.json); start, stop, restart, reload and logs calling the right stub commands on both
# platforms; nats -- with the admin password in the environment only. A temp HOME, never a real
# service, never the network.
# Run: bats packages/anfsd/tests </dev/null

load ../../core/tests/not  # not <command>: core/tests/not.bash

unset ANFS_JOB ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFSD_BIN \
    ANFS_NATS_PORT ANFS_NATS_HTTP_PORT NATS_URL NATS_USER NATS_PASSWORD
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_TABLE=tsv STUB="$T/stub"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.config/anfs/tools/nats" "$HOME/.config/anfs/tools/anfsd" \
    "$STUB/http" "$STUB/launchd" "$T/bin"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  mkdir -p "$HOME/.local/lib/anfs.d" && ln -s "$REPO/packages/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  ln -s "$REPO/distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$REPO/packages/anfsd/home/.local/bin/anfs-bus" "$HOME/.local/bin/anfs-bus"
  # anfsd's library: the inbox row counts what waits through it
  ln -s "$REPO/packages/anfsd/home/.local/lib/anfsd" "$HOME/.local/lib/anfsd"
  # pcm installed (its podman row is shown): a stub; "no pcm" takes it away
  printf '#!/bin/sh\nexit 0\n' > "$HOME/.local/bin/pcm" && chmod +x "$HOME/.local/bin/pcm"
  ln -s "$REPO/packages/nats/home/.config/anfs/tools/nats/nats.env" "$HOME/.config/anfs/tools/nats/nats.env"
  ln -s "$REPO/packages/anfsd/home/.config/anfs/tools/anfsd/anfsd.env" "$HOME/.config/anfs/tools/anfsd/anfsd.env"
  printf '# Your anfs organisations\norganizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  # curl -fsS -m 2 http://127.0.0.1:<port>/<path>: $STUB/http/<path before ?>, else exit 7
  cat > "$T/bin/curl" <<'STUB'
#!/usr/bin/env bash
url="${@: -1}"
echo "$url" >> "$STUB/curl.log"
p="${url#http://127.0.0.1:*/}" p="${p%%\?*}"
[[ -f "$STUB/http/$p" ]] || exit 7
cat "$STUB/http/$p"
STUB
  # launchctl: print answers from $STUB/launchd/<label> (missing: not loaded, 113)
  cat > "$T/bin/launchctl" <<'STUB'
#!/usr/bin/env bash
echo "launchctl $*" >> "$STUB/svc.log"
if [[ "$1" == print ]]; then f="$STUB/launchd/${2##*/}"; [[ -f "$f" ]] || exit 113; cat "$f"; fi
exit 0
STUB
  cat > "$T/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
echo "systemctl $*" >> "$STUB/svc.log"
if [[ "$2" == show ]]; then f="$STUB/systemd/${@: -1}"; [[ -f "$f" ]] && cat "$f" || printf 'ActiveState=inactive\nMainPID=0\n'; fi
# a unit with an <unit>.after-stop state: stop takes it, restart gives the running one back
f="$STUB/systemd/${@: -1}"
if [[ "$2" == stop && -f "$f.after-stop" ]]; then cp "$f" "$f.running"; cp "$f.after-stop" "$f"; fi
if [[ "$2" == restart && -f "$f.running" ]]; then mv "$f.running" "$f"; fi
exit 0
STUB
  printf '#!/bin/sh\necho "journalctl $*"\n' > "$T/bin/journalctl"
  # the nats CLI kv.sh runs (anfs-1e99h Q5, Q6): kv ls agm answers $STUB/kv-agm (one projection of
  # this host's, testhost, by default), kv get wsm spaces.testhost $STUB/kv-wsm-spaces (wsm's list
  # of one space), no file is no bucket; never this machine's NATS
  export ANFS_HOST=testhost
  printf 'routes.testhost.abcde23456\nrouts.other\nroutes.hostb.zzzzz23456\n' > "$STUB/kv-agm"
  printf '{"host":"testhost","spaces":[{"space":"anfs-dev","id":"abcde23456"}]}\n' > "$STUB/kv-wsm-spaces"
  cat > "$T/bin/nats" <<'STUB'
#!/usr/bin/env bash
echo "nats $*" >> "$STUB/nats.log"
args=" $* "
if [[ "$args" == *" kv ls agm "* ]]; then
  [[ -f "$STUB/kv-agm" ]] || { echo "nats: error: unable to load bucket: nats: bucket not found" >&2; exit 1; }
  cat "$STUB/kv-agm"; exit 0
fi
if [[ "$args" == *" kv get wsm spaces.testhost "* ]]; then
  [[ -f "$STUB/kv-wsm-spaces" ]] || { echo "nats: error: nats: bucket not found" >&2; exit 1; }
  cat "$STUB/kv-wsm-spaces"; exit 0
fi
echo "nats: error: not stubbed: $*" >&2
exit 1
STUB
  # loginctl show-user: $STUB/linger (no); enable-linger refused, as is sudo -n: never this machine's
  printf '#!/bin/sh\ncase "$*" in *show-user*) cat "$STUB/linger" 2>/dev/null || echo no ;; *) echo "Access denied" >&2; exit 1 ;; esac\n' > "$T/bin/loginctl"
  printf '#!/bin/sh\necho "sudo: a password is required" >&2\nexit 1\n' > "$T/bin/sudo"
  chmod +x "$T/bin/"*
  # the stubs, yq and bash, and the system's: never a harness of the person's
  mkdir -p "$T/sys"
  ln -s "$(command -v yq)" "$T/sys/yq"
  ln -s "$(command -v bash)" "$T/sys/bash"
  export PATH="$T/bin:$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  NS="$HOME/.local/state/anfs/tools/nats"
  AS="$HOME/.local/state/anfs/tools/anfsd"
  EV="$HOME/.local/state/anfs/events"
}

bus() { run --separate-stderr "$HOME/.local/bin/anfs-bus" "$@" </dev/null; }

# NATS and anfsd installed: STATE, the users, the units (as their hooks leave them), a fake anfsd
installed() {
  local os="${1:-macos}"
  mkdir -p "$NS/users" "$AS" "$HOME/.local/share/anfs/tools/anfsd/v0.1.0" "$HOME/Library/LaunchAgents" "$HOME/.config/systemd/user"
  for u in anfsd admin reader; do printf '%s\n' "pw-$u" > "$NS/users/$u"; done
  echo 47222 > "$NS/port"
  fake_anfsd "$HOME/.local/share/anfs/tools/anfsd/v0.1.0/anfsd" v0.1.0
  chmod +x "$HOME/.local/share/anfs/tools/anfsd/v0.1.0/anfsd"
  ln -s "$HOME/.local/share/anfs/tools/anfsd/v0.1.0/anfsd" "$HOME/.local/bin/anfsd"
  if [[ "$os" == macos ]]; then
    touch "$HOME/Library/LaunchAgents/io.anfs.nats.plist" "$HOME/Library/LaunchAgents/io.anfs.anfsd.plist"
  else
    touch "$HOME/.config/systemd/user/anfs-nats.service" "$HOME/.config/systemd/user/anfsd.service"
  fi
}

# A fake anfsd: its version, and `routes --json` from $STUB/rules.json ([] when none; with
# $STUB/routes.err, that on stderr and exit 1)
fake_anfsd() {
  printf '#!/bin/sh\ncase "$1" in routes) if [ -f "$STUB/routes.err" ]; then cat "$STUB/routes.err" >&2; exit 1; fi; cat "$STUB/rules.json" 2>/dev/null || echo "[]" ;; *) echo %s ;; esac\n' "$2" > "$1"
  chmod +x "$1"
}

# NATS answering, with the stream ANFS and its consumers dispatch's and the recorder's (and other
# streams given as name:subjects)
nats_up() {
  echo '{"status":"ok"}' > "$STUB/http/healthz"
  echo '{"version":"2.15.1","port":47222}' > "$STUB/http/varz"
  local extra="" s
  for s in "$@"; do extra+=",{\"name\":\"${s%%:*}\",\"config\":{\"subjects\":[\"${s#*:}\"]},\"state\":{\"messages\":1,\"bytes\":10}}"; done
  cat > "$STUB/http/jsz" <<JSON
{"streams":1,"account_details":[{"name":"\$G","stream_detail":[{"name":"ANFS","config":{"subjects":["anfs.>"]},
 "state":{"messages":42,"bytes":5120,"first_ts":"2026-10-01T10:00:00.123456Z","last_ts":"2026-10-23T17:00:00Z"},
 "consumer_detail":[{"name":"anfsd-dispatch","num_pending":0,"num_ack_pending":0},{"name":"anfsd-recorder","num_pending":3,"num_ack_pending":1}]}$extra]}]}
JSON
}

# anfsd's notifier ok, 3 sent today
notify_ok() {
  printf '{"state":"ok","via":"terminal-notifier","since":"2026-10-24T09:00:00Z","day":"%s","sent":3}\n' "$(date +%F)" > "$AS/notify.json"
}

# launchd has <label> running as <pid>
running() { printf 'gui/501/%s = {\n\tstate = running\n\tpid = %s\n}\n' "$1" "$2" > "$STUB/launchd/$1"; }

# A spool and cursors: machine 3 lines (2 shipped), space 1 line (none)
spool() {
  mkdir -p "$EV/machine" "$EV/abcde23456"
  printf 'a\nbb\nccc\n' > "$EV/machine/2026-10.jsonl"
  printf 'dddd\n' > "$EV/abcde23456/2026-10.jsonl"
  printf '{"machine/2026-10.jsonl":5}\n' > "$AS/cursors.json"
}

@test "status: all ok, exit 0" {
  installed
  nats_up
  running io.anfs.nats 111
  sleep 30 & local p=$!
  running io.anfs.anfsd "$p"
  echo "$p" > "$AS/anfsd.pid"
  echo '{"state":"connected","since":"2026-10-23T18:00:00Z"}' > "$AS/podman.json"
  notify_ok
  ANFS_SERVICE_OS=macos bus status
  kill "$p"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[0]}" = "nats	ok	v2.15.1, 127.0.0.1:47222 (monitoring 47223); running 111" ]
  [ "${lines[1]}" = "jetstream	ok	stream ANFS: 42 messages, 5.0 KiB, first 2026-10-01T10:00:00Z, last 2026-10-23T17:00:00Z" ]
  [ "${lines[2]}" = "anfsd	ok	pid $p, v0.1.0 (release)" ]
  [ "${lines[3]}" = "shipper	ok	nothing to ship" ]
  [ "${lines[4]}" = "recorder	ok	consumer anfsd-recorder: 3 pending, 1 awaiting ack (direct publishes into <scope>/<YYYY-MM>.bus.jsonl)" ]
  [ "${lines[5]}" = "dispatch	ok	0 routes loaded, 0 disabled, 0 invalid; 0 working, 0 queued, 0 held; wsm's projection of 1 space; 1 space's routes on the bus (agm's projection)" ]
  [ "${lines[6]}" = "podman	ok	connected since 2026-10-23T18:00:00Z: container.* and pod.* into the machine scope" ]
  [ "${lines[7]}" = "notify	ok	terminal-notifier, 3 sent today" ]
  [ "${lines[8]}" = "inbox	ok	0 waiting" ]
  [ "${#lines[@]}" -eq 9 ]
  grep -q '^http://127.0.0.1:47223/jsz?streams=true&config=true&consumers=true$' "$STUB/curl.log"
}

@test "status: dispatch (the rules, the runs, held ones and off rules) and a row per harness the rules use" {
  installed
  nats_up
  cat > "$STUB/rules.json" <<'JSON'
[{"route":"a","status":"ok","space":"anfs-dev","harness":"acme-agent"},
 {"route":"b","status":"disabled","space":"anfs-dev","harness":"widget-agent"},
 {"route":"c","status":"partial","space":"anfs-dev","harness":"antigravity"},
 {"route":"d","status":"invalid","space":"anfs-dev","harness":"zz-agent","reason":"x"},
 {"route":"e","status":"off","space":"lgat","harness":"acme-agent","reason":"dispatcher: none"}]
JSON
  local n=0
  for s in working submitted submitted completed; do
    n=$(( n + 1 ))
    mkdir -p "$AS/runs/r-$n"
    printf '{"state":"%s"}\n' "$s" > "$AS/runs/r-$n/run.json"
  done
  mkdir -p "$AS/runs/r-held1" "$AS/runs/r-held2"
  printf '{"state":"submitted","held":"rate"}\n' > "$AS/runs/r-held1/run.json"
  printf '{"state":"submitted","held":"queue"}\n' > "$AS/runs/r-held2/run.json"
  printf '#!/bin/sh\necho "2.1.296 (Acme Agent)"\n' > "$T/bin/acme-agent"
  printf '#!/bin/sh\nsleep 600\n' > "$T/bin/agy"
  chmod +x "$T/bin/acme-agent" "$T/bin/agy"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[5]}" = "dispatch	fail	2 routes loaded, 1 disabled, 1 off (anfsd.dispatcher: none), 1 invalid (agm route list); 1 working, 2 queued, 2 held; wsm's projection of 1 space; 1 space's routes on the bus (agm's projection)" ]
  [ "${lines[6]}" = "harness acme-agent	ok	$T/bin/acme-agent, 2.1.296 (Acme Agent)" ]
  [ "${lines[7]}" = "harness widget-agent	fail	widget-agent is not on PATH (a rule uses it)" ]
  [ "${lines[8]}" = "harness antigravity	ok	$T/bin/agy, version not asked: agy --version hangs" ]
  [ "${lines[9]}" = "podman	stopped	anfsd is not running" ]
  [ "${lines[10]}" = "notify	stopped	anfsd is not running" ]
  [ "${lines[11]}" = "inbox	ok	0 waiting" ]
  [ "${#lines[@]}" -eq 12 ]
}

@test "status: a rule this machine lacks a program for is unavailable (not invalid), with the first reason; the pause anfsd last read on the bus (dispatch.json's paused) is its own row (anfs-f03d, anfs-1e99h)" {
  installed
  nats_up
  cat > "$STUB/rules.json" <<'JSON'
[{"route":"fix-core-report","status":"unavailable","space":"anfs-dev","harness":"acme-agent","reason":"job: needs agm job (ppm install anfs/agm)"},
 {"route":"fix-stack-report","status":"unavailable","space":"anfs-dev","harness":"acme-agent","reason":"job: needs agm job (ppm install anfs/agm)"}]
JSON
  printf '#!/bin/sh\necho "2.1.296 (Acme Agent)"\n' > "$T/bin/acme-agent"
  chmod +x "$T/bin/acme-agent"
  printf '{"day_usd":0,"reserved_usd":0,"ceiling_usd":0,"paused":"since 2026-12-17T01:00:00Z by anfsd: breaker: 3 runs failed in a row","at":"2026-12-17T01:00:00Z"}\n' > "$AS/dispatch.json"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[5]}" = "dispatch	unavailable	0 routes loaded, 0 disabled, 2 unavailable here (job: needs agm job (ppm install anfs/agm)), 0 invalid (agm route list); 0 working, 0 queued, 0 held; 0.00 USD spent in 24 h (no ceiling); wsm's projection of 1 space; 1 space's routes on the bus (agm's projection)" ]
  [ "${lines[6]}" = "pause	paused	since 2026-12-17T01:00:00Z by anfsd: breaker: 3 runs failed in a row (agm dispatch resume)" ]
  [ "${lines[7]}" = "harness acme-agent	ok	$T/bin/acme-agent, 2.1.296 (Acme Agent)" ]
}

@test "status: wsm's projection missing: anfsd loads no space, the dispatch row says why; the projections said as the bus has them (anfs-1e99h Q6, Q13)" {
  installed
  nats_up
  echo "anfsd: wsm's projection of the spaces is not on the bus (spaces.testhost): no space loads until wsm publishes it (anfs bus reload)" > "$STUB/routes.err"
  ANFS_SERVICE_OS=macos bus status dispatch
  [ "$status" -eq 1 ]
  [ "$output" = "dispatch	fail	anfsd routes failed: wsm's projection of the spaces is not on the bus (spaces.testhost): no space loads until wsm publishes it (anfs bus reload) (agm route list)" ]
  rm "$STUB/routes.err" "$STUB/kv-wsm-spaces" "$STUB/kv-agm"
  ANFS_SERVICE_OS=macos bus status dispatch
  [[ "$output" == *"; no projection of the spaces on the bus (wsm projection apply); no routes on the bus (agm route apply)" ]]
  printf '{"host":"testhost","spaces":[{"space":"a","id":"aaaaa23456"},{"space":"b","id":"bbbbb23456"}]}\n' > "$STUB/kv-wsm-spaces"
  printf 'routes.hostb.zzzzz23456\n' > "$STUB/kv-agm"
  ANFS_SERVICE_OS=macos bus status dispatch
  [[ "$output" == *"; wsm's projection of 2 spaces; no routes on the bus for testhost (agm route apply)" ]]
}

@test "status: the dispatch row says the 24 h spend (the runs' cost_usd) against anfsd's ceiling and what working runs hold (anfs-f03d)" {
  installed
  nats_up
  printf '%s\n' '[{"route":"a","status":"ok","space":"anfs-dev","harness":"acme-agent"}]' > "$STUB/rules.json"
  printf '#!/bin/sh\necho "2.1.347 (Acme Agent)"\n' > "$T/bin/acme-agent"
  chmod +x "$T/bin/acme-agent"
  local now old
  now=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
  old=$(date -u -v-2d +%Y-%m-%dT%H:%M:%S.000Z 2>/dev/null || date -u -d '2 days ago' +%Y-%m-%dT%H:%M:%S.000Z)
  mkdir -p "$AS/runs/r-1" "$AS/runs/r-2" "$AS/runs/r-3" "$AS/runs/r-4"
  printf '{"state":"completed","ended":"%s","cost_usd":0.093}\n' "$now" > "$AS/runs/r-1/run.json"
  printf '{"state":"failed","ended":"%s","cost_usd":0.5,"cost_estimated":true}\n' "$now" > "$AS/runs/r-2/run.json"
  printf '{"state":"completed","ended":"%s","cost_usd":7}\n' "$old" > "$AS/runs/r-3/run.json"
  printf '{"state":"working","started":"%s"}\n' "$now" > "$AS/runs/r-4/run.json"
  # no dispatch.json (an anfsd before v0.8.0): the spend alone, said so
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[5]}" = "dispatch	ok	1 routes loaded, 0 disabled, 0 invalid; 1 working, 0 queued, 0 held; 0.59 USD spent in 24 h (no dispatch.json: an anfsd before v0.8.0); wsm's projection of 1 space; 1 space's routes on the bus (agm's projection)" ]
  printf '{"day_usd":0.593,"reserved_usd":2,"ceiling_usd":20,"at":"%s"}\n' "$now" > "$AS/dispatch.json"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[5]}" = "dispatch	ok	1 routes loaded, 0 disabled, 0 invalid; 1 working, 0 queued, 0 held; 0.59 of 20.00 USD spent in 24 h, 2.00 held by working runs; wsm's projection of 1 space; 1 space's routes on the bus (agm's projection)" ]
  printf '{"day_usd":0,"reserved_usd":0,"ceiling_usd":0,"at":"%s"}\n' "$now" > "$AS/dispatch.json"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[5]}" = "dispatch	ok	1 routes loaded, 0 disabled, 0 invalid; 1 working, 0 queued, 0 held; 0.59 USD spent in 24 h (no ceiling); wsm's projection of 1 space; 1 space's routes on the bus (agm's projection)" ]
  # nothing spent and no file: the row as before
  rm -rf "$AS/runs" "$AS/dispatch.json"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[5]}" = "dispatch	ok	1 routes loaded, 0 disabled, 0 invalid; 0 working, 0 queued, 0 held; wsm's projection of 1 space; 1 space's routes on the bus (agm's projection)" ]
}

@test "status: NATS down and anfsd stopped: each says so, exit 1; nothing installed says how" {
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "nats	not installed	ppm install anfs/nats" ]
  [ "${lines[1]}" = "jetstream	fail	NATS is not answering" ]
  [ "${lines[2]}" = "anfsd	not installed	ppm install anfs/anfsd" ]
  installed
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "nats	stopped	anfs bus up nats" ]
  [ "${lines[2]}" = "anfsd	stopped	v0.1.0 (release); anfs bus up anfsd" ]
  # loaded, but nothing answers
  running io.anfs.nats 111
  ANFS_SERVICE_OS=macos bus status
  [[ "${lines[0]}" == "nats	fail	running 111, but nothing answers on 127.0.0.1:47223"* ]]
}

@test "status: the shipper's lag per scope from cursors.json and the spool" {
  installed
  nats_up
  spool
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[3]}" = "shipper	lag	abcde23456: 1 lines, 5 B not shipped" ]
  [ "${lines[4]}" = "shipper	lag	machine: 1 lines, 4 B not shipped" ]
  printf '{"machine/2026-10.jsonl":9,"abcde23456/2026-10.jsonl":5}\n' > "$AS/cursors.json"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[3]}" = "shipper	ok	nothing to ship" ]
}

@test "status: the recorder: its consumer's counts; missing while anfsd runs is a fail; anfsd down; layer users named on nats's row" {
  installed
  nats_up
  printf 'ANFS_BUS_LAYERS=cnfs lgat\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  ANFS_SERVICE_OS=macos bus status
  [[ "${lines[0]}" == "nats	ok	v2.15.1, 127.0.0.1:47222 (monitoring 47223)"*"; layer users cnfs lgat" ]] || { echo "${lines[0]}"; false; }
  [ "${lines[4]}" = "recorder	ok	consumer anfsd-recorder: 3 pending, 1 awaiting ack (direct publishes into <scope>/<YYYY-MM>.bus.jsonl)" ]
  sed -i.bak 's/"anfsd-recorder"/"other"/' "$STUB/http/jsz"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[4]}" = "recorder	stopped	anfsd is not running" ]
  sleep 30 & local p=$!
  echo "$p" > "$AS/anfsd.pid"
  ANFS_SERVICE_OS=macos bus status
  kill "$p"
  [ "$status" -eq 1 ]
  [ "${lines[4]}" = "recorder	fail	no consumer anfsd-recorder on ANFS (an anfsd before v0.4.0: anfs bus restart anfsd)" ]
  # the recorder's .bus.jsonl is not the shipper's: no lag for it
  mkdir -p "$EV/machine"
  printf 'x\n' > "$EV/machine/2026-10.bus.jsonl"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[3]}" = "shipper	ok	nothing to ship" ]
  rm -f "$STUB/http/healthz"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[3]}" = "recorder	fail	NATS is not answering" ] || [ "${lines[4]}" = "recorder	fail	NATS is not answering" ]
}

@test "status: another stream on anfs.> is a fail; no ANFS yet is a fail; --json is the rows" {
  installed
  nats_up 'OTHER:anfs.machine.>'
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[2]}" = "jetstream	fail	another stream holds anfs.>: OTHER (anfs.machine.>) (anfsd cannot make ANFS)" ]
  echo '{"account_details":[]}' > "$STUB/http/jsz"
  ANFS_TABLE= ANFS_SERVICE_OS=macos bus status --json
  [ "$status" -eq 1 ]
  run yq -p json -o json -I0 '.[1]' <<< "$output"
  [ "$output" = '{"service":"jetstream","status":"fail","detail":"no stream ANFS yet (anfsd makes it when it starts)","pid":null,"role":null}' ]
}

@test "status: service names alone read only their rows; --json's pid (anfsd running) and role (nats's: link.env's, else alone)" {
  installed
  nats_up
  running io.anfs.nats 111
  sleep 30 & local p=$!
  running io.anfs.anfsd "$p"
  echo "$p" > "$AS/anfsd.pid"
  ANFS_TABLE= ANFS_SERVICE_OS=macos bus status anfsd nats --json
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(yq -p json -o tsv '.[] | [.service, .pid // "-", .role // "-"]' <<< "$output")" = "$(printf 'nats\t-\talone\nanfsd\t%s\t-' "$p")" ]
  # none of the other groups was read: not the rules (anfsd routes), not jetstream's /jsz
  : > "$STUB/curl.log"
  printf '#!/bin/sh\necho called >> "%s/rules.called"; echo v0.1.0\n' "$STUB" > "$HOME/.local/share/anfs/tools/anfsd/v0.1.0/anfsd"
  ANFS_TABLE= ANFS_SERVICE_OS=macos bus status anfsd --json
  [ ! -e "$STUB/rules.called" ] || [ "$(grep -c . "$STUB/rules.called")" -le 1 ]
  ! grep -q jsz "$STUB/curl.log"
  kill "$p"
  # anfsd gone (its pid dead): no pid; a leaf's link.env
  printf 'ANFS_NATS_ROLE=leaf\n' > "$NS/link.env"
  ANFS_TABLE= ANFS_SERVICE_OS=macos bus status anfsd nats --json
  [ "$(yq -p json -o tsv '.[] | [.service, .pid // "-", .role // "-"]' <<< "$output")" = "$(printf 'nats\t-\tleaf\nanfsd\t-\t-')" ]
  # a glob reads every group, as before
  fake_anfsd "$HOME/.local/share/anfs/tools/anfsd/v0.1.0/anfsd" v0.1.0
  ANFS_TABLE= ANFS_SERVICE_OS=macos bus status 'ship*' --json
  [ "$(yq -p json -o tsv '.[].service' <<< "$output")" = shipper ]
}

@test "status: ANFSD_BIN is from source; on Linux the units through systemctl, and linger" {
  installed linux
  nats_up
  mkdir -p "$STUB/systemd"
  printf 'ActiveState=active\nMainPID=222\n' > "$STUB/systemd/anfsd.service"
  printf 'ActiveState=active\nMainPID=111\n' > "$STUB/systemd/anfs-nats.service"
  fake_anfsd "$T/dev-anfsd" dev
  printf 'ANFSD_BIN=%s\n' "$T/dev-anfsd" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  echo '{}' > "$AS/cursors.json"
  sleep 30 & local p=$!
  echo "$p" > "$AS/anfsd.pid"
  echo '{"state":"connected","since":"2026-10-23T18:00:00Z"}' > "$AS/podman.json"
  echo '{"state":"unavailable","error":"no notify-send","sent":0}' > "$AS/notify.json"
  ANFS_SERVICE_OS=linux bus status
  [ "$status" -eq 1 ]
  [ "${lines[2]}" = "anfsd	ok	pid $p, dev (from source: $T/dev-anfsd)" ]
  [ "${lines[7]}" = "notify	unavailable	no notify-send" ]
  [ "${lines[8]}" = "linger	off	sudo loginctl enable-linger $USER: without it the bus stops when you log out (install has not tried: an anfs before 0.39.0)" ]
  echo yes > "$STUB/linger"
  ANFS_SERVICE_OS=linux bus status
  kill "$p"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[8]}" = "linger	ok	the bus runs without a login" ]
}

@test "status: linger says whether install tried, and what refused it (anfs-bfq9)" {
  local st="$HOME/.local/state/anfs/linger"
  mkdir -p "${st%/*}"
  printf 'refused\t1765900800\tloginctl: Access denied; sudo -n: sudo: a password is required\n' > "$st"
  ANFS_SERVICE_OS=linux bus status linger
  [ "$status" -eq 1 ]
  [[ "$output" == "linger	off	sudo loginctl enable-linger $USER: without it the bus stops when you log out (install tried "*": loginctl: Access denied; sudo -n: sudo: a password is required)" ]] || { echo "$output"; false; }
  printf 'enabled\t1765900800\tloginctl\n' > "$st"
  ANFS_SERVICE_OS=linux bus status linger
  [ "$status" -eq 1 ]
  [[ "$output" == *"(install turned it on "*" through loginctl; it is off now)" ]] || { echo "$output"; false; }
  # the person's choice: said, and not a failure
  ANFS_LINGER=false ANFS_SERVICE_OS=linux bus status linger
  [ "$status" -eq 0 ]
  [ "$output" = "linger	off	ANFS_LINGER=false: install leaves it off (the bus stops when you log out)" ]
}

@test "status: podman: connected, away (the error, the next try; exit 0), off (exit 0), no state, anfsd down" {
  installed
  nats_up
  running io.anfs.nats 111
  sleep 30 & local p=$!
  running io.anfs.anfsd "$p"
  echo "$p" > "$AS/anfsd.pid"
  notify_ok
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[6]}" = "podman	fail	anfsd has written no podman.json (an anfsd before v0.3.0: anfs bus restart anfsd)" ]
  printf '%s\n' '{"state":"away","since":"2026-10-23T18:00:00Z","error":"Error: Cannot connect to Podman. Please verify your connection","next":"2026-10-23T18:01:00Z"}' > "$AS/podman.json"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[6]}" = "podman	away	Error: Cannot connect to Podman. Please verify your connection; next try 2026-10-23T18:01:00Z (on macOS: podman machine start)" ]
  echo '{"state":"off","since":"2026-10-23T18:00:00Z"}' > "$AS/podman.json"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[6]}" = "podman	off	ANFSD_PODMAN=off (anfsd.local.env)" ]
  echo '{"state":"connected","since":"2026-10-23T18:00:00Z"}' > "$AS/podman.json"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 0 ]
  [ "${lines[6]}" = "podman	ok	connected since 2026-10-23T18:00:00Z: container.* and pod.* into the machine scope" ]
  # anfsd gone: its file says nothing about now
  kill "$p"
  wait "$p" 2>/dev/null || true
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[6]}" = "podman	stopped	anfsd is not running" ]
}

@test "status: no podman row without pcm (no containers for anfsd to follow)" {
  installed
  nats_up
  running io.anfs.nats 111
  sleep 30 & local p=$!
  running io.anfs.anfsd "$p"
  echo "$p" > "$AS/anfsd.pid"
  notify_ok
  rm -f "$HOME/.local/bin/pcm"
  ANFS_SERVICE_OS=macos bus status
  kill "$p"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[6]}" = "notify	ok	terminal-notifier, 3 sent today" ]
  not grep -q '^podman' <<< "$output"
}

# a row of the plan shape (THING CHANGE STATUS DETAIL), its words as the text prints them
row() { grep -Eq "^$1 +$2 +$3 +$4\$" <<< "$output" || { echo "no row: $*"; echo "$output"; false; }; }

@test "up, down, restart on macOS: launchctl, NATS first up and last down; -n the plan" {
  installed
  ANFS_SERVICE_OS=macos bus up -n
  [ "$status" -eq 0 ]
  row nats run plan start
  row anfsd run plan start
  [[ "$output" == *"nothing is changed (-n)"*"next: anfs bus up"* ]]
  [ ! -s "$STUB/svc.log" ] || not grep -q bootstrap "$STUB/svc.log"
  ANFS_SERVICE_OS=macos bus up
  [ "$status" -eq 0 ]
  row nats run done started
  row anfsd run done started
  [[ "$output" == *"Started 2 services"* ]]
  grep -x "launchctl bootstrap gui/$(id -u) $HOME/Library/LaunchAgents/io.anfs.nats.plist" "$STUB/svc.log"
  [ "$(grep bootstrap "$STUB/svc.log" | tail -1)" = "launchctl bootstrap gui/$(id -u) $HOME/Library/LaunchAgents/io.anfs.anfsd.plist" ]
  : > "$STUB/svc.log"
  ANFS_SERVICE_OS=macos bus down
  row anfsd run done stopped
  row nats run done stopped
  [ "$(grep -n stopped <<< "$output" | head -1 | cut -d: -f2 | cut -c1-5)" = anfsd ]
  [ "$(cat "$STUB/svc.log")" = "launchctl bootout gui/$(id -u)/io.anfs.anfsd
launchctl bootout gui/$(id -u)/io.anfs.nats" ]
  # already running: up keeps it
  running io.anfs.nats 111
  ANFS_SERVICE_OS=macos bus up nats
  row nats keep done "already running"
  ANFS_SERVICE_OS=macos bus up bogus
  [ "$status" -eq 64 ]
}

@test "restart nats renders server.conf from nats.local.env; restart anfsd writes ANFSD_BIN's path" {
  installed
  printf 'ANFS_NATS_PORT=47555\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  ANFS_SERVICE_OS=macos bus restart nats
  [ "$status" -eq 0 ]
  grep -qx 'listen: 127.0.0.1:47555' "$NS/server.conf"
  [ "$(cat "$NS/port")" = 47555 ]
  grep -q '<string>-c</string>' "$HOME/Library/LaunchAgents/io.anfs.nats.plist"
  fake_anfsd "$T/dev-anfsd" dev
  printf 'ANFSD_BIN=%s\n' "$T/dev-anfsd" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  ANFS_SERVICE_OS=macos bus restart anfsd
  [ "$status" -eq 0 ]
  tr -d ' \n' < "$HOME/Library/LaunchAgents/io.anfs.anfsd.plist" | grep -q "<array><string>$T/dev-anfsd</string><string>run</string></array>"
  printf 'ANFSD_BIN=%s\n' "$T/none" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  ANFS_SERVICE_OS=macos bus restart anfsd
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"ANFSD_BIN=$T/none is not an executable file"* ]]
}

@test "Linux: up, down, reload through systemctl --user; nothing installed is 69" {
  ANFS_SERVICE_OS=linux bus up
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"nats is not installed"*"ppm install anfs/nats"* ]]
  installed linux
  ANFS_SERVICE_OS=linux bus up anfsd
  [ "$status" -eq 0 ]
  grep -qx 'systemctl --user restart anfsd.service' "$STUB/svc.log"
  : > "$STUB/svc.log"
  ANFS_SERVICE_OS=linux bus down
  [ "$(cat "$STUB/svc.log")" = "systemctl --user stop anfsd.service
systemctl --user stop anfs-nats.service" ]
  : > "$STUB/svc.log"
  ANFS_SERVICE_OS=linux bus reload -n
  [ "$status" -eq 0 ]
  [ ! -s "$STUB/svc.log" ]
  ANFS_SERVICE_OS=linux bus reload
  [ "$status" -eq 0 ]
  row anfsd run done reloaded
  # the projections first, while NATS runs (it does not here: none published), then the signal
  [ "$(cat "$STUB/svc.log")" = "systemctl --user show -p ActiveState -p MainPID anfs-nats.service
systemctl --user kill -s HUP anfsd.service" ] || { cat "$STUB/svc.log"; false; }
  ANFS_SERVICE_OS=macos bus reload
  [ "$status" -eq 69 ]
}

@test "Linux: a service systemd could not start is failed, exit 1, not started (anfs-2y2l)" {
  installed linux
  printf '#!/usr/bin/env bash\necho "systemctl $*" >> "$STUB/svc.log"\n[[ "$2" != restart ]]\n' > "$T/bin/systemctl"
  ANFS_SERVICE_OS=linux bus up anfsd
  [ "$status" -eq 1 ]
  [[ "$output" != *" started"* ]]
  [[ "$output$stderr" == *"could not start anfsd.service"* ]]
  row anfsd run failed "did not start"
}

@test "logs: the files on macOS, the journal on Linux; -f follows" {
  installed
  printf 'n1\nn2\n' > "$NS/nats-server.log"
  ANFS_SERVICE_OS=macos bus logs nats
  [ "$output" = "n1
n2" ]
  ANFS_SERVICE_OS=linux bus logs
  [ "$output" = "journalctl --user -u anfs-nats.service -u anfsd.service -n 50 --no-pager" ]
  ANFS_SERVICE_OS=linux bus logs anfsd -f
  [ "$output" = "journalctl --user -u anfsd.service -n 50 -f" ]
}

@test "nats --: the admin user and the URL in the environment, never on the command line" {
  installed
  printf '#!/bin/sh\necho "args: $*"\necho "env: $NATS_URL $NATS_USER $NATS_PASSWORD"\n' > "$HOME/.local/bin/nats"
  chmod +x "$HOME/.local/bin/nats"
  ANFS_SERVICE_OS=macos bus nats -- stream info ANFS --json
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "args: stream info ANFS --json" ]
  [ "${lines[1]}" = "env: nats://127.0.0.1:47222 admin pw-admin" ]
  rm "$NS/port"
  ANFS_SERVICE_OS=macos bus nats -- stream ls
  [ "$status" -eq 69 ]
}

@test "anfs bus is anfs-bus through anfs's package seam, exit status and all" {
  installed
  run --separate-stderr env ANFS_SERVICE_OS=macos "$HOME/.local/bin/anfs" bus status </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == "nats	stopped	"* ]]
  run "$HOME/.local/bin/anfs" help
  [[ "$output" == *bus* ]]
}

@test "status: the inbox row: what waits, the oldest, a policy change named; waiting is not a failure" {
  A="$HOME/.local/state/anfs/tools/anfsd/approvals"
  NOW=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
  OLD=$(date -u -v-2H +%Y-%m-%dT%H:%M:%S.000Z 2>/dev/null || date -u -d '2 hours ago' +%Y-%m-%dT%H:%M:%S.000Z)
  mkdir -p "$A/01a16b00-0000-7000-8000-0000000a0001" "$A/01a16b00-0000-7000-8000-0000000a0002"
  echo '{"id":"01a16b00-0000-7000-8000-0000000a0001","step":"merge","state":"requested","space":"anfs-dev","requested":"'"$OLD"'","repos":[]}' > "$A/01a16b00-0000-7000-8000-0000000a0001/approval.json"
  echo '{"id":"01a16b00-0000-7000-8000-0000000a0002","step":"policy","state":"requested","space":"anfs-dev","requested":"'"$NOW"'","now":"merge=auto"}' > "$A/01a16b00-0000-7000-8000-0000000a0002/approval.json"
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" == *"inbox	ok	2 waiting (2 approvals, 0 unhandled), oldest 2h; a policy change waits: anfs-dev (agm message ls --to person)"* ]] || { echo "$output"; false; }
}

@test "status: notify: ok (the notifier, sent today; another day's count is 0), off and unavailable (exit 0), failing, no state, anfsd down" {
  installed
  nats_up
  running io.anfs.nats 111
  sleep 30 & local p=$!
  running io.anfs.anfsd "$p"
  echo "$p" > "$AS/anfsd.pid"
  echo '{"state":"connected","since":"2026-10-23T18:00:00Z"}' > "$AS/podman.json"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[7]}" = "notify	fail	anfsd has written no notify.json (an anfsd before agents/06c: anfs bus restart anfsd)" ]
  notify_ok
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[7]}" = "notify	ok	terminal-notifier, 3 sent today" ]
  echo '{"state":"ok","via":"osascript","day":"2020-01-01","sent":9}' > "$AS/notify.json"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[7]}" = "notify	ok	osascript, 0 sent today" ]
  echo '{"state":"off","sent":0}' > "$AS/notify.json"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[7]}" = "notify	off	ANFS_NOTIFY=off (anfs.local.env)" ]
  echo '{"state":"off","error":"a leaf: the hub mbp2 notifies","sent":0}' > "$AS/notify.json"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[7]}" = "notify	off	a leaf: the hub mbp2 notifies" ]
  # the rules the spaces turn on (anfsd v0.10.0): none said so, else counted
  printf '{"state":"ok","via":"terminal-notifier","day":"%s","sent":1,"rules":0}\n' "$(date +%F)" > "$AS/notify.json"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[7]}" = "notify	ok	terminal-notifier, 1 sent today; no space turns any on (anfsd.routes: - {on: <type>, notify: person})" ]
  printf '{"state":"ok","via":"terminal-notifier","day":"%s","sent":1,"rules":2}\n' "$(date +%F)" > "$AS/notify.json"
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[7]}" = "notify	ok	terminal-notifier, 1 sent today; 2 rules" ]
  echo '{"state":"unavailable","error":"no terminal-notifier or osascript","sent":0}' > "$AS/notify.json"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[7]}" = "notify	unavailable	no terminal-notifier or osascript" ]
  printf '{"state":"failing","via":"curl","error":"curl: (6) Could not resolve host","day":"%s","sent":2}\n' "$(date +%F)" > "$AS/notify.json"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [ "${lines[7]}" = "notify	fail	curl: (6) Could not resolve host (2 sent today)" ]
  kill "$p"
  wait "$p" 2>/dev/null || true
  ANFS_SERVICE_OS=macos bus status
  [ "${lines[7]}" = "notify	stopped	anfsd is not running" ]
}

@test "status: post-merge: a row per source anfsd ran a suite for (passed; failed, soft; running with the last and the queued, soft); none without; unreadable is a fail" {
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" != *post-merge* ]]
  P="$AS/post-merge"
  mkdir -p "$P/anfs/kernel" "$P/anfs/extensions" "$P/zeta"
  sha=0123456789abcdef0123456789abcdef01234567
  printf '{"source":"anfs/kernel","last":{"result":"passed","commit":"%s","ended":"2026-10-24T11:00:00Z","summary":"859 passed, 0 failed, 61 files, 8 at a time, 102s"}}\n' "$sha" > "$P/anfs/kernel/status.json"
  printf '{"source":"anfs/extensions","running":{"commit":"%s","started":"2026-10-24T12:00:00Z"},"queued":"fedcba9876543210fedcba9876543210fedcba98","last":{"result":"failed","commit":"%s","ended":"2026-10-24T11:00:00Z","summary":"","detail":"exit 64: all: unknown option --slow"}}\n' "$sha" "$sha" > "$P/anfs/extensions/status.json"
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" == *"post-merge anfs/kernel	ok	passed at 0123456 (2026-10-24T11:00:00Z): 859 passed, 0 failed, 61 files, 8 at a time, 102s"* ]] || { echo "$output"; false; }
  [[ "$output" == *"post-merge anfs/extensions	running	running 0123456 since 2026-10-24T12:00:00Z; last failed at 0123456 (2026-10-24T11:00:00Z): exit 64: all: unknown option --slow; fedcba9 queued"* ]] || { echo "$output"; false; }
  printf '{"source":"anfs/kernel","last":{"result":"failed","commit":"%s","ended":"2026-10-24T13:00:00Z","summary":"858 passed, 1 failed, 61 files, 8 at a time, 99s"}}\n' "$sha" > "$P/anfs/kernel/status.json"
  echo '{"source":"anfs/extensions"}' > "$P/anfs/extensions/status.json"
  echo 'not json' > "$P/zeta/status.json"
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" == *"post-merge anfs/kernel	failed	failed at 0123456 (2026-10-24T13:00:00Z): 858 passed, 1 failed, 61 files, 8 at a time, 99s"* ]] || { echo "$output"; false; }
  [[ "$output" == *"post-merge anfs/extensions	ok	nothing run yet"* ]] || { echo "$output"; false; }
  [[ "$output" == *"post-merge zeta	fail	status.json unreadable: ~/.local/state/anfs/tools/anfsd/post-merge/zeta/status.json"* ]] || { echo "$output"; false; }
  # only the unreadable one fails the exit
  rm "$P/zeta/status.json"
  installed
  nats_up
  running io.anfs.nats 111
  sleep 30 & local p=$!
  running io.anfs.anfsd "$p"
  echo "$p" > "$AS/anfsd.pid"
  echo '{"state":"connected","since":"2026-10-23T18:00:00Z"}' > "$AS/podman.json"
  notify_ok
  ANFS_SERVICE_OS=macos bus status
  kill "$p"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "${lines[9]}" = "post-merge anfs/extensions	ok	nothing run yet" ]
  [ "${lines[10]}" = "post-merge anfs/kernel	failed	failed at 0123456 (2026-10-24T13:00:00Z): 858 passed, 1 failed, 61 files, 8 at a time, 99s" ]
}

@test "status: the links (remote-agents/03, anfs-u8krt): a hub's row per device (up, lag, last seen; down soft; not sourced a fail); one per hub joined; none alone" {
  installed
  nats_up
  # alone: no row
  printf 'ANFS_NATS_ROLE=alone\n' > "$NS/link.env"
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" != *link* ]]
  # a hub of mbp2 (up), air (down), old (not sourced yet)
  printf 'ANFS_NATS_ROLE=hub\nANFS_NATS_DOMAIN=mini\nANFS_NATS_SOURCES=mbp2 air old\n' > "$NS/link.env"
  echo '{"leafnodes":1,"leafs":[{"name":"anfs-mbp2","account":"$G","rtt":"2ms"}]}' > "$STUB/http/leafz"
  # each device's source is its staging stream's (anfsd's ANFS_SRC_<device>, sourced by ANFS)
  yq -p json -o json -i '.account_details[0].stream_detail += [
      {"name":"ANFS_SRC_mbp2","config":{},"sources":[{"name":"ANFS","external":{"api":"$JS.mbp2.API"},"lag":0,"active":4000000000}]},
      {"name":"ANFS_SRC_air","config":{},"sources":[{"name":"ANFS","external":{"api":"$JS.air.API"},"lag":3,"active":7200000000000}]}]' "$STUB/http/jsz"
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" == *$'link mbp2\tok\tup: a device of this hub, its ANFS sourced, 0 behind; last seen 4s ago'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'link air\tdown\tnot connected (asleep, or off the tailnet); last seen 2h ago: its events wait on it'* ]]
  [[ "$output" == *$'link old\tfail\tdown, and ANFS does not source it'* ]]
  [[ "$output" != *password* ]]
  # a device joined to mini and lab: mini up, lab down with when it was last seen up
  printf 'ANFS_NATS_ROLE=leaf\nANFS_NATS_DOMAIN=mbp2\nANFS_NATS_HUB_DOMAIN=mini\nANFS_NATS_HUB_URL=nats-leaf://mini:7422\nANFS_NATS_HUBS=mini=aaaaaaaaa1,bbbbbbbbb2 lab=ccccccccc3\n' > "$NS/link.env"
  echo '{"leafnodes":2,"leafs":[{"name":"anfs-mini","account":"$G"},{"name":"anfs-lab","account":"$G"}]}' > "$STUB/http/leafz"
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" == *$'link mini\tok\tup: joined to mini for aaaaaaaaa1,bbbbbbbbb2; this host\'s ANFS is sourced there'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'link lab\tok\tup: joined to lab for ccccccccc3'* ]]
  seen=$(cat "$NS/link.seen.lab")
  echo '{"leafnodes":1,"leafs":[{"name":"anfs-mini","account":"$G"}]}' > "$STUB/http/leafz"
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" == *$'link lab\tdown\tnot connected to lab (off, asleep, or the join not approved yet: anfs bus logs nats); last seen '"$seen"'; events wait here'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'link mini\tok'* ]]
}

# JetStream reserves a stream's max_bytes when it is made (anfs-ytxbm): the jetstream row says what
# the streams reserve of the store's cap, and how many more devices' staging streams fit; a row
# jetstream store, near (soft), at 80% or with no room for another; a device up whose staging
# stream is missing (anfsd could not make it) is a fail, not "sourced"
@test "status: the store's reservations (anfs-ytxbm): reserved of the cap, room for devices, near; up but not staged" {
  installed
  nats_up
  # no figures (an older /jsz): the row as before
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" == *$'jetstream\tok\tstream ANFS: 42 messages, 5.0 KiB, first 2026-10-01T10:00:00Z, last 2026-10-23T17:00:00Z\n'* ]] || { echo "$output"; false; }
  # a hub at the defaults with two devices staged at 16MiB: room for 62 more
  printf 'ANFS_NATS_ROLE=hub\nANFS_NATS_DOMAIN=mini\nANFS_NATS_SOURCES=mbp2 air\n' > "$NS/link.env"
  echo '{"leafnodes":2,"leafs":[{"name":"anfs-mbp2"},{"name":"anfs-air"}]}' > "$STUB/http/leafz"
  yq -p json -o json -i '.reserved_storage = 1107296256 | .config.max_storage = 2147483648 | .account_details[0].stream_detail += [
      {"name":"ANFS_SRC_mbp2","config":{"max_bytes":16777216},"sources":[{"name":"ANFS","external":{"api":"$JS.mbp2.API"},"lag":0,"active":4000000000}]},
      {"name":"ANFS_SRC_air","config":{"max_bytes":16777216},"sources":[{"name":"ANFS","external":{"api":"$JS.air.API"},"lag":0,"active":4000000000}]}]' "$STUB/http/jsz"
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" == *$'jetstream\tok\tstream ANFS: 42 messages, 5.0 KiB, first 2026-10-01T10:00:00Z, last 2026-10-23T17:00:00Z; store: 1.0 GiB of 2.0 GiB reserved, 2 device(s) staged, room for 62 more\n'* ]] || { echo "$output"; false; }
  [[ "$output" != *"jetstream store"* ]]
  [[ "$output" == *$'link air\tok\tup: a device of this hub, its ANFS sourced, 0 behind'* ]]
  # an anfsd before anfs-ytxbm: one device staged at ANFS's 1GiB, no room for another; air's
  # staging stream refused, so air is up and not sourced
  yq -p json -o json -i '.reserved_storage = 2147483648 | del(.account_details[0].stream_detail[] | select(.name == "ANFS_SRC_air")) |
      (.account_details[0].stream_detail[] | select(.name == "ANFS_SRC_mbp2") | .config.max_bytes) = 1073741824' "$STUB/http/jsz"
  ANFS_SERVICE_OS=macos bus status
  [ "$status" -eq 1 ]
  [[ "$output" == *$'store: 2.0 GiB of 2.0 GiB reserved, 1 device(s) staged, room for 0 more'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'jetstream store\tnear\t2.0 GiB of 2.0 GiB reserved (100%), room for 0 more device(s) at 1.0 GiB each: the next join\'s staging stream will be refused, and anfsd then ships nothing; raise ANFS_NATS_MAX_FILE'* ]]
  [[ "$output" == *$'link air\tfail\tup, but ANFS does not source it: no staging stream ANFS_SRC_air'* ]]
  [[ "$output" == *$'link mbp2\tok'* ]]
  # the store row alone is soft: with air staged (and room for none), nothing fails because of it
  printf 'ANFS_NATS_ROLE=hub\nANFS_NATS_DOMAIN=mini\nANFS_NATS_SOURCES=mbp2\n' > "$NS/link.env"
  ANFS_SERVICE_OS=macos bus status jetstream
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  # 80% reserved and room left: near, with the room
  yq -p json -o json -i '.reserved_storage = 1718000000 | (.account_details[0].stream_detail[] | select(.name == "ANFS_SRC_mbp2") | .config.max_bytes) = 16777216' "$STUB/http/jsz"
  ANFS_SERVICE_OS=macos bus status
  [[ "$output" == *$'jetstream store\tnear\t1.6 GiB of 2.0 GiB reserved (80%), room for 25 more device(s) at 16.0 MiB each; raise'* ]] || { echo "$output"; false; }
}

# anfs bus test: a notify.test event in the machine scope's log (the shipper's to take), then
# notify.json's test until it names that subject (a stand-in anfsd answers here); sent is 0,
# dropped or failed 1 with why; no answer in --wait is a fail saying why; anfsd down, 69; a leaf
# publishes and does not wait
@test "test: published, and what anfsd's notify sink made of it; down, a leaf, no answer" {
  installed
  sleep 30 & local p=$!
  echo "$p" > "$AS/anfsd.pid"
  # the stand-in: the event's subject, once it is in the log, answered in notify.json
  answer() {
    local f i s
    for i in $(seq 50); do
      f=("$EV"/machine/*.jsonl)
      if [[ -s "${f[0]}" ]]; then
        s=$(yq -p json -oy -r 'select(.type == "io.anfs.notify.test") | .subject' "${f[0]}" | tail -1)
        printf '{"state":"ok","sent":1,"test":{"subject":"%s","status":"%s","detail":"%s","at":"x"}}\n' "$s" "$1" "$2" > "$AS/notify.json"
        return
      fi
      sleep 0.1
    done
  }
  answer sent terminal-notifier &
  ANFS_EVENT_LOG=on bus test --wait 10
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [[ "$output" == *"notify.test"*"sent"*"terminal-notifier"* ]]
  grep -q '"type":"io.anfs.notify.test","subject":"t-' "$EV"/machine/*.jsonl
  rm -f "$EV"/machine/*.jsonl
  answer dropped ANFS_NOTIFY=off &
  ANFS_EVENT_LOG=on bus test --wait 10
  [ "$status" -eq 1 ]
  [[ "$output" == *"dropped"*"ANFS_NOTIFY=off"* ]]
  # nothing answers
  ANFS_EVENT_LOG=on bus test --wait 1
  [ "$status" -eq 1 ]
  [[ "$output" == *"failed"*"anfsd did not take it in 1s"* ]]
  # a leaf: the hub tells you
  printf 'ANFS_NATS_ROLE=leaf\nANFS_NATS_HUB_DOMAIN=mbp2\n' > "$NS/link.env"
  ANFS_EVENT_LOG=on bus test --wait 1
  [ "$status" -eq 0 ]
  [[ "$output" == *"published"*"its hub mbp2 tells you"* ]]
  kill "$p"; wait "$p" 2>/dev/null || true
  ANFS_EVENT_LOG=on bus test
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"anfsd is not running"* ]]
}

@test "reload nats: server.conf rendered, NATS told by SIGHUP; anfsd restarted only when link.env changed; a leaf listener's, the feature flags' or the accounts' change restarts NATS, its store moved first when due" {
  installed linux
  mkdir -p "$STUB/systemd"
  printf 'ActiveState=active\nMainPID=4242\n' > "$STUB/systemd/anfs-nats.service"
  printf 'ActiveState=active\nMainPID=4343\n' > "$STUB/systemd/anfsd.service"
  ANFS_HOST=mini ANFS_SERVICE_OS=linux bus reload nats
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  grep -qx 'listen: 127.0.0.1:47222' "$NS/server.conf"
  grep -qx 'systemctl --user kill -s HUP anfs-nats.service' "$STUB/svc.log"
  # link.env is new: anfsd reads it at its start
  row anfsd run done "restarted \(link.env changed\)"
  : > "$STUB/svc.log"
  ANFS_HOST=mini ANFS_SERVICE_OS=linux bus reload nats
  [ "$status" -eq 0 ]
  [ "$(grep -c 'kill -s HUP anfs-nats.service' "$STUB/svc.log")" = 1 ]
  not grep -Eq '^anfsd +run +done +restarted' <<< "$output"
  # a hub now: a leaf listener and its account HOST, which NATS is restarted for; its store
  # (here a stand-in stream) moved from $G with NATS stopped
  mkdir -p "$NS/jetstream/\$G/streams/ANFS"
  printf 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=100.64.1.2\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  : > "$STUB/svc.log"
  printf 'ActiveState=inactive\nMainPID=0\n' > "$STUB/systemd/anfs-nats.service.after-stop"
  ANFS_HOST=mini ANFS_SERVICE_OS=linux bus reload nats
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  row nats run done "restarted \(its leaf listener, feature flags or accounts changed\)"
  not grep -q 'kill -s HUP anfs-nats.service' "$STUB/svc.log"
  grep -qx 'systemctl --user stop anfs-nats.service' "$STUB/svc.log"
  [ -d "$NS/jetstream/HOST/streams/ANFS" ] && [ ! -e "$NS/jetstream/\$G" ]
  # a hub's first device: its account (dvm's joins, a stand-in dvm), NATS restarts again; no
  # store to move, so not stopped first
  cat > "$T/dvm" <<'DVM'
#!/bin/sh
echo '{"leaves":[{"device":"air","key":"UAIR","spaces":["aaaaaaaaa1"]}],"hubs":[],"seed":""}'
DVM
  chmod +x "$T/dvm"
  : > "$STUB/svc.log"
  ANFS_BUS_DVM="$T/dvm" ANFS_HOST=mini ANFS_SERVICE_OS=linux bus reload nats
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  grep -qx '  DEVICE_air: {' "$NS/server.conf"
  row nats run done "restarted \(its leaf listener, feature flags or accounts changed\)"
  not grep -q 'stop anfs-nats.service' "$STUB/svc.log"
  # nothing of the accounts changed (the same device and space): told by SIGHUP
  : > "$STUB/svc.log"
  ANFS_BUS_DVM="$T/dvm" ANFS_HOST=mini ANFS_SERVICE_OS=linux bus reload nats
  grep -q 'kill -s HUP anfs-nats.service' "$STUB/svc.log"
  # its space changed: restarted (NATS's reload keeps a leaf on the account it was bound to)
  sed -i.bak 's/aaaaaaaaa1/bbbbbbbbb2/' "$T/dvm"
  : > "$STUB/svc.log"
  ANFS_BUS_DVM="$T/dvm" ANFS_HOST=mini ANFS_SERVICE_OS=linux bus reload nats
  grep -Eq '^nats +run +done +restarted' <<< "$output"
  not grep -q 'kill -s HUP anfs-nats.service' "$STUB/svc.log"
  # revoked: restarted, so its leaf connection goes
  printf '#!/bin/sh\necho %s\n' "'{\"leaves\":[],\"hubs\":[],\"seed\":\"\"}'" > "$T/dvm"
  : > "$STUB/svc.log"
  ANFS_BUS_DVM="$T/dvm" ANFS_HOST=mini ANFS_SERVICE_OS=linux bus reload nats
  grep -Eq '^nats +run +done +restarted' <<< "$output"
  not grep -q 'DEVICE_' "$NS/server.conf"
  bus reload sideways
  [ "$status" -eq 64 ]
}

@test "status: no agents row (roles are retired: anfsd runs no long-running agent), and agm is not asked for one" {
  installed
  nats_up
  running io.anfs.nats 111
  sleep 30 & local p=$!
  running io.anfs.anfsd "$p"
  echo "$p" > "$AS/anfsd.pid"
  echo '{"state":"connected","since":"2026-10-23T18:00:00Z"}' > "$AS/podman.json"
  notify_ok
  printf '{"state":"running","pid":%s,"since":"2026-12-23T03:00:00Z","restarts":0}\n' "$p" > "$AS/session-watch.json"
  # agm installed: each call noted
  printf '#!/bin/sh\necho "$*" >> "%s/agm.calls"\nexit 64\n' "$T" > "$HOME/.local/bin/agm"
  chmod +x "$HOME/.local/bin/agm"
  ANFS_SERVICE_OS=macos bus status
  kill "$p"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  not grep -q '^agents' <<< "$output"
  [ ! -e "$T/agm.calls" ] || { cat "$T/agm.calls"; false; }
}

@test "status: session watch, with agm installed: running (its pid), backoff (soft), off (soft), missing and a gone pid fail, no state, anfsd down" {
  installed
  nats_up
  running io.anfs.nats 111
  sleep 30 & local p=$!
  sleep 30 & local w=$!
  running io.anfs.anfsd "$p"
  echo "$p" > "$AS/anfsd.pid"
  echo '{"state":"connected","since":"2026-10-23T18:00:00Z"}' > "$AS/podman.json"
  notify_ok
  printf '#!/bin/sh\n[ "$1" = status ] || exit 64\necho "[]"\n' > "$HOME/.local/bin/agm"
  chmod +x "$HOME/.local/bin/agm"
  row() { ANFS_SERVICE_OS=macos bus status; ROW=$(printf '%s\n' "${lines[@]}" | grep '^session watch' || true); }
  printf '{"state":"running","pid":%s,"since":"2026-12-23T03:00:00Z","restarts":2}\n' "$w" > "$AS/session-watch.json"
  row; [ "$ROW" = "session watch	ok	agm session watch, pid $w, since 2026-12-23T03:00:00Z, 2 restarts" ]
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  echo '{"state":"backoff","since":"2026-12-23T03:00:00Z","restarts":1,"error":"another agm session watch runs (agm keeps one a machine)","next":"2026-12-23T03:01:00Z"}' > "$AS/session-watch.json"
  row; [ "$ROW" = "session watch	backoff	another agm session watch runs (agm keeps one a machine); next start 2026-12-23T03:01:00Z" ]
  [ "$status" -eq 0 ]
  echo '{"state":"off","error":"ANFSD_WATCH=off"}' > "$AS/session-watch.json"
  row; [[ "$ROW" == "session watch	off	ANFSD_WATCH=off (anfsd.local.env)"* ]]
  [ "$status" -eq 0 ]
  echo '{"state":"missing","error":"agm not found on PATH (ppm install anfs/agm)"}' > "$AS/session-watch.json"
  row; [ "$ROW" = "session watch	fail	agm not found on PATH (ppm install anfs/agm)" ]
  [ "$status" -eq 1 ]
  kill "$w"; wait "$w" 2>/dev/null || true
  printf '{"state":"running","pid":%s,"since":"x","restarts":0}\n' "$w" > "$AS/session-watch.json"
  row; [[ "$ROW" == "session watch	fail	pid $w is gone"* ]]
  rm "$AS/session-watch.json"
  row; [[ "$ROW" == "session watch	fail	anfsd has written no session-watch.json"* ]]
  kill "$p"; wait "$p" 2>/dev/null || true
  row; [ "$ROW" = "session watch	stopped	anfsd is not running" ]
}

@test "reload: the packages' projections published first (meta.projection: ppm list --meta projection), a row each, then SIGHUP; route list: the notify routes (anfs-1e99h Q5, Q13)" {
  installed
  nats_up
  running io.anfs.nats 111
  running io.anfs.anfsd 222
  # ppm: agm declares its projection; the command it names says what it did (a stub on PATH)
  cat > "$T/bin/ppm" <<'STUB'
#!/bin/sh
[ "$*" = "list --meta projection --json" ] || exit 1
echo '[{"package":"anfs/agm","status":"installed","value":"{\"run\":[\"agm\",\"route\",\"apply\"]}"},{"package":"anfs/x","status":"installed","value":"null"}]'
STUB
  printf '#!/bin/sh\necho "agm $*" >> "$STUB/agm.log"\necho "Published 2, removed 0 of agm'"'"'s projections (11 as they are)"\necho "next: agm route list"\n' > "$T/bin/agm"
  chmod +x "$T/bin/ppm" "$T/bin/agm"
  ANFS_SERVICE_OS=macos bus reload -n
  [ "$status" -eq 0 ] && [ ! -e "$STUB/agm.log" ]
  ANFS_SERVICE_OS=macos bus reload
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(cat "$STUB/agm.log")" = "agm route apply" ]
  [[ "$output" == *"anfs/agm"*run*done*"projection published: Published 2, removed 0 of agm's projections (11 as they are)"* ]] || { echo "$output"; false; }
  [[ "$output" == *anfsd*run*done*reloaded* ]]
  grep -q "launchctl kill .*io.anfs.anfsd" "$STUB/svc.log" || { cat "$STUB/svc.log"; false; }
  # one that fails is a failed row
  printf '#!/bin/sh\necho "agm: the bus cannot be asked" >&2\nexit 69\n' > "$T/bin/agm"
  ANFS_SERVICE_OS=macos bus reload
  [ "$status" -ne 0 ] && [[ "$output" == *"anfs/agm"*run*failed*"projection not published (69): agm: the bus cannot be asked"* ]] || { echo "$output"; false; }
  # route list: anfsd routes --notify --json as ROUTE STATUS SPACE ON
  printf '#!/bin/sh\n[ "$*" = "routes --notify --json" ] || exit 9\necho '"'"'[{"route":"tell","status":"ok","space":"anfs","space_id":"abcde23456","on":"run.failed","notify":"person","reason":""},{"route":"bad","status":"invalid","space":"anfs","space_id":"abcde23456","on":"","notify":"person","reason":"on: is \\"required\\""}]'"'"'\n' > "$HOME/.local/share/anfs/tools/anfsd/v0.1.0/anfsd"
  bus route list
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "${lines[0]}" = "tell	ok	anfs	run.failed" ]
  [ "${lines[1]}" = "bad	invalid	anfs	-" ]
  ANFS_TABLE= run --separate-stderr "$HOME/.local/bin/anfs-bus" route list --json </dev/null
  [[ "$output" == *'"reason":"on: is \"required\""'* && "$output" == *'"reason":null'* ]] || { echo "$output"; false; }
}
