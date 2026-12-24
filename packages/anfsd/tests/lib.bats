#!/usr/bin/env bats
# anfsd's library (home/.local/lib/anfsd/anfsd.sh, anfs-72pd1): the operations a tool above anfsd
# does on its state with anfsd down (agm's run, pause and long-running agent commands, whose own
# suites run them through agm), sourced as agm sources it, against files the tests make. A temp
# HOME; the stand-in anfsd is a process that notes its signals.
# Run: bats packages/anfsd/tests/lib.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFSD_BIN "${!ANFSD_@}"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfsd"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  LIBDIR="$REPO/packages/anfsd/home/.local/lib/anfsd"
  ln -s "$LIBDIR" "$HOME/.local/lib/anfsd"
  STATE="$HOME/.local/state/anfsd"
}

teardown() {
  [[ -z "${SLEEPER:-}" ]] || kill "$SLEEPER" 2>/dev/null || true
}

# bash with lib/anfs's paths and events and anfsd's library loaded (as agm has them), running <code>
lib() {
  run --separate-stderr bash -c 'source "$1/bash.sh"; source "$1/paths.sh"; source "$1/log.sh"; source "$1/events.sh"
    source "$(anfs_lib_dir anfsd)/anfsd.sh"; eval "$2"' _ "$ANFS_LIB" "$1" </dev/null
}

# a stand-in anfsd noting each SIGHUP and SIGUSR1 into $T/signals; its pid in anfsd.pid
sleeper() {
  bash -c 'trap "echo hup >> \"$1\"" HUP; trap "echo usr1 >> \"$1\"" USR1; while :; do sleep 0.1; done' _ "$T/signals" </dev/null >/dev/null 2>&1 &
  SLEEPER=$!
  mkdir -p "$STATE" && echo "$SLEEPER" > "$STATE/anfsd.pid"
}

@test "pid, reload, wake: anfsd's pid while it runs, SIGHUP and SIGUSR1 to it; 1 when it does not run" {
  lib 'anfsd_pid || echo none; anfsd_reload || echo none'
  [ "$status" -eq 0 ] && [ "$output" = $'none\nnone' ]
  mkdir -p "$STATE" && echo 999999 > "$STATE/anfsd.pid"
  lib 'anfsd_pid || echo gone'
  [ "$output" = gone ]
  sleeper
  lib 'anfsd_reload && echo "$REPLY"; anfsd_wake && echo "$REPLY"'
  [ "$status" -eq 0 ] && [ "$output" = "$SLEEPER"$'\n'"$SLEEPER" ]
  for _ in $(seq 50); do [[ "$(cat "$T/signals" 2>/dev/null)" == *usr1* ]] && break; sleep 0.1; done
  grep -qx hup "$T/signals" && grep -qx usr1 "$T/signals"
}

@test "pause, paused, resume: the flag's first line (since, by, why); already paused is 1 with its line; resume SIGHUPs" {
  lib 'anfsd_paused || echo "not paused"; anfsd_resume || echo "was not"'
  [ "$output" = $'not paused\nwas not' ]
  lib 'anfsd_pause shell:t "the spend looks wrong" && anfsd_paused && echo "$REPLY"'
  [ "$status" -eq 0 ] && [[ "$output" =~ ^since\ 20[0-9-]+T[0-9:]+Z\ by\ shell:t:\ the\ spend\ looks\ wrong$ ]]
  [ "$(cat "$STATE/paused")" = "$output" ]
  lib 'anfsd_pause shell:u again || echo "already: $REPLY"'
  [[ "$output" == "already: since "*" by shell:t: the spend looks wrong" ]]
  sleeper
  lib 'anfsd_resume && echo resumed'
  [ "$output" = resumed ] && [ ! -e "$STATE/paused" ]
  for _ in $(seq 50); do [[ -f "$T/signals" ]] && break; sleep 0.1; done
  grep -qx hup "$T/signals"
}

@test "agent wish and state: up and down replace each other (0700); the record as a line; none is 1; unreadable" {
  lib 'anfsd_agent_state abcde23456 coordinator || echo "rc $?"'
  [ "$output" = $'-\t-\t-\t-\t-\t-\t-\t-\t-\t-\nrc 1' ]
  lib 'anfsd_agent_wish abcde23456 coordinator up shell:t && anfsd_agent_state abcde23456 coordinator || true'
  d="$STATE/agents/abcde23456/coordinator"
  [[ "$(cat "$d/up")" =~ ^up\ 20[0-9-]+T[0-9:]+Z\ by\ shell:t$ ]] && [ ! -e "$d/down" ]
  [ "$(stat -f %Lp "$d" 2>/dev/null || stat -c %a "$d")" = 700 ]
  [[ "$output" == *$'\tup' ]]
  lib 'anfsd_agent_wish abcde23456 coordinator down "shell:t (attach)"'
  [[ "$(cat "$d/down")" == "down "*" by shell:t (attach)" ]] && [ ! -e "$d/up" ]
  printf '{"state":"running","pid":42,"restarts":1,"spent_usd":0.5,"updated":"u","since":"s","session":"blocked","waiting":"a question"}\n' > "$d/state.json"
  lib 'anfsd_agent_state abcde23456 coordinator'
  [ "$status" -eq 0 ] && [ "$output" = $'running\t42\t1\t-\t0.5\tu\ts\tblocked\ta question\tdown' ]
  echo '{not json' > "$d/state.json"
  lib 'anfsd_agent_state abcde23456 coordinator'
  [ "$status" -eq 0 ] && [[ "$output" == $'unreadable\t'* ]]
  lib 'anfsd_agent_wish abcde23456 coordinator sideways shell:t || echo "rc $?"'
  [ "$output" = "rc 64" ]
  lib 'anfsd_agent_log abcde23456 coordinator || echo none'
  [ "$output" = none ]
  echo "a turn" > "$d/out.log"
  lib 'anfsd_agent_log abcde23456 coordinator; anfsd_agent_home abcde23456 coordinator; echo "$REPLY"'
  [ "$output" = $'a turn\n'"$d" ]
}

@test "runs: the records as TSV, a run by its last 8 (none 1, several 2), its records, pending spool bytes, cancel" {
  local a=01a16a00-0000-7000-8000-00000000aaa1 b=01a16a00-0000-7000-8000-00000000aab1
  lib 'anfsd_runs; anfsd_run_find 0000aaa1 || echo "rc $?"'
  [ "$output" = "rc 1" ]
  mkdir -p "$STATE/runs/$a/events/abcde23456" "$STATE/runs/$b"
  printf '{"id":"%s","state":"working","rule":"r","role":"m","space":"s","harness":"h","submitted":"t","cost_usd":0.25,"cost_estimated":true}\n' "$a" > "$STATE/runs/$a/run.json"
  printf '{"id":"%s","state":"completed","rule":"r","role":"m","space":"s","harness":"h","submitted":"t","job":"j"}\n' "$b" > "$STATE/runs/$b/run.json"
  echo '{"type":"x"}' > "$STATE/runs/$a/event.json"
  printf '0123456789' > "$STATE/runs/$a/events/abcde23456/2026-12.jsonl"
  echo '{"abcde23456/2026-12.jsonl":4}' > "$STATE/runs/$a/cursors.json"
  lib 'anfsd_runs'
  [ "${lines[0]}" = "$a"$'\tworking\t-\tr\tm\ts\th\t-\tt\t-\t-\t-\t-\t-\t-\t~0.25' ] || { echo "$output"; false; }
  [ "${lines[1]}" = "$b"$'\tcompleted\t-\tr\tm\ts\th\tj\tt\t-\t-\t-\t-\t-\t-\t-' ]
  lib 'anfsd_run_find 0000aaa1 && echo "$REPLY"; anfsd_run_find 1 || echo "rc $? $REPLY"'
  [ "$output" = "$a"$'\nrc 2 2' ]
  lib 'anfsd_run_read '"$a"' event; anfsd_run_read '"$a"' log || echo "no log $?"; anfsd_run_has '"$a"' record && echo has; anfsd_run_read '"$a"' nope || echo "rc $?"; anfsd_run_read ../x record || echo "rc $?"'
  [ "$output" = $'{"type":"x"}\nno log 1\nhas\nrc 64\nrc 1' ] || { echo "$output"; false; }
  lib 'anfsd_run_pending '"$a"'; echo "$REPLY"; anfsd_run_where '"$a"'; echo "$REPLY"; anfsd_run_cancel '"$a"' shell:t'
  [ "$output" = $'6\n'"$STATE/runs/$a" ]
  [ "$(cat "$STATE/runs/$a/cancel")" = shell:t ]
  lib 'anfsd_run_cancel 01a16a00-0000-7000-8000-00000000ffff shell:t || echo "rc $?"'
  [ "$output" = "rc 1" ]
}

@test "redispatch request: the event line, rule, by, again and note as one JSON file (0700 directory); no note left out" {
  lib 'anfsd_redispatch_request "{\"id\":\"e\"}" fix shell:t true "look again" && echo "$REPLY"'
  [ "$status" -eq 0 ] && [[ "$output" == "$STATE/redispatch/"*.json ]]
  [ "$(yq -p json -o json -I0 . "$output")" = '{"event":"{\"id\":\"e\"}","rule":"fix","by":"shell:t","again":true,"note":"look again"}' ]
  [ "$(stat -f %Lp "$STATE/redispatch" 2>/dev/null || stat -c %a "$STATE/redispatch")" = 700 ]
  rm "$output"
  lib 'anfsd_redispatch_request "{}" "" shell:t false && cat "$REPLY"'
  [ "$(yq -p json -o json -I0 . <<< "$output")" = '{"event":"{}","rule":"","by":"shell:t","again":false}' ]
}
