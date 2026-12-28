#!/usr/bin/env bats
# agm message (lib/anfs/tools/agm/message.sh): ls and show of approvals and
# unhandled work from fixture records as anfsd leaves them (approvals/<id>/approval.json and its
# files; runs/<id>/run.json), read through anfsd's library with anfsd down; the answers and asks
# as the events on the bus anfsd acts on (message.answered, message.sent: anfs-1e99h; anfsd's
# checks of them are its own Go tests), --wait from the record's outcome;
# redispatch through agm's own (a stub anfsd's match); notes sent, listed, shown and answered in
# agm's state, with message.sent and message.answered in the recipient space's log; the toolkit
# API's grants. A temp HOME; PATH is the stubs, yq, bash, git and the system's.
# Run: bats packages/agm/tests/message.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFS_ANFSD_BIN ANFS_ACTOR ANFS_RUN ANFS_RPC AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv USER=t STUB="$T/stub"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.config/anfs/tools/anfsd" "$HOME/.config/anfs/tools/agm" "$STUB" "$T/sys"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  mkdir -p "$HOME/.local/lib/anfs.d" && ln -s "$REPO/packages/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  ln -s "$REPO/distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$REPO/packages/agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -s "$REPO/packages/agm/home/.local/lib/anfs/tools/agm" "$HOME/.local/lib/anfs/tools/agm"
  ln -s "$REPO/packages/agm/home/.config/anfs/tools/agm/agm.env" "$HOME/.config/anfs/tools/agm/agm.env"
  ln -s "$REPO/packages/anfsd/home/.config/anfs/tools/anfsd/anfsd.env" "$HOME/.config/anfs/tools/anfsd/anfsd.env"
  printf '# Your anfs organisations\norganizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  # anfsd: match says its args (agm redispatch); anything else recorded in anfsd.calls
  cat > "$T/anfsd" <<'SH'
#!/bin/sh
case "$1" in
  match) echo "match: $*"; exit 0 ;;
esac
printf '%s\n' "$*" >> "$STUB/anfsd.calls"
[ ! -f "$STUB/rc" ] || exit "$(cat "$STUB/rc")"
echo '{"status":"sent"}'
SH
  chmod +x "$T/anfsd"
  printf 'ANFS_ANFSD_BIN=%s\n' "$T/anfsd" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  for t in yq bash git; do ln -s "$(command -v "$t")" "$T/sys/$t"; done
  export PATH="$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  ST="$HOME/.local/state/anfs/tools/anfsd"
  MSG="$HOME/.local/state/anfs/tools/agm/messages"
  EVENTS="$HOME/.local/state/anfs/events"
  # two spaces with ids under the spaces root (anfs-dev is the fixtures' space), one without
  ORGS="$HOME/.local/share/anfs/organizations"  # a space <org>/<rest> at $ORGS/<org>/spaces/<rest> (anfs-384f5)
  mkdir -p "$ORGS/anfs-dev/spaces/sub" "$ORGS/acme/spaces" "$ORGS/noid/spaces"
  printf 'id: abcde23456\n' > "$ORGS/anfs-dev/spaces/space.yml"
  printf 'id: acmeacme23\n' > "$ORGS/acme/spaces/space.yml"
  printf 'name: noid\n' > "$ORGS/noid/spaces/space.yml"
  kv_fake
  NOW=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
  OLD=$(date -u -v-40d +%Y-%m-%dT%H:%M:%S.000Z 2>/dev/null || date -u -d '40 days ago' +%Y-%m-%dT%H:%M:%S.000Z)
  cd "$ORGS/anfs-dev/spaces"
}

# anfsd's state on the bus as agm's watch keeps it (published: from the fixtures under $ST)
load anfsd-state

am() { published; run --separate-stderr "$HOME/.local/bin/agm" message "$@" </dev/null; }

# The inbox's events (message.answered, message.sent: what anfsd acts on), one per line: subject
# actor scope kind verb|step via|job through|repos terminal reason
inboxed() {
  cat "$EVENTS"/*/*.jsonl 2>/dev/null | yq -p json -o tsv 'select(.type == "io.anfs.message.answered" or .type == "io.anfs.message.sent") |
    [.subject, .actor, (.source | sub("^/anfs/(spaces/)?"; "")), .data.kind, (.data.verb // .data.step), (.data.via // .data.job),
     (.data.through // .data.repos // "-"), (.data.terminal // "-"), (.data.reason // "-")]'
}

# anfsd running (its pid file names a live process), settling an approval as it would: once the
# answer is on the bus, <id>'s record gets settled and the outcome given (lines | separated)
# Usage: settles <id> <failed:true|false> <line>...
settles() {
  local id="$1" failed="$2"
  shift 2
  sleep 30 & echo "$!" > "$ST/anfsd.pid"
  LINES="$(printf '%s\n' "$@")" ID="$id" F="$failed" ST="$ST" EVENTS="$EVENTS" HELPER="$BATS_TEST_DIRNAME/anfsd-state.bash" bash -c '
    for i in $(seq 1 100); do
      if grep -qs "\"subject\":\"$ID\"" "$EVENTS"/*/*.jsonl; then
        f="$ST/approvals/$ID/approval.json"
        yq -i -p json -o json ".settled = \"now\" | .state = \"done\" | .outcome = {\"lines\": (strenv(LINES) | split(\"\n\") | map(select(. != \"\"))), \"failed\": (strenv(F) == \"true\")}" "$f"
        # anfsd publishes it and the watch keeps it
        source "$HELPER"; published
        exit 0
      fi
      sleep 0.05
    done' &
}

H40=$(printf 'b%.0s' {1..40})
B40=$(printf 'a%.0s' {1..40})
RUN1=01a16a00-0000-7000-8000-00000000aaa1
EV1=01a169de-e9bb-7000-8000-000000000001

# An approval: <id> <step> <state> [requested] [more JSON members]
approval() {
  local id="$1" step="$2" state="$3" req="${4:-$NOW}" more="${5:-}"
  mkdir -p "$ST/approvals/$id"
  cat > "$ST/approvals/$id/approval.json" <<JSON
{"id":"$id","step":"$step","state":"$state","space":"anfs-dev","space_id":"abcde23456","to":"person","policy":"person",
 "terminal":false,"run":"$RUN1","route":"fix-core-report","job":"fix-r-1","trigger":"$EV1","trigger_type":"source.pulled",
 "repos":[{"name":"core","origin":"$T/origin","main":"main","base":"$B40","head":"$H40","commits":3,"files":7,"source":"core"}],
 "packages":["anfs/pcm","anfs/anfs"],
 "commands":[["git","-C","$T/origin","merge","--ff-only","$H40"]],"requested":"$req"${more:+,$more}}
JSON
}

# A run record: <id> <state> [reason] [held] [submitted] [event] [subject]
runrec() {
  local id="$1" state="$2" reason="${3:-}" held="${4:-}" sub="${5:-$NOW}" ev="${6:-$EV1}" subj="${7:-r-1}"
  mkdir -p "$ST/runs/$id"
  cat > "$ST/runs/$id/run.json" <<JSON
{"id":"$id","route":"fix-core-report","space":"anfs-dev","space_id":"abcde23456","event":"$ev","event_type":"source.pulled",
 "subject":"$subj","actor":"shell:t","harness":"acme-agent","state":"$state",
 "reason":"$reason","held":"$held","held_since":"$sub","detail":"the event is 31h old (stale: 24h0m0s)","submitted":"$sub","ended":"$sub","summary":"Fixed it."}
JSON
  printf '{"specversion":"1.0","id":"%s","type":"io.anfs.source.pulled","data":{"title":"It broke"}}\n' "$ev" > "$ST/runs/$id/event.json"
}

# The event a redispatch finds by its id in the space's log (the month its id's time is in)
logged() {
  local month ms=$(( 16#${1:0:8}${1:9:4} ))
  TZ=UTC printf -v month '%(%Y-%m)T' $(( ms / 1000 ))
  mkdir -p "$EVENTS/abcde23456"
  printf '{"specversion":"1.0","id":"%s","source":"/anfs/spaces/abcde23456","type":"io.anfs.source.pulled","subject":"%s","time":"%s","datacontenttype":"application/json","actor":"shell:t","anfsv":1,"data":{}}\n' \
    "$1" "$2" "$NOW" >> "$EVENTS/abcde23456/$month.jsonl"
}

A1=01a16b00-0000-7000-8000-0000000a0001
A2=01a16b00-0000-7000-8000-0000000a0002
A3=01a16b00-0000-7000-8000-0000000a0003
A4=01a16b00-0000-7000-8000-0000000a0004

@test "ls: the space's approvals and unhandled work, from the files with anfsd down; --all; the list flags; --json; --to person" {
  rm "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"   # no anfsd at all: ls still reads
  approval "$A1" merge requested
  approval "$A2" install done
  approval "$A3" policy requested "$NOW" '"was":"merge=person,install=person,push=person","now":"merge=auto,install=person,push=person","terminal":true,"run":""'
  approval "$A4" merge refused "$OLD"
  runrec "$RUN1" auth-required
  # unhandled: a stale reject; a loop reject; a held run; a queue reject later handled by another
  # run (not work); a rate reject dismissed (gone from ls)
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  runrec 01a16a00-0000-7000-8000-0000000000b2 rejected loop "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e2 r-3
  runrec 01a16a00-0000-7000-8000-0000000000b3 submitted "" rate "$NOW" 01a169de-e9bb-7000-8000-0000000000e3 r-4
  runrec 01a16a00-0000-7000-8000-0000000000b4 rejected queue "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e4 r-5
  runrec 01a16a00-0000-7000-8000-0000000000b5 completed "" "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e4 r-5
  runrec 01a16a00-0000-7000-8000-0000000000b6 rejected rate "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e6 r-6
  echo '{"verb":"dismiss","actor":"shell:t"}' > "$ST/runs/01a16a00-0000-7000-8000-0000000000b6/dismissed.json"
  am ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 5 ]
  [[ "${lines[0]}" == "000a0001	approval	anfs-dev	person	merge core +3	"*"	requested" ]]
  [[ "${lines[1]}" == "000a0003	approval	anfs-dev	person	policy anfsd.approvals: merge=auto,install=person,push=person	"*"	requested (at a terminal)" ]]
  [[ "${lines[2]}" == "000000b1	unhandled	anfs-dev	person	source.pulled r-2 for fix-core-report (stale)	"*"	rejected" ]]
  [[ "${lines[3]}" == "000000b2	unhandled	anfs-dev	person	source.pulled r-3 for fix-core-report (loop)	"*"	rejected" ]]
  [[ "${lines[4]}" == "000000b3	unhandled	anfs-dev	person	source.pulled r-4 for fix-core-report (held: rate)	"*"	held" ]]
  # the same from below the space's directory, by SPACE, and as the person's
  cd "$ORGS/anfs-dev/spaces/sub"; am ls; [ "${#lines[@]}" -eq 5 ]
  cd "$HOME"
  am ls anfs-dev; [ "${#lines[@]}" -eq 5 ]
  am ls --to person; [ "${#lines[@]}" -eq 5 ]
  am ls --to anfs-dev; [ "${#lines[@]}" -eq 5 ]
  # another space has none of them; outside any space a SPACE or --to is needed
  am ls acme; [ "$status" -eq 0 ] && [ -z "$output" ]
  am ls; [ "$status" -eq 64 ] && [[ "$stderr" == *"no space at ."* ]]
  am ls nowhere; [ "$status" -eq 2 ]
  am ls noid; [ "$status" -eq 1 ] && [[ "$stderr" == *"has no id"* ]]
  am ls acme --to person; [ "$status" -eq 64 ]
  cd "$ORGS/anfs-dev/spaces"
  am ls --all
  [ "${#lines[@]}" -eq 7 ]
  [[ "$output" == *"000a0002	approval	anfs-dev	person	install anfs/pcm, anfs/anfs	"*"	done"* ]]
  [[ "$output" == *"000000b6	unhandled	anfs-dev	person	source.pulled r-6 for fix-core-report (rate)	"*"	dismissed"* ]]
  [[ "$output" != *"000a0004"* ]]   # older than 30 days
  am ls --space='lgat,lgat/*'
  [ -z "$output" ]
  am ls --kind=unhandled --status=rejected
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "000000b1	"* && "${lines[1]}" == "000000b2	"* ]]
  _ANFS_TABLE= am ls --json
  run yq -p json -o json -I0 '[.[] | [.message, .id, .kind, .step, .for, .state]] | (.[0], .[4])' <<< "$output"
  [ "${lines[0]}" = '["000a0001","'"$A1"'","approval","merge","person","requested"]' ]
  [ "${lines[1]}" = '["000000b3","01a16a00-0000-7000-8000-0000000000b3","unhandled","dispatch","person","held"]' ]
  # a delayed run that starts leaves by itself
  runrec 01a16a00-0000-7000-8000-0000000000b3 working "" "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e3 r-4
  am ls
  [ "${#lines[@]}" -eq 4 ]
  rm -rf "$ST"
  am ls
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "ls on a terminal ends with the count of the rows shown (N waiting; --all: N in the last 30 days, 0 when empty); piped and --json never" {
  approval "$A1" merge requested
  approval "$A2" install done
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  _ANFS_TABLE=aligned am ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 4 ]
  [[ "${lines[0]}" == "MESSAGE "*"STATUS" ]]
  [ "${lines[3]}" = "2 waiting" ]
  _ANFS_TABLE=aligned am ls --all
  [ "${lines[4]}" = "3 in the last 30 days" ]
  _ANFS_TABLE=aligned am ls --space='lgat,lgat/*'
  [ "$output" = "0 waiting" ]
  _ANFS_TABLE=aligned am ls --step=merge
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[2]}" = "1 waiting" ]
  _ANFS_TABLE= am ls
  [ "${#lines[@]}" -eq 2 ] && [[ "$output" != *waiting* ]]
  _ANFS_TABLE= am ls --json
  [[ "$output" == "["*"]" && "$output" != *waiting* ]]
  rm -rf "$ST"
  _ANFS_TABLE=aligned am ls
  [ "$output" = "0 waiting" ]
}

@test "show: an approval's step and why it is yours, the trigger, the run, the repos, verify, the exact commands, what follows, how to answer" {
  git init -q -b main "$T/origin"
  approval "$A1" merge requested "$NOW" '"then":["install: ppm install anfs/pcm -y"],"by_hand":["core: containers/ui changed: pcm down ui && pcm up ui, by hand"],"space_yml":["core: spaces/space.yml (approvals)"],"verify":{"argv":["agm","job","run","fix-r-1","core","--","packages/core/tests/all"],"exit":0,"log":"verify.log"}'
  printf 'core aaaaaaa..bbbbbbb\nbbbbbbb fix it\n' > "$ST/approvals/$A1/commits.txt"
  printf 'core\n x | 2 +-\n' > "$ST/approvals/$A1/diffstat.txt"
  printf '$ agm job run fix-r-1 core\n747 passed\nexit 0\n' > "$ST/approvals/$A1/verify.log"
  runrec "$RUN1" auth-required
  am show 000a0001
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "${lines[0]}" = "Name: $A1" ]
  [ "${lines[1]}" = "Kind: approval" ]
  [ "${lines[2]}" = "Step: merge (yours: person)" ]
  [[ "$output" == *$'\nFor: person\n'* ]]
  [[ "$output" == *$'\nTrigger: source.pulled r-1 "It broke" ('"$EV1)"* ]]
  [[ "$output" == *$'\nRun: '"$RUN1 (route fix-core-report in anfs-dev (acme-agent), auth-required)"* ]]
  [[ "$output" == *$'\nSummary:\n  Fixed it.'* ]]
  [[ "$output" == *$'\nRepos:\n  - core aaaaaaa..bbbbbbb  3 commits, 7 files  ('*"source core; would expire: gone (no branch fix-r-1))"* ]]
  [[ "$output" == *$'\nCommits:\n  core aaaaaaa..bbbbbbb\n  bbbbbbb fix it'* ]]
  [[ "$output" == *$'\nWARNING: this merge changes a space.yml (what agents may do, who answers):\n  core: spaces/space.yml (approvals)'* ]]
  [[ "$output" == *$'\nVerify: agm job run fix-r-1 core -- packages/core/tests/all: exit 0'*"747 passed"* ]]
  [[ "$output" == *$'\nApprove runs:\n  git -C '"$T/origin merge --ff-only $H40"$'\n\nBy hand'* ]]
  [[ "$output" == *$'\nBy hand (anfsd does not):\n  - core: containers/ui changed'* ]]
  [[ "$output" == *$'\nThen (each its own approval):\n  - install: ppm install anfs/pcm -y'* ]]
  [[ "$output" == *$'\nAnswer: agm message answer 000a0001 approve|refuse\n'* ]]
  am --json show 000a0001
  run yq -p json -r '.kind + " " + .approval.step + " " + .run.state + " " + (.verify_tail | length | tostring)' <<< "$output"
  [ "$output" = "approval merge auth-required 3" ]
  # a policy: the values, terminal only
  approval "$A3" policy requested "$NOW" '"was":"merge=person,install=person,push=person","now":"merge=auto,install=person,push=person","terminal":true,"run":""'
  am show 000a0003
  [[ "$output" == *$'\nTerminal: answered only at a terminal: agm message answer 000a0003 approve, the id typed back\n'* ]]
  [[ "$output" == *$'\nPolicy of anfs-dev:\n  In force: merge=person,install=person,push=person\n  The file: merge=auto,install=person,push=person'* ]]
  # unhandled work
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  am show 000000b1
  [ "${lines[0]}" = "Name: 01a16a00-0000-7000-8000-0000000000b1 (unhandled dispatch work)" ]
  [[ "$output" == *$'\nState: rejected (stale: the event is 31h old'* ]]
  [[ "$output" == *$'\nAnswer: agm message answer 000000b1 redispatch [--note TEXT]|dismiss [--reason TEXT] (redispatch: a run after all; dismiss: nobody will)'* ]]
  am --json show 000000b1
  [ "$(yq -p json -r '.kind + " " + .run.state' <<< "$output")" = "unhandled rejected" ]
  am show ffffffff
  [ "$status" -eq 2 ]
  am show 'x;y'
  [ "$status" -eq 64 ]
}

@test "answer approve: asks (no terminal: 77), -y puts message.answered on the bus with the actor, in the approval's space; --through; --via ui; --wait" {
  export ANFS_EVENT_LOG=on
  approval "$A1" merge requested
  am answer 000a0001 approve
  [ "$status" -eq 77 ]
  [ -z "$(inboxed)" ]
  am answer 000a0001 approve -y
  [ "$status" -eq 0 ]
  [[ "$output$stderr" == *"anfsd is not running, it acts on it at its start"* ]]
  [ "$(inboxed)" = "$A1	shell:t	abcde23456	approval	approve	cli	-	-	-" ]
  rm -r "$EVENTS"
  ANFS_ACTOR=acme-agent:5a52abcd am answer 000a0001 approve -y --through install --via ui
  [ "$(inboxed)" = "$A1	acme-agent:5a52abcd	abcde23456	approval	approve	ui	install	-	-" ]
  rm -r "$EVENTS"
  am answer 000a0001 approve -y --through deploy
  [ "$status" -eq 64 ]
  am answer 000a0001 approve -y --via mail
  [ "$status" -eq 64 ]
  am answer ffffffff approve -y
  [ "$status" -eq 2 ]
  am answer 000a0001 merge -y
  [ "$status" -eq 64 ]
  # the verb is the kind's
  am answer 000a0001 dismiss -y
  [ "$status" -eq 2 ] && [[ "$stderr" == *"is an approval: approve or refuse it"* ]]
  am answer 000a0001 approve -y --wait soon
  [ "$status" -eq 64 ]
  [ -z "$(inboxed)" ]
  # the event log off: nothing written, said, exit 1
  ANFS_EVENT_LOG=off am answer 000a0001 approve -y
  [ "$status" -eq 1 ] && [[ "$stderr" == *"the answer not written (the event log is off"* ]]
  # --wait: what anfsd kept in the record once it settled it, and exit 1 when a step failed
  settles "$A1" true "merged core f98e452..6d5753b (fast-forward)" "install failed: boom"
  am answer 000a0001 approve -y
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "merged core f98e452..6d5753b (fast-forward)" ]
  [ "${lines[1]}" = "install failed: boom" ]
  # answered: not waiting
  am answer 000a0001 refuse -y
  [ "$status" -eq 1 ] && [[ "$stderr" == *"is done, not waiting"* ]]
  approval "$A2" merge requested
  settles "$A2" false "merged core f98e452..6d5753b (fast-forward)"
  ANFS_JSON=1 am answer 000a0002 approve -y
  [ "$status" -eq 0 ]
  [ "$output" = '{"id":"'"$A2"'","answer":"approve","status":"settled","failed":false,"lines":["merged core f98e452..6d5753b (fast-forward)"]}' ]
  # nobody settles it: still running, how to look
  approval "$A4" merge requested
  am answer 000a0004 approve -y --wait 1
  [ "$status" -eq 0 ] && [[ "$output" == "still running after 1s: merge 000a0004 (agm message show 000a0004; anfs bus logs anfsd"* ]]
  kill "$(cat "$ST/anfsd.pid")" 2>/dev/null || true
}

@test "answer approve of a policy, or a push under push: person, or --through push: typed back at a terminal here; -y, the toolkit API and no terminal: 77, nothing written" {
  export ANFS_EVENT_LOG=on
  approval "$A3" policy requested "$NOW" '"terminal":true,"was":"merge=person","now":"merge=auto"'
  am answer 000a0003 approve -y
  [ "$status" -eq 77 ] && [[ "$stderr" == *"-y does not answer the policy change of anfs-dev (merge=person -> merge=auto)"* ]]
  ANFS_RPC=1 am answer 000a0003 approve
  [ "$status" -eq 77 ] && [[ "$stderr" == *"answered only at a terminal"* ]]
  am answer 000a0003 approve
  [ "$status" -eq 77 ] && [[ "$stderr" == *"answered only at a terminal, and there is none"* ]]
  approval "$A1" merge requested
  am answer 000a0001 approve --through push -y
  [ "$status" -eq 77 ] && [[ "$stderr" == *"merge 000a0001 through push"* ]]
  [ -z "$(inboxed)" ]
  # refusing one needs no terminal
  am answer 000a0003 refuse -y --reason no
  [ "$status" -eq 0 ]
  [ "$(inboxed)" = "$A3	shell:t	abcde23456	approval	refuse	cli	-	-	no" ]
  # at a terminal (a pty), the id typed back: terminal=true; another id: not given
  command -v script >/dev/null || skip "no script(1) for a pty"
  rm -r "$EVENTS"
  approval "$A3" policy requested "$NOW" '"terminal":true,"was":"merge=person","now":"merge=auto"'
  tty_answer() {
    # typed once the prompt is up; stdin kept open until agm is done (EOF would reach the pty first)
    if [[ "$(uname)" == Darwin ]]; then { sleep 1; printf '%s\n' "$1"; sleep 2; } | script -q /dev/null "$HOME/.local/bin/agm" message answer 000a0003 approve --wait 0
    else { sleep 1; printf '%s\n' "$1"; sleep 2; } | script -qec "$HOME/.local/bin/agm message answer 000a0003 approve --wait 0" /dev/null
    fi
  }
  run tty_answer nope0000
  [[ "$output" == *"Type 000a0003 to approve it"* && "$output" == *"not given (the id was not typed back)"* ]]
  [ -z "$(inboxed)" ]
  run tty_answer 000a0003
  [ "$(inboxed)" = "$A3	shell:t	abcde23456	approval	approve	cli	-	true	-" ]
}

@test "answer refuse --reason; dismiss --reason; redispatch through agm redispatch (--again for stale and loop, an outcome; --note); send --ask on the bus" {
  export ANFS_EVENT_LOG=on
  approval "$A1" merge requested
  am answer 000a0001 refuse --reason "not this way" -y
  [ "$status" -eq 0 ]
  [ "$(inboxed)" = "$A1	shell:t	abcde23456	approval	refuse	cli	-	-	not this way" ]
  rm -r "$EVENTS"
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  runrec 01a16a00-0000-7000-8000-0000000000b3 submitted "" rate "$NOW" 01a169de-e9bb-7000-8000-0000000000e3 r-4
  am answer 000000b1 dismiss --reason "old news"
  [ "$status" -eq 77 ]
  am answer 000000b1 dismiss --reason "old news" -y
  [ "$status" -eq 0 ]
  [ "$(inboxed)" = "01a16a00-0000-7000-8000-0000000000b1	shell:t	abcde23456	unhandled	dismiss	cli	-	-	old news" ]
  rm -r "$EVENTS"
  am answer 000000b1 approve -y
  [ "$status" -eq 2 ] && [[ "$stderr" == *"is unhandled work: redispatch or dismiss it"* ]]
  # dismissed (anfsd's dismissed.json): not again
  echo '{"verb":"dismiss","actor":"shell:t"}' > "$ST/runs/01a16a00-0000-7000-8000-0000000000b3/dismissed.json"
  # redispatch: agm's own, a request for anfsd (stale: --again)
  logged 01a169de-e9bb-7000-8000-0000000000e1 r-2
  logged 01a169de-e9bb-7000-8000-0000000000e3 r-4
  am answer 000000b1 redispatch -y --note "look again"
  [ "$status" -eq 0 ]
  # the request a key in agm's bucket (anfs-1e99h Q7)
  run yq -p json -o tsv '[(.event | from_json | .id), .route, .again, .note]' "$KV"/agm/session.create.testhost.*
  [ "$output" = "01a169de-e9bb-7000-8000-0000000000e1	fix-core-report	true	look again" ]
  rm "$KV"/agm/session.create.testhost.*
  rm -r "$EVENTS"
  # send --ask: message.sent of kind approval, in the space at . (its id the approval's), with the
  # job's directory and the repos asked, else every repo of the job (anfs-1e99h Q9)
  local jd="$HOME/.local/share/anfs/organizations/anfs/jobs/hand-1"
  mkdir -p "$jd" && printf 'branch: hand-1\nrepos:\n  - {name: core}\n  - {name: stack}\n  - {name: docs}\n' > "$jd/.job.yml"
  am send --to person --ask merge --job hand-1 --repo core --repo stack
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  run inboxed
  [[ "$output" =~ ^01[0-9a-f-]{34}$'\t'"shell:t	abcde23456	approval	merge	hand-1	core stack	-	-"$ ]]
  id=$(cut -f1 <<< "$output")
  [ "$(cat "$EVENTS"/*/*.jsonl | yq -p json -r 'select(.subject == "'"$id"'") | .data.job_dir')" = "$jd" ]
  am send --to person --ask merge --job hand-1
  [[ "$output$stderr" == *": merge of hand-1 asked of the person (agm message show "*", once anfsd records it)"* ]]
  am send --to person --ask merge --job hand-1 --repo nope
  [ "$status" -eq 64 ] && [[ "$stderr" == *"job hand-1 has no repo 'nope'"* ]]
  am send --to person --ask merge --job hand-2
  [ "$status" -ne 0 ] && [[ "$stderr" == *"no job 'hand-2'"* ]]
  rm -r "$EVENTS"
  cd "$T"
  am send --to person --ask merge --job hand-1
  [ "$status" -eq 0 ]
  [[ "$(inboxed)" == *"	shell:t	machine	approval	merge	hand-1	core stack docs	-	-" ]]
  am send --to person --ask deploy --job hand-1
  [ "$status" -eq 64 ]
  am send --to person --ask merge
  [ "$status" -eq 64 ]
  am send --to person --ask merge --job 'a b'
  [ "$status" -eq 64 ]
  am send --to anfs-dev --ask merge --job hand-1
  [ "$status" -eq 64 ]
  am send --to person hello
  [ "$status" -eq 64 ]
}

# A run record anfsd ended with an outcome: <id> <state> <reason> <outcome> <detail> <event> <subject>
outrec() {
  local id="$1" state="$2" reason="$3" out="$4" det="$5" ev="$6" subj="$7"
  mkdir -p "$ST/runs/$id"
  cat > "$ST/runs/$id/run.json" <<JSON
{"id":"$id","route":"fix-core-report","space":"anfs-dev","space_id":"abcde23456","event":"$ev","event_type":"source.pulled",
 "subject":"$subj","actor":"shell:t","harness":"acme-agent","state":"$state",
 "reason":"$reason","job":"fix-$subj","submitted":"$NOW","ended":"$NOW","summary":"Tried.","verdict":"fixed","verdict_reason":"the flag",
 "redispatch_by":"anfsd","outcome":"$out","outcome_detail":"$det"}
JSON
  printf '{"specversion":"1.0","id":"%s","type":"io.anfs.source.pulled","data":{"title":"It broke"}}\n' "$ev" > "$ST/runs/$id/event.json"
}

@test "outcomes: a verify: that failed again and a needs-decision are unhandled (failed, decide); a redispatched one is not; show tails verify.log; dismiss" {
  outrec 01a16a00-0000-7000-8000-0000000000c1 failed verify inbox "verify failed again: exit 3: the tests broke" 01a169de-e9bb-7000-8000-0000000000f1 r-7
  printf '$ agm job run fix-r-7 core -- packages/core/tests/all\nnot ok 3 it\n12 passed, 1 failed\nexit 3\n' > "$ST/runs/01a16a00-0000-7000-8000-0000000000c1/verify.log"
  outrec 01a16a00-0000-7000-8000-0000000000c2 completed "" inbox "needs-decision: keep the flag?" 01a169de-e9bb-7000-8000-0000000000f2 r-8
  outrec 01a16a00-0000-7000-8000-0000000000c3 failed verify redispatched "verify failed: exit 3" 01a169de-e9bb-7000-8000-0000000000f3 r-9
  am ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "000000c1	unhandled	anfs-dev	person	source.pulled r-7 for fix-core-report (verify failed again: exit 3: the tests broke)	"*"	failed" ]]
  [[ "${lines[1]}" == "000000c2	unhandled	anfs-dev	person	source.pulled r-8 for fix-core-report (needs-decision: keep the flag?)	"*"	decide" ]]
  _ANFS_TABLE= am show 000000c1
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nState: failed (verify; yours: verify failed again: exit 3: the tests broke)\n'* ]]
  [[ "$output" == *$'\nVerdict: fixed (the flag)\n'* ]]
  [[ "$output" == *$'\nRedispatched by: anfsd\n'* ]]
  [[ "$output" == *$'\n  12 passed, 1 failed'* ]]
  [[ "$output" == *"(redispatch: in the same job, the note its prompt's last part; dismiss: nobody will)"* ]]
  logged 01a169de-e9bb-7000-8000-0000000000f2 r-8
  am answer 000000c2 redispatch --note "keep it" -y
  [ "$status" -eq 0 ]
  run yq -p json -o tsv '[(.event | from_json | .id), .again, .note]' "$KV"/agm/session.create.testhost.*
  [ "$output" = "01a169de-e9bb-7000-8000-0000000000f2	true	keep it" ]
  ANFS_EVENT_LOG=on am answer 000000c1 dismiss --reason "by hand" -y
  [ "$status" -eq 0 ]
  [ "$(inboxed)" = "01a16a00-0000-7000-8000-0000000000c1	shell:t	abcde23456	unhandled	dismiss	cli	-	-	by hand" ]
  am answer 000000c3 dismiss -y
  [ "$status" -eq 2 ]
}

@test "ANFS_RUN set: approve, refuse, redispatch, dismiss and --ask refused, nothing on the bus; reads and a note's done are fine" {
  export ANFS_EVENT_LOG=on
  approval "$A1" merge requested
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  export ANFS_RUN=01a16a00-0000-7000-8000-00000000ffff
  for c in "answer 000a0001 approve -y" "answer 000a0001 refuse -y" "answer 000000b1 redispatch -y" "answer 000000b1 dismiss -y" "send --to person --ask merge --job j"; do
    am $c
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"refused: ANFS_RUN is set"*"a run cannot"* ]]
  done
  [ -z "$(inboxed)" ] && [ ! -d "$ST/redispatch" ]
  am ls
  [ "$status" -eq 0 ]
  am send --to acme "a run's report" --kind report
  [ "$status" -eq 0 ]
  cd "$ORGS/acme/spaces"
  am ls
  id=$(cut -f1 <<< "$output")
  am answer "$id" done
  [ "$status" -eq 0 ]
}

@test "in a job's sandbox: answer and send --ask refused in one line, nothing in the sandbox's event log; reads go on (anfs-1e99h Q11)" {
  export ANFS_EVENT_LOG=on ANFS_AGM_SANDBOX=sb-1 _ANFS_UNIT_USER_HOME="$HOME"
  approval "$A1" merge requested
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  local c
  for c in "answer 000a0001 approve -y" "answer 000a0001 refuse -y" "answer 000000b1 dismiss -y" "answer 000000b1 redispatch -y" "send --to person --ask merge --job j"; do
    am $c
    [ "$status" -eq 1 ] || { echo "$c: $status $stderr"; false; }
    [[ "$stderr" == "anfs: agm message "*" refused: this shell is in job sb-1's sandbox"*"leave the job first (cd)" ]] || { echo "$c: $stderr"; false; }
  done
  [ -z "$(inboxed)" ] && [ ! -e "$KV/agm" ]
  am ls
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 2 ]
  # a HOME of its own (a test's) is no sandbox's
  _ANFS_UNIT_USER_HOME="$T/elsewhere" am answer 000a0001 refuse -y
  [ "$status" -eq 0 ]
}

@test "send a note or a report to a space's coordinator: kept by agm, message.sent in its log; ls, show, answer done (once), message.answered" {
  export ANFS_EVENT_LOG=on
  cd "$ORGS/anfs-dev/spaces/sub"
  ANFS_ACTOR=agent:abcd1234 am send --to acme "agm apply drops a skill" "in lgat"
  [ "$status" -eq 0 ]
  [[ "$output" == *": note to acme's coordinator (agm message show "*")"* ]]
  [ "$(ls "$MSG" | wc -l | tr -d ' ')" = 1 ]
  f=$(ls "$MSG"/*.json); id=$(basename "$f" .json)
  run yq -p json -o tsv '[.id, .kind, .to, .to_id, .from, .from_space, .text]' "$f"
  [ "$output" = "$id	note	acme	acmeacme23	agent:abcd1234	anfs-dev	agm apply drops a skill in lgat" ]
  # message.sent in acme's log, subject the message, its first line
  run yq -p json -o tsv '[.type, .subject, .actor, .data.kind, .data.from, .data.summary]' "$EVENTS"/acmeacme23/*.jsonl
  [ "$output" = "io.anfs.message.sent	$id	agent:abcd1234	note	agent:abcd1234	agm apply drops a skill in lgat" ]
  # a report from stdin, from a run's session (its actor: from)
  printf 'It broke\n\nSteps: run x\n' | ANFS_ACTOR=acme-agent:0000aaa1 run --separate-stderr "$HOME/.local/bin/agm" message send --to acme --kind report -
  [ "$status" -eq 0 ]
  # the coordinator's list: in acme, both, the oldest first; not the person's; not anfs-dev's
  cd "$ORGS/acme/spaces"
  am ls
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "${id: -8}	note	acme	coordinator	agent:abcd1234: agm apply drops a skill in lgat	"*"	new" ]]
  [[ "${lines[1]}" == *"	report	acme	coordinator	acme-agent:0000aaa1: It broke	"*"	new" ]]
  am ls --to person; [ -z "$output" ]
  am ls anfs-dev; [ -z "$output" ]
  am ls --kind=report; [ "${#lines[@]}" -eq 1 ]
  am show "${id: -8}"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: $id" ]
  [ "${lines[1]}" = "Kind: note" ]
  [[ "$output" == *$'\nFor: coordinator (of acme)\nFrom: agent:abcd1234 (in anfs-dev)\n'* ]]
  [[ "$output" == *$'\nState: new\n'* ]]
  [[ "$output" == *$'\nText:\n  agm apply drops a skill in lgat\n'* ]]
  [[ "$output" == *$'\nAnswer: agm message answer '"${id: -8}"' done [--reason TEXT]'* ]]
  am --json show "${id: -8}"
  [ "$(yq -p json -r '.kind + " " + .message.to + " " + (.answer == null | tostring)' <<< "$output")" = "note acme true" ]
  am answer "${id: -8}" approve
  [ "$status" -eq 2 ] && [[ "$stderr" == *"is a note: done is its answer"* ]]
  am answer "${id: -8}" done --reason "filed as lgat-x1y2z"
  [ "$status" -eq 0 ]
  [[ "$output" == "${id: -8}: done" ]]
  am answer "${id: -8}" done
  [ "$status" -eq 1 ] && [[ "$stderr" == *"answered already"* ]]
  run yq -p json -o tsv '[.type, .subject, .data.verb, .data.reason]' "$EVENTS"/acmeacme23/*.jsonl
  [ "${lines[2]}" = "io.anfs.message.answered	$id	done	filed as lgat-x1y2z" ]
  am ls
  [ "${#lines[@]}" -eq 1 ]
  am ls --all
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == *"	done" ]]
  am show "${id: -8}"
  [[ "$output" == *$'\nState: done\nAnswered: by shell:t (at '*': filed as lgat-x1y2z)'* ]]
  # what send refuses
  am send --to acme
  [ "$status" -eq 64 ]
  am send --to acme --kind memo hi
  [ "$status" -eq 64 ]
  am send hi
  [ "$status" -eq 64 ]
  am send --to nowhere hi
  [ "$status" -eq 2 ]
  am send --to noid hi
  [ "$status" -eq 1 ]
  am send --to acme --job j hi
  [ "$status" -eq 64 ]
}

@test "the toolkit API: list, show and count are reads; answer and send refused under --grant read, run under --grant write" {
  unset _ANFS_TABLE
  approval "$A1" merge requested
  cd "$HOME"
  # anfs rpc runs agm as a package's tool (meta: {rpc: true}): its cache of them (no ppm tracker
  # here, so never made again)
  mkdir -p "$HOME/.local/state/anfs/rpc"
  printf 'agm\tanfs/agm\n' > "$HOME/.local/state/anfs/rpc/declared"
  published
  run bash -c 'printf "%s\n" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"agm.message.list\",\"params\":{\"to\":\"person\"}}" "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"agm.message.show\",\"params\":{\"id\":\"000a0001\"}}" \
    "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"agm.message.answer\",\"params\":{\"id\":\"000a0001\",\"verb\":\"approve\",\"yes\":true}}" "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"agm.message.send\",\"params\":{\"to\":\"acme\",\"text\":[\"hi\"]}}" \
    "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"agm.message.count\"}" |
    "$HOME/.local/bin/anfs" rpc --grant read'
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == '{"jsonrpc":"2.0","id":1,"result":[{"message":"000a0001",'* ]]
  [[ "${lines[1]}" == '{"jsonrpc":"2.0","id":2,"result":{"kind":"approval","approval":{"id":"'"$A1"'"'* ]]
  [ "${lines[2]}" = '{"jsonrpc":"2.0","id":3,"error":{"code":-32002,"message":"refused: a write method (answer) under the read grant"}}' ]
  [ "${lines[3]}" = '{"jsonrpc":"2.0","id":4,"error":{"code":-32002,"message":"refused: a write method (send) under the read grant"}}' ]
  [[ "${lines[4]}" == '{"jsonrpc":"2.0","id":5,"result":{"v":1,"total":0,'* ]]
  [ -z "$(inboxed)" ]
  # under --grant write the answer goes on the bus; its result the answer's JSON
  run bash -c 'printf "%s\n" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"agm.message.answer\",\"params\":{\"id\":\"000a0001\",\"verb\":\"approve\",\"yes\":true}}" | ANFS_EVENT_LOG=on "$HOME/.local/bin/anfs" rpc --grant write'
  [ "${lines[0]}" = '{"jsonrpc":"2.0","id":1,"result":[{"result":{"id":"'"$A1"'","answer":"approve","status":"waiting"}}]}' ]
  [[ "$(inboxed)" == "$A1	shell:t	abcde23456	approval	approve	cli	-	-	-" ]]
}

@test "count: anfsd's summary key as agm's watch keeps it (--json, the prompt hook's one file read, and ANFS_JSON), the empty one without; text per space (anfs-1e99h Q7)" {
  am count --json
  [ "$status" -eq 0 ] && [ "$output" = '{"v":1,"total":0,"spaces":{}}' ]
  S='{"v":1,"total":3,"spaces":{"abcde23456":{"space":"acme","approvals":2,"unhandled":1,"oldest":"2026-10-24T09:00:00Z","items":["merge core +3","install anfs/pcm"]}}}'
  summary_is "$S"
  am count --json
  [ "$output" = "$S" ]
  ANFS_JSON=1 am count
  [ "$output" = "$S" ]
  ANFS_JSON= am count
  [ "$status" -eq 0 ]
  [[ "$output" == *acme*"2 approval(s), 1 unhandled"*"since 2026-10-24T09:00:00Z: merge core +3, install anfs/pcm"* ]]
  [[ "$output$stderr" == *"3 waiting"* ]]
  summary_is nope
  am count --json
  [ "$output" = '{"v":1,"total":0,"spaces":{}}' ]
  # no copy (the watch has not run): the empty one
  rm -r "$HOME/.local/state/anfs/tools/agm/anfsd"
  run --separate-stderr "$HOME/.local/bin/agm" message count --json </dev/null
  [ "$status" -eq 0 ] && [ "$output" = '{"v":1,"total":0,"spaces":{}}' ]
}

@test "agm message alone is the group's help; with only flags it lists" {
  approval "$A1" merge requested
  am
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: agm message <COMMAND>"*list*show*answer*send*count* ]]
  am --all
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 1 ]
}
