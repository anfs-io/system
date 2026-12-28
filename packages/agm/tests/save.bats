#!/usr/bin/env bats
# agm __save save|restore (lib/anfs/tools/agm/save.sh; anfs-r161v): agm's part of anfs service down --save
# and up --saved, its state in the file _ANFS_SERVICE_STATE. It works through agm's own commands,
# here a fake agm (_AGM_SAVE_AGM) that answers dispatch show and session list from files and says
# what it was asked; a fake ppm answers the harnesses' declarations. A temp HOME; never the bus,
# the session host or a harness.
# Run: timeout 300 bats packages/agm/tests/save.bats </dev/null

load ../../core/tests/not
load ../../core/tests/orgs

unset ANFS_JOB _ANFS_JOB_SAID ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_SERVICE_STATE $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  CORE="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  T=$(cd "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON
  export ANFS_LOG=off ANFS_EVENT_LOG=off GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=t@t
  [[ "$HOME" == "$T"/* ]] || return 1
  ORGS="$XDG_DATA_HOME/anfs/organizations" STUB="$T/stub"
  mkdir -p "$HOME/.local/bin" "$HOME/.config/anfs" "$STUB" "$T/bin"
  export ANFS_LIB="$(cd "$CORE/distro/lib/anfs" && pwd)" STUB
  AGM="$CORE/packages/agm/home/.local/bin/agm"
  mkdir -p "$T/sys"
  for c in bash yq jq git; do ln -s "$(command -v "$c")" "$T/sys/$c"; done
  export PATH="$T/bin:$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  org acme
  mkdir -p "$ORGS/acme/spaces/tech"
  # the fake agm: dispatch show from $STUB/dispatch, session list from $STUB/sessions (host) and
  # $STUB/headless, session show's status from $STUB/status-<name> (default idle)
  cat > "$T/bin/fake-agm" <<'FAKE'
#!/bin/sh
echo "agm $*" >> "$STUB/calls"
case "$1 $2" in
  "dispatch show") cat "$STUB/dispatch" ;;
  "dispatch pause") echo '{"status":"paused","paused":true,"reason":"anfs service down --save: up --saved resumes it"}' > "$STUB/dispatch" ;;
  "dispatch resume") echo '{"status":"not paused","paused":false}' > "$STUB/dispatch" ;;
  "session list") case " $* " in *" --headless "*) cat "$STUB/headless" 2>/dev/null || echo '[]' ;; *) cat "$STUB/sessions" ;; esac ;;
  "session show") printf '{"status":"%s"}\n' "$(cat "$STUB/status-$3" 2>/dev/null || echo idle)" ;;
  "session create") [ -f "$STUB/create-fails" ] && exit 1 ;;
esac
exit 0
FAKE
  # ppm: the harness h1, its command and its continue words
  cat > "$T/bin/ppm" <<'FAKE'
#!/bin/sh
echo '[{"package":"mine/h1","status":"installed","value":"{\"name\":\"h1\",\"command\":\"h1cmd\",\"start\":{\"continue\":[\"--continue\"]}}"}]'
FAKE
  chmod +x "$T/bin/"*
  export _AGM_SAVE_AGM="$T/bin/fake-agm" ANFS_AGM_SAVE_WAIT=2 _AGM_SAVE_POLL=1
  echo '{"status":"not paused","paused":false}' > "$STUB/dispatch"
  printf '[{"session":"acme/tech/1","name":"acmetech-k3f9","space":"acme/tech","harness":"h1","host":"sh1","status":"idle","model":"opus"},{"session":"0a1b2c3d","host":"headless","state":"completed"}]\n' > "$STUB/sessions"
  export _ANFS_SERVICE_STATE="$T/state.json"
  : > "$_ANFS_SERVICE_STATE"
}

agm() { "$AGM" "$@"; }

@test "save: dispatch, the host's sessions with their directory; pause, wait, remove" {
  run agm __save save -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(jq -r '.dispatch.paused' "$_ANFS_SERVICE_STATE")" = false ]
  [ "$(jq -r '.sessions | length' "$_ANFS_SERVICE_STATE")" = 1 ]
  [ "$(jq -r '.sessions[0].name' "$_ANFS_SERVICE_STATE")" = acmetech-k3f9 ]
  [ "$(jq -r '.sessions[0].dir' "$_ANFS_SERVICE_STATE")" = "$ORGS/acme/spaces/tech" ]
  [ "$(jq -r '.sessions[0].model' "$_ANFS_SERVICE_STATE")" = opus ]
  # in that order: paused, waited for, removed
  grep -n '' "$STUB/calls" | grep -E 'dispatch pause|session wait|session remove' > "$T/o"
  [[ "$(sed -n 1p "$T/o")" == *"dispatch pause --reason anfs service down --save"* ]]
  [[ "$(sed -n 2p "$T/o")" == *"session wait acmetech-k3f9 --timeout"* ]]
  [[ "$(sed -n 3p "$T/o")" == *"session remove acmetech-k3f9 -y"* ]]
}

@test "save -n: what it would do, nothing paused or removed" {
  run agm __save save -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"acme/tech/1"*"remove"*"plan"* ]] || { echo "$output"; false; }
  [[ "$output" == *"dispatch.pause"*"update"*"plan"* ]]
  not grep -qE 'dispatch pause|session remove|session wait' "$STUB/calls"
}

@test "save: paused already stays paused, and is not paused again" {
  echo '{"status":"paused","paused":true,"reason":"the person'"'"'s"}' > "$STUB/dispatch"
  run agm __save save -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  not grep -q 'dispatch pause' "$STUB/calls"
  [ "$(jq -r '.dispatch.paused' "$_ANFS_SERVICE_STATE")" = true ]
}

@test "save: a session still working: refused, nothing removed, dispatch resumed" {
  echo working > "$STUB/status-acmetech-k3f9"
  run agm __save save -y </dev/null
  [ "$status" -eq 75 ] || { echo "$output"; false; }
  [[ "$output" == *"still working"* ]]
  not grep -q 'session remove' "$STUB/calls"
  grep -q 'dispatch resume' "$STUB/calls"
}

@test "save: a headless session working past the wait: refused" {
  printf '[{"session":"0a1b2c3d","host":"headless","state":"working"}]\n' > "$STUB/headless"
  run agm __save save -y </dev/null
  [ "$status" -eq 75 ] || { echo "$output"; false; }
  [[ "$output" == *"headless session(s) still working"* ]]
  not grep -q 'session remove' "$STUB/calls"
}

@test "save: a job mid-merge (a rebase in its worktree): refused before anything" {
  git init -q -b main "$T/clone" && echo x > "$T/clone/f" && git -C "$T/clone" add -A && git -C "$T/clone" commit -qm init
  mkdir -p "$ORGS/acme/jobs/navy"
  printf 'branch: navy\n' > "$ORGS/acme/jobs/navy/.job.yml"
  git -C "$T/clone" worktree add -q -b navy "$ORGS/acme/jobs/navy/clone"
  mkdir -p "$(git -C "$ORGS/acme/jobs/navy/clone" rev-parse --absolute-git-dir)/rebase-merge"
  run agm __save save -y </dev/null
  [ "$status" -eq 75 ] || { echo "$output"; false; }
  [[ "$output" == *"navy"*"refused"*"mid-merge: clone, a rebase"* ]] || { echo "$output"; false; }
  not grep -q 'dispatch' "$STUB/calls"
}

@test "save: a coordinator outside the session host is recorded and said, never stopped" {
  local L="$HOME/.local/state/anfs/leases/acmetech22"
  mkdir -p "$L"
  local now pst
  now=$(date -u +%Y-%m-%dT%H:%M:%SZ) pst=$(LC_ALL=C ps -o lstart= -p $$ | tr -s ' ' | sed 's/^ //; s/ $//')
  printf '{"v":1,"space":"acmetech22","spacepath":"acme/tech","claim":"c1","holder":{"actor":"h1:12345678","kind":"h1","session":"12345678-aaaa","pid":%s,"pstart":"%s"},"state":"listening","claimed":"%s","renewed":"%s","ttl":90,"work_ttl":7200}\n' \
    "$$" "$pst" "$now" "$now" > "$L/coordinator.json"
  run agm __save save -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(jq -r '.outside[0].space' "$_ANFS_SERVICE_STATE")" = acme/tech ]
  [ "$(jq -r '.outside[0].harness' "$_ANFS_SERVICE_STATE")" = h1 ]
  [[ "$output" == *"acme/tech"*"skip"*"outside the session host"* ]] || { echo "$output"; false; }
}

@test "restore: the sessions again, --continue in their directory; dispatch resumed as it ran" {
  run agm __save save -y </dev/null
  [ "$status" -eq 0 ]
  : > "$STUB/calls"
  run agm __save restore -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -qx "agm session create h1 --dir $ORGS/acme/spaces/tech --space acme/tech --model opus --continue -y" "$STUB/calls"
  grep -q 'dispatch resume' "$STUB/calls"
}

@test "restore: each session in its saved space, whatever ANFS_SPACE the run has (pigeon)" {
  run agm __save save -y </dev/null
  : > "$STUB/calls"
  ANFS_SPACE=other/space run agm __save restore -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q "agm session create h1 --dir $ORGS/acme/spaces/tech --space acme/tech " "$STUB/calls"
}

@test "restore: paused when saved stays paused: never a resume" {
  echo '{"status":"paused","paused":true,"reason":"the person"}' > "$STUB/dispatch"
  run agm __save save -y </dev/null
  : > "$STUB/calls"
  run agm __save restore -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  not grep -q 'dispatch resume' "$STUB/calls"
  [[ "$output" == *"dispatch.pause"*"keep"* ]]
}

@test "restore: ran when saved, paused since by another: left paused" {
  run agm __save save -y </dev/null
  echo '{"status":"paused","paused":true,"reason":"the person again"}' > "$STUB/dispatch"
  : > "$STUB/calls"
  run agm __save restore -y </dev/null
  [ "$status" -eq 0 ]
  not grep -q 'dispatch resume' "$STUB/calls"
  [[ "$output" == *"paused since by another"* ]]
}

@test "restore -n: the plan, nothing created or resumed" {
  run agm __save save -y </dev/null
  : > "$STUB/calls"
  run agm __save restore -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"agm session create h1 --dir"*"--continue"* ]]
  not grep -qE 'session create|dispatch resume' "$STUB/calls"
}

@test "restore: the sessions outside the host listed with the line that resumes each" {
  printf '{"dispatch":{"paused":true,"status":"paused"},"sessions":[],"outside":[{"space":"acme/tech","harness":"h1","dir":"%s"}]}\n' "$ORGS/acme/spaces/tech" > "$_ANFS_SERVICE_STATE"
  run agm __save restore -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"cd $ORGS/acme/spaces/tech && h1cmd --continue"* ]] || { echo "$output"; false; }
}

@test "restore: a session that cannot start again fails, the rest go on" {
  run agm __save save -y </dev/null
  touch "$STUB/create-fails"
  run agm __save restore -y </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"failed"* ]]
  grep -q 'dispatch resume' "$STUB/calls"
}

@test "without _ANFS_SERVICE_STATE, or a phase it does not know: 64" {
  run env -u _ANFS_SERVICE_STATE "$AGM" __save save </dev/null
  [ "$status" -eq 64 ]
  run agm __save other </dev/null
  [ "$status" -eq 64 ]
}

@test "session create --continue: the harness's continue words after its command" {
  run agm session create --help </dev/null
  [[ "$output" == *"--continue"* ]]
}
