#!/usr/bin/env bats
# lib/anfs/scope.sh's anfs_active_space and anfs_active_org (anfs-0zvi6, pigeon): the command
# line, then ANFS_SPACE (a space path or a space id), then the directory (a job's worktree its
# job's space; the logical path, then the canonical), then none; the line when the environment and
# the directory differ; a list's rule; cli.sh's shared --space and --organization reaching it; an
# event's space. A temp HOME with every XDG directory in it.
# Run: timeout 120 bats packages/core/tests/active-space.bats </dev/null

bats_require_minimum_version 1.5.0

setup() {
  unset ANFS_SCOPE ANFS_SCOPE_RUN ANFS_SPACE _ANFS_SOURCES_DIR ANFS_JOB _ANFS_JOB_SAID _ANFS_SPACE_OPT _ANFS_ORG_OPT
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON ANFS_QUIET
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share"
  export XDG_STATE_HOME="$T/home/.local/state" XDG_CACHE_HOME="$T/home/.cache" ANFS_LOG=off
  LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  S="$HOME/.local/share/anfs/sources" ORGS="$HOME/.local/share/anfs/organizations"
  # acme (a root space, tech, tech/web) and beta (no root space), a job of acme's, a checkout
  # outside every tree
  mkdir -p "$S/acme" "$S/beta" "$T/acme/spaces" "$ORGS/acme/spaces/tech/web" "$ORGS/acme/spaces/ops" \
    "$ORGS/beta/machines" "$ORGS/acme/jobs/j/kernel/sub" "$ORGS/acme/jobs/k/kernel" "$T/checkout/sub" "$T/out"
  SPACES="$ORGS/acme/spaces"
  ln -s "$T/acme" "$S/acme/anfs"
  printf 'id: aaaaaaaaaa\n' > "$SPACES/space.yml"
  printf 'id: bbbbbbbbbb\n' > "$SPACES/tech/space.yml"
  printf 'id: cccccccccc\n' > "$SPACES/tech/web/space.yml"
  printf 'id: dddddddddd\n' > "$SPACES/ops/space.yml"
  printf 'branch: j\norg: acme\nspace: acme/tech\n' > "$ORGS/acme/jobs/j/.job.yml"
  printf 'branch: k\norg: acme\n' > "$ORGS/acme/jobs/k/.job.yml"
  # a source linked into a space (as technical/kernel is), and a link to a space from outside
  ln -s "$T/checkout" "$SPACES/tech/kernel"
  ln -s "$SPACES/tech/web" "$T/to-web"
  source "$LIB/paths.sh"
  source "$LIB/scope.sh"
}

act() { anfs_active_space "$@" && echo "$_ANFS_ACTIVE_SPACE|$_ANFS_ACTIVE_ORG|$_ANFS_ACTIVE_SID|$_ANFS_ACTIVE_FROM"; }

@test "the command line: a path, an organisation, a space id, a bare name from the directory; 2 when it names none" {
  cd "$T/out"
  [ "$(act --space acme/tech)" = "acme/tech|acme|bbbbbbbbbb|flag" ]
  [ "$(act --space acme/tech/)" = "acme/tech|acme|bbbbbbbbbb|flag" ]
  [ "$(act --space acme)" = "acme|acme|aaaaaaaaaa|flag" ]
  [ "$(act --space beta)" = "beta|beta||flag" ]
  [ "$(act --space cccccccccc)" = "acme/tech/web|acme|cccccccccc|flag" ]
  _ANFS_SPACE_OPT=acme/ops; [ "$(act)" = "acme/ops|acme|dddddddddd|flag" ]; _ANFS_SPACE_OPT=""
  run anfs_active_space --space acme/nope; [ "$status" -eq 2 ]
  anfs_active_space --space acme/nope || [[ "$_ANFS_ACTIVE_WHY" == *"'acme/nope' names no space"* ]]
  run anfs_active_space --space ../x; [ "$status" -eq 2 ]
  # a bare name: from the directory's walk (a child, the space itself, a sibling, the organisation)
  run anfs_active_space --space web; [ "$status" -eq 2 ]
  cd "$SPACES/tech"
  [ "$(act --space web)" = "acme/tech/web|acme|cccccccccc|flag" ]
  [ "$(act --space ops)" = "acme/ops|acme|dddddddddd|flag" ]
  [ "$(act --space tech)" = "acme/tech|acme|bbbbbbbbbb|flag" ]
  # the command line wins over the environment and the directory
  ANFS_SPACE=acme/ops; [ "$(act --space acme/tech/web)" = "acme/tech/web|acme|cccccccccc|flag" ]
}

@test "ANFS_SPACE: a path or a space id, never a bare name; it wins over the directory, with one line" {
  cd "$T/out"
  ANFS_SPACE=acme/tech; [ "$(act)" = "acme/tech|acme|bbbbbbbbbb|environment" ]
  ANFS_SPACE=dddddddddd; [ "$(act)" = "acme/ops|acme|dddddddddd|environment" ]
  ANFS_SPACE=acme; [ "$(act)" = "acme|acme|aaaaaaaaaa|environment" ]
  ANFS_SPACE=web run anfs_active_space; [ "$status" -eq 2 ]
  ANFS_SPACE=acme/nope; anfs_active_space || [[ "$_ANFS_ACTIVE_WHY" == "ANFS_SPACE=acme/nope: names no space"* ]]
  # outside every space: no line
  ANFS_SPACE=acme/tech run --separate-stderr anfs_active_space
  [ "$status" -eq 0 ] && [ -z "$stderr" ]
  # another space's directory: the environment's, and the line
  cd "$SPACES/ops"
  export ANFS_SPACE=acme/tech
  run --separate-stderr act
  [ "$status" -eq 0 ] && [ "$output" = "acme/tech|acme|bbbbbbbbbb|environment" ]
  [ "$stderr" = "acme/tech (from ANFS_SPACE; the directory is acme/ops's)" ]
  # the same space: no line; -q or --quiet: none; a tool another runs: none (it still follows it)
  cd "$SPACES/tech"; run --separate-stderr anfs_active_space; [ -z "$stderr" ]
  cd "$SPACES/ops"
  ANFS_QUIET=true run --separate-stderr anfs_active_space; [ -z "$stderr" ]
  run --separate-stderr anfs_active_space --quiet; [ -z "$stderr" ]
  ANFS_SCOPE_RUN=1 run --separate-stderr act
  [ "$output" = "acme/tech|acme|bbbbbbbbbb|environment" ] && [ -z "$stderr" ]
  # said once a run
  anfs_active_space 2>"$T/err1"; anfs_active_space 2>"$T/err2"
  [ -s "$T/err1" ] && [ ! -s "$T/err2" ]
}

@test "the directory: the nearest space.yml, logical then canonical; a job's worktree its job's space; an organisation's folder; none" {
  cd "$SPACES/tech/web"; [ "$(act)" = "acme/tech/web|acme|cccccccccc|directory" ]
  cd "$SPACES"; [ "$(act)" = "acme|acme|aaaaaaaaaa|directory" ]
  # a source linked into a space is in that space (the logical path first)
  cd "$SPACES/tech/kernel/sub"; [ "$(act)" = "acme/tech|acme|bbbbbbbbbb|directory" ]
  # a link to a space from outside: the canonical path
  cd "$T/to-web"; [ "$(act)" = "acme/tech/web|acme|cccccccccc|directory" ]
  # a job's worktree: its .job.yml's space, else its organisation
  cd "$ORGS/acme/jobs/j/kernel/sub"; [ "$(act)" = "acme/tech|acme|bbbbbbbbbb|directory" ]
  cd "$ORGS/acme/jobs/k/kernel"; [ "$(act)" = "acme|acme|aaaaaaaaaa|directory" ]
  # an organisation's folder in no space: the organisation (no root space: no id)
  cd "$ORGS/beta/machines"; [ "$(act)" = "beta|beta||directory" ]
  cd "$T/out"; run anfs_active_space; [ "$status" -eq 1 ] && [ -z "$output" ]
  anfs_active_space || [ "$_ANFS_ACTIVE_FROM" = none ]
  # the parts alone
  anfs_space_at "$SPACES/tech/web" && [ "$_ANFS_ACTIVE_SPACE" = acme/tech/web ]
  anfs_space_named bbbbbbbbbb && [ "$_ANFS_ACTIVE_SPACE" = acme/tech ] && [ "$_ANFS_ACTIVE_DIR" = "$SPACES/tech" ]
}

@test "--list: ANFS_SPACE and the directory for the command typed alone, the directory with ANFS_SCOPE=directory" {
  cd "$SPACES/tech"
  run anfs_active_space --list; [ "$status" -eq 1 ]
  ANFS_SCOPE=directory; [ "$(act --list)" = "acme/tech|acme|bbbbbbbbbb|directory" ]
  ANFS_SCOPE_RUN=1 run anfs_active_space --list; [ "$status" -eq 1 ]
  unset ANFS_SCOPE
  export ANFS_SPACE=acme/ops
  [ "$(act --list 2>/dev/null)" = "acme/ops|acme|dddddddddd|environment" ]
  ANFS_SCOPE_RUN=1 run anfs_active_space --list; [ "$status" -eq 1 ]
  # its command line, in any process
  ANFS_SCOPE_RUN=1; [ "$(act --list --space acme/tech/web)" = "acme/tech/web|acme|cccccccccc|flag" ]
}

@test "anfs_active_org: --organization, the shared option, else the active space's first segment" {
  cd "$T/out"
  anfs_active_org --organization beta && [ "$REPLY" = beta ] && [ "$_ANFS_ACTIVE_FROM" = flag ]
  _ANFS_ORG_OPT=acme anfs_active_org && [ "$REPLY" = acme ]
  run anfs_active_org --organization nope; [ "$status" -eq 2 ]
  run anfs_active_org; [ "$status" -eq 1 ]
  ANFS_SPACE=acme/tech anfs_active_org && [ "$REPLY" = acme ] && [ "$_ANFS_ACTIVE_FROM" = environment ]
  cd "$ORGS/beta/machines"; anfs_active_org && [ "$REPLY" = beta ]
}

@test "scope_org: ANFS_SPACE's organisation narrows the typed command's list whatever ANFS_SCOPE says" {
  cd "$T/out"
  ANFS_SPACE=acme/tech run --separate-stderr anfs_scope_org false
  [ "$status" -eq 0 ] && [ "$stderr" = "acme (from ANFS_SPACE); --all for every organisation" ]
  ANFS_SPACE=acme/tech run anfs_scope_org true; [ "$status" -eq 1 ]
  ANFS_SPACE=acme/tech ANFS_SCOPE_RUN=1 run anfs_scope_org false; [ "$status" -eq 1 ]
}

# A tool declaring the shared options, run as a person types it
tool() {
  cat > "$T/tool" <<EOF
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/bash.sh"; source "$LIB/paths.sh"; source "$LIB/log.sh"; source "$LIB/cli.sh"; source "$LIB/scope.sh"
CLI_TOOL=tt CLI_VERSION=1 CLI_DESCRIPTION="tt: a test" CLI_COMMON="where"
cli_cmd where "Where it acts" --space
cli_cmd org "Which organisation" --organization
cli_cmd both "Both" --space "SPEC: A space of mine" --organization
cli_group thing "Things"
cli_cmd "thing list" "Things" --space --table "THING:thing SPACE:space"
cli_cmd plain "Nothing"
cmd_where() { local rc=0; anfs_active_space || rc=\$?; echo "\$rc \${REPLY:-} \$_ANFS_ACTIVE_FROM"; }
cmd_org() { local rc=0; anfs_active_org || rc=\$?; echo "\$rc \${REPLY:-}"; }
cmd_both() { echo "\$_ANFS_SPACE_OPT|\$_ANFS_ORG_OPT"; }
cmd_thing_list() { echo "\${_ANFS_SPACE_OPT:-}|\${CLI_FILTER[space]:-}"; }
cmd_plain() { :; }
cli_standard
cli_dispatch "\$@"
EOF
  chmod +x "$T/tool"
}

@test "cli.sh: --space and --organization declared on a command, their values the resolver's; __spaces" {
  tool
  cd "$T/out"
  run "$T/tool" where --space acme/tech; [ "$output" = "0 acme/tech flag" ]
  run "$T/tool" where; [ "$output" = "1  none" ]
  ANFS_SPACE=acme/ops run "$T/tool" where; [ "$output" = "0 acme/ops environment" ]
  run "$T/tool" org --organization beta; [ "$output" = "0 beta" ]
  run "$T/tool" both --space x --organization y; [ "$output" = "x|y" ]
  run "$T/tool" plain --space acme; [ "$status" -eq 64 ]
  # a list with a space key: --space is its filter flag, not the resolver's
  run "$T/tool" thing list --space acme; [ "$output" = "|acme" ]
  run "$T/tool" where -h
  [[ "$output" == *"--space <space>"*"ANFS_SPACE"* ]] || [[ "$output" == *"--space"*"ANFS_SPACE"* ]]
  run "$T/tool" both -h; [[ "$output" == *"A space of mine"* ]] && [[ "$output" == *"--organization"* ]]
  run "$T/tool" __spaces
  [[ "$(printf '%s' "$output" | tr '\0' '\n')" == *$'where\tcmd_where\tspace'* ]]
  [[ "$(printf '%s' "$output" | tr '\0' '\n')" == *$'both\tcmd_both\tspace organization'* ]]
  [[ "$(printf '%s' "$output" | tr '\0' '\n')" == *$'thing list\tcmd_thing_list\tspace filter'* ]]
  [[ "$(printf '%s' "$output" | tr '\0' '\n')" == *$'plain\tcmd_plain\t'* ]]
}

@test "an event's space: ANFS_SPACE, a job's worktree its job's space, the directory; never the command's --space" {
  cd "$ORGS/acme/jobs/j/kernel"
  ( source "$LIB/log.sh"; source "$LIB/events.sh"; _ANFS_SPACE_OPT=acme/ops anfs_event_log a.b one )
  ls "$HOME/.local/state/anfs/events/bbbbbbbbbb/"*.jsonl
  cd "$T/out"
  ( source "$LIB/log.sh"; source "$LIB/events.sh"; ANFS_SPACE=cccccccccc anfs_event_log a.b two )
  grep -q '"subject":"two"' "$HOME/.local/state/anfs/events/cccccccccc/"*.jsonl
  run bash -c "source '$LIB/paths.sh'; source '$LIB/log.sh'; source '$LIB/events.sh'; ANFS_SPACE=acme/nope anfs_event_log a.b three"
  [[ "$output" == *"ANFS_SPACE=acme/nope names no space: the event goes to the machine scope"* ]]
}
