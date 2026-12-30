#!/usr/bin/env bats
# psm and skill.yml (anfs-fk39q, anfs-euh1y's first step): a source's skill says beside its SKILL.md
# what it is and what it requires; install puts what it requires in first, recursively, each
# claimed for the skill that requires it (skill:<address>), refuses a cycle and a requirement
# nothing has; remove lets go of those claims; apply follows the skill.yml as it is now; validate
# checks it. The setup is skills.bats's: the skills CLI a stub, HOME and every XDG directory in the
# test's temp directory.
# Run: timeout 300 bats packages/psm/tests/requires.bats </dev/null


unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  # the package's own path, no ..: psm knows its kind (skills) from its package.yml (lib/anfs/kinds.sh)
  PSM="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/home/.local/bin/psm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  HOME="$T/home"
  XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME _ANFS_SOURCES_DIR
  unset ANFS_PSM_CONFIG_HOME ANFS_PSM_DATA_HOME ANFS_PSM_STATE_HOME ANFS_PSM_CACHE_HOME ANFS_PPM_STATE_HOME
  export HOME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
  export ANFS_LOG=off   # no log file from tests (lib/anfs/log.sh)
  [[ "$HOME" == "$T"/* ]] || return 1
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" "$T/bin"
  export ANFS_LIB="$(cd "$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)" && pwd)"

  # skills stub: `skills list` lists $SKILLS_LIST (nothing by default); everything else is logged.
  # npx fails and says it ran: nothing goes through npx (anfs-etut4)
  cat > "$T/bin/skills" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == list ]] && { echo "${SKILLS_LIST:-[]}"; exit 0; }
echo "$*" >> "$SKILLS_LOG"
STUB
  printf '#!/usr/bin/env bash\necho "npx $*" >> "$NPX_RAN"; exit 1\n' > "$T/bin/npx"
  chmod +x "$T/bin/skills" "$T/bin/npx"
  export SKILLS_LOG="$T/skills.log" NPX_RAN="$T/npx.ran" PATH="$T/bin:$PATH"
  REC="$XDG_STATE_HOME/anfs/tools/psm/skills.yml"

  # Installed harness packages: ai/acme (acme-agent, its own folder) and ai/widget (reads .agents)
  source_dir ai
  harness acme '{acme-agent: Acme Agent}' '~/.acme/skills' .acme/skills
  harness widget '{widget-agent: Widget Agent}' '~/.agents/skills' .agents/skills
}

# An organisation <org> (resolve: auto) whose default source is at $T/srcs/<org>, listed (with an
# optional URL as its origin) and linked like `anfs source pull` does
source_dir() {
  mkdir -p "$T/srcs/$1" "$HOME/.local/share/anfs/sources/$1"
  ln -sfn "$T/srcs/$1" "$HOME/.local/share/anfs/sources/$1/anfs"
  { [[ -s "$HOME/.config/anfs/machine.yml" ]] || echo organizations: > "$HOME/.config/anfs/machine.yml"; printf '  %s: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$1" "${2:-$T/srcs/$1}" >> "$HOME/.config/anfs/machine.yml"; }
}

# An installed ppm package ai/<pkg>: meta.agent <map of id: display name>, meta.skills {user, project}
harness() {
  mkdir -p "$T/srcs/ai/packages/$1" "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai"
  printf 'meta:\n  agent: %s\n  skills:\n    user: %s\n    project: %s\n' "$2" "$3" "$4" > "$T/srcs/ai/packages/$1/package.yml"
  echo 'version: 0.1.0' > "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/$1.yml"
}

skill() {
  mkdir -p "$T/srcs/$1/skills/$2"
  printf -- '---\nname: %s\ndescription: test\n---\n' "$2" > "$T/srcs/$1/skills/$2/SKILL.md"
}

psm() { "$PSM" "$@"; }

# skill.yml for skill <org>/<name>: kind original, requires the rest of the arguments
requires() {
  local org="$1" name="$2" r list=""
  shift 2
  for r in "$@"; do list+="${list:+, }$r"; done
  printf 'kind: original\nversion: 0.1.0\nrequires: [%s]\n' "$list" > "$T/srcs/$org/skills/$name/skill.yml"
}

by_of() { yq -r ".skills[] | select(.address == \"$1\") | .by | join(\",\")" "$REC"; }

@test "install: what a skill requires is linked first, recursively, each claimed for what requires it" {
  source_dir acme
  skill acme a; skill acme b; skill acme c
  requires acme a b
  requires acme b c
  run psm install acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"require acme/c (for acme/b)"*"require acme/b (for acme/a)"* ]]
  for s in a b c; do [ "$(cd -P "$HOME/.agents/skills/$s" && pwd)" = "$T/srcs/acme/skills/$s" ]; done
  [ "$(yq -r '[.skills[].address] | join(" ")' "$REC")" = "acme/c acme/b acme/a" ]
  [ "$(by_of acme/a)" = manual ]
  [ "$(by_of acme/b)" = skill:acme/a ]
  [ "$(by_of acme/c)" = skill:acme/b ]
}

@test "install: a cycle is refused, naming it, and nothing is installed" {
  source_dir acme
  skill acme a; skill acme b
  requires acme a b
  requires acme b a
  run psm install acme/a
  [ "$status" -ne 0 ]
  [[ "$output" == *"a cycle of requires: acme/a -> acme/b -> acme/a"* ]]
  [ ! -e "$HOME/.agents/skills" ]
  [ ! -f "$REC" ]
  # itself
  requires acme b b
  run psm install acme/b
  [ "$status" -ne 0 ]
  [[ "$output" == *"a cycle of requires: acme/b -> acme/b"* ]]
}

@test "install: a requirement nothing has is said, and nothing is installed" {
  source_dir acme
  skill acme a
  requires acme a nope
  run psm install acme/a
  [ "$status" -ne 0 ]
  [[ "$output" == *"acme/a requires nope: no source has it"* ]]
  [ ! -e "$HOME/.agents/skills/a" ]
}

@test "a requirement resolves in the requiring skill's organisation or a lower one, never above" {
  source_dir top
  source_dir low
  skill top x; skill low x
  skill top only-top
  skill low a; skill low b
  requires low a x
  run psm install low/a
  [ "$status" -eq 0 ]
  [ "$(cd -P "$HOME/.agents/skills/x" && pwd)" = "$T/srcs/low/skills/x" ]
  [ "$(by_of low/x)" = skill:low/a ]
  requires low b only-top
  run psm install low/b
  [ "$status" -ne 0 ]
  [[ "$output" == *"low/b requires only-top: it is top/only-top, of a higher-priority organisation"* ]]
  [ ! -e "$HOME/.agents/skills/b" ]
}

@test "a requirement of the skills CLI's is added through it, not read further" {
  source_dir acme
  skill acme a
  requires acme a owner/repo:helper
  run psm install acme/a
  [ "$status" -eq 0 ]
  grep -qx 'add owner/repo -g -y -s helper -a acme-agent -a widget-agent' "$SKILLS_LOG"
  [ "$(by_of owner/repo:helper)" = skill:acme/a ]
}

@test "install -n: the requirements' plan too; nothing changed" {
  source_dir acme
  skill acme a; skill acme b
  requires acme a b
  run psm install -n acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"require acme/b (for acme/a)"* ]]
  [[ "$output" == *"record acme/b: asked for by skill:acme/a"* ]]
  [ ! -e "$HOME/.agents/skills" ]
  [ ! -f "$REC" ]
}

@test "remove: what only the skill required goes with it; what someone else asks for stays" {
  source_dir acme
  skill acme a; skill acme b; skill acme c
  requires acme a b c
  run psm install acme/a
  [ "$status" -eq 0 ]
  run psm install acme/c
  [ "$(by_of acme/c)" = "skill:acme/a,manual" ] || [ "$(by_of acme/c)" = "manual,skill:acme/a" ]
  run psm remove -n acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"forget acme/b (required by acme/a only)"* ]]
  [[ "$output" == *"keep   acme/c: still asked for by manual"* ]]
  [ -L "$HOME/.agents/skills/b" ]
  run psm remove -y acme/a
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.agents/skills/a" ] && [ ! -e "$HOME/.agents/skills/b" ]
  [ -L "$HOME/.agents/skills/c" ]
  [ "$(yq -r '[.skills[].address] | join(" ")' "$REC")" = "acme/c" ]
  [ "$(by_of acme/c)" = manual ]
  # a skill required by another stays when it is removed by hand
  requires acme c b
  run psm install acme/c
  run psm remove -y acme/b
  [[ "$output" == *"keep   acme/b: still asked for by skill:acme/c"* ]]
  [ -L "$HOME/.agents/skills/b" ]
}

@test "apply: a requirement added to skill.yml is installed and claimed; one dropped is let go" {
  source_dir acme
  skill acme a; skill acme b
  run psm install acme/a
  [ ! -e "$HOME/.agents/skills/b" ]
  requires acme a b
  run psm apply -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"require acme/b (for acme/a)"* ]]
  [ ! -e "$HOME/.agents/skills/b" ]
  run psm apply
  [ "$status" -eq 0 ]
  [ -L "$HOME/.agents/skills/b" ]
  [ "$(by_of acme/b)" = skill:acme/a ]
  requires acme a
  run psm apply
  [ "$status" -eq 0 ]
  [[ "$output" == *"release acme/b: acme/a no longer requires it"* ]]
  [ ! -e "$HOME/.agents/skills/b" ]
  [ "$(yq -r '[.skills[].address] | join(" ")' "$REC")" = "acme/a" ]
}

@test "show: the skill.yml's kind and requires" {
  source_dir acme
  skill acme a; skill acme b
  requires acme a b
  psm install acme/a >/dev/null
  run psm show acme/a --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.kind + " " + (.requires | join(","))' <<< "$output")" = "original b" ]
}

@test "validate: skill.yml against its schema, upstream for a derived one, requires resolved" {
  source_dir acme
  skill acme good; skill acme none; skill acme bad; skill acme derived; skill acme loop; skill acme lost
  requires acme good none
  printf 'kind: mine\nextra: 1\n' > "$T/srcs/acme/skills/bad/skill.yml"
  printf 'kind: derived\n' > "$T/srcs/acme/skills/derived/skill.yml"
  requires acme loop loop
  requires acme lost gone
  run psm validate --json
  [ "$status" -eq 1 ]
  row() { jq -r --arg t "$1" --arg r "$2" '.[] | select(.thing == $t and .rule == $r) | .status' <<< "$output" | head -1; }
  [ "$(row acme/good skill.yml)" = ok ]
  [ "$(row acme/good requires)" = ok ]
  [ "$(row acme/none skill.yml)" = warn ]
  [ "$(row acme/bad skill.yml)" = fail ]
  [ "$(row acme/derived upstream)" = fail ]
  [ "$(row acme/loop requires)" = fail ]
  [ "$(row acme/lost requires)" = fail ]
  run psm validate acme/good --json
  [ "$status" -eq 0 ]
  run psm validate "$T/srcs/acme/skills/good" --json
  [ "$status" -eq 0 ]
}

@test "pointer show: two lines naming the anfs skill once it is installed; nothing before" {
  source_dir acme
  skill acme anfs
  run psm pointer show
  [ "$status" -eq 0 ] && [ -z "$output" ]
  psm install acme/anfs >/dev/null
  run psm pointer show
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == *"load the anfs skill before building anything"* ]]
  [[ "${lines[1]}" == "Search the catalog first: anfs catalog list"* ]]
}
