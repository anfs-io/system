#!/usr/bin/env bats
# agm message (lib/agm/message.sh): ls and show of approvals and
# unhandled work from fixture records as anfsd leaves them (approvals/<id>/approval.json and its
# files; runs/<id>/run.json), read through anfsd's library with anfsd down; the answers through a
# stub anfsd that records its argv (the inbox path, whose checks are anfsd's own Go tests);
# redispatch through agm's own (a stub anfsd's match); notes sent, listed, shown and answered in
# agm's state, with message.sent and message.answered in the recipient space's log; the toolkit
# API's grants. A temp HOME; PATH is the stubs, yq, bash, git and the system's.
# Run: bats packages/agm/tests/message.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFSD_BIN ANFS_ACTOR ANFS_AS ANFS_RUN ANFS_RPC AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_TABLE=tsv USER=t STUB="$T/stub"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.config/anfsd" "$HOME/.config/agm" "$STUB" "$T/sys"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  mkdir -p "$HOME/.local/lib/anfs.d" && ln -s "$REPO/packages/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  ln -s "$REPO/distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$REPO/packages/agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  ln -s "$REPO/packages/agm/home/.local/lib/agm" "$HOME/.local/lib/agm"
  ln -s "$REPO/packages/agm/home/.config/agm/agm.env" "$HOME/.config/agm/agm.env"
  # anfsd's library (anfs/anfsd's ~/.local/lib/anfsd): agm's way to its state (anfs-72pd1)
  ln -s "$REPO/packages/anfsd/home/.local/lib/anfsd" "$HOME/.local/lib/anfsd"
  ln -s "$REPO/packages/anfsd/home/.config/anfsd/anfsd.env" "$HOME/.config/anfsd/anfsd.env"
  printf '# Your anfs organisations\norganizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  # anfsd: inbox's argv, one per line, then exit $STUB/rc (0); match says its args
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
  printf 'ANFSD_BIN=%s\n' "$T/anfsd" > "$HOME/.config/anfsd/anfsd.local.env"
  for t in yq bash git; do ln -s "$(command -v "$t")" "$T/sys/$t"; done
  export PATH="$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  ST="$HOME/.local/state/anfsd"
  MSG="$HOME/.local/state/agm/messages"
  EVENTS="$HOME/.local/state/anfs/events"
  # two spaces with ids under the spaces root (anfs-dev is the fixtures' space), one without
  SPACES="$HOME/.local/share/anfs/spaces"
  mkdir -p "$SPACES/anfs-dev/sub" "$SPACES/acme" "$SPACES/noid"
  printf 'id: abcde23456\n' > "$SPACES/anfs-dev/space.yml"
  printf 'id: acmeacme23\n' > "$SPACES/acme/space.yml"
  printf 'name: noid\n' > "$SPACES/noid/space.yml"
  NOW=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
  OLD=$(date -u -v-40d +%Y-%m-%dT%H:%M:%S.000Z 2>/dev/null || date -u -d '40 days ago' +%Y-%m-%dT%H:%M:%S.000Z)
  cd "$SPACES/anfs-dev"
}

am() { run --separate-stderr "$HOME/.local/bin/agm" message "$@" </dev/null; }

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
 "terminal":false,"run":"$RUN1","rule":"fix-core-report","job":"fix-r-1","trigger":"$EV1","trigger_type":"source.updated",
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
{"id":"$id","rule":"fix-core-report","space":"anfs-dev","space_id":"abcde23456","event":"$ev","event_type":"source.updated",
 "subject":"$subj","actor":"shell:t","role":"maintainer","address":"anfs-dev/maintainer","harness":"acme-agent","state":"$state",
 "reason":"$reason","held":"$held","held_since":"$sub","detail":"the event is 31h old (stale: 24h0m0s)","submitted":"$sub","ended":"$sub","summary":"Fixed it."}
JSON
  printf '{"specversion":"1.0","id":"%s","type":"io.anfs.source.updated","data":{"title":"It broke"}}\n' "$ev" > "$ST/runs/$id/event.json"
}

# The event a redispatch finds by its id in the space's log (the month its id's time is in)
logged() {
  local month ms=$(( 16#${1:0:8}${1:9:4} ))
  TZ=UTC printf -v month '%(%Y-%m)T' $(( ms / 1000 ))
  mkdir -p "$EVENTS/abcde23456"
  printf '{"specversion":"1.0","id":"%s","source":"/anfs/spaces/abcde23456","type":"io.anfs.source.updated","subject":"%s","time":"%s","datacontenttype":"application/json","actor":"shell:t","anfsv":1,"data":{}}\n' \
    "$1" "$2" "$NOW" >> "$EVENTS/abcde23456/$month.jsonl"
}

A1=01a16b00-0000-7000-8000-0000000a0001
A2=01a16b00-0000-7000-8000-0000000a0002
A3=01a16b00-0000-7000-8000-0000000a0003
A4=01a16b00-0000-7000-8000-0000000a0004

@test "ls: the space's approvals and unhandled work, from the files with anfsd down; --all; the list flags; --json; --to person" {
  rm "$HOME/.config/anfsd/anfsd.local.env"   # no anfsd at all: ls still reads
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
  [[ "${lines[2]}" == "000000b1	unhandled	anfs-dev	person	source.updated r-2 for fix-core-report (stale)	"*"	rejected" ]]
  [[ "${lines[3]}" == "000000b2	unhandled	anfs-dev	person	source.updated r-3 for fix-core-report (loop)	"*"	rejected" ]]
  [[ "${lines[4]}" == "000000b3	unhandled	anfs-dev	person	source.updated r-4 for fix-core-report (held: rate)	"*"	held" ]]
  # the same from below the space's directory, by SPACE, and as the person's
  cd "$SPACES/anfs-dev/sub"; am ls; [ "${#lines[@]}" -eq 5 ]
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
  cd "$SPACES/anfs-dev"
  am ls --all
  [ "${#lines[@]}" -eq 7 ]
  [[ "$output" == *"000a0002	approval	anfs-dev	person	install anfs/pcm, anfs/anfs	"*"	done"* ]]
  [[ "$output" == *"000000b6	unhandled	anfs-dev	person	source.updated r-6 for fix-core-report (rate)	"*"	dismissed"* ]]
  [[ "$output" != *"000a0004"* ]]   # older than 30 days
  am ls --space='lgat,lgat/*'
  [ -z "$output" ]
  am ls --kind=unhandled --status=rejected
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "000000b1	"* && "${lines[1]}" == "000000b2	"* ]]
  ANFS_TABLE= am ls --json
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
  ANFS_TABLE=aligned am ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 4 ]
  [[ "${lines[0]}" == "MESSAGE "*"STATUS" ]]
  [ "${lines[3]}" = "2 waiting" ]
  ANFS_TABLE=aligned am ls --all
  [ "${lines[4]}" = "3 in the last 30 days" ]
  ANFS_TABLE=aligned am ls --space='lgat,lgat/*'
  [ "$output" = "0 waiting" ]
  ANFS_TABLE=aligned am ls --step=merge
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[2]}" = "1 waiting" ]
  ANFS_TABLE= am ls
  [ "${#lines[@]}" -eq 2 ] && [[ "$output" != *waiting* ]]
  ANFS_TABLE= am ls --json
  [[ "$output" == "["*"]" && "$output" != *waiting* ]]
  rm -rf "$ST"
  ANFS_TABLE=aligned am ls
  [ "$output" = "0 waiting" ]
}

@test "show: an approval's step and why it is yours, the trigger, the run, the repos, verify, the exact commands, what follows, how to answer" {
  git init -q -b main "$T/origin"
  approval "$A1" merge requested "$NOW" '"then":["install: ppm install anfs/pcm -y"],"by_hand":["core: containers/ui changed: pcm down ui && pcm up ui, by hand"],"space_yml":["core: spaces/space.yml (approvals)"],"verify":{"argv":["agm","work","run","fix-r-1","core","--","packages/core/tests/all"],"exit":0,"log":"verify.log"}'
  printf 'core aaaaaaa..bbbbbbb\nbbbbbbb fix it\n' > "$ST/approvals/$A1/commits.txt"
  printf 'core\n x | 2 +-\n' > "$ST/approvals/$A1/diffstat.txt"
  printf '$ agm work run fix-r-1 core\n747 passed\nexit 0\n' > "$ST/approvals/$A1/verify.log"
  runrec "$RUN1" auth-required
  am show 000a0001
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "${lines[0]}" = "Name: $A1" ]
  [ "${lines[1]}" = "Kind: approval" ]
  [ "${lines[2]}" = "Step: merge (yours: person)" ]
  [[ "$output" == *$'\nFor: person\n'* ]]
  [[ "$output" == *$'\nTrigger: source.updated r-1 "It broke" ('"$EV1)"* ]]
  [[ "$output" == *$'\nRun: '"$RUN1 (rule fix-core-report, anfs-dev/maintainer (acme-agent), auth-required)"* ]]
  [[ "$output" == *$'\nSummary:\n  Fixed it.'* ]]
  [[ "$output" == *$'\nRepos:\n  - core aaaaaaa..bbbbbbb  3 commits, 7 files  ('*"source core; would expire: gone (no branch fix-r-1))"* ]]
  [[ "$output" == *$'\nCommits:\n  core aaaaaaa..bbbbbbb\n  bbbbbbb fix it'* ]]
  [[ "$output" == *$'\nWARNING: this merge changes a space.yml (what agents may do, who answers):\n  core: spaces/space.yml (approvals)'* ]]
  [[ "$output" == *$'\nVerify: agm work run fix-r-1 core -- packages/core/tests/all: exit 0'*"747 passed"* ]]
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

@test "answer approve: asks (no terminal: 77), -y answers through anfsd inbox with the actor; --through; --via ui; --wait" {
  approval "$A1" merge requested
  am answer 000a0001 approve
  [ "$status" -eq 77 ]
  [ ! -f "$STUB/anfsd.calls" ]
  am answer 000a0001 approve -y
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor shell:t --via cli --wait 60" ]
  rm "$STUB/anfsd.calls"
  ANFS_ACTOR=acme-agent:5a52abcd am answer 000a0001 approve -y --through install --via ui
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor acme-agent:5a52abcd --via ui --wait 60 --through install" ]
  am answer 000a0001 approve -y --through deploy
  [ "$status" -eq 64 ]
  am answer ffffffff approve -y
  [ "$status" -eq 2 ]
  am answer 000a0001 merge -y
  [ "$status" -eq 64 ]
  # the verb is the kind's
  am answer 000a0001 dismiss -y
  [ "$status" -eq 2 ] && [[ "$stderr" == *"is an approval: approve or refuse it"* ]]
  rm "$STUB/anfsd.calls"
  am answer 000a0001 approve -y --wait 0
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor shell:t --via cli --wait 0" ]
  am answer 000a0001 approve -y --wait soon
  [ "$status" -eq 64 ]
  # what anfsd inbox answer says (the outcome) and its exit pass through
  printf '#!/bin/sh\necho "merged core f98e452..6d5753b (fast-forward)"\necho "install failed: boom"\nexit 1\n' > "$T/anfsd"
  am answer 000a0001 approve -y
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "merged core f98e452..6d5753b (fast-forward)" ]
  [ "${lines[1]}" = "install failed: boom" ]
}

@test "answer approve of a policy, or a push under push: person: no y/N here, anfsd asks at the terminal; its 77 passed on" {
  approval "$A3" policy requested "$NOW" '"terminal":true'
  echo 77 > "$STUB/rc"
  am answer 000a0003 approve -y
  [ "$status" -eq 77 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A3 approve --actor shell:t --via cli --wait 60 -y" ]
  rm "$STUB/anfsd.calls" "$STUB/rc"
  am answer 000a0003 approve
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A3 approve --actor shell:t --via cli --wait 60" ]
  approval "$A1" merge requested
  rm "$STUB/anfsd.calls"
  am answer 000a0001 approve --through push
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor shell:t --via cli --wait 60 --through push" ]
}

@test "answer refuse --reason; dismiss --reason; redispatch through agm redispatch (--again for stale and loop, an outcome; --note); send --ask" {
  approval "$A1" merge requested
  am answer 000a0001 refuse --reason "not this way" -y
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 refuse --actor shell:t --via cli --wait 60 --reason not this way" ]
  rm "$STUB/anfsd.calls"
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  runrec 01a16a00-0000-7000-8000-0000000000b3 submitted "" rate "$NOW" 01a169de-e9bb-7000-8000-0000000000e3 r-4
  am answer 000000b1 dismiss --reason "old news"
  [ "$status" -eq 77 ]
  am answer 000000b1 dismiss --reason "old news" -y
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer 01a16a00-0000-7000-8000-0000000000b1 dismiss --actor shell:t --via cli --reason old news" ]
  am answer 000000b1 approve -y
  [ "$status" -eq 2 ] && [[ "$stderr" == *"is unhandled work: redispatch or dismiss it"* ]]
  # redispatch: agm's own, a request for anfsd (stale: --again)
  logged 01a169de-e9bb-7000-8000-0000000000e1 r-2
  logged 01a169de-e9bb-7000-8000-0000000000e3 r-4
  am answer 000000b1 redispatch -y --note "look again"
  [ "$status" -eq 0 ]
  run yq -p json -o tsv '[(.event | from_json | .id), .rule, .again, .note]' "$ST"/redispatch/*.json
  [ "$output" = "01a169de-e9bb-7000-8000-0000000000e1	fix-core-report	true	look again" ]
  rm "$ST"/redispatch/*.json
  am answer 000000b3 redispatch -y
  [ "$status" -eq 0 ]
  run yq -p json -o tsv '[(.event | from_json | .id), .again]' "$ST"/redispatch/*.json
  [ "$output" = "01a169de-e9bb-7000-8000-0000000000e3	false" ]
  # send --ask: anfsd inbox ask, in the space at . (by id and path)
  rm "$STUB/anfsd.calls"
  am send --to person --ask merge --job hand-1 --repo core --repo stack
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox ask merge --job hand-1 --actor shell:t --repo core --repo stack --space abcde23456 --space-path anfs-dev" ]
  rm "$STUB/anfsd.calls"
  cd "$T"
  am send --to person --ask merge --job hand-1
  [ "$(cat "$STUB/anfsd.calls")" = "inbox ask merge --job hand-1 --actor shell:t" ]
  am send --to person --ask deploy --job hand-1
  [ "$status" -eq 64 ]
  am send --to person --ask merge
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
{"id":"$id","rule":"fix-core-report","space":"anfs-dev","space_id":"abcde23456","event":"$ev","event_type":"source.updated",
 "subject":"$subj","actor":"shell:t","role":"maintainer","address":"anfs-dev/maintainer","harness":"acme-agent","state":"$state",
 "reason":"$reason","job":"fix-$subj","submitted":"$NOW","ended":"$NOW","summary":"Tried.","verdict":"fixed","verdict_reason":"the flag",
 "redispatch_by":"anfsd","outcome":"$out","outcome_detail":"$det"}
JSON
  printf '{"specversion":"1.0","id":"%s","type":"io.anfs.source.updated","data":{"title":"It broke"}}\n' "$ev" > "$ST/runs/$id/event.json"
}

@test "outcomes: a verify: that failed again and a needs-decision are unhandled (failed, decide); a redispatched one is not; show tails verify.log; dismiss" {
  outrec 01a16a00-0000-7000-8000-0000000000c1 failed verify inbox "verify failed again: exit 3: the tests broke" 01a169de-e9bb-7000-8000-0000000000f1 r-7
  printf '$ agm work run fix-r-7 core -- packages/core/tests/all\nnot ok 3 it\n12 passed, 1 failed\nexit 3\n' > "$ST/runs/01a16a00-0000-7000-8000-0000000000c1/verify.log"
  outrec 01a16a00-0000-7000-8000-0000000000c2 completed "" inbox "needs-decision: keep the flag?" 01a169de-e9bb-7000-8000-0000000000f2 r-8
  outrec 01a16a00-0000-7000-8000-0000000000c3 failed verify redispatched "verify failed: exit 3" 01a169de-e9bb-7000-8000-0000000000f3 r-9
  am ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "000000c1	unhandled	anfs-dev	person	source.updated r-7 for fix-core-report (verify failed again: exit 3: the tests broke)	"*"	failed" ]]
  [[ "${lines[1]}" == "000000c2	unhandled	anfs-dev	person	source.updated r-8 for fix-core-report (needs-decision: keep the flag?)	"*"	decide" ]]
  ANFS_TABLE= am show 000000c1
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nState: failed (verify; yours: verify failed again: exit 3: the tests broke)\n'* ]]
  [[ "$output" == *$'\nVerdict: fixed (the flag)\n'* ]]
  [[ "$output" == *$'\nRedispatched by: anfsd\n'* ]]
  [[ "$output" == *$'\n  12 passed, 1 failed'* ]]
  [[ "$output" == *"(redispatch: in the same job, the note its prompt's last part; dismiss: nobody will)"* ]]
  logged 01a169de-e9bb-7000-8000-0000000000f2 r-8
  am answer 000000c2 redispatch --note "keep it" -y
  [ "$status" -eq 0 ]
  run yq -p json -o tsv '[(.event | from_json | .id), .again, .note]' "$ST"/redispatch/*.json
  [ "$output" = "01a169de-e9bb-7000-8000-0000000000f2	true	keep it" ]
  am answer 000000c1 dismiss --reason "by hand" -y
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer 01a16a00-0000-7000-8000-0000000000c1 dismiss --actor shell:t --via cli --reason by hand" ]
  am answer 000000c3 dismiss -y
  [ "$status" -eq 2 ]
}

@test "ANFS_RUN set: approve, refuse, redispatch, dismiss and --ask refused, nothing asked of anfsd; reads and a note's done are fine" {
  approval "$A1" merge requested
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  export ANFS_RUN=01a16a00-0000-7000-8000-00000000ffff
  for c in "answer 000a0001 approve -y" "answer 000a0001 refuse -y" "answer 000000b1 redispatch -y" "answer 000000b1 dismiss -y" "send --to person --ask merge --job j"; do
    am $c
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"refused: ANFS_RUN is set"*"a run cannot"* ]]
  done
  [ ! -f "$STUB/anfsd.calls" ] && [ ! -d "$ST/redispatch" ]
  am ls
  [ "$status" -eq 0 ]
  am send --to acme "a run's report" --kind report
  [ "$status" -eq 0 ]
  cd "$SPACES/acme"
  am ls
  id=$(cut -f1 <<< "$output")
  am answer "$id" done
  [ "$status" -eq 0 ]
}

@test "send a note or a report to a space's coordinator: kept by agm, message.sent in its log; ls, show, answer done (once), message.answered" {
  export ANFS_EVENT_LOG=on
  cd "$SPACES/anfs-dev/sub"
  ANFS_ACTOR=agent:abcd1234 am send --to acme "agm sync drops a skill" "in lgat"
  [ "$status" -eq 0 ]
  [[ "$output" == *": note to acme's coordinator (agm message show "*")"* ]]
  [ "$(ls "$MSG" | wc -l | tr -d ' ')" = 1 ]
  f=$(ls "$MSG"/*.json); id=$(basename "$f" .json)
  run yq -p json -o tsv '[.id, .kind, .to, .to_id, .from, .from_space, .text]' "$f"
  [ "$output" = "$id	note	acme	acmeacme23	agent:abcd1234	anfs-dev	agm sync drops a skill in lgat" ]
  # message.sent in acme's log, subject the message, its first line
  run yq -p json -o tsv '[.type, .subject, .actor, .data.kind, .data.from, .data.summary]' "$EVENTS"/acmeacme23/*.jsonl
  [ "$output" = "io.anfs.message.sent	$id	agent:abcd1234	note	agent:abcd1234	agm sync drops a skill in lgat" ]
  # a report from stdin, as an agent's role (ANFS_AS: from)
  printf 'It broke\n\nSteps: run x\n' | ANFS_AS=anfs-dev/coordinator run --separate-stderr "$HOME/.local/bin/agm" message send --to acme --kind report -
  [ "$status" -eq 0 ]
  # the coordinator's list: in acme, both, the oldest first; not the person's; not anfs-dev's
  cd "$SPACES/acme"
  am ls
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "${id: -8}	note	acme	coordinator	agent:abcd1234: agm sync drops a skill in lgat	"*"	new" ]]
  [[ "${lines[1]}" == *"	report	acme	coordinator	anfs-dev/coordinator: It broke	"*"	new" ]]
  am ls --to person; [ -z "$output" ]
  am ls anfs-dev; [ -z "$output" ]
  am ls --kind=report; [ "${#lines[@]}" -eq 1 ]
  am show "${id: -8}"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: $id" ]
  [ "${lines[1]}" = "Kind: note" ]
  [[ "$output" == *$'\nFor: coordinator (of acme)\nFrom: agent:abcd1234 (in anfs-dev)\n'* ]]
  [[ "$output" == *$'\nState: new\n'* ]]
  [[ "$output" == *$'\nText:\n  agm sync drops a skill in lgat\n'* ]]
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

@test "the toolkit API: list, show and summary are reads; answer and send refused under --grant read, run under --grant write" {
  unset ANFS_TABLE
  approval "$A1" merge requested
  cd "$HOME"
  # anfs rpc runs agm as a package's tool (meta: {rpc: true}): its cache of them (no ppm tracker
  # here, so never made again)
  mkdir -p "$HOME/.local/state/anfs/rpc"
  printf 'agm\tanfs/agm\n' > "$HOME/.local/state/anfs/rpc/declared"
  run bash -c 'printf "%s\n" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"agm.message.list\",\"params\":{\"to\":\"person\"}}" "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"agm.message.show\",\"params\":{\"id\":\"000a0001\"}}" \
    "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"agm.message.answer\",\"params\":{\"id\":\"000a0001\",\"verb\":\"approve\",\"yes\":true}}" "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"agm.message.send\",\"params\":{\"to\":\"acme\",\"text\":[\"hi\"]}}" \
    "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"agm.message.summary\"}" |
    "$HOME/.local/bin/anfs" rpc --grant read'
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == '{"jsonrpc":"2.0","id":1,"result":[{"message":"000a0001",'* ]]
  [[ "${lines[1]}" == '{"jsonrpc":"2.0","id":2,"result":{"kind":"approval","approval":{"id":"'"$A1"'"'* ]]
  [ "${lines[2]}" = '{"jsonrpc":"2.0","id":3,"error":{"code":-32002,"message":"refused: a write method (answer) under the read grant"}}' ]
  [ "${lines[3]}" = '{"jsonrpc":"2.0","id":4,"error":{"code":-32002,"message":"refused: a write method (send) under the read grant"}}' ]
  [[ "${lines[4]}" == '{"jsonrpc":"2.0","id":5,"result":{"v":1,"total":0,'* ]]
  [ ! -f "$STUB/anfsd.calls" ]
  # under --grant write the answer goes on, under --json, which the answer passes on to anfsd
  run bash -c 'printf "%s\n" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"agm.message.answer\",\"params\":{\"id\":\"000a0001\",\"verb\":\"approve\",\"yes\":true}}" | "$HOME/.local/bin/anfs" rpc --grant write'
  [[ "${lines[0]}" == '{"jsonrpc":"2.0","id":1,"result":'* ]]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor shell:t --via cli --wait 60 --json" ]
}

@test "summary: anfsd's summary.json as it is (--json, the prompt hook's fast read, and ANFS_JSON), the empty one without; text per space" {
  am summary --json
  [ "$status" -eq 0 ] && [ "$output" = '{"v":1,"total":0,"spaces":{}}' ]
  mkdir -p "$ST/inbox"
  printf '%s\n' '{"v":1,"total":3,"spaces":{"abcde23456":{"space":"acme","approvals":2,"unhandled":1,"oldest":"2026-10-24T09:00:00Z","items":["merge core +3","install anfs/pcm"]}}}' > "$ST/inbox/summary.json"
  am summary --json
  [ "$output" = "$(cat "$ST/inbox/summary.json")" ]
  ANFS_JSON=1 am summary
  [ "$output" = "$(cat "$ST/inbox/summary.json")" ]
  ANFS_JSON= am summary
  [ "$status" -eq 0 ]
  [[ "$output" == *acme*"2 approval(s), 1 unhandled"*"since 2026-10-24T09:00:00Z: merge core +3, install anfs/pcm"* ]]
  [[ "$output$stderr" == *"3 waiting"* ]]
  echo 'nope' > "$ST/inbox/summary.json"
  am summary --json
  [ "$output" = '{"v":1,"total":0,"spaces":{}}' ]
  # no anfsd's library here: the empty one
  rm "$HOME/.local/lib/anfsd"
  am summary --json
  [ "$status" -eq 0 ] && [ "$output" = '{"v":1,"total":0,"spaces":{}}' ]
}

@test "agm message alone is the group's help; with only flags it lists" {
  approval "$A1" merge requested
  am
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: agm message <COMMAND>"*list*show*answer*send*summary* ]]
  am --all
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 1 ]
}
