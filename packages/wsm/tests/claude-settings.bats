#!/usr/bin/env bats
# wsm and a space's .claude/settings.json (agents/06b): wsm owns only the hooks whose command is
# core/anfs's adapter (~/.local/lib/anfs/claude/hook) and merges them into the file, keeping
# everything a person put there; the inbox entry in every installed space, the coordinator's five
# with coordinator: claude (arm: task: no listener entries); idempotent; a file that is not JSON
# left alone without -f, moved aside with it; a link refused (one owner); remove takes wsm's hooks
# out and the file when nothing else is left; settings.local.json never touched; wsm ls says the
# state; coordinator: parsed (unknown keys and values warn and count as none); wsm listen takes
# the wake set and window from it. jq only checks the JSON here.
# Run: bats packages/wsm/tests/claude-settings.bats

load helper

setup() {
  wsm_setup
  mksource acme >/dev/null
  H="$HOME/.local/lib/anfs/claude/hook"
  S="$WSM_SPACES_HOME/acme/.claude/settings.json"
}

# the hook handlers of <event>, one line each: their args joined, then the flags
handlers() {
  jq -r --arg e "$1" '.hooks[$e] // [] | .[] | .hooks[] |
    [(.command | if . == env.H then "H" else . end), ((.args // []) | join(" ")),
     (if .asyncRewake then "rewake" else "sync" end), (.timeout | tostring)] | join("|")' "${2:-$S}"
}
export -f handlers 2>/dev/null || true

@test "every installed space gets the inbox entry; coordinator: none or absent gets nothing else" {
  space_def acme <<<$'id: acmeroot22\nrepositories: []'
  run wsm install acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"claude settings: written (the inbox line)"* ]]
  jq -e . "$S" >/dev/null
  [ "$(H="$H" handlers UserPromptSubmit)" = "H|inbox|sync|5" ]
  [ "$(jq -r '.hooks | keys | join(",")' "$S")" = UserPromptSubmit ]
  space_def acme <<<$'id: acmeroot22\ncoordinator: none'
  wsm install acme >/dev/null
  [ "$(jq -r '.hooks | keys | join(",")' "$S")" = UserPromptSubmit ]
}

@test "coordinator: claude: the five entries, the absolute path, exec form, asyncRewake with a day's timeout" {
  space_def acme <<<$'id: acmeroot22\n---\ncoordinator: claude'
  run wsm install acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"claude settings: written (the coordinator (hooks) and the inbox line)"* ]]
  [[ "$H" == /* ]]
  export H
  [ "$(handlers SessionStart)" = $'H|session-start|sync|10\nH|listen --max 86340|rewake|86400' ]
  [ "$(handlers Stop)" = "H|listen --max 86340|rewake|86400" ]
  [ "$(handlers UserPromptSubmit)" = "H|prompt|sync|5" ]
  [ "$(handlers SessionEnd)" = "H|session-end|sync|3" ]
  # exec form: command and args, every one a command hook
  [ "$(jq '[.hooks[][] | .hooks[] | select(.type != "command" or (.args | type) != "array")] | length' "$S")" -eq 0 ]
  [ "$(ls_field acme claude)" = ok ]
}

@test "arm: task: no listener entries, --arm task to session-start and prompt; the long form's keys" {
  space_def acme <<<$'id: acmeroot22\ncoordinator: {harness: claude, wake: [report.filed, "run.*"], window: 10s, arm: task}'
  wsm install acme >/dev/null
  export H
  [ "$(handlers SessionStart)" = "H|session-start --arm task|sync|10" ]
  [ "$(handlers UserPromptSubmit)" = "H|prompt --arm task|sync|5" ]
  [ "$(handlers SessionEnd)" = "H|session-end|sync|3" ]
  [ "$(jq -r '.hooks.Stop // "none"' "$S")" = none ]
}

@test "unknown keys or values warn and count as none" {
  local y
  for y in 'coordinator: {harness: claude, colour: red}' 'coordinator: {harness: firstmate}' \
           'coordinator: firstmate' 'coordinator: {harness: claude, arm: later}' \
           'coordinator: {harness: claude, wake: report.filed}' 'coordinator: {harness: claude, window: soon}'; do
    space_def acme <<<"id: acmeroot22"$'\n'"$y"
    run wsm install acme
    [ "$status" -eq 0 ]
    [[ "$output" == *"acme: coordinator: "*"treated as none"* ]] || { echo "$y: $output"; false; }
    [ "$(jq -r '.hooks | keys | join(",")' "$S")" = UserPromptSubmit ] || { echo "$y"; false; }
  done
}

@test "a person's settings are kept: keys, their own hooks, and their own handlers in wsm's events" {
  space_def acme <<<$'id: acmeroot22\ncoordinator: claude'
  mkdir -p "$(dirname "$S")"
  cat > "$S" <<'EOF'
{
  "permissions": {"allow": ["Bash(ls:*)"], "deny": []},
  "env": {"FOO": "bar"},
  "hooks": {
    "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "/usr/local/bin/guard", "args": ["x"]}]}],
    "Stop": [{"hooks": [{"type": "command", "command": "/opt/notify", "timeout": 7}]}]
  },
  "model": "opus"
}
EOF
  printf '{"permissions":{"allow":["Bash(rm:*)"]}}\n' > "$(dirname "$S")/settings.local.json"
  local before_local
  before_local=$(cat "$(dirname "$S")/settings.local.json")
  wsm install acme >/dev/null
  export H
  [ "$(jq -c .permissions "$S")" = '{"allow":["Bash(ls:*)"],"deny":[]}' ]
  [ "$(jq -r .env.FOO "$S")" = bar ] && [ "$(jq -r .model "$S")" = opus ]
  [ "$(handlers PreToolUse)" = "/usr/local/bin/guard|x|sync|null" ]
  # the person's Stop hook first, wsm's after it
  [ "$(handlers Stop)" = $'/opt/notify||sync|7\nH|listen --max 86340|rewake|86400' ]
  [ "$(cat "$(dirname "$S")/settings.local.json")" = "$before_local" ]
  # idempotent: nothing written the second time, the same bytes
  local sum
  sum=$(cksum < "$S")
  run wsm install acme
  [[ "$output" == *"claude settings: up to date"* ]]
  [ "$(cksum < "$S")" = "$sum" ]
  # an older wsm entry (another path to the hook) is replaced, not kept beside the new one
  jq '.hooks.Stop += [{"hooks":[{"type":"command","command":"/old/home/.local/lib/anfs/claude/hook","args":["listen"]}]}]' "$S" > "$S.n" && mv "$S.n" "$S"
  [ "$(ls_field acme claude)" = outdated ]
  [[ "$(ls_field acme note)" == *"claude settings outdated"* ]]
  wsm install acme >/dev/null
  [ "$(handlers Stop)" = $'/opt/notify||sync|7\nH|listen --max 86340|rewake|86400' ]
  # coordinator: claude to none: the coordinator's entries go, the person's stay
  space_def acme <<<$'id: acmeroot22\ncoordinator: none'
  wsm install acme >/dev/null
  [ "$(handlers Stop)" = "/opt/notify||sync|7" ]
  [ "$(jq -r '.hooks.SessionStart // "none"' "$S")" = none ]
  [ "$(handlers UserPromptSubmit)" = "H|inbox|sync|5" ]
  # remove: wsm's hooks out, the person's file stays
  wsm remove -y acme >/dev/null
  [ -f "$S" ]
  [ "$(jq -r '.hooks | keys | join(",")' "$S")" = PreToolUse,Stop ]
  [ "$(jq -r .model "$S")" = opus ]
  [ "$(cat "$(dirname "$S")/settings.local.json")" = "$before_local" ]
}

@test "remove: a file with only wsm's hooks goes, and .claude with it when empty" {
  space_def acme <<<$'id: acmeroot22\ncoordinator: claude'
  wsm install acme >/dev/null
  [ -f "$S" ]
  wsm remove -y acme >/dev/null
  [ ! -e "$S" ] && [ ! -e "$(dirname "$S")" ]
}

@test "a file that is not JSON is left alone; -f moves it aside and writes" {
  space_def acme <<<$'id: acmeroot22\nrepositories: []'
  mkdir -p "$(dirname "$S")"
  printf '{ "permissions": oops\n' > "$S"
  run wsm install acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"settings.json is not a JSON object: wsm install -f acme moves it aside"* ]]
  [ "$(cat "$S")" = '{ "permissions": oops' ]
  [ "$(ls_field acme claude)" = invalid ]
  run wsm install -f acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"moved aside"* ]]
  [ "$(cat "$WSM_STATE_HOME/backup/acme/.claude/settings.json")" = '{ "permissions": oops' ]
  jq -e .hooks.UserPromptSubmit "$S" >/dev/null
  # a JSON array is not settings either
  printf '[1]\n' > "$S"
  run wsm install acme
  [ "$status" -ne 0 ]
}

@test "a source that ships .claude/settings.json is refused: one owner" {
  space_def acme <<<$'id: acmeroot22\nrepositories: []'
  space_file acme .claude/settings.json '{"model":"x"}'
  run wsm install acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"settings.json is a link"*"one owner"* ]] || { echo "$output"; false; }
  [ "$(cat "$BATS_TEST_TMPDIR/srcs/acme/spaces/.claude/settings.json")" = '{"model":"x"}' ]
  [ "$(ls_field acme claude)" = refused ]
}

@test "dry run writes nothing" {
  space_def acme <<<$'id: acmeroot22\ncoordinator: claude'
  wsm install acme >/dev/null
  rm "$S"
  run wsm install -n acme
  [[ "$output" == *"would write claude settings"* ]]
  [ ! -e "$S" ]
}

@test "the real home's settings are never touched" {
  space_def acme <<<$'id: acmeroot22\ncoordinator: claude'
  wsm install acme >/dev/null
  [ ! -e "$HOME/.claude/settings.json" ]
  [ ! -e "$HOME/.claude" ]
}

@test "wsm listen: the coordinator's wake set and window from coordinator:, --type and --window still win" {
  PATH="$(dirname "$(command -v bash)"):$(dirname "$(command -v yq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH USER=tester TMPDIR="$BATS_TEST_TMPDIR" ANFS_EVENTS=on
  space_def acme <<<$'id: acmeroot22\ncoordinator: {harness: claude, wake: [deploy.done], window: 1s}'
  wsm install acme >/dev/null
  cd "$WSM_SPACES_HOME/acme"
  sleep 1000 3>&- & local hp=$!
  local c
  c=$(wsm lease claim --pid "$hp" --session s1 coordinator)
  wsm listen --claim "$c" --max 20s coordinator > "$BATS_TEST_TMPDIR/l.out" 2>&1 3>&- &
  local lp=$!
  sleep 1.5
  # not in the space's set: does not wake; deploy.done does, the batch after a second
  ANFS_ACTOR=shell:other bash -c 'source "$HOME/.local/lib/anfs/bash.sh"; for l in paths log files events; do source "$HOME/.local/lib/anfs/$l.sh"; done
    anfs_emit report.filed r-1 title=no; anfs_emit deploy.done d-1'
  local rc=0
  wait "$lp" || rc=$?
  kill "$hp" 2>/dev/null || true
  [ "$rc" -eq 0 ] || { cat "$BATS_TEST_TMPDIR/l.out"; false; }
  grep -q 'deploy.done' "$BATS_TEST_TMPDIR/l.out"
  ! grep -q 'report.filed' "$BATS_TEST_TMPDIR/l.out"
}
