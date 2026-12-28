#!/usr/bin/env bats
# psm ls follows the directory (anfs-xt1ee, lib/anfs/scope.sh): with ANFS_SCOPE=directory, inside
# an organisation's folder only the linked skills of its sources, one line on stderr; --all is
# every one's. Setup as skills.bats's (the skills CLI a stub, npx one that fails, HOME and XDG in the test's temp directory).
# Run: timeout 300 bats packages/psm/tests/scope.bats </dev/null

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  PSM="$BATS_TEST_DIRNAME/../home/.local/bin/psm"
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

ids() { cut -f1 <<< "$output" | sort | xargs; }

@test "ls: inside an organisation's folder, its sources' skills; --all and outside, every one" {
  source_dir acme
  source_dir beta
  skill acme hello
  skill beta bye
  psm install acme/hello beta/bye >/dev/null
  export ANFS_SCOPE=directory
  mkdir -p "$HOME/spaces/acme/tech"
  cd "$HOME/spaces/acme/tech"
  run --separate-stderr psm ls
  [ "$status" -eq 0 ]
  [ "$(ids)" = "acme/hello" ]
  [ "$stderr" = "acme (from the current directory); --all for every organisation" ]
  run --separate-stderr psm ls --json
  [ "$(yq -p json -r '.[].skill' <<< "$output" | xargs)" = "acme/hello" ]
  [ -z "$stderr" ]
  run --separate-stderr psm ls --all
  [[ "$(ids)" == *"acme/hello"*"beta/bye"* ]]
  [ -z "$stderr" ]
  # a source checkout is its organisation's folder
  cd "$T/srcs/beta/skills"
  run --separate-stderr psm ls
  [ "$(ids)" = "beta/bye" ]
  cd "$HOME"
  run --separate-stderr psm ls
  [ "$(ids)" = "acme/hello beta/bye" ]
  [ -z "$stderr" ]
  # ANFS_SCOPE=all: every one, wherever
  cd "$HOME/spaces/acme"
  ANFS_SCOPE=all run --separate-stderr psm ls
  [ "$(ids)" = "acme/hello beta/bye" ]
}
