#!/usr/bin/env bats
# wsm and the coordinator (agents/06b, 06b2): each space's agm.coordinator is recorded by wsm install
# beside the coordinator's lease (coordinator.policy, read by the harness's adapter: Claude Code's is
# anfs/claude's), the default a coordinator; wsm ls notes an outdated one; remove deletes it. wsm
# writes no Claude Code settings, the person's ~/.claude/settings.json or a space's. sh/20-tools/wsm.sh
# exports no spaces' home (the adapter derives it from XDG), in bash and zsh. Each space's wsm.anfs
# (enabled|none) is recorded beside it (anfs.policy), and lease.sh's anfs_space_enabled answers for every adapter, wsm's ANFS_WSM_ANFS the
# machine's default (agents/06's anfs-key, wsm-d).
# Run: bats packages/wsm/tests/coordinator.bats

load helper

setup() {
  wsm_setup
  mksource acme >/dev/null
  P="$ANFS_STATE_HOME/leases/acmeroot22/coordinator.policy"
}

@test "sh/20-tools/wsm.sh exports no spaces' home and asks wsm nothing, in bash and zsh" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/wsm" <<EOF
#!/bin/sh
echo "\$*" >> "$BATS_TEST_TMPDIR/asked"
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/wsm"
  local sh probe="$BATS_TEST_TMPDIR/probe" p="$BATS_TEST_TMPDIR/bin:/usr/bin:/bin"
  cat > "$probe" <<EOF
. "$BATS_TEST_DIRNAME/../../core/home/.config/sh/10-lib/anfs-shell.sh"
. "$BATS_TEST_DIRNAME/../home/.config/sh/20-tools/wsm.sh"
printf '%s\n' "\$(env | grep -c '^WSM_SPACES_HOME=')"
EOF
  for sh in bash zsh; do
    if ! command -v "$sh" >/dev/null; then [ "$sh" = zsh ] || false; continue; fi
    local -a run=(bash --norc --noprofile)
    [ "$sh" = bash ] || run=(zsh -f)
    [ "$(env -u WSM_SPACES_HOME PATH="$p" "${run[@]}" "$probe")" = 0 ] || { echo "$sh"; false; }
  done
  [ ! -e "$BATS_TEST_TMPDIR/asked" ] || { cat "$BATS_TEST_TMPDIR/asked"; false; }
}

# --- agm.coordinator -------------------------------------------------------------------------------------

@test "install records the policy beside the lease: a coordinator by default, none, arm: task; no space settings file" {
  space_def acme <<<$'id: acmeroot22\nrepositories: []'
  run wsm install acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"coordinator: claude hooks"* ]]
  [ "$(cat "$P")" = "claude hooks" ]
  [ ! -e "$ORGS/acme/spaces/.claude" ]
  [ ! -e "$HOME/.claude" ]
  [ "$(ls_field acme coordinator)" = ok ]
  run wsm install acme
  [[ "$output" == *"coordinator: claude hooks (up to date)"* ]]
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: none}}'
  [ "$(ls_field acme coordinator)" = outdated ]
  [[ "$(ls_field acme note)" == *"coordinator outdated"* ]]
  [ "$(ls_field acme status)" = partial ]
  wsm install acme >/dev/null
  [ "$(cat "$P")" = none ]
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: claude, wake: [report.created, "run.*"], window: 10s, arm: task}}'
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "claude task" ]
  space_def acme <<<$'id: acmeroot22\n---\nagm: {coordinator: {harness: claude}}'
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "claude hooks" ]
  # the keys of the coordinator's runs (anfsd's) are not the policy's: passed over, no warning
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: claude, arm: task, model: opus, concurrency: 1, queue: 2, budget_usd: 2, tools: [Read], disallowed_tools: [Bash]}}'
  run wsm install acme
  [ "$status" -eq 0 ] && [[ "$output" != *"treated as none"* ]] || { echo "$output"; false; }
  [ "$(cat "$P")" = "claude task" ]
  # remove: the policy goes with the space
  wsm remove -y acme >/dev/null
  [ ! -e "$P" ]
  [ ! -e "$HOME/.claude" ]
}

@test "show: the policy merged, each value's layer named (wsm's default, ANFS_WSM_ANFS, space.yml); the record against it apart" {
  space_def acme <<<$'id: acmeroot22\nrepositories: []'
  wsm install acme >/dev/null
  run wsm show acme
  [ "$status" -eq 0 ]
  [[ "$output" == *$'Policy:\n  coordinator: claude  # wsm\'s default\n  anfs: enabled  # wsm\'s default\n'* ]]
  [[ "$output" == *$'Recorded at install, against the policy now:\n  - coordinator: claude hooks (the policy: claude hooks)\n  - anfs: unset (space.yml\'s wsm.anfs: unset, the adapter takes ANFS_WSM_ANFS)'* ]]
  run wsm show acme --json
  [ "$(yq -p json -o json -I0 '[.merged.values, .merged.provenance]' <<< "$output")" = '[{"coordinator":"claude","anfs":"enabled"},{".coordinator":"default",".anfs":"default"}]' ]
  [ "$(yq -p json -r '[.merged.layers[] | .label] | join(",")' <<< "$output")" = "wsm's default,space.yml" ]
  [ "$(yq -p json -o json -I0 '.recorded[0]' <<< "$output")" = '{"what":"coordinator","recorded":"claude hooks","wanted":"claude hooks"}' ]
  # the machine's ANFS_WSM_ANFS: from wsm.local.env, then the environment
  mkdir -p "$ANFS_WSM_CONFIG_HOME"
  echo 'ANFS_WSM_ANFS=none' > "$ANFS_WSM_CONFIG_HOME/wsm.local.env"
  run wsm show acme
  [[ "$output" == *$'  anfs: none  # ANFS_WSM_ANFS (wsm.local.env)\n'* ]]
  ANFS_WSM_ANFS=enabled run wsm show acme
  [[ "$output" == *$'  anfs: enabled  # ANFS_WSM_ANFS (the environment)\n'* ]]
  rm "$ANFS_WSM_CONFIG_HOME/wsm.local.env"
  # the space's own, whole: a map replaces the default; the record is outdated until install
  space_def acme <<<$'id: acmeroot22\nwsm: {anfs: none}\nagm: {coordinator: {harness: claude, arm: task}}'
  run wsm show acme
  [[ "$output" == *$'Policy:\n  coordinator:  # space.yml\n    harness: claude\n    arm: task\n  anfs: none  # space.yml\n'* ]]
  [[ "$output" == *"  - coordinator: claude hooks (the policy: claude task)"* ]]
  [[ "$output" == *"  - anfs: unset (space.yml's wsm.anfs: none)"* ]]
  run wsm show acme --json
  [ "$(yq -p json -o json -I0 '[.merged.values.coordinator, .merged.provenance[".coordinator"]]' <<< "$output")" = '[{"harness":"claude","arm":"task"},"space"]' ]
}

@test "unknown keys or values warn and are recorded as none" {
  local y
  for y in '{harness: claude, colour: red}' '{harness: Acme_Agent}' \
           '"two words"' '{harness: claude, arm: later}' \
           '{harness: claude, wake: report.created}' '{harness: claude, window: soon}'; do
    space_def acme <<<"id: acmeroot22"$'\n'"agm: {coordinator: $y}"
    run wsm install acme
    [ "$status" -eq 0 ]
    [[ "$output" == *"acme: agm.coordinator: "*"treated as none"* ]] || { echo "$y: $output"; false; }
    [ "$(cat "$P")" = none ] || { echo "$y"; false; }
  done
}

@test "the harness by the cascade: the space's (any harness's name), its parent space's, the machine's (agm), wsm's fallback without agm" {
  # the space's own: any harness's name, in the map or alone
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: acme-agent, arm: task}}'
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "acme-agent task" ]
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: acme-agent}'
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "acme-agent hooks" ] && [ "$(ls_field acme coordinator)" = ok ]
  # a subspace that states none takes its parent's; its own wins
  space_def acme team <<<$'id: acmeteam22'
  local T="$ANFS_STATE_HOME/leases/acmeteam22/coordinator.policy"
  wsm install acme/team >/dev/null
  [ "$(cat "$T")" = "acme-agent hooks" ]
  run wsm show acme/team
  [[ "$output" == *$'  coordinator: acme-agent  # acme\'s space.yml\n'* ]] || { echo "$output"; false; }
  space_def acme team <<<$'id: acmeteam22\nagm: {coordinator: {harness: none}}'
  wsm install acme/team >/dev/null
  [ "$(cat "$T")" = none ]
  # none stated on the path: the machine's, as agm says (asked at install, not by ls)
  space_def acme <<<$'id: acmeroot22'
  mkdir -p "$HOME/.local/bin"
  cat > "$HOME/.local/bin/agm" <<EOF
#!/bin/sh
echo "\$1" >> "$BATS_TEST_TMPDIR/agm.asked"
case "\$1" in
  __coordinator_harness) cat "$BATS_TEST_TMPDIR/agm.harness" ;;
  __mcp_servers) cat >/dev/null; echo '[]' ;;
  *) cat >/dev/null ;;
esac
EOF
  chmod +x "$HOME/.local/bin/agm"
  echo other-agent > "$BATS_TEST_TMPDIR/agm.harness"
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "other-agent hooks" ]
  : > "$BATS_TEST_TMPDIR/agm.asked"
  [ "$(ls_field acme coordinator)" = ok ]
  ! grep -q __coordinator_harness "$BATS_TEST_TMPDIR/agm.asked"
  run wsm show acme
  [[ "$output" == *$'  coordinator: other-agent  # agm\'s (agm __coordinator_harness)\n'* ]] || { echo "$output"; false; }
  # the machine's none (no harness meets the contract): none; a word that is no name: none
  echo none > "$BATS_TEST_TMPDIR/agm.harness"
  wsm install acme >/dev/null
  [ "$(cat "$P")" = none ]
  echo 'Not A Name' > "$BATS_TEST_TMPDIR/agm.harness"
  wsm install acme >/dev/null
  [ "$(cat "$P")" = none ]
  # no agm: wsm's fallback, as before agm chose
  rm "$HOME/.local/bin/agm"
  wsm install acme >/dev/null
  [ "$(cat "$P")" = "claude hooks" ]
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

# --- wsm.anfs (agents/06's anfs-key) -----------------------------------------------------------------

@test "anfs: install records it beside the policy (enabled, none), absent records nothing; ls says outdated; remove deletes it" {
  local A="$ANFS_STATE_HOME/leases/acmeroot22/anfs.policy"
  space_def acme <<<$'id: acmeroot22'
  run wsm install acme
  [ "$status" -eq 0 ] && [[ "$output" != *"anfs:"* ]] || { echo "$output"; false; }
  [ ! -e "$A" ] && [ -e "$P" ]
  space_def acme <<<$'id: acmeroot22\nwsm: {anfs: none}'
  [ "$(ls_field acme coordinator)" = outdated ]
  [[ "$(ls_field acme note)" == *"coordinator outdated"* ]]
  run wsm install -n acme
  [[ "$output" == *"would record anfs: none"* ]] && [ ! -e "$A" ]
  run wsm install acme
  [[ "$output" == *"  anfs: none"* ]] || { echo "$output"; false; }
  [ "$(cat "$A")" = none ] && [ "$(ls_field acme coordinator)" = ok ]
  run wsm install acme
  [[ "$output" == *"anfs: none (up to date)"* ]]
  space_def acme <<<$'id: acmeroot22\nwsm: {anfs: enabled}\nagm: {coordinator: {harness: none}}'
  wsm install acme >/dev/null
  [ "$(cat "$A")" = enabled ] && [ "$(cat "$P")" = none ]
  # taken out of space.yml: the record goes (the machine's default)
  space_def acme <<<$'id: acmeroot22'
  [ "$(ls_field acme coordinator)" = outdated ]
  run wsm install acme
  [[ "$output" == *"anfs: unset (the machine's ANFS_WSM_ANFS)"* ]] || { echo "$output"; false; }
  [ ! -e "$A" ] && [ "$(ls_field acme coordinator)" = ok ]
  space_def acme <<<$'id: acmeroot22\nwsm: {anfs: none}'
  wsm install acme >/dev/null
  wsm remove -y acme >/dev/null
  [ ! -e "$A" ] && [ ! -e "$P" ] && [ ! -d "${A%/*}" ]
}

@test "anfs: a value other than enabled or none warns, in install and ls, and is recorded as none" {
  local A="$ANFS_STATE_HOME/leases/acmeroot22/anfs.policy" y
  for y in off true '{on: 1}' '""' '[enabled]'; do
    space_def acme <<<"id: acmeroot22"$'\n'"wsm: {anfs: $y}"
    run wsm install acme
    [ "$status" -eq 0 ]
    [[ "$output" == *"acme: wsm.anfs: is enabled or none: treated as none"* ]] || { echo "$y: $output"; false; }
    [ "$(cat "$A")" = none ] || { echo "$y"; false; }
    run wsm ls
    [ "$status" -eq 0 ] && [[ "$output" == *"acme: wsm.anfs: is enabled or none: treated as none"* ]] || { echo "$y: $output"; false; }
  done
  space_def acme <<<$'id: acmeroot22\nwsm: {anfs: enabled}'
  wsm install acme >/dev/null
  run wsm ls
  [[ "$output" != *"anfs:"* ]]
}

@test "anfs: wsm id create records it with the policy for an installed space" {
  NOID=1 space_def acme <<<'wsm: {anfs: none}'
  wsm install acme >/dev/null
  [ ! -d "$ANFS_STATE_HOME/leases" ]
  run wsm id create acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme: coordinator: claude hooks"* && "$output" == *"acme: anfs: none"* ]] || { echo "$output"; false; }
  local id
  id=$(space_id acme)
  [ "$(cat "$ANFS_STATE_HOME/leases/$id/anfs.policy")" = none ]
}

# lease.sh's anfs_space_enabled <space id>: what every harness's adapter asks
enabled() {
  bash -c 'source "$ANFS_LIB/bash.sh"; for l in paths log files events lease; do source "$ANFS_LIB/$l.sh"; done
    anfs_space_enabled "$1"; echo "$?:$REPLY"' _ "$@"
}

@test "anfs_space_enabled: the space's recorded anfs: wins both ways; absent, ANFS_WSM_ANFS (environment, wsm.local.env, wsm.env), else enabled" {
  local d="$ANFS_STATE_HOME/leases/acmeroot22"
  [ "$(enabled acmeroot22)" = 0:enabled ]
  [ "$(enabled "")" = 0:enabled ]
  [ "$(ANFS_WSM_ANFS=none enabled acmeroot22)" = 1:none ]
  [ "$(ANFS_WSM_ANFS=enabled enabled acmeroot22)" = 0:enabled ]
  # the shipped file (its default commented), then the person's file, then the environment
  mkdir -p "$ANFS_WSM_CONFIG_HOME"
  ln -s "$BATS_TEST_DIRNAME/../home/.config/anfs/tools/wsm/wsm.env" "$ANFS_WSM_CONFIG_HOME/wsm.env"
  grep -qx '#ANFS_WSM_ANFS=enabled' "$ANFS_WSM_CONFIG_HOME/wsm.env"
  [ "$(enabled acmeroot22)" = 0:enabled ]
  echo 'ANFS_WSM_ANFS=none' > "$ANFS_WSM_CONFIG_HOME/wsm.local.env"
  [ "$(enabled acmeroot22)" = 1:none ]
  [ "$(enabled "")" = 1:none ]
  [ "$(ANFS_WSM_ANFS=enabled enabled acmeroot22)" = 0:enabled ]
  # an empty value in the environment is no value: the files'
  [ "$(ANFS_WSM_ANFS= enabled acmeroot22)" = 1:none ]
  # the space's record beats the machine's value, both ways
  mkdir -p "$d"
  echo enabled > "$d/anfs.policy"
  [ "$(enabled acmeroot22)" = 0:enabled ]
  echo none > "$d/anfs.policy"
  [ "$(ANFS_WSM_ANFS=enabled enabled acmeroot22)" = 1:none ]
  rm "$ANFS_WSM_CONFIG_HOME/wsm.local.env"
  [ "$(enabled acmeroot22)" = 1:none ]
  # anything but enabled is none
  [ "$(ANFS_WSM_ANFS=yes enabled other00000)" = 1:none ]
}

@test "ANFS_WSM_ANFS is wsm's setting: wsm config show, set and unset; anfs's ANFS_ENABLED is not read" {
  mkdir -p "$ANFS_WSM_CONFIG_HOME" "$ANFS_CONFIG_HOME"
  ln -s "$BATS_TEST_DIRNAME/../home/.config/anfs/tools/wsm/wsm.env" "$ANFS_WSM_CONFIG_HOME/wsm.env"
  run wsm config show ANFS_WSM_ANFS
  [ "$status" -eq 0 ] && [ "$output" = enabled ]
  run wsm config set ANFS_WSM_ANFS=none
  [ "$status" -eq 0 ]
  grep -qx 'ANFS_WSM_ANFS=none' "$ANFS_WSM_CONFIG_HOME/wsm.local.env"
  [ "$(wsm config show ANFS_WSM_ANFS)" = none ]
  [ "$(enabled other00000)" = 1:none ]
  wsm config remove ANFS_WSM_ANFS >/dev/null
  [ "$(enabled other00000)" = 0:enabled ]
  # the old name, in anfs's files or the environment, is nothing
  echo 'ANFS_ENABLED=none' > "$ANFS_CONFIG_HOME/anfs.local.env"
  [ "$(ANFS_ENABLED=none enabled other00000)" = 0:enabled ]
  not grep -q ANFS_ENABLED "$BATS_TEST_DIRNAME/../../core/home/.config/anfs/anfs.env"
}
