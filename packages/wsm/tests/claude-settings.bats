#!/usr/bin/env bats
# wsm and Claude Code (agents/06b, 06b2). The coordinator's hooks go into the person's
# ~/.claude/settings.json (the test's HOME), written by core/wsm's install.sh (wsm __claude
# install) and taken out by its removal: wsm owns only the handlers whose command is core/anfs's
# adapter (~/.local/lib/anfs/claude/hook) and merges them in, keeping everything else;
# idempotent; not JSON or a link refused; wsm ls warns when they are wrong. sh/wsm.sh exports
# WSM_SPACES_HOME (what the hook compares with), in bash and zsh. Each
# space's coordinator: is recorded by wsm install beside the role's lease (coordinator.policy, read
# by the hook), the default a coordinator; wsm ls notes an outdated one; remove deletes it. No
# space gets a .claude/settings.json. wsm's statusLine is on by default (WSM_CLAUDE_STATUSLINE=off
# leaves it out), never over the person's own; wsm config set|unset rewrites the file. wsm listen takes the wake set and window from coordinator:.
# jq only checks the JSON here.
# Run: bats packages/wsm/tests/claude-settings.bats

load helper

setup() {
  wsm_setup
  mksource acme >/dev/null
  H="$HOME/.local/lib/anfs/claude/hook"
  S="$HOME/.claude/settings.json"
  P="$ANFS_STATE_HOME/leases/acmeroot22/coordinator.policy"
  export H
}

# the hook handlers of <event>, one line each: their args joined, then the flags
handlers() {
  jq -r --arg e "$1" '.hooks[$e] // [] | .[] | .hooks[] |
    [(.command | if . == env.H then "H" else . end), ((.args // []) | join(" ")),
     (if .asyncRewake then "rewake" else "sync" end), (.timeout | tostring)] | join("|")' "${2:-$S}"
}

# --- ~/.claude/settings.json -------------------------------------------------------------------

@test "__claude install: the five entries, the absolute path, exec form, asyncRewake with a day's timeout" {
  run wsm __claude install
  [ "$status" -eq 0 ]
  [[ "$output" == "claude settings: written (~/.claude/settings.json: the coordinator's hooks and the status line)" ]] || { echo "$output"; false; }
  [[ "$H" == /* ]]
  [ "$(handlers SessionStart)" = $'H|session-start|sync|10\nH|listen --max 86340|rewake|86400' ]
  [ "$(handlers Stop)" = "H|listen --max 86340|rewake|86400" ]
  [ "$(handlers UserPromptSubmit)" = "H|prompt|sync|5" ]
  [ "$(handlers SessionEnd)" = "H|session-end|sync|3" ]
  # exec form: command and args, every one a command hook
  [ "$(jq '[.hooks[][] | .hooks[] | select(.type != "command" or (.args | type) != "array")] | length' "$S")" -eq 0 ]
  # idempotent: the same bytes, nothing written
  local sum
  sum=$(cksum < "$S")
  run wsm __claude install
  [[ "$output" == "claude settings: up to date"* ]]
  [ "$(cksum < "$S")" = "$sum" ]
  run wsm ls
  [ "$status" -eq 0 ] && [[ "$output" != *"claude"* ]]
}

@test "a person's settings are kept: keys, their own hooks, their handlers first in wsm's events; remove takes only wsm's" {
  mkdir -p "$HOME/.claude"
  cat > "$S" <<'EOF'
{
  "permissions": {"allow": ["Bash(ls:*)"], "deny": []},
  "env": {"FOO": "bar"},
  "hooks": {
    "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "/usr/local/bin/guard", "args": ["x"]}]}],
    "Stop": [{"hooks": [{"type": "command", "command": "/opt/herdr/hook", "timeout": 7}]}]
  },
  "model": "opus"
}
EOF
  printf '{"permissions":{"allow":["Bash(rm:*)"]}}\n' > "$HOME/.claude/settings.local.json"
  local before_local
  before_local=$(cat "$HOME/.claude/settings.local.json")
  wsm __claude install >/dev/null
  [ "$(jq -c .permissions "$S")" = '{"allow":["Bash(ls:*)"],"deny":[]}' ]
  [ "$(jq -r .env.FOO "$S")" = bar ] && [ "$(jq -r .model "$S")" = opus ]
  [ "$(handlers PreToolUse)" = "/usr/local/bin/guard|x|sync|null" ]
  [ "$(handlers Stop)" = $'/opt/herdr/hook||sync|7\nH|listen --max 86340|rewake|86400' ]
  [ "$(cat "$HOME/.claude/settings.local.json")" = "$before_local" ]
  # an older wsm entry (another path to the hook, or 06b's --arm) is outdated, then replaced
  jq '.hooks.Stop += [{"hooks":[{"type":"command","command":"/old/home/.local/lib/anfs/claude/hook","args":["listen"]}]}]' "$S" > "$S.n" && mv "$S.n" "$S"
  run wsm ls
  [[ "$output" == *"~/.claude/settings.json: wsm's Claude Code hooks are outdated: ppm install core/wsm writes them"* ]] || { echo "$output"; false; }
  wsm __claude install >/dev/null
  [ "$(handlers Stop)" = $'/opt/herdr/hook||sync|7\nH|listen --max 86340|rewake|86400' ]
  # remove: wsm's hooks out, the person's file stays
  run wsm __claude remove
  [ "$status" -eq 0 ] && [[ "$output" == *"taken out of ~/.claude/settings.json"* ]]
  [ "$(jq -r '.hooks | keys | join(",")' "$S")" = PreToolUse,Stop ]
  [ "$(handlers Stop)" = "/opt/herdr/hook||sync|7" ]
  [ "$(jq -r .model "$S")" = opus ]
  [ "$(cat "$HOME/.claude/settings.local.json")" = "$before_local" ]
  # without wsm's hooks: nothing to say, nothing to remove
  run wsm ls
  [[ "$output" != *"claude"* ]]
  local sum
  sum=$(cksum < "$S")
  run wsm __claude remove
  [ "$status" -eq 0 ] && [ -z "$output" ] && [ "$(cksum < "$S")" = "$sum" ]
}

@test "remove: a file with only wsm's hooks goes; ~/.claude stays" {
  wsm __claude install >/dev/null
  wsm __claude remove >/dev/null
  [ ! -e "$S" ] && [ -d "$HOME/.claude" ]
}

@test "not a JSON object, or a link, is refused, saying so; ls warns" {
  mkdir -p "$HOME/.claude"
  printf '{ "permissions": oops\n' > "$S"
  run wsm __claude install
  [ "$status" -ne 0 ]
  [[ "$output" == *"settings.json is not a JSON object"* ]]
  [ "$(cat "$S")" = '{ "permissions": oops' ]
  run wsm ls
  [[ "$output" == *"is not a JSON object"* ]]
  run wsm __claude remove
  [ "$status" -eq 0 ] && [ "$(cat "$S")" = '{ "permissions": oops' ]
  printf '[1]\n' > "$S"
  run wsm __claude install
  [ "$status" -ne 0 ]
  printf '{}\n' > "$BATS_TEST_TMPDIR/real.json"
  rm "$S" && ln -s "$BATS_TEST_TMPDIR/real.json" "$S"
  run wsm __claude install
  [ "$status" -ne 0 ]
  [[ "$output" == *"settings.json is a link"*"one owner"* ]] || { echo "$output"; false; }
  [ "$(cat "$BATS_TEST_TMPDIR/real.json")" = '{}' ]
  run wsm ls
  [[ "$output" == *"is a link"* ]]
}

@test "sh/wsm.sh exports WSM_SPACES_HOME from wsm config get, in bash and zsh; a value already set wins; never empty" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/wsm" <<'EOF'
#!/bin/sh
[ "$1 $2 $3" = "config get WSM_SPACES_HOME" ] || exit 64
[ -n "${ROOT_OUT:-}" ] || exit 1
echo "$ROOT_OUT"
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/wsm"
  local sh probe="$BATS_TEST_TMPDIR/probe" p="$BATS_TEST_TMPDIR/bin:/usr/bin:/bin"
  cat > "$probe" <<EOF
. "$BATS_TEST_DIRNAME/../home/.config/sh/wsm.sh"
printf '%s|%s\n' "\${WSM_SPACES_HOME-unset}" "\$(env | grep -c '^WSM_SPACES_HOME=')"
EOF
  for sh in bash zsh; do
    if ! command -v "$sh" >/dev/null; then [ "$sh" = zsh ] || false; continue; fi
    local -a run=(bash --norc --noprofile)
    [ "$sh" = bash ] || run=(zsh -f)
    [ "$(env -u WSM_SPACES_HOME PATH="$p" ROOT_OUT=/r/spaces "${run[@]}" "$probe")" = "/r/spaces|1" ] || { echo "$sh"; false; }
    [ "$(env PATH="$p" WSM_SPACES_HOME=/mine ROOT_OUT=/r/spaces "${run[@]}" "$probe")" = "/mine|1" ] || { echo "$sh"; false; }
    [ "$(env -u WSM_SPACES_HOME PATH="$p" "${run[@]}" "$probe")" = "unset|0" ] || { echo "$sh"; false; }
  done
}

@test "core/wsm's install.sh: post_install writes the hooks, post_remove takes them out" {
  run bash -c 'ppm_register_callback() { :; }; ppm_fail() { echo "FAIL $*"; return 1; }; user_message() { :; }
    source "$1/install.sh"; post_install' _ "$BATS_TEST_DIRNAME/.."
  [ "$status" -eq 0 ] && [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  [ "$(handlers Stop)" = "H|listen --max 86340|rewake|86400" ]
  run bash -c 'user_message() { :; }; source "$1/install.sh"; post_remove' _ "$BATS_TEST_DIRNAME/.."
  [ "$status" -eq 0 ]
  [ ! -e "$S" ]
}

# --- coordinator: ------------------------------------------------------------------------------

@test "install records the policy beside the lease: a coordinator by default, none, arm: task; no space settings file" {
  space_def acme <<<$'id: acmeroot22\nrepositories: []'
  run wsm install acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"coordinator: claude hooks"* ]]
  [ "$(cat "$P")" = "claude hooks" ]
  [ ! -e "$WSM_SPACES_HOME/acme/.claude" ]
  [ ! -e "$S" ]
  [ "$(ls_field acme coordinator)" = ok ]
  run wsm install acme
  [[ "$output" == *"coordinator: claude hooks (up to date)"* ]]
  space_def acme <<<$'id: acmeroot22\ncoordinator: none'
  [ "$(ls_field acme coordinator)" = outdated ]
  [[ "$(ls_field acme note)" == *"coordinator outdated"* ]]
  [ "$(ls_field acme status)" = partial ]
  wsm install acme >/dev/null
  [ "$(cat "$P")" = none ]
  space_def acme <<<$'id: acmeroot22\ncoordinator: {harness: claude, wake: [report.filed, "run.*"], window: 10s, arm: task}'
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "claude task" ]
  space_def acme <<<$'id: acmeroot22\n---\ncoordinator: claude'
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "claude hooks" ]
  # remove: the policy goes with the space
  wsm remove -y acme >/dev/null
  [ ! -e "$P" ]
}

@test "unknown keys or values warn and are recorded as none" {
  local y
  for y in 'coordinator: {harness: claude, colour: red}' 'coordinator: {harness: firstmate}' \
           'coordinator: firstmate' 'coordinator: {harness: claude, arm: later}' \
           'coordinator: {harness: claude, wake: report.filed}' 'coordinator: {harness: claude, window: soon}'; do
    space_def acme <<<"id: acmeroot22"$'\n'"$y"
    run wsm install acme
    [ "$status" -eq 0 ]
    [[ "$output" == *"acme: coordinator: "*"treated as none"* ]] || { echo "$y: $output"; false; }
    [ "$(cat "$P")" = none ] || { echo "$y"; false; }
  done
}

@test "a space with no id has no coordinator: nothing recorded, no note; a dry run records nothing" {
  NOID=1 space_def acme <<<'repositories: []'
  run wsm install acme
  [ "$status" -eq 0 ] && [[ "$output" != *"coordinator:"* ]]
  [ ! -d "$ANFS_STATE_HOME/leases" ]
  [[ "$(ls_field acme note)" != *coordinator* ]]
  space_def acme <<<$'id: acmeroot22'
  run wsm install -n acme
  [[ "$output" == *"would record coordinator: claude hooks"* ]]
  [ ! -e "$P" ]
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
  not grep -q 'report.filed' "$BATS_TEST_TMPDIR/l.out"
}

# --- the status line ------------------------------------------------------------------------------

sl() { jq -c '.statusLine // empty' "$S"; }

@test "the status line: on by default, quoted for a shell; off takes wsm's out and keeps the hooks; remove takes it out" {
  wsm __claude install >/dev/null
  [ "$(sl)" = "{\"type\":\"command\",\"command\":\"'$H' statusline\"}" ] || { sl; false; }
  # the command runs in a shell: outside a space it prints nothing and exits 0
  run sh -c "$(jq -r .statusLine.command "$S")" < <(printf '{"session_id":"s1","cwd":"%s"}' "$HOME")
  [ "$status" -eq 0 ] && [ -z "$output" ]
  run wsm __claude install
  [[ "$output" == "claude settings: up to date"* ]]
  # moved inside the file by someone else: still wsm's, still up to date
  jq '{statusLine} + del(.statusLine)' "$S" > "$S.n" && mv "$S.n" "$S"
  run wsm __claude install
  [[ "$output" == "claude settings: up to date"* ]] || { echo "$output"; false; }
  run env WSM_CLAUDE_STATUSLINE=off "$WSM" __claude install
  [ "$output" = "claude settings: written (~/.claude/settings.json: the coordinator's hooks)" ] || { echo "$output"; false; }
  [ -z "$(sl)" ] && [ "$(handlers Stop)" = "H|listen --max 86340|rewake|86400" ]
  run env WSM_CLAUDE_STATUSLINE=maybe "$WSM" __claude install
  [[ "$output" == *"WSM_CLAUDE_STATUSLINE is on or off, not 'maybe': taken as off"* ]]
  [ -z "$(sl)" ]
  wsm __claude install >/dev/null
  [ -n "$(sl)" ]
  run wsm __claude remove
  [ "$status" -eq 0 ] && [ ! -e "$S" ]
}

@test "a person's statusLine is never touched: install says how to compose; off and remove leave it" {
  mkdir -p "$HOME/.claude"
  printf '{"statusLine":{"type":"command","command":"~/.claude/sl.sh","padding":1},"model":"opus"}\n' > "$S"
  local mine='{"type":"command","command":"~/.claude/sl.sh","padding":1}'
  run wsm __claude install
  [ "$status" -eq 0 ]
  [[ "$output" == *"claude settings: statusLine is yours (~/.claude/sl.sh): kept; for the coordinator's line, have it also run '$H' statusline with the same stdin and print what that prints"* ]] || { echo "$output"; false; }
  [[ "$output" == *"written (~/.claude/settings.json: the coordinator's hooks)" ]]
  [ "$(sl)" = "$mine" ]
  run env WSM_CLAUDE_STATUSLINE=off "$WSM" __claude install
  [[ "$output" != *"statusLine is yours"* ]] && [ "$(sl)" = "$mine" ]
  wsm __claude remove >/dev/null
  [ "$(jq -c . "$S")" = '{"statusLine":'"$mine"',"model":"opus"}' ]
}

@test "wsm config set|unset WSM_CLAUDE_STATUSLINE rewrites the settings at once; the environment still wins" {
  mkdir -p "$WSM_CONFIG_HOME"
  ln -s "$BATS_TEST_DIRNAME/../home/.config/wsm/wsm.env" "$WSM_CONFIG_HOME/wsm.env"
  wsm __claude install >/dev/null
  run wsm config set WSM_CLAUDE_STATUSLINE=off
  [ "$status" -eq 0 ]
  [[ "$output" == *"claude settings: written (~/.claude/settings.json: the coordinator's hooks)"* ]] || { echo "$output"; false; }
  [ -z "$(sl)" ]
  # wsm's install.sh reads it too
  wsm __claude install >/dev/null
  [ -z "$(sl)" ]
  run wsm config unset WSM_CLAUDE_STATUSLINE
  [[ "$output" == *"the coordinator's hooks and the status line"* ]] || { echo "$output"; false; }
  [ -n "$(sl)" ]
  run env WSM_CLAUDE_STATUSLINE=on "$WSM" config set WSM_CLAUDE_STATUSLINE=off
  [[ "$output" == *"is set in the environment"* ]]
  [ -n "$(sl)" ]
  # another setting leaves the file alone
  local sum
  sum=$(cksum < "$S")
  run wsm config set WSM_SPACES_HOME="$HOME/spaces"
  [[ "$output" != *"claude settings"* ]] && [ "$(cksum < "$S")" = "$sum" ]
}
