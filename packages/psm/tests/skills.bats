#!/usr/bin/env bats
# psm (plan resources/03-skills): a source's skill is linked as its whole directory into
# ~/.agents/skills/<name> and each installed harness's declared folder; any other address is npx's;
# psm records who asked. skills is a stub (it logs its arguments; `list` answers $SKILLS_LIST), so
# nothing is installed and nothing touches the network; npx fails if run. HOME and every XDG
# directory are in the test's temp directory.
# Run: timeout 300 bats packages/psm/tests/skills.bats </dev/null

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

@test "install <source>/<name>: the skill's directory linked, relative, in .agents and the harness's folder; recorded by hand" {
  source_dir acme
  skill acme hello
  run psm install acme/hello
  [ "$status" -eq 0 ]
  [ -L "$HOME/.agents/skills/hello" ]
  [[ "$(readlink "$HOME/.agents/skills/hello")" != /* ]]
  [ "$(cd -P "$HOME/.agents/skills/hello" && pwd)" = "$T/srcs/acme/skills/hello" ]
  [ "$(cd -P "$HOME/.acme/skills/hello" && pwd)" = "$T/srcs/acme/skills/hello" ]
  [ ! -e "$HOME/.widget" ]   # widget-agent's folder is the shared one: nothing more
  [ ! -s "$SKILLS_LOG" ]    # never the skills CLI
  [ "$(yq -r '.skills[0] | [.address, .name, .how, .scope, (.by | join(","))] | join(" ")' "$REC")" = "acme/hello hello link user manual" ]
  # live: a file added to the skill is there at once
  echo more > "$T/srcs/acme/skills/hello/extra.md"
  [ -f "$HOME/.acme/skills/hello/extra.md" ]
}

@test "__skill_md: the SKILL.md of the skill at a directory, recorded or not; none is 1" {
  skill acme hello
  run psm __skill_md "$T/srcs/acme/skills/hello"
  [ "$status" -eq 0 ]
  [ "$output" = $'---\nname: hello\ndescription: test\n---' ]
  run psm __skill_md "$T/srcs/acme/skills"
  [ "$status" -eq 1 ] && [ -z "$output" ]
  run psm __skill_md
  [ "$status" -eq 64 ]
}

@test "add is install; a bare name is the highest-priority source's, and the lower one is shadowed" {
  source_dir top
  source_dir low
  skill top hello
  skill low hello
  run psm install hello
  [ "$status" -eq 0 ]
  [[ "$output" == *"shadows the same skill in: low"* ]]
  [ "$(cd -P "$HOME/.agents/skills/hello" && pwd)" = "$T/srcs/top/skills/hello" ]
  run psm ls --all --json
  run yq -p json -r '.[] | .skill + " " + (.status // "-")' <<< "$output"
  [[ "$output" == *"top/hello ok"* ]]
  [[ "$output" == *"low/hello shadowed"* ]]
}

@test "an npx address goes to npx -g for the detected agents; :skill is one skill" {
  run psm install owner/repo:one other/repo
  [ "$status" -eq 0 ]
  run cat "$SKILLS_LOG"
  [ "${lines[0]}" = "add owner/repo -g -y -s one -a acme-agent -a widget-agent" ]
  [ "${lines[1]}" = "add other/repo -g -y -s * -a acme-agent -a widget-agent" ]
  [ "$(yq -r '[.skills[] | .address + "=" + .how + "=" + .name] | join(" ")' "$REC")" = "owner/repo:one=npx=one other/repo=npx=*" ]
}

@test "interception: a source's skill named through npx (its repo's URL, or :name) is linked" {
  source_dir acme git@github.com:acme-org/skills.git
  skill acme hello
  skill acme bye
  run psm install https://github.com/acme-org/skills:hello someone/else:bye
  [ "$status" -eq 0 ]
  [ ! -s "$SKILLS_LOG" ]
  [ -L "$HOME/.agents/skills/hello" ] && [ -L "$HOME/.agents/skills/bye" ]
  [ "$(yq -r '[.skills[].address] | join(" ")' "$REC")" = "acme/hello acme/bye" ]
  # the source as a whole repo is refused: name its skills
  run psm install acme-org/skills
  [ "$status" -ne 0 ]
  [[ "$output" == *"is the source acme"* ]]
}

@test "unknown addresses fail before anything is installed" {
  source_dir acme
  skill acme hello
  run psm install acme/hello acme/nope
  [ "$status" -ne 0 ]
  [[ "$output" == *"no skill 'nope' in acme"* ]]
  [ ! -e "$HOME/.agents/skills/hello" ]
  run psm install nothing-here
  [[ "$output" == *"no source has a skill 'nothing-here'"* ]]
}

@test "install without -y and no terminal: one skill or an npx address installs, nothing asks or says failed (anfs-avjd)" {
  source_dir acme
  skill acme hello
  run psm install acme/hello </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *failed* ]]
  run psm install owner/repo </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *failed* ]]
  grep -q -- '^add .*owner/repo.* -y' "$SKILLS_LOG"
}

@test "install source/: every skill of the source, asking first" {
  source_dir acme
  skill acme hello
  skill acme bye
  run psm install acme/ </dev/null
  [ "$status" -eq 77 ]
  # said, not just "failed" (anfs-avjd): what it would do, and the way past it
  [[ "$output" == *"install acme/ installs 2 skills; pass -y to confirm without a terminal"* ]]
  [[ "$output" != *failed* ]]
  [ ! -e "$HOME/.agents/skills" ]
  run psm install -y acme/
  [ "$status" -eq 0 ]
  [ -L "$HOME/.agents/skills/hello" ] && [ -L "$HOME/.agents/skills/bye" ]
}

@test "install and remove select as psm list does (anfs-2fev4): a glob, !<glob>, a filter; nothing selected is 69" {
  source_dir acme
  skill acme hello
  skill acme help
  skill acme bye
  run psm install -y 'acme/he*' '!*help'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$HOME/.agents/skills/hello" ] && [ ! -e "$HOME/.agents/skills/help" ] && [ ! -e "$HOME/.agents/skills/bye" ]
  run psm install -n acme/ --skill '!*hel*' </dev/null
  [[ "$output" == *"link   ~/.agents/skills/bye -> acme/bye"* && "$output" != *"skills/help ->"* ]]
  run psm install -y nobody/
  [ "$status" -eq 69 ] && [[ "$output" == *"nothing in psm list matches nobody/"* ]]
  # remove: of the recorded skills only
  run psm remove -n --how link </dev/null
  [[ "$output" == *"Plan for psm remove acme/hello; nothing is changed (-n):"* ]]
  run psm remove -y 'acme/*'
  [ "$status" -eq 0 ] && [ ! -e "$HOME/.agents/skills/hello" ]
}

@test "an npx copy of a source skill is replaced by the link (npx removes it); anything else in the way fails" {
  source_dir acme
  skill acme hello
  skill acme mine
  mkdir -p "$HOME/.agents/skills/hello" "$HOME/.agents/skills/mine"
  echo copy > "$HOME/.agents/skills/hello/SKILL.md"
  echo own > "$HOME/.agents/skills/mine/SKILL.md"
  export SKILLS_LIST='[{"name":"hello","agents":["Acme Agent","Widget Agent"],"source":"","path":"'"$HOME"'/.agents/skills/hello"}]'
  run psm install acme/hello
  [ "$status" -eq 0 ]
  [ "$(cat "$SKILLS_LOG")" = "remove hello -g -y -a acme-agent widget-agent" ]
  [ "$(cd -P "$HOME/.agents/skills/hello" && pwd)" = "$T/srcs/acme/skills/hello" ]
  run psm install acme/mine
  [ "$status" -ne 0 ]
  [[ "$output" == *"in the way of acme/mine"* ]]
  [ "$(cat "$HOME/.agents/skills/mine/SKILL.md")" = own ]
  [ "$(yq -r '[.skills[].address] | join(" ")' "$REC")" = "acme/hello" ]
}

@test "a harness folder that is a link to ~/.agents/skills gets no second link" {
  source_dir acme
  skill acme hello
  mkdir -p "$HOME/.agents/skills" "$HOME/.acme"
  ln -s ../.agents/skills "$HOME/.acme/skills"
  run psm install acme/hello
  [ "$status" -eq 0 ]
  [ -L "$HOME/.agents/skills/hello" ]
  [ "$(ls "$HOME/.agents/skills")" = hello ]
  run psm ls --json
  [ "$(yq -p json -r '.[0].status' <<< "$output")" = ok ]
}

@test "ls: ok, partial (a harness folder lacks it), replaced (npx put a copy there), missing src; install puts it back" {
  source_dir acme
  skill acme hello
  psm install acme/hello >/dev/null
  _ANFS_TABLE=aligned run psm ls
  [[ "${lines[0]}" == "SKILL"*"STATUS"*"HOW"*"BY" ]]
  run psm ls --json
  [ "$(yq -p json -r '.[0] | [.skill, .status, .how, .by] | join(" ")' <<< "$output")" = "acme/hello ok link manual" ]
  rm "$HOME/.acme/skills/hello"
  [ "$(psm ls --json | yq -p json -r '.[0].status')" = partial ]
  rm "$HOME/.agents/skills/hello"
  mkdir "$HOME/.agents/skills/hello"
  [ "$(psm list --json | yq -p json -r '.[0].status')" = replaced ]
  rmdir "$HOME/.agents/skills/hello"
  run psm install acme/hello
  [ "$status" -eq 0 ]
  [ "$(psm ls --json | yq -p json -r '.[0].status')" = ok ]
  mv "$T/srcs/acme/skills/hello" "$T/srcs/acme/skills/gone"
  [ "$(psm ls --json | yq -p json -r '.[0].status')" = "missing src" ]
}

@test "remove: only once nobody asks; a --by claim and manual's are separate" {
  source_dir acme
  skill acme hello
  psm install --by stack:acme/base acme/hello >/dev/null
  psm install acme/hello >/dev/null
  [ "$(yq -r '.skills[0].by | join(",")' "$REC")" = "stack:acme/base,manual" ]
  run psm remove acme/hello </dev/null
  [ "$status" -eq 77 ]
  run psm remove -y hello
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   acme/hello: still asked for by stack:acme/base"* ]]
  [ -L "$HOME/.agents/skills/hello" ]
  # another stack letting go is not this one's claim
  run psm rm -y --by stack:acme/other acme/hello
  [[ "$output" == *"keep   acme/hello: still asked for by stack:acme/base"* ]]
  run psm rm -y --by stack:acme/base acme/hello
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.agents/skills/hello" ] && [ ! -e "$HOME/.acme/skills/hello" ]
  [ "$(yq -r '.skills | length' "$REC")" = 0 ]
  [ -f "$T/srcs/acme/skills/hello/SKILL.md" ]   # the source is never touched
}

@test "remove -n: the plan (kept and why, each link, the npx remove, the entry forgotten); nothing changed" {
  source_dir acme
  skill acme hello
  skill acme solo
  psm install --by stack:acme/base acme/hello >/dev/null
  psm install acme/solo >/dev/null
  psm install owner/repo:one >/dev/null
  : > "$SKILLS_LOG"
  local before
  before=$(cd "$HOME" && find . | LC_ALL=C sort; cat "$REC")
  run psm remove -n acme/hello acme/solo owner/repo:one nope </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for psm remove acme/hello acme/solo owner/repo:one nope; nothing is changed (-n):"* ]]
  [[ "$output" == *"keep   acme/hello: still asked for by stack:acme/base"* ]]
  [[ "$output" == *"unlink ~/.agents/skills/solo"*"unlink ~/.acme/skills/solo"*"forget acme/solo"* ]]
  [[ "$output" == *"npx    remove one"*"forget owner/repo:one"* ]]
  [[ "$output" == *"skip   nope: not installed"* ]]
  [[ "$output" == *"Nothing is changed (-n)"* ]]
  [ "$(cd "$HOME" && find . | LC_ALL=C sort; cat "$REC")" = "$before" ]
  # the skills CLI was asked nothing but its list
  [ ! -s "$SKILLS_LOG" ]
  [ ! -e "$NPX_RAN" ]
  # without -y the plan comes before the question
  run psm remove acme/solo </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"psm remove acme/solo will:"*"unlink ~/.agents/skills/solo"* ]]
  [ -L "$HOME/.agents/skills/solo" ]
}

@test "remove: an npx skill goes through npx with -a, never unscoped; an unrecorded npx skill too" {
  psm install owner/repo:one >/dev/null
  : > "$SKILLS_LOG"
  export SKILLS_LIST='[{"name":"one","agents":["Acme Agent"],"source":"owner/repo"},{"name":"hand","agents":["Widget Agent"]}]'
  run psm rm -y owner/repo:one hand
  [ "$status" -eq 0 ]
  run cat "$SKILLS_LOG"
  [ "${lines[0]}" = "remove one -g -y -a acme-agent" ]
  [ "${lines[1]}" = "remove hand -g -y -a widget-agent" ]
}

@test "show: the record, each link and its state, the SKILL.md; by address, asked address or name" {
  source_dir acme
  skill acme hello
  run psm install --by stack:acme/base acme/hello
  [ "$status" -eq 0 ]
  run psm show hello --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.skill, .status, .how, (.by | join(",")), .name] | join(" ")' <<< "$output")" = "acme/hello ok link stack:acme/base hello" ]
  [ "$(yq -p json -r '.links | map(.path + "=" + .state) | join(" ")' <<< "$output")" = "$HOME/.agents/skills/hello=ok $HOME/.acme/skills/hello=ok" ]
  [[ "$(yq -p json -r '.skill_md' <<< "$output")" == *"name: hello"* ]]
  rm "$HOME/.acme/skills/hello"
  run psm show acme/hello --json
  [ "$(yq -p json -r '.status + " " + (.links | map(.state) | join(","))' <<< "$output")" = "partial ok,missing" ]
  run psm show acme/hello
  [ "$status" -eq 0 ]
  [[ "$output" == *"Name: acme/hello"* && "$output" == *"SKILL.md:"* ]]
  run psm show nope
  [ "$status" -ne 0 ]
  [[ "$output" == *"not installed: nope"* ]]
  # path: a recorded skill's directory (a linked one's source); none: the config directory (anfs-glxb9)
  run psm skill path hello
  [ "$status" -eq 0 ]
  [ "$output" = "$(psm show hello --json | yq -p json -r .path)" ]
  run psm path
  [ "$status" -eq 0 ] && [ "$output" = "$XDG_CONFIG_HOME/anfs/tools/psm" ]
  run psm path nope
  [ "$status" -eq 69 ]
  run psm cd hello
  [ "$status" -eq 69 ] && [[ "$output" == *'cd "$(psm path hello)"'* ]]
}

@test "install --by records its label; list --json is what anfs reads (skill, status, asked)" {
  source_dir acme
  skill acme hello
  run psm install -y --by stack:acme/base acme/hello
  [ "$status" -eq 0 ]
  run psm ls --json
  [ "$(yq -p json -r '.[0] | .skill + " " + .status + " " + .by' <<< "$output")" = "acme/hello ok stack:acme/base" ]
  [ "$(yq -p json -r '.[0].asked | join(" ")' <<< "$output")" = "acme/hello" ]
  run psm install -y --stack acme/base acme/hello
  [ "$status" -eq 64 ]
  run psm install -y --by "" acme/hello
  [ "$status" -eq 64 ]
}

@test "a claim is opaque: any label (space:x/y, a bare stack) is stored and let go of, never interpreted" {
  source_dir acme
  skill acme hello
  psm install -y --by space:x/y acme/hello >/dev/null
  psm install -y --by stack acme/hello >/dev/null
  psm install -y --by stack:acme/base acme/hello >/dev/null
  [ "$(yq -r '.skills[0].by | join(",")' "$REC")" = "space:x/y,stack,stack:acme/base" ]
  run psm rm -y --by stack acme/hello
  [[ "$output" == *"keep   acme/hello: still asked for by space:x/y,stack:acme/base"* ]]
  psm rm -y --by stack:acme/base acme/hello >/dev/null
  run psm rm -y --by space:x/y acme/hello
  [ "$status" -eq 0 ]
  [ "$(yq -r '.skills | length' "$REC")" = 0 ]
}

@test "the record: a legacy hand (manual's name before 2026-12-14) reads as manual and is written back as manual" {
  source_dir acme
  skill acme hello
  psm install acme/hello >/dev/null
  yq -i '.skills[0].by = ["hand"]' "$REC"
  [ "$(psm ls --json | yq -p json -r '.[0].by')" = manual ]
  psm install -y --by stack:acme/base acme/hello >/dev/null
  [ "$(yq -r '.skills[0].by | join(",")' "$REC")" = "manual,stack:acme/base" ]
  yq -i '.skills[0].by = ["stack:acme/base", "hand"]' "$REC"
  run psm rm -y acme/hello
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   acme/hello: still asked for by stack:acme/base"* ]]
  [ "$(yq -r '.skills[0].by | join(",")' "$REC")" = stack:acme/base ]
}

@test "the record: the address asked for and the canonical one; remove finds it by either" {
  source_dir acme
  skill acme hello
  psm install owner/repo:hello >/dev/null
  [ "$(yq -r '.skills[0].address' "$REC")" = acme/hello ]
  [ "$(yq -r '.skills[0].asked | join(" ")' "$REC")" = "acme/hello owner/repo:hello" ]
  run psm rm -y owner/repo:hello
  [ "$status" -eq 0 ]
  [ "$(yq -r '.skills | length' "$REC")" = 0 ]
}

@test "the record: a linked skill's source commit (ref); written whole, nothing left beside it" {
  source_dir acme
  skill acme hello
  git -C "$T/srcs/acme" init -q && git -C "$T/srcs/acme" add . &&
    git -C "$T/srcs/acme" -c user.email=t@t -c user.name=t commit -qm init
  psm install acme/hello >/dev/null
  [ "$(yq -r '.skills[0].ref' "$REC")" = "$(git -C "$T/srcs/acme" rev-parse --short HEAD)" ]
  [ -z "$(find "$XDG_STATE_HOME/anfs/tools/psm" -name '.*tmp*')" ]
}

@test "a moved skill: list says moved, sync links it from where it is, its claims kept" {
  source_dir acme
  source_dir beta
  skill acme hello
  psm install -y --by stack:acme/base acme/hello >/dev/null
  psm install acme/hello >/dev/null
  mkdir -p "$T/srcs/beta/skills" && mv "$T/srcs/acme/skills/hello" "$T/srcs/beta/skills/hello"
  [ "$(psm ls --json | yq -p json -r '.[0].status')" = moved ]
  run psm apply
  [ "$status" -eq 0 ]
  [[ "$output" == *"moved  acme/hello -> beta/hello"* ]]
  [ "$(cd -P "$HOME/.agents/skills/hello" && pwd)" = "$T/srcs/beta/skills/hello" ]
  [ "$(cd -P "$HOME/.acme/skills/hello" && pwd)" = "$T/srcs/beta/skills/hello" ]
  [ "$(yq -r '.skills[0] | .address + " " + (.by | join(","))' "$REC")" = "beta/hello stack:acme/base,manual" ]
  [ "$(psm ls --json | yq -p json -r '.[0].status')" = ok ]
  run psm prune -y
  [ "$(yq -r '.skills | length' "$REC")" = 1 ]
}

@test "the run lock: another psm run changing the record is 75" {
  mkdir -p "$XDG_STATE_HOME/anfs/tools/psm/run.lock"
  sleep 30 & local holder=$!
  echo "$holder" > "$XDG_STATE_HOME/anfs/tools/psm/run.lock/pid"
  run psm apply
  kill "$holder"; wait "$holder" 2>/dev/null || true
  [ "$status" -eq 75 ]
  [[ "$output" == *"another psm run"* ]]
  run psm ls
  [ "$status" -eq 0 ]
}

@test "sync: links into a harness installed later; an npx address waits for an agent" {
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/acme.yml" "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/widget.yml"
  source_dir acme
  skill acme hello
  run psm install acme/hello owner/repo
  [ "$status" -eq 0 ]
  [[ "$output" == *"wait   owner/repo"* ]]
  [ ! -s "$SKILLS_LOG" ]
  [ ! -e "$HOME/.acme/skills/hello" ]
  [ "$(psm ls --json | yq -p json -r '.[] | select(.how == "npx") | .status')" = waiting ]
  harness acme '{acme-agent: Acme Agent}' '~/.acme/skills' .acme/skills
  run psm apply
  [ "$status" -eq 0 ]
  [ -L "$HOME/.acme/skills/hello" ]
  [ "$(cat "$SKILLS_LOG")" = "add owner/repo -g -y -s * -a acme-agent" ]
}

@test "agents remove: the harness's folder loses psm's links, the shared one keeps them" {
  source_dir acme
  skill acme hello
  psm install acme/hello >/dev/null
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/acme.yml"   # removed: ppm calls psm agent rm after
  run psm agent remove -y acme-agent
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.acme/skills/hello" ]
  [ -L "$HOME/.agents/skills/hello" ]
  # widget-agent's folder is the shared one: removing widget-agent keeps every link
  run psm agent remove -y widget-agent
  [ -L "$HOME/.agents/skills/hello" ]
}

# -n (anfs-d955c): the plan, nothing changed: HOME's files and the record as they were, the skills
# CLI asked nothing but its list, no run lock taken. Not the caches every run keeps (~/.cache,
# anfs's kinds register)
home_state() { (cd "$HOME" && find . \( -path ./.cache -o -path ./.local/state/anfs \) -prune -o -print | LC_ALL=C sort; cat "$REC" 2>/dev/null || true); }

@test "install -n: each link, the skills CLI's add, each record; nothing changed; source/ without -y: the plan, then the question" {
  source_dir acme
  skill acme hello
  skill acme bye
  psm install --by stack:acme/base acme/bye >/dev/null
  : > "$SKILLS_LOG"
  local before
  before=$(home_state)
  run psm install -n acme/hello acme/bye owner/repo:one </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for psm install acme/hello acme/bye owner/repo:one; nothing is changed (-n):"* ]]
  [[ "$output" == *"link   ~/.agents/skills/hello -> acme/hello"*"link   ~/.acme/skills/hello -> acme/hello"*"record acme/hello: asked for by manual"* ]]
  [[ "$output" == *"ok     acme/bye: linked everywhere"*"record acme/bye: asked for by manual too (with stack:acme/base)"* ]]
  [[ "$output" == *"npx    skills add owner/repo -g -y -s one -a acme-agent -a widget-agent"*"record owner/repo:one: asked for by manual"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  [ "$(home_state)" = "$before" ]
  [ ! -s "$SKILLS_LOG" ] && [ ! -e "$NPX_RAN" ]
  [ ! -e "$XDG_STATE_HOME/anfs/tools/psm/run.lock" ]
  # a whole source/ without -y: the plan, then the question (77 with no terminal), nothing done
  run psm install acme/ </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"psm install acme/ will:"*"link   ~/.agents/skills/hello -> acme/hello"*"install acme/ installs 2 skills; pass -y"* ]]
  [ "$(home_state)" = "$before" ]
}

@test "install -n: an npx copy the link replaces, a copy in the way; nothing changed" {
  source_dir acme
  skill acme hello
  skill acme mine
  mkdir -p "$HOME/.agents/skills/hello" "$HOME/.agents/skills/mine"
  echo copy > "$HOME/.agents/skills/hello/SKILL.md"
  echo own > "$HOME/.agents/skills/mine/SKILL.md"
  export SKILLS_LIST='[{"name":"hello","agents":["Acme Agent","Widget Agent"],"source":"","path":"'"$HOME"'/.agents/skills/hello"}]'
  local before
  before=$(home_state)
  run psm install -n acme/hello acme/mine
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"npx    skills remove hello -g -y: the npx copy goes, the source's is linked"*"link   ~/.agents/skills/hello -> acme/hello"* ]]
  [[ "$output" == *"fail   in the way of acme/mine: ~/.agents/skills/mine"* ]]
  [ "$(home_state)" = "$before" ]
  [ ! -s "$SKILLS_LOG" ]
}

@test "sync -n: a moved skill's unlinks, its new links and record, an npx add; nothing changed" {
  source_dir acme
  source_dir beta
  skill acme hello
  psm install --by stack:acme/base acme/hello >/dev/null
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/acme.yml"
  psm install owner/repo >/dev/null
  harness acme '{acme-agent: Acme Agent}' '~/.acme/skills' .acme/skills
  mkdir -p "$T/srcs/beta/skills" && mv "$T/srcs/acme/skills/hello" "$T/srcs/beta/skills/hello"
  : > "$SKILLS_LOG"
  local before
  before=$(home_state)
  run psm apply -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for psm apply; nothing is changed (-n):"* ]]
  [[ "$output" == *"moved  acme/hello -> beta/hello"*"unlink ~/.agents/skills/hello"*"record acme/hello is beta/hello now"*"link   ~/.agents/skills/hello -> beta/hello"* ]]
  [[ "$output" == *"npx    skills add owner/repo -g -y -s * -a acme-agent -a widget-agent"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  [ "$(home_state)" = "$before" ]
  [ ! -s "$SKILLS_LOG" ] && [ ! -e "$NPX_RAN" ]
  # the real sync does what the plan said
  run psm apply
  [ "$status" -eq 0 ]
  [ "$(cd -P "$HOME/.agents/skills/hello" && pwd)" = "$T/srcs/beta/skills/hello" ]
}

@test "update -n: the skills CLI's update, then sync's plan; nothing changed" {
  source_dir acme
  skill acme hello
  psm install acme/hello owner/repo >/dev/null
  rm "$HOME/.acme/skills/hello"
  : > "$SKILLS_LOG"
  local before
  before=$(home_state)
  run psm upgrade -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for psm upgrade; nothing is changed (-n):"*"npx    skills update -g -y: every npx skill to its latest"*"link   ~/.acme/skills/hello -> acme/hello"* ]]
  [ "$(home_state)" = "$before" ]
  # --json: the plan as an action's JSON Lines, nothing else on stdout
  local out
  out=$(psm upgrade -n --json </dev/null 2>/dev/null)
  [ "$(yq -p json -r 'select(.info) | .info' <<< "$out" | grep -c '^npx    skills update')" -eq 1 ]
  [ "$(home_state)" = "$before" ]
  [ ! -s "$SKILLS_LOG" ]
}

@test "agent remove -n: each link out of the agent's folder, the skills CLI's remove; without -y the plan, then the question" {
  source_dir acme
  skill acme hello
  psm install acme/hello >/dev/null
  export SKILLS_LIST='[{"name":"one","agents":["Acme Agent"],"source":"owner/repo"}]'
  : > "$SKILLS_LOG"
  local before
  before=$(home_state)
  # acme installed: its folder is an installed harness's, kept; npx's skills go for it
  run psm agent remove -n acme-agent </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for psm agent remove acme-agent; nothing is changed (-n):"* ]]
  [[ "$output" == *"npx    skills remove one -g -y -a acme-agent (unlinks one from acme-agent)"*"Nothing is changed (-n)" ]]
  [[ "$output" != *"unlink ~/"* ]]
  [ "$(home_state)" = "$before" ]
  [ ! -s "$SKILLS_LOG" ]
  # removed (ppm calls it after): its folder loses psm's links
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/acme.yml"
  before=$(home_state)
  run psm agent remove -n acme-agent </dev/null
  [[ "$output" == *"unlink ~/.acme/skills/hello (acme-agent's folder)"* ]] || { echo "$output"; return 1; }
  [[ "$output" != *".agents/skills/hello"* ]]
  [ "$(home_state)" = "$before" ]
  [ ! -s "$SKILLS_LOG" ]
  run psm agent remove acme-agent </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"psm agent remove acme-agent will:"*"unlink ~/.acme/skills/hello"* ]]
  [ "$(home_state)" = "$before" ]
  run psm agent remove -y acme-agent
  [ ! -e "$HOME/.acme/skills/hello" ]
  [ -L "$HOME/.agents/skills/hello" ]
}

@test "prune: an unrecorded npx skill and a dead link (claims and links), asking first; -n only says" {
  source_dir acme
  skill acme hello
  skill acme keep
  psm install -y --by stack:acme/base acme/hello >/dev/null
  psm install acme/hello acme/keep owner/repo >/dev/null
  rm -rf "$T/srcs/acme/skills/hello"
  : > "$SKILLS_LOG"
  export SKILLS_LIST='[{"name":"stray","agents":["Widget Agent"],"source":""},{"name":"x","agents":["Widget Agent"],"source":"owner/repo"}]'
  run psm prune </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"dead        acme/hello: no source has hello (asked for by stack:acme/base,manual)"* ]]
  [[ "$output" == *"unrecorded  stray"* ]]
  [[ "$output" != *"unrecorded  x"* ]]   # what a recorded * repo installed is asked for
  [[ "$output" != *"acme/keep"* ]]
  run psm prune -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"dead        acme/hello"* && "$output" == *"unrecorded  stray"* ]]
  [ ! -s "$SKILLS_LOG" ]
  [ -L "$HOME/.agents/skills/hello" ] && [ -L "$HOME/.acme/skills/hello" ]
  [ "$(yq -r '[.skills[].address] | join(" ")' "$REC")" = "acme/hello acme/keep owner/repo" ]
  run psm prune -y
  [ "$status" -eq 0 ]
  [ "$(cat "$SKILLS_LOG")" = "remove stray -g -y -a widget-agent" ]
  [ "$(yq -r '[.skills[].address] | join(" ")' "$REC")" = "acme/keep owner/repo" ]
  [ ! -L "$HOME/.agents/skills/hello" ] && [ ! -L "$HOME/.acme/skills/hello" ]
  [ -L "$HOME/.agents/skills/keep" ] && [ -L "$HOME/.acme/skills/keep" ]
  export SKILLS_LIST='[]'
  run psm prune -y
  [ "$output" = "Nothing to prune" ]
}

@test "prune: a moved skill is not dead (sync re-links it)" {
  source_dir acme
  source_dir beta
  skill acme hello
  psm install acme/hello >/dev/null
  mkdir -p "$T/srcs/beta/skills" && mv "$T/srcs/acme/skills/hello" "$T/srcs/beta/skills/hello"
  run psm prune -y
  [ "$status" -eq 0 ]
  [ "$output" = "Nothing to prune" ]
  [ "$(yq -r '.skills[0].address' "$REC")" = acme/hello ]
}

@test "old ~/.config/anfs/tools/psm configs are no longer read, and said so; the repo commands are gone" {
  mkdir -p "$HOME/.config/anfs/tools/psm"
  printf 'sources:\n  - repo: o/r\n' > "$HOME/.config/anfs/tools/psm/mine.yml"
  run psm ls
  [ "$status" -eq 0 ]
  [[ "$output" == *"mine.yml is no longer read"* ]]
  [ ! -s "$SKILLS_LOG" ]
  run psm repo ls
  [ "$status" -eq 64 ]
}

@test "implode: psm's links, npx's skills and psm's dirs go; the source and the user's files stay" {
  source_dir acme
  skill acme hello
  psm install acme/hello >/dev/null
  mkdir -p "$HOME/.keep/skills" "$HOME/agent/skills/a"
  echo keep > "$HOME/.keep/settings"
  echo mine > "$HOME/agent/skills/a/SKILL.md"
  export SKILLS_LIST='[{"name":"a","agents":["Acme Agent"]}]'
  run psm implode -y
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.agents/skills/hello" ] && [ ! -e "$HOME/.acme/skills/hello" ]
  [ ! -e "$XDG_STATE_HOME/anfs/tools/psm" ]
  [ "$(cat "$SKILLS_LOG")" = "remove a -g -y -a acme-agent" ]
  [ -f "$HOME/.keep/settings" ]
  [ "$(cat "$HOME/agent/skills/a/SKILL.md")" = mine ]
  [ -f "$T/srcs/acme/skills/hello/SKILL.md" ]
}

@test "implode -n: the plan's rows (each link, npx skill and directory), nothing removed; no -y and no terminal: 77" {
  source_dir acme
  skill acme hello
  psm install acme/hello >/dev/null
  export SKILLS_LIST='[{"name":"a","agents":["Acme Agent"]}]'
  run psm implode -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"hello"*"remove"*"plan"* ]]
  [[ "$output" == *"a "*"remove"*"plan"*"an npx skill"* ]]
  [[ "$output" == *"nothing is changed (-n)"* ]]
  [ -L "$HOME/.agents/skills/hello" ]
  [ -e "$XDG_STATE_HOME/anfs/tools/psm" ]
  [ ! -s "$SKILLS_LOG" ]
  run psm implode </dev/null
  [ "$status" -eq 77 ]
  [ -L "$HOME/.agents/skills/hello" ]
}

@test "agents ls: AGENT, one per detected agent" {
  run psm agent ls --json
  [ "$output" = '[{"agent":"acme-agent"},{"agent":"widget-agent"}]' ]
}

@test "the CLI is the skills program, never npx; without it, the install command and 69 (anfs-etut4)" {
  psm install o/r >/dev/null
  grep -q '^add o/r -g ' "$SKILLS_LOG"
  [ ! -e "$NPX_RAN" ]
  rm "$T/bin/skills"
  PATH="$T/bin:$(dirname "$(type -P yq)"):/usr/bin:/bin" run psm install o/r2
  [ "$status" -eq 69 ]
  [[ "$output" == *"the skills CLI is not installed: ppm install psm"* ]]
  [ ! -e "$NPX_RAN" ]
}

# psm's ppm callback (install.sh's psm_ppm_changed), run as ppm runs it: install.sh sourced, with
# ppm's message helpers stubbed (what it says lands in $T/said)
callback() {
  (
    user_message() { echo "$*" >> "$T/said"; }
    ppm_fail() { echo "fail: $*" >> "$T/said"; return 1; }
    _PPM_CURRENT_PACKAGE=anfs/psm _ANFS_LIB_DIR="$ANFS_LIB"
    # as ppm runs it: the sources configured (lib/ppm/sources.sh)
    # shellcheck source=/dev/null
    source "$ANFS_LIB/paths.sh"; source "$ANFS_LIB/log.sh"; source "$ANFS_LIB/sources.sh"; source "$ANFS_LIB/resolve.sh"; anfs_gitsrc_env
    # shellcheck source=/dev/null
    source "$BATS_TEST_DIRNAME/../install.sh"
    psm_ppm_changed "$@"
  )
}

@test "callback: psm apply failing is the callback's failure, said, so ppm's run fails (anfs-8fwow)" {
  psm() { [ "$1" != apply ] || return 2; command psm "$@"; }
  run callback package.installed ai/acme
  [ "$status" -ne 0 ] || { echo "$output"; return 1; }
  grep -q "fail: psm apply reported failures" "$T/said"
  unset -f psm
}

@test "callback: a gone package that declared no agent says nothing" {
  callback package.installed ai/acme   # psm records the agents installed packages declare
  [ "$(cat "$XDG_STATE_HOME/anfs/tools/psm/agents")" = "$(printf '%s\n' acme-agent widget-agent)" ]
  : > "$SKILLS_LOG"
  callback package.removed anfs/op       # its package.yml is gone (no source has it)
  [ ! -s "$T/said" ]
  [ ! -s "$SKILLS_LOG" ]
}

@test "callback: a gone package whose agent no installed package declares names it, and the command" {
  callback package.installed ai/acme
  rm -rf "$T/srcs/ai/packages/widget" "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/widget.yml"   # gone, then removed
  callback package.removed ai/widget
  [ "$(cat "$T/said")" = "widget-agent: no installed package declares this agent now (ai/widget is gone); unlink its skills with: psm agent rm widget-agent" ]
  [ "$(cat "$XDG_STATE_HOME/anfs/tools/psm/agents")" = acme-agent ]
}

@test "callback: a removed package with its package.yml still unlinks its agent, as before" {
  callback package.installed ai/acme
  source_dir acme
  skill acme hello
  psm install acme/hello >/dev/null
  rm "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/acme.yml"
  callback package.removed ai/acme
  [ ! -e "$HOME/.acme/skills/hello" ]
  [ ! -s "$T/said" ]
  [ "$(cat "$XDG_STATE_HOME/anfs/tools/psm/agents")" = widget-agent ]
}

# anfs-9q1t: a plain ~/.acme/skills/<name> from before psm (an npx copy) in the way of the link.
# A copy whose every file is a version the source's history has is moved into psm's backup and the
# link made; anything else is left, saying why.
git_source() {
  source_dir acme
  skill acme hello
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_CONFIG_GLOBAL=/dev/null
  git -C "$T/srcs/acme" init -q
  echo "old notes" > "$T/srcs/acme/skills/hello/notes.md"
  git -C "$T/srcs/acme" add -A && git -C "$T/srcs/acme" commit -qm v1
  # the copy is of v1
  mkdir -p "$HOME/.acme/skills"
  cp -R "$T/srcs/acme/skills/hello" "$HOME/.acme/skills/hello"
  echo "new notes" > "$T/srcs/acme/skills/hello/notes.md"
  git -C "$T/srcs/acme" commit -qam v2
}

@test "a pre-psm copy of the skill (an older version of its files) in a harness folder is moved to the backup, then linked" {
  git_source
  run psm install acme/hello
  [ "$status" -eq 0 ]
  [[ "$output" == *"backup"*"~/.acme/skills/hello"*"a copy of acme/hello from before psm"* ]]
  [ "$(cd -P "$HOME/.acme/skills/hello" && pwd)" = "$T/srcs/acme/skills/hello" ]
  local b
  b=$(find "$XDG_STATE_HOME/anfs/tools/psm/backup" -path '*/.acme/skills/hello/notes.md')
  [ "$(cat "$b")" = "old notes" ]
}

@test "a plain skill directory that is not a copy (a file changed, or one the source never had) is left, saying why" {
  git_source
  echo "mine" >> "$HOME/.acme/skills/hello/notes.md"
  run psm install acme/hello
  [ "$status" -ne 0 ]
  [[ "$output" == *"in the way of acme/hello"*"~/.acme/skills/hello"*"notes.md is not one of acme/hello's versions"* ]]
  [ "$(tail -1 "$HOME/.acme/skills/hello/notes.md")" = mine ]
  [ ! -L "$HOME/.acme/skills/hello" ]
  git -C "$T/srcs/acme" show HEAD~1:skills/hello/notes.md > "$HOME/.acme/skills/hello/notes.md"
  echo extra > "$HOME/.acme/skills/hello/extra.md"
  run psm install acme/hello
  [ "$status" -ne 0 ]
  [[ "$output" == *"extra.md is not one of acme/hello's versions"* ]]
  [ -f "$HOME/.acme/skills/hello/extra.md" ]
}

@test "completion: <org>/<name> from sources/<org>/<source>/skills, and the name; never the source's label" {
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/c/extra/skills/hello"
  printf -- '---\nname: hello\ndescription: test\n---\n' > "$HOME/.local/share/anfs/sources/c/extra/skills/hello/SKILL.md"
  run psm __complete install ''
  [ "$status" -eq 0 ]
  [[ $'\n'"$output"$'\n' == *$'\n'hello$'\n'c/hello$'\n'* ]]
  [[ "$output" != *extra* ]]
}

@test "__reclaim (stm's, a stack renamed): every skill's claim, each label once; 0 and the record untouched when none has it" {
  mkdir -p "${REC%/*}"
  printf 'skills:\n  - {address: a/x, by: [stack:o/a, stack:o/b]}\n  - {address: a/y, by: [stack:o/a]}\n  - {address: a/z}\n' > "$REC"
  run psm __reclaim stack:o/a stack:o/b
  [ "$status" -eq 0 ] && [ "$output" = 2 ]
  [ "$(yq -r '[.skills[] | (.by // []) | join(",")] | join(" ")' "$REC")" = "stack:o/b stack:o/b " ]
  before=$(cksum < "$REC")
  run psm __reclaim stack:o/a stack:o/c
  [ "$status" -eq 0 ] && [ "$output" = 0 ] && [ "$(cksum < "$REC")" = "$before" ]
  run psm __reclaim stack:o/a
  [ "$status" -eq 64 ]
  # another psm run holds the record: 75, nothing changed
  printf 'skills:\n  - {address: a/x, by: [stack:o/a]}\n' > "$REC"
  mkdir -p "${REC%/*}/run.lock"
  sleep 300 & echo $! > "${REC%/*}/run.lock/pid"
  run psm __reclaim stack:o/a stack:o/b
  kill %1 2>/dev/null || true
  [ "$status" -eq 75 ] && [ "$(yq -r '.skills[0].by[0]' "$REC")" = stack:o/a ]
}

@test "__relocate (a source's relocation, lib/anfs/rename.sh): ids and paths into the checkout follow it, a skill <new> has merged; -n says it, changes nothing" {
  local o="$T/sources/core" n="$T/sources/anfs/kernel"
  mkdir -p "${REC%/*}" "$o" "$n"
  cat > "$REC" <<YML
skills:
  - {address: core/sk, asked: [core/sk, "x/y:sk"], name: sk, how: link, dir: $o/skills/sk, by: [manual, "stack:core/s"]}
  - {address: core/dup, asked: [core/dup], name: dup, how: link, dir: $o/skills/dup, by: [stack:core/s]}
  - {address: anfs/dup, asked: [anfs/dup], name: dup, how: link, dir: $n/skills/dup, by: [manual]}
  - {address: owner/repo, name: "*", how: npx, repo: owner/repo, by: [stack:core/s]}
YML
  before=$(cksum < "$REC")
  run psm __relocate -n core anfs "$o" "$n"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '~/.local/state/anfs/tools/psm/skills.yml\trewrite\taddress, asked, dir and by: core/... -> anfs/...')" ]
  [ "$(cksum < "$REC")" = "$before" ]
  run psm __relocate core anfs "$o" "$n"
  [ "$status" -eq 0 ]
  [ "$(cut -f2 <<< "$output")" = rewritten ]
  [ "$(yq -r '.skills | length' "$REC")" = 3 ]
  [ "$(yq -r '.skills[0] | [.address, (.asked | join(",")), .dir, (.by | join(","))] | join(" ")' "$REC")" = "anfs/sk anfs/sk,x/y:sk $n/skills/sk manual,stack:anfs/s" ]
  [ "$(yq -r '.skills[] | select(.address == "anfs/dup") | [(.asked | join(",")), (.by | join(","))] | join(" ")' "$REC")" = "anfs/dup stack:anfs/s,manual" ]
  [ "$(yq -r '.skills[] | select(.how == "npx") | .address + " " + (.by | join(","))' "$REC")" = "owner/repo stack:anfs/s" ]
  # again: nothing to do, nothing said
  run psm __relocate core anfs "$o" "$n"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  # the same organisation (a delegated source's name): only the paths
  cat > "$REC" <<YML
skills:
  - {address: mine/sk, asked: [mine/sk], name: sk, how: link, dir: $o/skills/sk, by: [manual]}
YML
  run psm __relocate mine mine "$o" "$n"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '~/.local/state/anfs/tools/psm/skills.yml\trewritten\tdir: paths into the checkout')" ]
  [ "$(yq -r '.skills[0] | .address + " " + .dir' "$REC")" = "mine/sk $n/skills/sk" ]
  run psm __relocate core anfs "$o"
  [ "$status" -eq 64 ]
}

@test "section: the whole psm: block, keyless; the sources' skills offered; the default's other entries and keys kept; none, null" {
  # declared: package.yml's meta.section, a schema whose title is the block's comment
  [ "$(yq -r '.meta.section.schema' "$BATS_TEST_DIRNAME/../package.yml")" = section.schema.yml ]
  [ "$(yq -r '.title' "$BATS_TEST_DIRNAME/../section.schema.yml")" = "the agent skills installed in the space" ]
  [ "$(yq -r '.properties | keys | join(",")' "$BATS_TEST_DIRNAME/../section.schema.yml")" = "skills,inherit" ]
  source_dir acme
  skill acme hello
  run psm section show --questions
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.key + " " + .tool + " " + (.default | tostring)' <<< "$output")" = "psm psm null" ]
  [ "$(yq -p json -r '.questions[0].choices | map(.value) | join(",")' <<< "$output")" = acme/hello ]
  run psm section show --answers '{"skills": ["acme/hello"]}'
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '.' <<< "$output")" = '{"key":"psm","value":{"skills":["acme/hello"]}}' ]
  run psm section show --answers '{"skills": []}'
  [ "$(yq -p json -r '.value' <<< "$output")" = null ]
  # the default in force is the block: its addresses the default answer, its {repo:} entries and inherit kept
  def='{"skills": ["acme/hello", {"repo": "owner/repo"}], "inherit": false}'
  run psm section show --questions --defaults "$def"
  [ "$(yq -p json -o json -I0 '.questions[0].default' <<< "$output")" = '["acme/hello"]' ]
  [ "$(yq -p json -o json -I0 '.default' <<< "$output")" = '{"skills":["acme/hello",{"repo":"owner/repo"}],"inherit":false}' ]
  run psm section show --defaults "$def" --answers '{"skills": []}'
  [ "$(yq -p json -o json -I0 '.value' <<< "$output")" = '{"skills":[{"repo":"owner/repo"}],"inherit":false}' ]
  # the old keyed form is no argument it takes
  run psm section show skills
  [ "$status" -eq 64 ]
}
