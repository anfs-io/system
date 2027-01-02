#!/usr/bin/env bats
# psm.skills in space.yml and wsm skill: a space's skills installed into its directory by the skills
# CLI (lib/anfs/skill.sh), for the agents ppm installed. skills is a stub: it logs its working
# directory and arguments, and `list` answers $SKILLS_LIST; npx fails if run (anfs-etut4). No
# network, nothing real installed.
# Run: bats packages/wsm/tests/skills.bats

load helper
setup() {
  wsm_setup
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/skills" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == list ]] && { echo "${SKILLS_LIST:-[]}"; exit 0; }
echo "$PWD|$*" >> "$SKILLS_LOG"
STUB
  printf '#!/usr/bin/env bash\necho "npx $*" >> "$NPX_RAN"; exit 1\n' > "$BATS_TEST_TMPDIR/bin/npx"
  chmod +x "$BATS_TEST_TMPDIR/bin/skills" "$BATS_TEST_TMPDIR/bin/npx"
  export SKILLS_LOG="$BATS_TEST_TMPDIR/skills.log" NPX_RAN="$BATS_TEST_TMPDIR/npx.ran" PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  mksource acme >/dev/null
  SD="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  agent widget '{widget-agent: Widget Agent}'
}

# An installed ppm package ai/<pkg> declaring meta.agent: <yaml> (a map of id: display name)
agent() {
  local s="$BATS_TEST_TMPDIR/srcs/ai/packages/$1"
  [[ -e "$HOME/.local/share/anfs/sources/ai/anfs" ]] || mksource ai >/dev/null
  mkdir -p "$s" "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai"
  printf 'meta:\n  agent: %s\n' "$2" > "$s/package.yml"
  echo 'version: 0.1.0' > "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/$1.yml"
}

# A skill <name> in the source at spaces/<dir>/<name>/SKILL.md
skill_file() {
  mkdir -p "$SD/$1/$2"
  printf -- '---\nname: %s\ndescription: t\n---\n' "$2" > "$SD/$1/$2/SKILL.md"
}

@test "install: a path's skills by name, a remote's as *, in the space's directory" {
  skill_file tech/skills hello
  skill_file tech/skills bye
  space_def acme tech <<'EOF'
psm:
  skills:
    - repo: ./skills
    - repo: owner/repo
    - repo: other/repo
      skills: [one]
EOF
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  local dir; dir=$(cd -P "$SD/tech/skills" && pwd)
  run cat "$SKILLS_LOG"
  [ "${lines[0]}" = "$ORGS/acme/spaces/tech|add $dir -y -s bye -s hello -a widget-agent" ]
  [ "${lines[1]}" = "$ORGS/acme/spaces/tech|add owner/repo -y -s * -a widget-agent" ]
  [ "${lines[2]}" = "$ORGS/acme/spaces/tech|add other/repo -y -s one -a widget-agent" ]
}

@test "install: the skills come after the files; a skill dir copied in the source is not linked as a file by itself" {
  skill_file tech/skills hello
  space_def acme tech <<<'psm: {skills: [{repo: ./skills}]}'
  wsm install acme/tech >/dev/null
  [ -L "$ORGS/acme/spaces/tech/space.yml" ]
  # the skill's own file is a space file too (it is in spaces/): linked like any
  [ -L "$ORGS/acme/spaces/tech/skills/hello/SKILL.md" ]
}

@test "a child space inherits its parent's skills, in its own directory, at its own install; the parent's install never runs the child's" {
  skill_file org/skills hello
  space_def acme org <<<'psm: {skills: [{repo: ./skills}]}'
  space_def acme org/team <<<'repositories: []'
  local dir; dir=$(cd -P "$SD/org/skills" && pwd)
  # the space above it is installed with it (anfs-imyze R13), its skills in its own directory
  wsm install acme/org/team >/dev/null
  run cat "$SKILLS_LOG"
  [ "$output" = "$ORGS/acme/spaces/org|add $dir -y -s hello -a widget-agent"$'\n'"$ORGS/acme/spaces/org/team|add $dir -y -s hello -a widget-agent" ] || { echo "$output"; false; }
  : > "$SKILLS_LOG"
  wsm install acme/org >/dev/null
  run cat "$SKILLS_LOG"
  [ "${#lines[@]}" -eq 1 ]
  [[ "$output" == "$ORGS/acme/spaces/org|add "* ]]
  # psm.inherit: false, its own alone
  space_def acme org/team <<<$'repositories: []\npsm: {inherit: false}'
  : > "$SKILLS_LOG"
  wsm install acme/org/team >/dev/null
  [ ! -s "$SKILLS_LOG" ]
}

@test "no agent yet: waiting, exit 0, nothing run" {
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/widget.yml"
  space_def acme tech <<<'psm: {skills: [{repo: owner/repo}]}'
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"skills: waiting for an agent"* ]]
  [ ! -s "$SKILLS_LOG" ]
  run wsm skill ls --json
  [ "$(yq -p json -r '.[0].status' <<< "$output")" = waiting ]
}

@test "no skills CLI: a warning, not a failure; a space without skills never asks for it" {
  rm "$BATS_TEST_TMPDIR/bin/skills"
  # PATH without any skills: a directory that has one among other tools (Homebrew's in
  # /opt/homebrew/bin) becomes links to its programs but skills
  local p="" d f farm="$BATS_TEST_TMPDIR/noskills"
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    if [[ -e "$d/skills" ]]; then
      mkdir -p "$farm/${#p}"
      for f in "$d"/*; do [[ "${f##*/}" == skills ]] || ln -s "$f" "$farm/${#p}/"; done
      d="$farm/${#p}"
    fi
    p+="${p:+:}$d"
  done < <(printf '%s' "$PATH" | tr ':' '\n')
  PATH="$p" run type -P skills
  [ "$status" -ne 0 ]
  space_def acme plain <<<'repositories: []'
  PATH="$p" run wsm install acme/plain
  [ "$status" -eq 0 ]
  [[ "$output" != *skills\ CLI* ]]
  space_def acme tech <<<'psm: {skills: [{repo: owner/repo}]}'
  PATH="$p" run wsm install acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"the skills CLI is not installed"*"ppm install wsm"* ]]
  [ ! -e "$NPX_RAN" ]
}

@test "a missing skills directory or a repo-less entry fails the space's install" {
  space_def acme tech <<<'psm: {skills: [{repo: ./nope}]}'
  run wsm install acme/tech
  [ "$status" -eq 1 ]
  [[ "$output" == *"no such skills directory in acme/tech: ./nope"* ]]
}

@test "skill ls: SKILL STATUS REPO; statuses from the CLI; null when not installed" {
  skill_file tech/skills hello
  skill_file tech/skills bye
  space_def acme tech <<'EOF'
psm:
  skills:
    - repo: ./skills
    - repo: owner/repo
EOF
  space_def acme other <<<'psm: {skills: [{repo: o/r, skills: [x]}]}'
  _ANFS_TABLE=aligned run wsm skill ls
  [[ "${lines[0]}" == "SKILL"*"STATUS"*"REPO" ]]
  wsm install acme/tech >/dev/null
  export SKILLS_LIST='[{"name":"hello","agents":["Widget Agent"]}]'
  run wsm skill ls --json
  [ "$status" -eq 0 ]
  run yq -p json -r '.[] | .skill + " " + (.status // "null") + " " + .space + " " + .name' <<< "$output"
  [ "${lines[0]}" = "acme/other/x null acme/other x" ]
  [ "${lines[1]}" = "acme/tech/bye missing acme/tech bye" ]
  [ "${lines[2]}" = "acme/tech/hello ok acme/tech hello" ]
  [ "${lines[3]}" = "acme/tech/* * acme/tech *" ]
  # the list flags
  run wsm skill ls --space=acme/tech --status='ok,[*]' --columns=name,status
  [ "$output" = $'hello\tok\n*\t*' ]
  agent acme '{acme-agent: Acme Agent}'
  run wsm skill ls acme/tech --json
  [ "$(yq -p json -r '.[] | select(.name == "hello") | .status' <<< "$output")" = partial ]
}

@test "skill ls: an agent whose project folder is the shared .agents/skills has the CLI's copy there, listed or not" {
  space_def acme tech <<<'psm: {skills: [{repo: o/r, skills: [a, b]}]}'
  wsm install acme/tech >/dev/null
  local h="$ORGS/acme/spaces/tech"
  # the CLI's project list leaves such an agent out (packages/psm/AGENTS.md); acme-agent has its own
  agent gizmo '{gizmo-agent: Gizmo Agent}'
  printf '  skills: {project: .agents/skills}\n' >> "$BATS_TEST_TMPDIR/srcs/ai/packages/gizmo/package.yml"
  export SKILLS_LIST='[{"name":"a","agents":["Widget Agent"],"path":"'"$h"'/.agents/skills/a"},{"name":"b","agents":["Widget Agent"],"path":"'"$h"'/.widget/skills/b"}]'
  run wsm skill ls acme/tech --json
  [ "$(yq -p json -r '.[] | .name + " " + .status' <<< "$output" | xargs)" = "a ok b partial" ]
  agent acme '{acme-agent: Acme Agent}'
  run wsm skill ls acme/tech --json
  [ "$(yq -p json -r '.[] | .name + " " + .status' <<< "$output" | xargs)" = "a partial b partial" ]
}

@test "skill remove: asks; -y removes the declared, installed ones; a name; never an undeclared one" {
  space_def acme tech <<<'psm: {skills: [{repo: o/r, skills: [a, b]}]}'
  wsm install acme/tech >/dev/null
  export SKILLS_LIST='[{"name":"a","agents":["Widget Agent"]},{"name":"b","agents":["Widget Agent"]},{"name":"mine","agents":["Widget Agent"]}]'
  : > "$SKILLS_LOG"
  run wsm skill remove acme/tech </dev/null
  [ "$status" -eq 77 ]
  [ ! -s "$SKILLS_LOG" ]
  run wsm skill rm -y acme/tech/b
  [ "$status" -eq 0 ]
  [ "$(cat "$SKILLS_LOG")" = "$ORGS/acme/spaces/tech|remove b -y -a widget-agent" ]
  run wsm skill rm -y acme/tech/mine
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/tech declares no skill mine"* ]]
  : > "$SKILLS_LOG"
  run wsm skill rm -y acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$SKILLS_LOG")" = "$ORGS/acme/spaces/tech|remove a b -y -a widget-agent" ]
}

@test "skill remove of a remote *: what skills-lock.json says came from that repo" {
  space_def acme tech <<<'psm: {skills: [{repo: o/r}]}'
  wsm install acme/tech >/dev/null
  printf '{"version":1,"skills":{"x":{"source":"o/r"},"y":{"source":"else/where"}}}\n' > "$ORGS/acme/spaces/tech/skills-lock.json"
  export SKILLS_LIST='[{"name":"x","agents":["Widget Agent"]},{"name":"y","agents":["Widget Agent"]}]'
  : > "$SKILLS_LOG"
  wsm skill rm -y acme/tech >/dev/null
  [ "$(cat "$SKILLS_LOG")" = "$ORGS/acme/spaces/tech|remove x -y -a widget-agent" ]
}

@test "wsm remove: the space's skills first, the empty lock and skill dirs go, a skill it did not declare stays" {
  space_def acme tech <<<'psm: {skills: [{repo: o/r, skills: [a]}]}'
  wsm install acme/tech >/dev/null
  local h="$ORGS/acme/spaces/tech"
  mkdir -p "$h/.agents/skills" "$h/.acme/skills"
  printf '{"version":1,"skills":{}}\n' > "$h/skills-lock.json"
  export SKILLS_LIST='[{"name":"a","agents":["Widget Agent"]},{"name":"mine","agents":["Widget Agent"]}]'
  : > "$SKILLS_LOG"
  run wsm remove -y acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$SKILLS_LOG")" = "$h|remove a -y -a widget-agent" ]
  [ ! -e "$h" ]
}

@test "remove keeps what the user put there: a lock with skills, a non-empty skill dir" {
  space_def acme tech <<<'psm: {skills: [{repo: o/r, skills: [a]}]}'
  wsm install acme/tech >/dev/null
  local h="$ORGS/acme/spaces/tech"
  mkdir -p "$h/.agents/skills/mine"
  echo x > "$h/.agents/skills/mine/SKILL.md"
  printf '{"version":1,"skills":{"mine":{"source":"x/y"}}}\n' > "$h/skills-lock.json"
  wsm remove -y acme/tech >/dev/null
  [ -f "$h/skills-lock.json" ]
  [ -f "$h/.agents/skills/mine/SKILL.md" ]
}

@test "add steps around what the skills CLI wrote: the lock and the copies it names" {
  space_def acme tech <<<'psm: {skills: [{repo: o/r, skills: [hello]}]}'
  wsm install acme/tech >/dev/null
  local h="$ORGS/acme/spaces/tech"
  mkdir -p "$h/.agents/skills/hello" "$h/.acme/skills/hello" "$h/.acme/notes"
  echo x > "$h/.agents/skills/hello/SKILL.md"
  echo x > "$h/.acme/skills/hello/SKILL.md"
  echo mine > "$h/.acme/notes/n.md"
  printf '{"version":1,"skills":{"hello":{"source":"o/r"}}}\n' > "$h/skills-lock.json"
  run wsm file adopt "$h"
  [ "$status" -eq 0 ]
  [ ! -e "$SD/tech/skills-lock.json" ]
  [ ! -e "$SD/tech/.agents" ]
  [ ! -e "$SD/tech/.acme/skills" ]
  [ -f "$SD/tech/.acme/notes/n.md" ]
  run wsm file adopt "$h/skills-lock.json"
  [ "$status" -eq 1 ]
  [[ "$output" == *"written by the skills CLI"* ]]
}

@test "implode removes every space's skills" {
  space_def acme a <<<'psm: {skills: [{repo: o/r, skills: [x]}]}'
  space_def acme b <<<'psm: {skills: [{repo: o/r, skills: [y]}]}'
  wsm install acme/ -y >/dev/null
  export SKILLS_LIST='[{"name":"x","agents":["Widget Agent"]},{"name":"y","agents":["Widget Agent"]}]'
  : > "$SKILLS_LOG"
  wsm implode -y >/dev/null 2>&1
  run sort "$SKILLS_LOG"
  [ "${lines[0]}" = "$ORGS/acme/spaces/a|remove x -y -a widget-agent" ]
  [ "${lines[1]}" = "$ORGS/acme/spaces/b|remove y -y -a widget-agent" ]
}

# --- the ppm callback (install.sh) ---------------------------------------------------------

callback() {
  # As ppm runs it: install.sh sourced, wsm on PATH
  mkdir -p "$BATS_TEST_TMPDIR/wbin"
  ln -sf "$WSM" "$BATS_TEST_TMPDIR/wbin/wsm"
  PATH="$BATS_TEST_TMPDIR/wbin:$PATH" bash -c '
    ppm_fail() { echo "FAIL $*"; return 1; }
    user_message() { :; }
    source "$1/lib/anfs/paths.sh"
    source "$1/lib/anfs/log.sh"
    # the sources configured, as ppm has them (lib/ppm/sources.sh)
    source "$1/lib/anfs/sources.sh"
    source "$1/lib/anfs/resolve.sh"
    anfs_gitsrc_env
    source "$2"
    shift 2
    wsm_ppm_changed "$@"' - "$BATS_TEST_DIRNAME/../../../distro" "$BATS_TEST_DIRNAME/../install.sh" "$@"
}

@test "wsm_ppm_changed package.installed: an agent package re-syncs every installed space; another does nothing" {
  space_def acme tech <<<'psm: {skills: [{repo: o/r, skills: [x]}]}'
  wsm install acme/tech >/dev/null
  mkdir -p "$BATS_TEST_TMPDIR/srcs/ai/packages/tool"
  echo 'version: 0.1.0' > "$BATS_TEST_TMPDIR/srcs/ai/packages/tool/package.yml"
  : > "$SKILLS_LOG"
  run callback package.installed ai/tool
  [ "$status" -eq 0 ]
  [ ! -s "$SKILLS_LOG" ]
  run callback package.installed ai/tool ai/widget
  [ "$status" -eq 0 ]
  [ "$(cat "$SKILLS_LOG")" = "$ORGS/acme/spaces/tech|add o/r -y -s x -a widget-agent" ]
}

@test "wsm_ppm_changed package.removed: unlinks only an agent nothing else declares" {
  agent acme '{acme-agent: Acme Agent}'
  agent acme2 '{acme-agent: Acme Agent}'
  space_def acme tech <<<'psm: {skills: [{repo: o/r, skills: [x]}]}'
  wsm install acme/tech >/dev/null
  export SKILLS_LIST='[{"name":"x","agents":["Widget Agent","Acme Agent"]},{"name":"mine","agents":["Widget Agent"]}]'
  : > "$SKILLS_LOG"
  # acme2 goes; acme still declares acme-agent
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/acme2.yml"
  run callback package.removed ai/acme2
  [ "$status" -eq 0 ]
  [ ! -s "$SKILLS_LOG" ]
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/widget.yml"
  run callback package.removed ai/widget
  [ "$status" -eq 0 ]
  [ "$(cat "$SKILLS_LOG")" = "$ORGS/acme/spaces/tech|remove x -y -a widget-agent" ]
}

@test "a space's directory replaced by a link: not installed (the check), so no skills run through it" {
  space_def acme tech <<<'psm: {skills: [{repo: o/r}]}'
  wsm install acme/tech >/dev/null
  : > "$SKILLS_LOG"
  mv "$ORGS/acme/spaces/tech" "$BATS_TEST_TMPDIR/elsewhere"
  ln -s "$BATS_TEST_TMPDIR/elsewhere" "$ORGS/acme/spaces/tech"
  ln -sfn "$SD/tech/space.yml" "$BATS_TEST_TMPDIR/elsewhere/space.yml"
  run wsm skill install acme/tech
  [ "$status" -eq 0 ]
  run wsm skill rm -y acme/tech
  [ ! -s "$SKILLS_LOG" ]
  [ "$(ls_field acme/tech status)" = "not installed" ]
}

@test "remove is never unscoped: -a for the agents it is installed for; wsm drops the shared copy and lock entry, nothing else" {
  agent acme '{acme-agent: Acme Agent}'
  agent gizmo '{gizmo-agent: Gizmo Agent}'
  space_def acme tech <<<'psm: {skills: [{repo: o/r, skills: [a]}]}'
  wsm install acme/tech >/dev/null
  local h="$ORGS/acme/spaces/tech"
  mkdir -p "$h/.agents/skills/a" "$h/skills/a"
  echo copy > "$h/.agents/skills/a/SKILL.md"
  echo mine > "$h/skills/a/SKILL.md"
  printf '{"version":1,"skills":{"a":{"source":"o/r"},"keep":{"source":"x/y"}}}\n' > "$h/skills-lock.json"
  export SKILLS_LIST='[{"name":"a","agents":["Gizmo Agent","Acme Agent","Unknown Agent"]}]'
  : > "$SKILLS_LOG"
  run wsm skill rm -y acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$SKILLS_LOG")" = "$h|remove a -y -a gizmo-agent acme-agent" ]
  [ ! -e "$h/.agents/skills/a" ]
  [ "$(cat "$h/skills/a/SKILL.md")" = mine ]
  [ "$(yq -p json -r '.skills | keys | join(",")' "$h/skills-lock.json")" = keep ]
}

# --- a source's skills, linked (plan resources/03-skills) -----------------------------------------

# A skill in source <id>'s skills/<name>; a harness package declaring its project folder
src_skill() {
  srcdir "$1"; [[ -e "$REPLY" ]] || mksource "$1" >/dev/null
  mkdir -p "$BATS_TEST_TMPDIR/srcs/$1/skills/$2"
  printf -- '---\nname: %s\ndescription: t\n---\n' "$2" > "$BATS_TEST_TMPDIR/srcs/$1/skills/$2/SKILL.md"
}
acme_harness() {
  agent acme '{acme-agent: Acme Agent}'
  printf 'meta:\n  agent: {acme-agent: Acme Agent}\n  skills: {user: ~/.acme/skills, project: .acme/skills}\n' > "$BATS_TEST_TMPDIR/srcs/ai/packages/acme/package.yml"
}

@test "skills: an address naming a source's skill is linked (.agents and the harness's folder), never npx; the rest is npx's" {
  acme_harness
  src_skill lib hello
  space_def acme tech <<'EOF'
psm:
  skills:
    - lib/hello
    - owner/repo:one
    - other/repo
EOF
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  local h="$ORGS/acme/spaces/tech" d
  d=$(cd -P "$BATS_TEST_TMPDIR/srcs/lib/skills/hello" && pwd)
  [ "$(cd -P "$h/.agents/skills/hello" && pwd)" = "$d" ]
  [ "$(cd -P "$h/.acme/skills/hello" && pwd)" = "$d" ]
  # absolute, so the space's directory can move to another depth; a relative one is rewritten
  [ "$(readlink "$h/.agents/skills/hello")" = "$d" ] && [ "$(readlink "$h/.acme/skills/hello")" = "$d" ]
  run cat "$SKILLS_LOG"
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = "$h|add owner/repo -y -s one -a acme-agent -a widget-agent" ]
  [ "${lines[1]}" = "$h|add other/repo -y -s * -a acme-agent -a widget-agent" ]
  run wsm skill ls acme/tech --json
  [ "$(yq -p json -r '.[0] | [.skill, .status, .repo] | join(" ")' <<< "$output")" = "acme/tech/hello ok lib/hello" ]
  # live: a file added to the skill in the source is in the space at once
  echo more > "$BATS_TEST_TMPDIR/srcs/lib/skills/hello/extra.md"
  [ -f "$h/.acme/skills/hello/extra.md" ]
  # wsm ls is not bothered by them
  [ "$(ls_field acme/tech status)" = ok ]
  rm "$h/.agents/skills/hello"
  ln -s ../../../../../../sources/lib/anfs/skills/hello "$h/.agents/skills/hello"
  [ "$(cd -P "$h/.agents/skills/hello" && pwd)" = "$d" ]
  wsm install acme/tech >/dev/null
  [ "$(readlink "$h/.agents/skills/hello")" = "$d" ]
}

@test "skill show: a linked one's directory, links and SKILL.md (psm's to read); an npx one's copy and state; one not declared is 1" {
  acme_harness
  mkdir -p "$HOME/.local/bin"
  ln -s "$BATS_TEST_DIRNAME/../../psm/home/.local/bin/psm" "$HOME/.local/bin/psm"
  src_skill lib hello
  space_def acme tech <<'EOF'
psm:
  skills:
    - lib/hello
    - owner/repo:one
EOF
  run wsm skill show acme/tech/hello --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.skill, (.status | tag), .how, .space, .repo, .name, (.links | length)] | join(" ")' <<< "$output")" = "acme/tech/hello !!null link acme/tech lib/hello hello 0" ]
  wsm install acme/tech >/dev/null
  local h="$ORGS/acme/spaces/tech" d
  d=$(cd -P "$BATS_TEST_TMPDIR/srcs/lib/skills/hello" && pwd)
  run wsm skill show acme/tech/hello --json
  [ "$(yq -p json -r '.status + " " + (.links | map(.path + "=" + .state) | join(" "))' <<< "$output")" = "ok $h/.agents/skills/hello=ok $h/.acme/skills/hello=ok" ]
  [ "$(cd -P "$(yq -p json -r '.path' <<< "$output")" && pwd)" = "$d" ]
  [[ "$(yq -p json -r '.skill_md' <<< "$output")" == *"name: hello"* ]]
  rm "$h/.acme/skills/hello"
  run wsm skill show acme/tech/hello --json
  [ "$(yq -p json -r '.status + " " + (.links | map(.state) | join(","))' <<< "$output")" = "partial ok,missing" ]
  export SKILLS_LIST='[{"name":"one","agents":["Widget Agent","Acme Agent"]}]'
  mkdir -p "$h/.agents/skills/one"
  printf -- '---\nname: one\n---\nOne.\n' > "$h/.agents/skills/one/SKILL.md"
  run wsm skill show acme/tech/one --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.status, .how, .repo, .path, (.links | map(.state) | join(","))] | join(" ")' <<< "$output")" = "ok npx owner/repo $h/.agents/skills/one ok,missing" ]
  [[ "$(yq -p json -r '.skill_md' <<< "$output")" == *"One."* ]]
  run wsm skill show acme/tech/hello
  [[ "$output" == "Name: acme/tech/hello"* && "$output" == *"Linked in:"* && "$output" == *"SKILL.md:"* ]]
  run wsm skill show acme/tech/nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/tech declares no skill nope"* ]]
  run wsm skill show hello
  [ "$status" -eq 64 ]
}

@test "skills: an unknown source skill fails the space's skills, the rest installed" {
  src_skill lib hello
  space_def acme tech <<<'psm: {skills: [lib/hello, lib/nope]}'
  run wsm install acme/tech
  [ "$status" -ne 0 ]
  [[ "$output" == *"no skill 'nope' in lib"* ]]
  [ -L "$ORGS/acme/spaces/tech/.agents/skills/hello" ]
}

@test "skills: in a git repository the links go in .git/info/exclude; remove takes the links and the lines" {
  acme_harness
  src_skill lib hello
  space_def acme tech <<<'psm: {skills: [lib/hello]}'
  mkdir -p "$ORGS/acme/spaces/tech"
  git -C "$ORGS/acme/spaces/tech" init -q
  wsm install acme/tech >/dev/null
  local x="$ORGS/acme/spaces/tech/.git/info/exclude"
  grep -qx '/.agents/skills/hello' "$x"
  grep -qx '/.acme/skills/hello' "$x"
  [ -z "$(git -C "$ORGS/acme/spaces/tech" status --porcelain -- .agents .acme)" ]
  # a second install adds no line twice
  wsm install acme/tech >/dev/null
  [ "$(grep -c hello "$x")" -eq 2 ]
  run wsm skill rm -y acme/tech/hello
  [ "$status" -eq 0 ]
  [ ! -e "$ORGS/acme/spaces/tech/.agents/skills/hello" ] && [ ! -e "$ORGS/acme/spaces/tech/.acme/skills/hello" ]
  not grep -q hello "$x"
  [ -f "$BATS_TEST_TMPDIR/srcs/lib/skills/hello/SKILL.md" ]
}

@test "skills: outside any repository nothing is excluded; wsm remove unlinks, a dangling one too" {
  src_skill lib hello
  src_skill lib bye
  space_def acme tech <<<'psm: {skills: [lib/hello, lib/bye]}'
  wsm install acme/tech >/dev/null
  [ -L "$ORGS/acme/spaces/tech/.agents/skills/bye" ]
  # bye leaves the source: its link dangles, and the space no longer names it
  rm -rf "$BATS_TEST_TMPDIR/srcs/lib/skills/bye"
  space_def acme tech <<<'psm: {skills: [lib/hello]}'
  run wsm remove -y acme/tech
  [ "$status" -eq 0 ]
  [ ! -L "$ORGS/acme/spaces/tech/.agents/skills/hello" ]
  [ ! -L "$ORGS/acme/spaces/tech/.agents/skills/bye" ]
}

@test "skills: an npx copy this space's lock names gives way to the source's link" {
  src_skill lib hello
  local h="$ORGS/acme/spaces/tech"
  space_def acme tech <<<'psm: {skills: [lib/hello]}'
  mkdir -p "$h/.agents/skills/hello"
  echo copy > "$h/.agents/skills/hello/SKILL.md"
  printf '{"version":1,"skills":{"hello":{"source":"owner/repo"}}}\n' > "$h/skills-lock.json"
  export SKILLS_LIST='[{"name":"hello","agents":["Widget Agent"],"path":"'"$h"'/.agents/skills/hello"}]'
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [[ "$(cat "$SKILLS_LOG")" == "$h|remove hello -y -a widget-agent" ]]
  [ -L "$h/.agents/skills/hello" ]
}

@test "skills: something else in the way of a link fails, and stays" {
  src_skill lib hello
  local h="$ORGS/acme/spaces/tech"
  space_def acme tech <<<'psm: {skills: [lib/hello]}'
  mkdir -p "$h/.agents/skills/hello"
  echo mine > "$h/.agents/skills/hello/SKILL.md"
  run wsm install acme/tech
  [ "$status" -ne 0 ]
  [[ "$output" == *"in the way of the skill lib/hello"* ]]
  [ "$(cat "$h/.agents/skills/hello/SKILL.md")" = mine ]
}

@test "skills: a removed harness's project folder loses the links (wsm __agents_rm); the shared folder keeps them" {
  acme_harness
  src_skill lib hello
  space_def acme tech <<<'psm: {skills: [lib/hello]}'
  wsm install acme/tech >/dev/null
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/acme.yml"
  run wsm __agents_rm acme-agent
  [ "$status" -eq 0 ]
  [ ! -e "$ORGS/acme/spaces/tech/.acme/skills/hello" ]
  [ -L "$ORGS/acme/spaces/tech/.agents/skills/hello" ]
}

@test "skills: install -n says what it would link" {
  src_skill lib hello
  space_def acme tech <<<'psm: {skills: [lib/hello]}'
  wsm install acme/tech >/dev/null
  run wsm skill install -n acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"would link skill lib/hello"* ]]
}

# --- The cascade (anfs-49rxo): a space's skills reach its subspaces, as a setting ---------------

@test "cascade: a root space's source skill reaches every subspace below it; each subspace adds its own" {
  acme_harness
  src_skill lib hello
  src_skill lib bye
  space_def acme <<<'psm: {skills: [lib/hello]}'
  space_def acme team <<<'psm: {skills: [lib/bye]}'
  space_def acme team/web <<<'{}'
  wsm install acme acme/team acme/team/web >/dev/null
  local d; d=$(cd -P "$BATS_TEST_TMPDIR/srcs/lib/skills/hello" && pwd)
  for h in acme acme/team acme/team/web; do
    [ "$(cd -P "$(sp "$h")/.agents/skills/hello" && pwd)" = "$d" ] || { echo "$h"; false; }
    [ "$(cd -P "$(sp "$h")/.acme/skills/hello" && pwd)" = "$d" ] || { echo "$h"; false; }
  done
  # team's own reaches web, never the root
  [ -L "$ORGS/acme/spaces/team/.agents/skills/bye" ] && [ -L "$ORGS/acme/spaces/team/web/.agents/skills/bye" ]
  [ ! -e "$ORGS/acme/spaces/.agents/skills/bye" ]
  run wsm skill ls acme/team/web --json
  [ "$(yq -p json -r '[.[] | .skill + "<" + .from] | join(" ")' <<< "$output")" = "acme/team/web/bye<acme/team acme/team/web/hello<acme" ] || { echo "$output"; false; }
  [ "$(ls_field acme/team/web state)" = ok ]
}

@test "cascade: a subspace turns it off (psm.inherit: false), and below it inherits that; one below states true again" {
  src_skill lib hello
  space_def acme <<<'psm: {skills: [lib/hello]}'
  space_def acme team <<<'psm: {inherit: false}'
  space_def acme team/web <<<'{}'
  space_def acme team/api <<<'psm: {inherit: true}'
  wsm install acme acme/team acme/team/web acme/team/api >/dev/null
  [ -L "$ORGS/acme/spaces/.agents/skills/hello" ]
  [ ! -e "$ORGS/acme/spaces/team/.agents/skills/hello" ]
  [ ! -e "$ORGS/acme/spaces/team/web/.agents/skills/hello" ]
  # api inherits team's, and team has its own alone: nothing
  [ ! -e "$ORGS/acme/spaces/team/api/.agents/skills/hello" ]
  # team inherits again: web and api with it
  space_def acme team <<<'{}'
  wsm install acme/team acme/team/web acme/team/api >/dev/null
  [ -L "$ORGS/acme/spaces/team/.agents/skills/hello" ] && [ -L "$ORGS/acme/spaces/team/web/.agents/skills/hello" ] && [ -L "$ORGS/acme/spaces/team/api/.agents/skills/hello" ]
}

@test "cascade: a skill the root space drops leaves the subspace at its install or entering (ls says it); a link of the person's stays" {
  src_skill lib hello
  src_skill lib bye
  space_def acme <<<'psm: {skills: [lib/hello, lib/bye]}'
  space_def acme team <<<'{}'
  wsm install acme acme/team >/dev/null
  [ -L "$ORGS/acme/spaces/team/.agents/skills/bye" ]
  ln -s "$BATS_TEST_TMPDIR" "$ORGS/acme/spaces/team/.agents/skills/mine"
  space_def acme <<<'psm: {skills: [lib/hello]}'
  run wsm ls acme/team
  [ "$output" = $'acme/team\tincomplete\t-\t-\twsm install acme/team (1 skill link no longer declared)' ] || { echo "$output"; false; }
  cd "$ORGS/acme/spaces/team"
  run wsm exec </dev/null
  [ "$output" = "wsm: acme/team: unlinked 1 skill link no longer declared" ] || { echo "$output"; false; }
  [ ! -e "$ORGS/acme/spaces/team/.agents/skills/bye" ] && [ -L "$ORGS/acme/spaces/team/.agents/skills/hello" ]
  [ -L "$ORGS/acme/spaces/team/.agents/skills/mine" ]
  [ "$(ls_field acme/team state)" = ok ]
  # and by install: the root drops hello too
  space_def acme <<<'repositories: []'
  run wsm install acme/team
  [[ "$output" == *"unlinked skill hello from .agents/skills/hello (no longer declared)"* ]] || { echo "$output"; false; }
  [ ! -e "$ORGS/acme/spaces/team/.agents/skills/hello" ]
}

@test "cascade: a skill the root space adds makes the subspace incomplete; entering links it" {
  src_skill lib hello
  space_def acme <<<'{}'
  space_def acme team <<<'{}'
  wsm install acme acme/team >/dev/null
  space_def acme <<<'psm: {skills: [lib/hello]}'
  [ "$(ls_field acme/team state)" = incomplete ]
  cd "$ORGS/acme/spaces/team"
  run wsm exec </dev/null
  [ "$output" = "wsm: acme/team: linked 1 skill" ] || { echo "$output"; false; }
  [ -L "$ORGS/acme/spaces/team/.agents/skills/hello" ]
}

@test "skills: psm reads a space's addresses (anfs-fk39q): a selector as psm list --all selects, what each requires, the umbrella anfs in every space; none the user scope has" {
  acme_harness
  mkdir -p "$HOME/.local/bin"
  ln -s "$BATS_TEST_DIRNAME/../../psm/home/.local/bin/psm" "$HOME/.local/bin/psm"
  src_skill anfs anfs; src_skill anfs wim; src_skill anfs dsm; src_skill anfs tool; src_skill anfs ui
  local S="$BATS_TEST_TMPDIR/srcs/anfs/skills"
  printf 'kind: original\nrequires: [dsm]\naudience: user\n' > "$S/wim/skill.yml"
  printf 'kind: original\naudience: developer\n' > "$S/tool/skill.yml"
  printf 'kind: original\naudience: developer\n' > "$S/ui/skill.yml"
  space_def acme tech <<'EOF2'
psm:
  skills:
    - anfs/wim
    - anfs/ --audience developer
EOF2
  space_def acme plain <<<'repositories: []'
  run wsm install acme/tech acme/plain
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  local h="$ORGS/acme/spaces/tech" p="$ORGS/acme/spaces/plain" n
  for n in wim dsm tool ui anfs; do [ -L "$h/.agents/skills/$n" ] && [ -L "$h/.acme/skills/$n" ] || { echo "no $n"; false; }; done
  # a space with no skills of its own has the umbrella
  [ -L "$p/.agents/skills/anfs" ] && [ "$(ls "$p/.agents/skills")" = anfs ]
  # what the user scope has is met there: dsm (wim's requirement) is not linked again, and goes
  mkdir -p "$HOME/.agents/skills/dsm"
  echo x > "$HOME/.agents/skills/dsm/SKILL.md"
  wsm install acme/tech >/dev/null
  [ ! -e "$h/.agents/skills/dsm" ] && [ -L "$h/.agents/skills/wim" ]
  # a selector that selects nothing is said
  space_def acme tech <<<$'psm:\n  skills: [nobody/]'
  run --separate-stderr wsm install acme/tech
  [[ "$stderr" == *"acme/tech: skills: nobody/: selects no skill of a source"* ]] || { echo "$stderr"; false; }
}

@test "ls --columns naming no STATE, NEXT or reason reads no skill of the disk's state (psm's; jersey anfs-6deiy)" {
  src_skill lib hello
  space_def acme <<<'psm: {skills: [lib/hello]}'
  wsm install acme >/dev/null
  # psm's __space, which _skill_addrs asks, logged (each address as it is, as without psm)
  mkdir -p "$HOME/.local/bin"
  printf '#!/usr/bin/env bash\n[[ "$1" == __space ]] || exit 1\necho ran >> "%s"\ncat\n' "$BATS_TEST_TMPDIR/psm.ran" > "$HOME/.local/bin/psm"
  chmod +x "$HOME/.local/bin/psm"
  wsm ls --space acme --json --columns space,dir,file,parent,sections,sources >/dev/null
  [ ! -e "$BATS_TEST_TMPDIR/psm.ran" ]
  [ "$(wsm ls --space acme --json --columns space,sections | yq -p json -o json -I0 '.[0]')" = '{"space":"acme","sections":{"psm":{"skills":["lib/hello"]}}}' ]
  # STATE, a sort or a filter on it, and no --columns: read
  for args in "--columns space,state" "--columns space,dir --sort state" "--columns space --state ok" ""; do
    rm -f "$BATS_TEST_TMPDIR/psm.ran"
    # shellcheck disable=SC2086
    wsm ls --space acme --json $args >/dev/null
    [ -s "$BATS_TEST_TMPDIR/psm.ran" ] || { echo "not read: $args"; false; }
  done
  [ "$(wsm ls --space acme --json --columns space,state | yq -p json -r '.[0].state')" = ok ]
}

@test "skills: the schemas a linked skill names (skill.yml schemas:) are added to the space's store through psm and dsm; -n says so" {
  acme_harness
  mkdir -p "$HOME/.local/bin"
  ln -s "$BATS_TEST_DIRNAME/../../psm/home/.local/bin/psm" "$HOME/.local/bin/psm"
  # dsm: a log of what psm asks it (its own suite holds what schema add does)
  cat > "$BATS_TEST_TMPDIR/bin/dsm" <<'STUB'
#!/usr/bin/env bash
echo "dsm $*" >> "$BATS_TEST_TMPDIR/dsm.log"
[[ "$1 $2" != "schema list" ]] || echo '[]'
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm"
  src_skill lib hello
  printf 'kind: original\nschemas: [anfs/report]\n' > "$BATS_TEST_TMPDIR/srcs/lib/skills/hello/skill.yml"
  src_skill lib plain
  space_def acme tech <<<'psm: {skills: [lib/hello, lib/plain]}'
  run wsm install acme/tech -n
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -qxF 'dsm schema add acme/tech anfs/report -n' "$BATS_TEST_TMPDIR/dsm.log"
  rm "$BATS_TEST_TMPDIR/dsm.log"
  run wsm install acme/tech
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -qxF 'dsm schema add acme/tech anfs/report' "$BATS_TEST_TMPDIR/dsm.log"
}

@test "skills: the schemas the space's routines' skills name are added too (agm __routine_skills, handed the space's blocks)" {
  acme_harness
  mkdir -p "$HOME/.local/bin"
  ln -s "$BATS_TEST_DIRNAME/../../psm/home/.local/bin/psm" "$HOME/.local/bin/psm"
  cat > "$BATS_TEST_TMPDIR/bin/dsm" <<'STUB'
#!/usr/bin/env bash
echo "dsm $*" >> "$BATS_TEST_TMPDIR/dsm.log"
[[ "$1 $2" != "schema list" ]] || echo '[]'
STUB
  # agm: the skills of the routines in the blocks it is handed
  cat > "$HOME/.local/bin/agm" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == __routine_skills ]] || exit 64
cat > "$BATS_TEST_TMPDIR/agm.in"
echo "$2" > "$BATS_TEST_TMPDIR/agm.args"
echo lib/writer
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm" "$HOME/.local/bin/agm"
  src_skill lib writer
  printf 'kind: original\nschemas: [anfs/digest]\n' > "$BATS_TEST_TMPDIR/srcs/lib/skills/writer/skill.yml"
  space_def acme tech <<<'agm: {routines: [{routine: lib/week}]}'
  run wsm install acme/tech
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$BATS_TEST_TMPDIR/agm.args")" = acme/tech ]
  jq -e '.[0].space == "acme/tech" and .[0].sections.agm.routines[0].routine == "lib/week"' "$BATS_TEST_TMPDIR/agm.in"
  grep -qxF 'dsm schema add acme/tech anfs/digest' "$BATS_TEST_TMPDIR/dsm.log"
}
