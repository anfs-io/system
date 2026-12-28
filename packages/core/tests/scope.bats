#!/usr/bin/env bats
# lib/anfs/scope.sh (anfs-xt1ee): the organisation and space a directory is in, what a list
# scopes to, a bare name against the directory, and only the command typed following it
# (cli_dispatch's ANFS_SCOPE_RUN). A temp HOME with every XDG directory in it.
# Run: timeout 120 bats packages/core/tests/scope.bats </dev/null

bats_require_minimum_version 1.5.0

setup() {
  unset ANFS_SCOPE ANFS_SCOPE_RUN _ANFS_SOURCES_DIR ANFS_JOB _ANFS_JOB_SAID
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON ANFS_QUIET
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share"
  export XDG_STATE_HOME="$T/home/.local/state" XDG_CACHE_HOME="$T/home/.cache" ANFS_LOG=off
  LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  S="$HOME/.local/share/anfs/sources" ORGS="$HOME/.local/share/anfs/organizations"
  # acme: its default source a link to $T/acme (spaces/ and packages/), its tree under its
  # organisation's directory (organizations/acme/spaces, XDG's), a job of it beside
  mkdir -p "$S/acme" "$T/acme/spaces/tech/web" "$T/acme/packages/x" "$ORGS/acme/spaces/tech/web/repo" "$ORGS/stray/spaces" \
    "$ORGS/acme/jobs/j/kernel"
  SPACES="$ORGS/acme/spaces"
  ln -s "$T/acme" "$S/acme/anfs"
  : > "$T/acme/spaces/space.yml"
  printf 'id: aaaaaaaaaa\n' > "$SPACES/space.yml"
  printf 'id: bbbbbbbbbb\n' > "$SPACES/tech/space.yml"
  source "$LIB/paths.sh"
  source "$LIB/scope.sh"
}

at() { anfs_scope_at "$1" && echo "$ANFS_SCOPE_ORG|$_ANFS_SCOPE_SPACE"; }

@test "scope_at: the tree, a sub-space, a job, a source checkout (through its link); none outside" {
  [ "$(at "$SPACES")" = "acme|acme" ]
  [ "$(at "$SPACES/tech/web/repo")" = "acme|acme/tech" ]
  [ "$(at "$ORGS/acme/jobs/j/kernel")" = "acme|" ]
  [ "$(at "$T/acme/packages/x")" = "acme|" ]
  [ "$(at "$S/acme/anfs/spaces/tech")" = "acme|acme" ]
  run anfs_scope_at "$HOME"; [ "$status" -eq 1 ]
  run anfs_scope_at "$ORGS"; [ "$status" -eq 1 ]
  # a folder of the tree that is no organisation
  run anfs_scope_at "$ORGS/stray/spaces"; [ "$status" -eq 1 ]
}

@test "scope_org: only with ANFS_SCOPE=directory, without --all, for the command typed; the line on stderr" {
  cd "$SPACES/tech"
  run anfs_scope_org false; [ "$status" -eq 1 ]
  export ANFS_SCOPE=directory
  run --separate-stderr anfs_scope_org false
  [ "$status" -eq 0 ]
  [ "$stderr" = "acme (from the current directory); --all for every organisation" ]
  anfs_scope_org false 2>/dev/null && [ "$REPLY" = acme ]
  run anfs_scope_org true; [ "$status" -eq 1 ]
  ANFS_JSON=true run --separate-stderr anfs_scope_org false
  [ "$status" -eq 0 ] && [ -z "$stderr" ]
  ANFS_SCOPE_RUN=1 run anfs_scope_org false; [ "$status" -eq 1 ]
  ANFS_SCOPE=bogus run --separate-stderr anfs_scope_org false
  [ "$status" -eq 1 ] && [[ "$stderr" == *"ANFS_SCOPE is directory or all, not bogus"* ]]
  cd "$HOME"
  run anfs_scope_org false; [ "$status" -eq 1 ]
}

@test "scope_name: a child of the space you are in, else of the organisation; 1 with a /, 2 outside" {
  export ANFS_SCOPE=directory
  cd "$SPACES/tech/web/repo"
  anfs_scope_name frontend && [ "$REPLY" = acme/tech/frontend ]
  cd "$T/acme/packages"
  anfs_scope_name m && [ "$REPLY" = acme/m ]
  run anfs_scope_name acme/m; [ "$status" -eq 1 ]
  cd "$HOME"
  run anfs_scope_name m; [ "$status" -eq 2 ]
  ANFS_SCOPE=all run anfs_scope_name m; [ "$status" -eq 1 ]
}

@test "scope_name with <exists>: a child, the space itself, a sibling, up to the organisation; 3 naming what was tried" {
  export ANFS_SCOPE=directory
  known() { case "$1" in acme/tech|acme/ops|acme) return 0 ;; esac; return 1; }
  cd "$SPACES/tech/web/repo"
  anfs_scope_name tech known && [ "$REPLY" = acme/tech ]
  anfs_scope_name ops known && [ "$REPLY" = acme/ops ]
  anfs_scope_name acme known && [ "$REPLY" = acme ]
  run anfs_scope_name nope known; [ "$status" -eq 3 ]
  anfs_scope_name nope known || [ "$_ANFS_SCOPE_TRIED" = "acme/tech/nope, acme/nope" ]
  anfs_scope_levels; [ "${ANFS_SCOPE_LEVELS[*]}" = "acme/tech acme" ]
}

@test "cli_dispatch: the run's first tool takes ANFS_SCOPE_RUN; a tool it runs has another pid" {
  cat > "$T/tool" <<EOF2
#!/usr/bin/env bash
source "$LIB/paths.sh"; source "$LIB/log.sh"; source "$LIB/table.sh"; source "$LIB/cli.sh"
CLI_TOOL=tool CLI_DESCRIPTION="t" CLI_COMMON="run"
cli_cmd run "Print the marker and whether this pid holds it, then a child's"
cmd_run() { echo "\$ANFS_SCOPE_RUN \$\$ \$([[ "\$ANFS_SCOPE_RUN" == "\$\$" ]] && echo top)"; [[ -n "\${CHILD:-}" ]] || CHILD=1 "$T/tool" run; }
cli_dispatch "\$@"
EOF2
  chmod +x "$T/tool"
  run "$T/tool" run
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == *" top" ]]
  [[ "${lines[1]}" != *" top" ]]
  [ "${lines[0]%% *}" = "${lines[1]%% *}" ]
}
