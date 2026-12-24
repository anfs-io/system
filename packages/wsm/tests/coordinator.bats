#!/usr/bin/env bats
# wsm and the coordinator (agents/06b, 06b2): each space's coordinator: is recorded by wsm install
# beside the role's lease (coordinator.policy, read by the harness's adapter: Claude Code's is
# anfs/claude's), the default a coordinator; wsm ls notes an outdated one; remove deletes it. wsm
# writes no Claude Code settings, the person's ~/.claude/settings.json or a space's. sh/20-tools/wsm.sh
# exports WSM_SPACES_HOME (what the adapter compares with), in bash and zsh. wsm wait takes the
# wake set and window from coordinator:. Each space's anfs: (enabled|none) is recorded beside it
# (anfs.policy), and lease.sh's anfs_space_enabled answers for every adapter, wsm's WSM_ANFS the
# machine's default (agents/06's anfs-key, wsm-d).
# Run: bats packages/wsm/tests/coordinator.bats

load helper

setup() {
  wsm_setup
  mksource acme >/dev/null
  P="$ANFS_STATE_HOME/leases/acmeroot22/coordinator.policy"
}

@test "sh/20-tools/wsm.sh exports WSM_SPACES_HOME from wsm home path, marked, in bash and zsh; a value of the person's wins; never empty" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/wsm" <<'EOF'
#!/bin/sh
[ "$1 $2 $3" = "home path spaces" ] || exit 64
[ -n "${ROOT_OUT:-}" ] || exit 1
echo "$ROOT_OUT"
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/wsm"
  local sh probe="$BATS_TEST_TMPDIR/probe" p="$BATS_TEST_TMPDIR/bin:/usr/bin:/bin"
  cat > "$probe" <<EOF
. "$BATS_TEST_DIRNAME/../../core/home/.config/sh/10-lib/anfs-shell.sh"
. "$BATS_TEST_DIRNAME/../home/.config/sh/20-tools/wsm.sh"
printf '%s|%s|%s\n' "\${WSM_SPACES_HOME-unset}" "\$(env | grep -c '^WSM_SPACES_HOME=')" "\${WSM_SPACES_HOME_SHELL-unset}"
EOF
  for sh in bash zsh; do
    if ! command -v "$sh" >/dev/null; then [ "$sh" = zsh ] || false; continue; fi
    local -a run=(bash --norc --noprofile)
    [ "$sh" = bash ] || run=(zsh -f)
    [ "$(env -u WSM_SPACES_HOME PATH="$p" ROOT_OUT=/r/spaces "${run[@]}" "$probe")" = "/r/spaces|1|/r/spaces" ] || { echo "$sh"; false; }
    [ "$(env PATH="$p" WSM_SPACES_HOME=/mine ROOT_OUT=/r/spaces "${run[@]}" "$probe")" = "/mine|1|unset" ] || { echo "$sh"; false; }
    # its own export, from the shell this one came from: read again (a move since)
    [ "$(env PATH="$p" WSM_SPACES_HOME=/old WSM_SPACES_HOME_SHELL=/old ROOT_OUT=/r/spaces "${run[@]}" "$probe")" = "/r/spaces|1|/r/spaces" ] || { echo "$sh"; false; }
    [ "$(env -u WSM_SPACES_HOME PATH="$p" "${run[@]}" "$probe")" = "unset|0|unset" ] || { echo "$sh"; false; }
  done
}

# --- coordinator: ------------------------------------------------------------------------------

@test "install records the policy beside the lease: a coordinator by default, none, arm: task; no space settings file" {
  space_def acme <<<$'id: acmeroot22\nrepositories: []'
  run wsm install acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"coordinator: claude hooks"* ]]
  [ "$(cat "$P")" = "claude hooks" ]
  [ ! -e "$WSM_SPACES_HOME/acme/.claude" ]
  [ ! -e "$HOME/.claude" ]
  [ "$(ls_field acme coordinator)" = ok ]
  run wsm install acme
  [[ "$output" == *"coordinator: claude hooks (up to date)"* ]]
  space_def acme <<<$'id: acmeroot22\ncoordinator: none'
  [ "$(ls_field acme coordinator)" = outdated ]
  [[ "$(ls_field acme note)" == *"coordinator outdated"* ]]
  [ "$(ls_field acme status)" = partial ]
  wsm install acme >/dev/null
  [ "$(cat "$P")" = none ]
  space_def acme <<<$'id: acmeroot22\ncoordinator: {harness: claude, wake: [report.created, "run.*"], window: 10s, arm: task}'
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "claude task" ]
  space_def acme <<<$'id: acmeroot22\n---\ncoordinator: claude'
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "claude hooks" ]
  # remove: the policy goes with the space
  wsm remove -y acme >/dev/null
  [ ! -e "$P" ]
  [ ! -e "$HOME/.claude" ]
}

@test "show: the policy merged, each value's layer named (wsm's default, WSM_ANFS, space.yml); the record against it apart" {
  space_def acme <<<$'id: acmeroot22\nrepositories: []'
  wsm install acme >/dev/null
  run wsm show acme
  [ "$status" -eq 0 ]
  [[ "$output" == *$'Policy:\n  coordinator: claude  # wsm\'s default\n  anfs: enabled  # wsm\'s default\n'* ]]
  [[ "$output" == *$'Recorded at install, against the policy now:\n  - coordinator: claude hooks (the policy: claude hooks)\n  - anfs: unset (space.yml\'s anfs: unset, the adapter takes WSM_ANFS)'* ]]
  run wsm show acme --json
  [ "$(yq -p json -o json -I0 '[.merged.values, .merged.provenance]' <<< "$output")" = '[{"coordinator":"claude","anfs":"enabled"},{".coordinator":"default",".anfs":"default"}]' ]
  [ "$(yq -p json -r '[.merged.layers[] | .label] | join(",")' <<< "$output")" = "wsm's default,space.yml" ]
  [ "$(yq -p json -o json -I0 '.recorded[0]' <<< "$output")" = '{"what":"coordinator","recorded":"claude hooks","wanted":"claude hooks"}' ]
  # the machine's WSM_ANFS: from wsm.local.env, then the environment
  mkdir -p "$WSM_CONFIG_HOME"
  echo 'WSM_ANFS=none' > "$WSM_CONFIG_HOME/wsm.local.env"
  run wsm show acme
  [[ "$output" == *$'  anfs: none  # WSM_ANFS (wsm.local.env)\n'* ]]
  WSM_ANFS=enabled run wsm show acme
  [[ "$output" == *$'  anfs: enabled  # WSM_ANFS (the environment)\n'* ]]
  rm "$WSM_CONFIG_HOME/wsm.local.env"
  # the space's own, whole: a map replaces the default; the record is outdated until install
  space_def acme <<<$'id: acmeroot22\ncoordinator: {harness: claude, arm: task}\nanfs: none'
  run wsm show acme
  [[ "$output" == *$'Policy:\n  coordinator:  # space.yml\n    harness: claude\n    arm: task\n  anfs: none  # space.yml\n'* ]]
  [[ "$output" == *"  - coordinator: claude hooks (the policy: claude task)"* ]]
  [[ "$output" == *"  - anfs: unset (space.yml's anfs: none)"* ]]
  run wsm show acme --json
  [ "$(yq -p json -o json -I0 '[.merged.values.coordinator, .merged.provenance[".coordinator"]]' <<< "$output")" = '[{"harness":"claude","arm":"task"},"space"]' ]
}

@test "unknown keys or values warn and are recorded as none" {
  local y
  for y in 'coordinator: {harness: claude, colour: red}' 'coordinator: {harness: acme-agent}' \
           'coordinator: acme-agent' 'coordinator: {harness: claude, arm: later}' \
           'coordinator: {harness: claude, wake: report.created}' 'coordinator: {harness: claude, window: soon}'; do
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

@test "wsm wait: the coordinator's wake set and window from coordinator:, --type and --window still win" {
  PATH="$(dirname "$(command -v bash)"):$(dirname "$(command -v yq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH USER=tester TMPDIR="$BATS_TEST_TMPDIR" ANFS_EVENT_LOG=on
  space_def acme <<<$'id: acmeroot22\ncoordinator: {harness: claude, wake: [deploy.done], window: 1s}'
  wsm install acme >/dev/null
  cd "$WSM_SPACES_HOME/acme"
  sleep 1000 3>&- & local hp=$!
  local c
  c=$(wsm lease claim --pid "$hp" --session s1 coordinator)
  wsm wait --claim "$c" --max 20s coordinator > "$BATS_TEST_TMPDIR/l.out" 2>&1 3>&- &
  local lp=$!
  sleep 1.5
  # not in the space's set: does not wake; deploy.done does, the batch after a second
  ANFS_ACTOR=shell:other bash -c 'source "$ANFS_LIB/bash.sh"; for l in paths log files events; do source "$ANFS_LIB/$l.sh"; done
    anfs_event_log report.created r-1 title=no; anfs_event_log deploy.done d-1'
  local rc=0
  wait "$lp" || rc=$?
  kill "$hp" 2>/dev/null || true
  [ "$rc" -eq 0 ] || { cat "$BATS_TEST_TMPDIR/l.out"; false; }
  grep -q 'deploy.done' "$BATS_TEST_TMPDIR/l.out"
  not grep -q 'report.created' "$BATS_TEST_TMPDIR/l.out"
}

@test "wsm has no Claude Code settings: no __claude, and wsm ls says nothing of ~/.claude/settings.json" {
  space_def acme <<<$'id: acmeroot22'
  wsm install acme >/dev/null
  run wsm __claude install
  [ "$status" -eq 64 ]
  [ ! -e "$HOME/.claude" ]
  mkdir -p "$HOME/.claude"
  printf '{ "permissions": oops\n' > "$HOME/.claude/settings.json"
  run wsm ls
  [ "$status" -eq 0 ] && [[ "$output" != *"claude"* ]] || { echo "$output"; false; }
  [ "$(cat "$HOME/.claude/settings.json")" = '{ "permissions": oops' ]
}

# --- anfs: (agents/06's anfs-key) -----------------------------------------------------------------

@test "anfs: install records it beside the policy (enabled, none), absent records nothing; ls says outdated; remove deletes it" {
  local A="$ANFS_STATE_HOME/leases/acmeroot22/anfs.policy"
  space_def acme <<<$'id: acmeroot22'
  run wsm install acme
  [ "$status" -eq 0 ] && [[ "$output" != *"anfs:"* ]] || { echo "$output"; false; }
  [ ! -e "$A" ] && [ -e "$P" ]
  space_def acme <<<$'id: acmeroot22\nanfs: none'
  [ "$(ls_field acme coordinator)" = outdated ]
  [[ "$(ls_field acme note)" == *"coordinator outdated"* ]]
  run wsm install -n acme
  [[ "$output" == *"would record anfs: none"* ]] && [ ! -e "$A" ]
  run wsm install acme
  [[ "$output" == *"  anfs: none"* ]] || { echo "$output"; false; }
  [ "$(cat "$A")" = none ] && [ "$(ls_field acme coordinator)" = ok ]
  run wsm install acme
  [[ "$output" == *"anfs: none (up to date)"* ]]
  space_def acme <<<$'id: acmeroot22\nanfs: enabled\ncoordinator: none'
  wsm install acme >/dev/null
  [ "$(cat "$A")" = enabled ] && [ "$(cat "$P")" = none ]
  # taken out of space.yml: the record goes (the machine's default)
  space_def acme <<<$'id: acmeroot22'
  [ "$(ls_field acme coordinator)" = outdated ]
  run wsm install acme
  [[ "$output" == *"anfs: unset (the machine's WSM_ANFS)"* ]] || { echo "$output"; false; }
  [ ! -e "$A" ] && [ "$(ls_field acme coordinator)" = ok ]
  space_def acme <<<$'id: acmeroot22\nanfs: none'
  wsm install acme >/dev/null
  wsm remove -y acme >/dev/null
  [ ! -e "$A" ] && [ ! -e "$P" ] && [ ! -d "${A%/*}" ]
}

@test "anfs: a value other than enabled or none warns, in install and ls, and is recorded as none" {
  local A="$ANFS_STATE_HOME/leases/acmeroot22/anfs.policy" y
  for y in 'anfs: off' 'anfs: true' 'anfs: {on: 1}' 'anfs: ""' 'anfs: [enabled]'; do
    space_def acme <<<"id: acmeroot22"$'\n'"$y"
    run wsm install acme
    [ "$status" -eq 0 ]
    [[ "$output" == *"acme: anfs: is enabled or none: treated as none"* ]] || { echo "$y: $output"; false; }
    [ "$(cat "$A")" = none ] || { echo "$y"; false; }
    run wsm ls
    [ "$status" -eq 0 ] && [[ "$output" == *"acme: anfs: is enabled or none: treated as none"* ]] || { echo "$y: $output"; false; }
  done
  space_def acme <<<$'id: acmeroot22\nanfs: enabled'
  wsm install acme >/dev/null
  run wsm ls
  [[ "$output" != *"anfs:"* ]]
}

@test "anfs: wsm id --new records it with the policy for an installed space" {
  NOID=1 space_def acme <<<'anfs: none'
  wsm install acme >/dev/null
  [ ! -d "$ANFS_STATE_HOME/leases" ]
  run wsm id --new acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme: coordinator: claude hooks"* && "$output" == *"acme: anfs: none"* ]] || { echo "$output"; false; }
  local id
  id=$(wsm id acme)
  [ "$(cat "$ANFS_STATE_HOME/leases/$id/anfs.policy")" = none ]
}

# lease.sh's anfs_space_enabled <space id>: what every harness's adapter asks
enabled() {
  bash -c 'source "$ANFS_LIB/bash.sh"; for l in paths log files events lease; do source "$ANFS_LIB/$l.sh"; done
    anfs_space_enabled "$1"; echo "$?:$REPLY"' _ "$@"
}

@test "anfs_space_enabled: the space's recorded anfs: wins both ways; absent, WSM_ANFS (environment, wsm.local.env, wsm.env), else enabled" {
  local d="$ANFS_STATE_HOME/leases/acmeroot22"
  [ "$(enabled acmeroot22)" = 0:enabled ]
  [ "$(enabled "")" = 0:enabled ]
  [ "$(WSM_ANFS=none enabled acmeroot22)" = 1:none ]
  [ "$(WSM_ANFS=enabled enabled acmeroot22)" = 0:enabled ]
  # the shipped file (its default commented), then the person's file, then the environment
  mkdir -p "$WSM_CONFIG_HOME"
  ln -s "$BATS_TEST_DIRNAME/../home/.config/wsm/wsm.env" "$WSM_CONFIG_HOME/wsm.env"
  grep -qx '#WSM_ANFS=enabled' "$WSM_CONFIG_HOME/wsm.env"
  [ "$(enabled acmeroot22)" = 0:enabled ]
  echo 'WSM_ANFS=none' > "$WSM_CONFIG_HOME/wsm.local.env"
  [ "$(enabled acmeroot22)" = 1:none ]
  [ "$(enabled "")" = 1:none ]
  [ "$(WSM_ANFS=enabled enabled acmeroot22)" = 0:enabled ]
  # an empty value in the environment is no value: the files'
  [ "$(WSM_ANFS= enabled acmeroot22)" = 1:none ]
  # the space's record beats the machine's value, both ways
  mkdir -p "$d"
  echo enabled > "$d/anfs.policy"
  [ "$(enabled acmeroot22)" = 0:enabled ]
  echo none > "$d/anfs.policy"
  [ "$(WSM_ANFS=enabled enabled acmeroot22)" = 1:none ]
  rm "$WSM_CONFIG_HOME/wsm.local.env"
  [ "$(enabled acmeroot22)" = 1:none ]
  # anything but enabled is none
  [ "$(WSM_ANFS=yes enabled other00000)" = 1:none ]
}

@test "WSM_ANFS is wsm's setting: wsm config get, set and unset; anfs's ANFS_ENABLED is not read" {
  mkdir -p "$WSM_CONFIG_HOME" "$ANFS_CONFIG_HOME"
  ln -s "$BATS_TEST_DIRNAME/../home/.config/wsm/wsm.env" "$WSM_CONFIG_HOME/wsm.env"
  run wsm config get WSM_ANFS
  [ "$status" -eq 0 ] && [ "$output" = enabled ]
  run wsm config set WSM_ANFS=none
  [ "$status" -eq 0 ]
  grep -qx 'WSM_ANFS=none' "$WSM_CONFIG_HOME/wsm.local.env"
  [ "$(wsm config get WSM_ANFS)" = none ]
  [ "$(enabled other00000)" = 1:none ]
  wsm config unset WSM_ANFS >/dev/null
  [ "$(enabled other00000)" = 0:enabled ]
  # the old name, in anfs's files or the environment, is nothing
  echo 'ANFS_ENABLED=none' > "$ANFS_CONFIG_HOME/anfs.local.env"
  [ "$(ANFS_ENABLED=none enabled other00000)" = 0:enabled ]
  not grep -q ANFS_ENABLED "$BATS_TEST_DIRNAME/../../core/home/.config/anfs/anfs.env"
}
