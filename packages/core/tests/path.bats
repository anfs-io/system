#!/usr/bin/env bats
# The paths register (lib/anfs/paths, read by roots.sh; anfs-61j5z): where every activity's files
# go. paths.sh, anfs_tool_paths and job.sh read it (job.sh under bash 3.2, before bash.sh), a
# machine's machine.yml paths: moves a root, the environment's ANFS_<BASE>_<WORD>_HOME wins over
# both; `anfs path list|show|update` through the real anfs in a temp HOME (every XDG directory in
# it). Nothing reaches the person's home, wsm, ppm or the network.
# Run: bats packages/core/tests/path.bats

unset ANFS_JOB ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

load not

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  LIB="$(cd -P "$packages/../distro/lib/anfs" && pwd -P)"
  export ANFS_LIB="$LIB"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/bin" "$tools"
  for t in bash git yq jq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME ANFS_SOURCES_HOME
  unset $(compgen -v | grep -E '^ANFS_[A-Z]+_[A-Z]+_HOME$') PCM_CONFIG_HOME PCM_DATA_HOME PCM_STATE_HOME PCM_CACHE_HOME
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_TABLE=tsv ANFS_MACHINE_DEFAULT= GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  D="$HOME/.local/share/anfs"
  MY="$HOME/.config/anfs/machine.yml"
}

# A snippet in a fresh bash that sourced paths.sh
in_paths() { run "$BASH" -c 'set -euo pipefail; source "$1/paths.sh"; eval "$2"' _ "$LIB" "$1"; }

@test "the register: every activity's base and template, a root a base and its first word" {
  in_paths 'anfs_paths_load; printf "%s\n" "${ANFS_PATH_ACTIVITIES[@]}"; anfs_roots | cut -f1 | paste -sd" " -'
  [ "$status" -eq 0 ]
  [ "${lines[*]:0:10}" = "tool source organization space job scratch vm machine container image" ]
  [ "${lines[10]}" = "config.tools data.tools state.tools cache.tools data.sources data.organizations data.spaces data.jobs cache.jobs cache.scratch cache.images" ]
}

@test "paths.sh: the sources, spaces and jobs homes and a tool's four come from the register" {
  in_paths 'echo "$ANFS_SOURCES_HOME"; anfs_spaces_home; echo "$REPLY"; anfs_jobs_home; echo "$REPLY"
    anfs_tool_paths pcm; echo "$PCM_CONFIG_HOME $PCM_DATA_HOME $PCM_STATE_HOME $PCM_CACHE_HOME"'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$D/sources" ]
  [ "${lines[1]}" = "$D/spaces" ]
  [ "${lines[2]}" = "$D/jobs" ]
  [ "${lines[3]}" = "$HOME/.config/anfs/tools/pcm $D/tools/pcm $HOME/.local/state/anfs/tools/pcm $HOME/.cache/anfs/tools/pcm" ]
  # <TOOL>_*_HOME stay as the environment's overrides
  PCM_DATA_HOME="$T/elsewhere" in_paths 'anfs_tool_paths pcm; echo "$PCM_DATA_HOME"'
  [ "$output" = "$T/elsewhere" ]
}

@test "precedence: the environment, then machine.yml's paths:, then the register; each says its layer" {
  printf 'organizations: {}\npaths:\n  data.jobs: ~/fast/jobs   # moved\n  data.tools: "%s/t d"\nupdates: {}\n' "$T" > "$MY"
  in_paths 'anfs_jobs_home; echo "$REPLY $ANFS_ROOT_LAYER"; anfs_tool_paths pcm; echo "$PCM_DATA_HOME"
    anfs_root data.spaces; echo "$REPLY $ANFS_ROOT_LAYER"'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$HOME/fast/jobs machine" ]
  [ "${lines[1]}" = "$T/t d/pcm" ]
  [ "${lines[2]}" = "$D/spaces register" ]
  ANFS_DATA_JOBS_HOME="$T/env-jobs" in_paths 'anfs_jobs_home; echo "$REPLY $ANFS_ROOT_LAYER"'
  [ "$output" = "$T/env-jobs environment" ]
  # a base set by the environment moves what the register puts under it, not machine.yml's roots
  ANFS_DATA_HOME="$T/d" in_paths 'anfs_root data.sources; echo "$REPLY"; anfs_jobs_home; echo "$REPLY"'
  [ "${lines[0]}" = "$T/d/sources" ]
  [ "${lines[1]}" = "$HOME/fast/jobs" ]
}

@test "job.sh finds the jobs root under bash 3.2, before bash.sh, machine.yml's too" {
  [ -x /bin/bash ] || skip "no /bin/bash"
  printf 'paths:\n  data.jobs: %s/j\n' "$T" > "$MY"
  run /bin/bash -c '_ANFS_JOB_LOAD_ONLY=1; . "$1/job.sh"; anfs_jobs_home; echo "$REPLY"' _ "$LIB"
  [ "$status" -eq 0 ]
  [ "$output" = "$T/j" ]
  # a job there is found: the handover's lookup
  mkdir -p "$T/j/navy" && : > "$T/j/navy/.job.yml"
  run /bin/bash -c '_ANFS_JOB_LOAD_ONLY=1; ANFS_JOB=navy; . "$1/job.sh"; anfs_job_find && echo "$REPLY"' _ "$LIB"
  [ "$output" = "$T/j/navy" ]
}

@test "anfs_path_reply: a value not given ends the path; one after it, or none fitting, is refused" {
  in_paths 'for a in "vm job=n name=deb" "vm job=n" "vm" "scratch job=n" "scratch name=x" "scratch" "source org=o label=l"; do
      set -- $a; anfs_path_reply $1 "" "${@:2}"; echo "${REPLY#"$HOME"/} ${ANFS_PATH_ROOT}"; done'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = ".local/share/anfs/jobs/n/vms/deb data.jobs" ]
  [ "${lines[1]}" = ".local/share/anfs/jobs/n/vms data.jobs" ]
  [ "${lines[2]}" = ".local/share/anfs/jobs data.jobs" ]
  [ "${lines[3]}" = ".cache/anfs/jobs/n/scratch cache.jobs" ]
  [ "${lines[4]}" = ".cache/anfs/scratch/x cache.scratch" ]
  [ "${lines[5]}" = ".cache/anfs/scratch cache.scratch" ]
  [ "${lines[6]}" = ".local/share/anfs/sources/o/l data.sources" ]
  in_paths 'anfs_path_reply vm "" name=x || echo "$? $ANFS_PATH_ERROR"; anfs_path_reply scratch "" job=j name=x || echo "$?"
    anfs_path_reply job "" "job=../x" || echo "$?"; anfs_path_reply source state || echo "$? $ANFS_PATH_ERROR"; anfs_path_reply nope "" || echo "$?"'
  [ "${lines[0]}" = "3 vm's name needs job first (jobs/<job>/vms/<name>)" ]
  [ "${lines[1]}" = "3" ]
  [ "${lines[2]}" = "3" ]
  [ "${lines[3]}" = "2 source is in data, not state" ]
  [ "${lines[4]}" = "1" ]
}

@test "anfs path list: each activity's row, its root, layer and path" {
  printf 'paths:\n  cache.scratch: %s/s\n' "$T" > "$MY"
  run --separate-stderr "$ANFS" path list </dev/null
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 14 ]
  [ "${lines[0]}" = "$(printf 'tool\tconfig\tconfig.tools\tregister\t~/.config/anfs/tools/<tool>')" ]
  [[ "$output" == *"$(printf 'vm\tdata\tdata.jobs\tregister\t~/.local/share/anfs/jobs/<job>/vms/<name>')"* ]]
  [[ "$output" == *"$(printf 'scratch\tcache\tcache.scratch\tmachine\t%s/s/<name>' "$T")"* ]]
  [[ "$output" == *"$(printf 'machine\tdata\tdata.organizations\tregister\t~/.local/share/anfs/organizations/<org>/machines/<name>')"* ]]
  [[ "$output" == *"$(printf 'image\tcache\tcache.images\tregister\t~/.cache/anfs/images/<org>/<name>/<arch>')"* ]]
  ANFS_TABLE= run "$ANFS" path ls --json </dev/null
  [ "$(jq -r '.[] | select(.root == "data.jobs" and .activity == "job") | [.dir, .env, .template] | join(" ")' <<< "$output")" = \
    "$D/jobs ANFS_DATA_JOBS_HOME jobs/<job>" ]
}

@test "anfs path show: the directory; -p makes it; --json its root and layer; usage errors are 64" {
  run --separate-stderr "$ANFS" path show vm --job navy deb </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "$D/jobs/navy/vms/deb" ]
  run "$ANFS" path show tool pcm --data </dev/null
  [ "$output" = "$D/tools/pcm" ]
  run "$ANFS" path show tool --tool pcm --cache </dev/null
  [ "$output" = "$HOME/.cache/anfs/tools/pcm" ]
  run "$ANFS" path show source anfs/kernel </dev/null
  [ "$output" = "$D/sources/anfs/kernel" ]
  run "$ANFS" path show space acme/web </dev/null
  [ "$output" = "$D/spaces/acme/web" ]
  run "$ANFS" path show job </dev/null
  [ "$output" = "$D/jobs" ]
  run "$ANFS" path show machine --org acme vm1 </dev/null
  [ "$output" = "$D/organizations/acme/machines/vm1" ]
  run "$ANFS" path show container acme/postgres </dev/null
  [ "$output" = "$D/organizations/acme/containers/postgres" ]
  run "$ANFS" path show image anfs/debian-13/arm64 </dev/null
  [ "$output" = "$HOME/.cache/anfs/images/anfs/debian-13/arm64" ]
  [ ! -e "$HOME/.cache/anfs/jobs/navy/scratch" ]
  run "$ANFS" path show scratch --job navy -p --json </dev/null
  [ "$status" -eq 0 ]
  [ -d "$HOME/.cache/anfs/jobs/navy/scratch" ]
  [ "$(jq -r '[.activity, .root, .base, .layer, .template, .env, .exists] | join(" ")' <<< "$output")" = \
    "scratch cache.jobs cache register jobs/<job>/scratch ANFS_CACHE_JOBS_HOME true" ]
  run --separate-stderr "$ANFS" path show nope </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"no activity 'nope' in the paths register (tool source organization space job scratch vm machine container image)"* ]]
  run --separate-stderr "$ANFS" path show scratch x --job y </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"no template of scratch takes job name"* ]]
  run --separate-stderr "$ANFS" path show tool pcm --data --cache </dev/null
  [ "$status" -eq 64 ]
}

@test "anfs path: the methods' grants (show a read, -p a write; update a write), help and completion" {
  [ "$("$ANFS" __grant path show tool </dev/null | tr '\0' '\n' | head -1)" = read ]
  [ "$("$ANFS" __grant path show tool -p </dev/null | tr '\0' '\n' | head -1)" = write ]
  [ "$("$ANFS" __grant path update data.jobs=/x </dev/null | tr '\0' '\n' | head -1)" = write ]
  run "$ANFS" __complete path show "" </dev/null
  [[ "$output" == *tool*vm* ]]
  run "$ANFS" __complete path update "" </dev/null
  [[ "$output" == *"data.jobs="* && "$output" == *"cache.scratch="* ]]
  run "$ANFS" path update -h </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"<root>=<dir>"* ]]
}

# A source's clone with a job's worktree, and a link into the job (as a tool's would be)
job_tree() {
  git init -q "$D/sources/o/r"
  git -C "$D/sources/o/r" commit -q --allow-empty -m init
  mkdir -p "$D/jobs/j1"
  git -C "$D/sources/o/r" worktree add -q -b j1 "$D/jobs/j1/r"
  : > "$D/jobs/j1/.job.yml"
  ln -s ../share/anfs/jobs/j1/r "$HOME/.local/bin/jl"
}

@test "anfs path update: -n changes nothing; then the content moves, machine.yml says so, links and worktrees follow" {
  job_tree
  run --separate-stderr "$ANFS" path update -n "data.jobs=$T/fast/jobs" </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"move"*"$T/fast/jobs"* && "$output" == *"paths: data.jobs: $T/fast/jobs"* ]]
  [ -d "$D/jobs/j1/r" ] && [ ! -e "$T/fast" ] && [ ! -e "$MY" ]
  run --separate-stderr "$ANFS" path update -y "data.jobs=$T/fast/jobs" </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$D/jobs" ] && [ -d "$T/fast/jobs/j1/r" ]
  [ "$(yq -r '.paths["data.jobs"]' "$MY")" = "$T/fast/jobs" ]
  [ "$(cd -P "$HOME/.local/bin/jl" && pwd -P)" = "$(cd -P "$T/fast/jobs/j1/r" && pwd -P)" ]
  [ "$(git -C "$T/fast/jobs/j1/r" rev-parse --abbrev-ref HEAD)" = j1 ]
  [[ "$(git -C "$D/sources/o/r" worktree list)" == *"$T/fast/jobs/j1/r"* ]]
  run "$ANFS" path show job j1 </dev/null
  [ "$output" = "$T/fast/jobs/j1" ]
  # back to the register's place: <root>= ; machine.yml's line goes, the parent it was in stays
  run --separate-stderr "$ANFS" path update -y "data.jobs=" </dev/null
  [ "$status" -eq 0 ]
  [ -d "$D/jobs/j1/r" ] && [ ! -e "$T/fast/jobs" ] && [ -d "$T/fast" ]
  [ "$(yq -r '.paths["data.jobs"] // "none"' "$MY")" = none ]
  [[ "$(git -C "$D/sources/o/r" worktree list)" == *"$D/jobs/j1/r"* ]]
}

@test "anfs path update refuses: a target not empty (73), the environment's root, two roots' word, no root (64)" {
  job_tree
  mkdir -p "$T/full" && : > "$T/full/x"
  run --separate-stderr "$ANFS" path update -y "data.jobs=$T/full" </dev/null
  [ "$status" -eq 73 ]
  [[ "$stderr" == *"is not empty"* ]]
  [ -d "$D/jobs/j1/r" ] && [ ! -e "$MY" ]
  run --separate-stderr env ANFS_DATA_JOBS_HOME="$D/jobs" "$ANFS" path update -y "data.jobs=$T/new" </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"ANFS_DATA_JOBS_HOME"*"unset"* ]]
  run --separate-stderr "$ANFS" path update -y "jobs=$T/new" </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"'jobs' is 2 roots' word: data.jobs cache.jobs"* ]]
  run --separate-stderr "$ANFS" path update -y "nope=$T/new" </dev/null
  [ "$status" -eq 64 ]
  run --separate-stderr "$ANFS" path update -y "data.jobs=$D/jobs/inside" </dev/null
  [ "$status" -eq 64 ]
  run --separate-stderr "$ANFS" path update -y "data.jobs=relative" </dev/null
  [ "$status" -eq 64 ]
  # an empty directory is a place to move into; a word one base alone has is its root
  mkdir -p "$T/empty"
  run --separate-stderr "$ANFS" path update -y "data.jobs=$T/empty" </dev/null
  [ "$status" -eq 0 ]
  [ -d "$T/empty/j1/r" ]
  mkdir -p "$HOME/.cache/anfs/scratch/a"
  run --separate-stderr "$ANFS" path update -y "scratch=$T/s" </dev/null
  [ "$status" -eq 0 ]
  [ -d "$T/s/a" ] && [ "$(yq -r '.paths["cache.scratch"]' "$MY")" = "$T/s" ]
}

@test "a root with nothing there yet: only machine.yml changes" {
  run --separate-stderr "$ANFS" path update -y "cache.scratch=$T/s" </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$T/s" ]
  [ "$(yq -r '.paths["cache.scratch"]' "$MY")" = "$T/s" ]
  run "$ANFS" path show scratch x </dev/null
  [ "$output" = "$T/s/x" ]
}
