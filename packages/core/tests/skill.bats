#!/usr/bin/env bats
# lib/anfs/skill.sh: the skills CLI with a scope (-g or a directory), the agents ppm's trackers
# declare, and what is installed. skills is a stub that logs its arguments and working directory;
# npx is one that fails, so a call through npx is a failure (anfs-etut4).
# Run: bats packages/core/tests/skill.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
load not  # not <command>: tests/not.bash

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_STATE_HOME="$HOME/.local/state" ANFS_LOG=off
  unset ANFS_PPM_STATE_HOME ANFS_DATA_HOME XDG_DATA_HOME XDG_CONFIG_HOME
  mkdir -p "$HOME" "$T/bin"
  cat > "$T/bin/skills" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == list ]] && { echo "${SKILLS_LIST:-[]}"; exit 0; }
printf '%s|%s\n' "$PWD" "$*" >> "$SKILLS_LOG"
STUB
  printf '#!/usr/bin/env bash\necho "npx $*" >> "$NPX_RAN"; exit 1\n' > "$T/bin/npx"
  chmod +x "$T/bin/skills" "$T/bin/npx"
  export SKILLS_LOG="$T/skills.log" NPX_RAN="$T/npx.ran" PATH="$T/bin:$PATH"
  # shellcheck source=/dev/null
  source "$LIB/paths.sh"
  source "$LIB/log.sh"
  source "$LIB/skill.sh"
}

@test "cli -g: -g before the first option; the skills program itself, never npx" {
  anfs_skill_cli -g add /x -y -s a -a widget-agent
  anfs_skill_cli -g remove a b -y -a widget-agent
  anfs_skill_cli -g update
  run cat "$SKILLS_LOG"
  [ "${lines[0]}" = "$PWD|add /x -g -y -s a -a widget-agent" ]
  [ "${lines[1]}" = "$PWD|remove a b -g -y -a widget-agent" ]
  [ "${lines[2]}" = "$PWD|update -g" ]
  [ ! -e "$NPX_RAN" ]
}

@test "cli <dir>: no -g, run in that directory, the caller's cwd unchanged" {
  mkdir -p "$T/space"
  local here="$PWD"
  anfs_skill_cli "$T/space" add /x -y -s a -a widget-agent
  [ "$PWD" = "$here" ]
  run cat "$SKILLS_LOG"
  [ "$output" = "$(cd "$T/space" && pwd)|add /x -y -s a -a widget-agent" ]
  anfs_skill_unlink "$T/space" acme-agent a b
  anfs_skill_remove "$T/space" a   # not installed (the list is empty): nothing run
  run cat "$SKILLS_LOG"
  [[ "${lines[1]}" == *"|remove a b -y -a acme-agent" ]]
  [ "${#lines[@]}" -eq 2 ]
  [ ! -e "$NPX_RAN" ]
}

@test "require: the skills program resolved once per process; missing, the install command and 1" {
  anfs_skill_require
  [ "$ANFS_SKILL_BIN" = "$T/bin/skills" ]
  rm "$T/bin/skills"
  anfs_skill_require            # resolved already: not looked up again
  ANFS_SKILL_BIN=""
  PATH="$T/bin:/usr/bin:/bin" run anfs_skill_require
  [ "$status" -eq 1 ]
  [[ "$output" == *"the skills CLI is not installed: ppm install psm"* ]]
  CLI_TOOL=wsm PATH="$T/bin:/usr/bin:/bin" run anfs_skill_require
  [[ "$output" == *"ppm install wsm"* ]]
  PATH="$T/bin:/usr/bin:/bin" run anfs_skill_cli -g list --json
  [ "$status" -eq 1 ]
  [ ! -e "$NPX_RAN" ]           # never npx in its place
}

@test "agents: meta.agent of installed ppm packages, a map (id: display name), one or a list, csv and sorted" {
  src ai
  addr_lib
  local s="$T/srcs/ai/packages" t="$XDG_STATE_HOME/anfs/tools/ppm/installed/ai"
  mkdir -p "$s/widget" "$s/map" "$s/two" "$s/none" "$t"
  printf 'meta:\n  agent: widget-agent\n' > "$s/widget/package.yml"
  printf 'meta:\n  agent: [gizmo-agent, acme-agent]\n' > "$s/two/package.yml"
  printf 'meta:\n  agent: {nimbus-agent: Nimbus Agent, nimbus-cli: Nimbus CLI}\n' > "$s/map/package.yml"
  echo 'version: 0.1.0' > "$s/none/package.yml"
  run anfs_skill_agents
  [ -z "$output" ]
  for p in widget two map none; do echo 'version: 0.1.0' > "$t/$p.yml"; done
  run anfs_skill_agents
  [ "$output" = "acme-agent,gizmo-agent,nimbus-agent,nimbus-cli,widget-agent" ]
  anfs_skill_agents_reply
  [ "$REPLY" = "acme-agent,gizmo-agent,nimbus-agent,nimbus-cli,widget-agent" ]
  run anfs_skill_package_agents ai/two
  [ "$output" = $'gizmo-agent\nacme-agent' ]
  run anfs_skill_package_agents ai/map
  [ "$output" = $'nimbus-agent\nnimbus-cli' ]
  run anfs_skill_package_agents ai/gone
  [ -z "$output" ]
}

@test "display, id: a map's display names both ways; a bare id has none; a removed package's still known" {
  agent_pkg acme '{acme-agent: Acme Agent}'
  agent_pkg widget '[widget-agent]'
  [ "$(anfs_skill_display acme-agent)" = "Acme Agent" ]
  [ "$(anfs_skill_id "Acme Agent")" = acme-agent ]
  not anfs_skill_display widget-agent
  not anfs_skill_display nosuch
  not anfs_skill_display ""
  not anfs_skill_id "Nosuch Agent"
  # its tracker gone (ppm removed it, then calls psm agent rm): the source's package.yml still says
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/acme.yml"
  [ "$(anfs_skill_display acme-agent)" = "Acme Agent" ]
  [ "$(anfs_skill_id "Acme Agent")" = acme-agent ]
  # built once in this shell: read from the table, not the package.yml, after that
  anfs_skill_display_reply acme-agent
  [ "$REPLY" = "Acme Agent" ]
  rm "$T/srcs/ai/packages/acme/package.yml"
  REPLY=""
  anfs_skill_display_reply acme-agent
  [ "$REPLY" = "Acme Agent" ]
}

@test "status: ok for every agent, partial for some, missing; unknown ids are not ok" {
  agent_pkg acme '{acme-agent: Acme Agent}'
  agent_pkg widget '{widget-agent: Widget Agent}'
  agent_pkg bare bare-agent
  export SKILLS_LIST='[{"name":"a","agents":["Widget Agent","Acme Agent"],"source":""},{"name":"b","agents":["Widget Agent"]}]'
  anfs_skill_load -g
  [ "$(anfs_skill_status a widget-agent,acme-agent)" = ok ]
  [ "$(anfs_skill_status b widget-agent,acme-agent)" = partial ]
  [ "$(anfs_skill_status c widget-agent)" = missing ]
  [ "$(anfs_skill_status a nosuch)" = partial ]
  # an id with no display name is not known to be there either: re-added, not skipped
  [ "$(anfs_skill_status a bare-agent)" = partial ]
}

@test "sync_rows: adds what is missing, skips what is there, forces local paths, waits without agents" {
  agent_pkg widget '{widget-agent: Widget Agent}'
  mkdir -p "$T/space"
  export SKILLS_LIST='[{"name":"a","agents":["Widget Agent"]}]'
  anfs_skill_load "$T/space"
  anfs_skill_sync_rows "$T/space" false widget-agent < <(printf '%s\n' "x|/s|a,b|" "y|o/r|*|" "z|/l|a|")
  [ "$ANFS_SKILL_SYNCED" = 2 ]
  [ "$ANFS_SKILL_CURRENT" = 1 ]
  run cat "$SKILLS_LOG"
  [[ "${lines[0]}" == *"|add /s -y -s b -a widget-agent" ]]
  [[ "${lines[1]}" == *"|add o/r -y -s * -a widget-agent" ]]
  : > "$SKILLS_LOG"
  anfs_skill_sync_rows "$T/space" true widget-agent <<< "z|/l|a|"
  [[ "$(cat "$SKILLS_LOG")" == *"|add /l -y -s a -a widget-agent" ]]
  anfs_skill_sync_rows "$T/space" true "" <<< "z|/l|a|"
  [ "$ANFS_SKILL_WAITING" = 1 ]
  [ "$ANFS_SKILL_SYNCED" = 0 ]
}

@test "cli: an empty, relative or missing scope is refused, nothing run" {
  run anfs_skill_cli "" list --json
  [ "$status" -eq 1 ]
  [[ "$output" == *"not a directory to install skills in: ''"* ]]
  run anfs_skill_cli relative add /x -y
  [ "$status" -eq 1 ]
  run anfs_skill_cli "$T/nope" add /x -y
  [ "$status" -eq 1 ]
  run anfs_skill_remove "" a
  [ "$status" -eq 1 ]
  [ ! -e "$SKILLS_LOG" ]
}

@test "has: a universal agent (the shared .agents/skills its project folder) the list leaves out counts when the copy is there" {
  agent_pkg acme '{acme-agent: Acme Agent}' .acme/skills
  agent_pkg widget '{widget-agent: Widget Agent}' .agents/skills
  agent_pkg gizmo '{gizmo-agent: Gizmo Agent}' '[./.agents/skills/]'
  agent_pkg nimbus '{nimbus-agent: Nimbus Agent}'
  export SKILLS_LIST='[{"name":"a","agents":["Acme Agent"],"path":"/s/.agents/skills/a"},{"name":"b","agents":["Acme Agent"],"path":"/s/.acme/skills/b"}]'
  anfs_skill_load -g
  [ "$(anfs_skill_status a widget-agent,acme-agent)" = ok ]
  [ "$(anfs_skill_status a gizmo-agent)" = ok ]
  [ "$(anfs_skill_status b widget-agent,acme-agent)" = partial ]
  [ "$(anfs_skill_status a nimbus-agent)" = partial ]
  anfs_skill_universal widget-agent
  anfs_skill_universal gizmo-agent
  not anfs_skill_universal acme-agent
  not anfs_skill_universal nimbus-agent
}

@test "remove: -a for the agents each is on, never unscoped; the shared copy and lock entry go, nothing else" {
  mkdir -p "$T/space/.agents/skills/a" "$T/space/skills/a" "$HOME/.agents/skills/a" "$HOME/agent/skills/a"
  printf '{"version":1,"skills":{"a":{},"keep":{}}}\n' > "$T/space/skills-lock.json"
  printf '{"version":3,"skills":{"a":{},"keep":{}},"dismissed":{}}\n' > "$HOME/.agents/.skill-lock.json"
  echo mine > "$T/space/skills/a/SKILL.md"
  echo mine > "$HOME/agent/skills/a/SKILL.md"
  agent_pkg acme '{acme-agent: Acme Agent}'
  agent_pkg widget '{widget-agent: Widget Agent}'
  export SKILLS_LIST='[{"name":"a","agents":["Acme Agent","Widget Agent"]}]'
  anfs_skill_remove "$T/space" a gone
  [ "${ANFS_SKILL_REMOVED[*]}" = a ]
  anfs_skill_remove -g a
  run cat "$SKILLS_LOG"
  [[ "${lines[0]}" == *"|remove a -y -a acme-agent widget-agent" ]]
  [[ "${lines[1]}" == *"|remove a -g -y -a acme-agent widget-agent" ]]
  [ ! -e "$T/space/.agents/skills/a" ] && [ ! -e "$HOME/.agents/skills/a" ]
  [ -f "$T/space/skills/a/SKILL.md" ]
  [ -f "$HOME/agent/skills/a/SKILL.md" ]
  [ "$(yq -p json -r '.skills | keys | join(",")' "$T/space/skills-lock.json")" = keep ]
  [ "$(yq -p json -r '.skills | keys | join(",")' "$HOME/.agents/.skill-lock.json")" = keep ]
  run anfs_skill_remove "" a
  [ "$status" -eq 1 ]
}

# --- addresses and live links (plan resources/03-skills) ----------------------------------------

# Sources for the address tests: the organisation <org> (resolve: auto), its default source at
# $T/srcs/<org> (linked at sources/<org>/anfs); its origin <url> when given, else that directory
src() {
  local f="$HOME/.config/anfs/machine.yml"
  mkdir -p "$T/srcs/$1" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources/$1"
  ln -sfn "$T/srcs/$1" "$HOME/.local/share/anfs/sources/$1/anfs"
  [[ -f "$f" ]] || echo 'organizations: {}' > "$f"
  O="$1" U="${2:-$T/srcs/$1}" yq -i '.organizations[strenv(O)] = {"resolve": "auto", "sources": {"anfs": {"origin": strenv(U)}}}' "$f"
}
sk() { mkdir -p "$T/srcs/$1/skills/$2"; echo s > "$T/srcs/$1/skills/$2/SKILL.md"; }
addr_lib() {
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  unset ANFS_CONFIG_HOME _ANFS_SOURCES_DIR
  source "$LIB/paths.sh"
  source "$LIB/sources.sh"
  source "$LIB/resolve.sh"
  anfs_gitsrc_env
}
# An installed ppm package ai/<pkg> (the source ai, resolve.sh loaded) declaring meta.agent <yaml>
# and, when given, meta.skills.project <folder>
agent_pkg() {
  [[ -e "$HOME/.local/share/anfs/sources/ai/anfs" ]] || { src ai; addr_lib; }
  mkdir -p "$T/srcs/ai/packages/$1" "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai"
  printf 'meta:\n  agent: %s\n' "$2" > "$T/srcs/ai/packages/$1/package.yml"
  [[ -z "${3:-}" ]] || printf '  skills: {project: %s}\n' "$3" >> "$T/srcs/ai/packages/$1/package.yml"
  echo 'version: 0.1.0' > "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/$1.yml"
}

@test "parse: source/name and a bare name link; owner/repo[:skill] is npx's; the interception" {
  src top git@github.com:org/top.git
  src low
  sk top a
  sk low a
  sk low b
  addr_lib
  anfs_skill_parse top/a
  [ "$ANFS_SKILL_HOW $ANFS_SKILL_NAME $ANFS_SKILL_ADDR $ANFS_SKILL_SHADOWED" = "link a top/a low" ]
  [ "$ANFS_SKILL_DIR" = "$(cd -P "$T/srcs/top/skills/a" && pwd)" ]
  anfs_skill_parse b
  [ "$ANFS_SKILL_HOW $ANFS_SKILL_ADDR" = "link low/b" ]
  anfs_skill_parse owner/repo
  [ "$ANFS_SKILL_HOW|$ANFS_SKILL_NAME|$ANFS_SKILL_REPO|$ANFS_SKILL_ADDR" = "npx|*|owner/repo|owner/repo" ]
  anfs_skill_parse git@gitlab.com:o/r:one
  [ "$ANFS_SKILL_HOW|$ANFS_SKILL_NAME|$ANFS_SKILL_REPO" = "npx|one|git@gitlab.com:o/r" ]
  # the repo is a source's, or the skill is one a source has: linked
  anfs_skill_parse https://github.com/org/top.git:a
  [ "$ANFS_SKILL_HOW $ANFS_SKILL_ADDR" = "link top/a" ]
  anfs_skill_parse someone/else:b
  [ "$ANFS_SKILL_HOW $ANFS_SKILL_ADDR" = "link low/b" ]
  not anfs_skill_parse org/top
  not anfs_skill_parse top/nope
  [ "$ANFS_SKILL_ERR" = "no skill 'nope' in top" ]
  not anfs_skill_parse nope
  not anfs_skill_parse ""
}

@test "link, state, unlink: the directory linked in .agents and each declared folder; the shared folder once" {
  src acme
  sk acme a
  addr_lib
  local s="$T/srcs/ai/packages" t="$XDG_STATE_HOME/anfs/tools/ppm/installed/ai"
  src ai
  mkdir -p "$T/srcs/ai/packages/acme" "$T/srcs/ai/packages/widget" "$t"
  printf 'meta:\n  agent: {acme-agent: Acme Agent}\n  skills: {user: ~/.acme/skills, project: .acme/skills}\n' > "$T/srcs/ai/packages/acme/package.yml"
  printf 'meta:\n  agent: widget-agent\n  skills: {user: [~/.agents/skills], project: [.agents/skills]}\n' > "$T/srcs/ai/packages/widget/package.yml"
  echo 'version: 0.1.0' | tee "$t/acme.yml" > "$t/widget.yml"
  local d; d=$(cd -P "$T/srcs/acme/skills/a" && pwd)
  anfs_skill_places "$HOME" user
  [ "${ANFS_SKILL_PLACES[*]}" = "$HOME/.agents/skills $HOME/.acme/skills" ]
  [ "$(anfs_skill_link_state "$HOME" user a "$d")" = missing ]
  anfs_skill_link "$HOME" user a "$d"
  [ ${#ANFS_SKILL_MADE[@]} -eq 2 ]
  [ "$(cd -P "$HOME/.acme/skills/a" && pwd)" = "$d" ]
  [ "$(anfs_skill_link_state "$HOME" user a "$d")" = ok ]
  # a project: below the base
  mkdir -p "$T/space"
  anfs_skill_link "$T/space" project a "$d"
  [ -L "$T/space/.agents/skills/a" ] && [ -L "$T/space/.acme/skills/a" ]
  # something else at the shared place: replaced; a link anywhere else stays on unlink
  rm "$HOME/.agents/skills/a"; mkdir "$HOME/.agents/skills/a"
  [ "$(anfs_skill_link_state "$HOME" user a "$d")" = replaced ]
  not anfs_skill_link "$HOME" user a "$d"
  [[ "${ANFS_SKILL_BLOCKED[0]}" == "$HOME/.agents/skills/a"$'\t'"in the way" ]]
  anfs_skill_unlink_dir "$HOME" user a "$d"
  [ ! -e "$HOME/.acme/skills/a" ] && [ -d "$HOME/.agents/skills/a" ]
  # without a dir: any link into a source's skills/<name>, dangling too
  rm -rf "$T/srcs/acme/skills/a"
  anfs_skill_unlink_dir "$T/space" project a
  [ ! -L "$T/space/.agents/skills/a" ] && [ ! -L "$T/space/.acme/skills/a" ]
}

@test "agent_folders: what the packages declaring an agent name, installed or not" {
  src ai
  mkdir -p "$T/srcs/ai/packages/acme" "$T/srcs/ai/packages/widget"
  printf 'meta:\n  agent: [acme-agent, x]\n  skills: {user: ~/.acme/skills}\n' > "$T/srcs/ai/packages/acme/package.yml"
  printf 'meta:\n  agent: {widget-agent: Widget Agent, y: Y}\n  skills: {user: ~/.widget/skills}\n' > "$T/srcs/ai/packages/widget/package.yml"
  addr_lib
  [ "$(anfs_skill_agent_folders acme-agent user)" = "~/.acme/skills" ]
  [ "$(anfs_skill_agent_folders widget-agent user)" = "~/.widget/skills" ]
  [ -z "$(anfs_skill_agent_folders gizmo-agent user)" ]
}
