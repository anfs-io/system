#!/usr/bin/env bats
# The paths register (lib/anfs/paths, read by roots.sh; anfs-61j5z): where every activity's files
# go. paths.sh, anfs_tool_paths and job.sh read it (job.sh under bash 3.2, before bash.sh), a
# machine's machine.yml paths: moves a root, the environment's ANFS_<BASE>_<WORD>_HOME wins over
# both; `anfs path list|show|update` through the real anfs in a temp HOME (every XDG directory in
# it). Nothing reaches the person's home, wsm, ppm or the network.
# Run: bats packages/core/tests/path.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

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
  unset ANFS_JSON COLUMNS ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME _ANFS_SOURCES_DIR
  unset $(compgen -v | grep -E '^ANFS_[A-Z]+_[A-Z]+_HOME$') ANFS_PCM_CONFIG_HOME ANFS_PCM_DATA_HOME ANFS_PCM_STATE_HOME ANFS_PCM_CACHE_HOME
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv _ANFS_MACHINE_DEFAULT= GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  D="$HOME/.local/share/anfs"
  MY="$HOME/.config/anfs/machine.yml"
}

# A snippet in a fresh bash that sourced paths.sh
in_paths() { run "$BASH" -c 'set -euo pipefail; source "$1/paths.sh"; eval "$2"' _ "$LIB" "$1"; }

@test "the register: every activity's base and template, a root a base and its first word" {
  in_paths 'anfs_paths_load; printf "%s\n" "${ANFS_PATH_ACTIVITIES[@]}"; anfs_roots | cut -f1 | paste -sd" " -'
  [ "$status" -eq 0 ]
  [ "${lines[*]:0:15}" = "tool source organization space job scratch vm machine container image iso updater socket credential feeds" ]
  [ "${lines[15]}" = "config.tools data.tools state.tools cache.tools lib.tools data.sources data.organizations cache.organizations cache.scratch cache.images cache.isos lib.updater runtime.sockets runtime.credentials cache.feeds.sqlite3" ]
}

@test "the runtime base: a resident server's socket under XDG_RUNTIME_DIR, else the state base's (macOS)" {
  in_paths 'anfs_path_reply socket "" name=dsmd.sock; echo "$REPLY $ANFS_PATH_ROOT"'
  [ "$status" -eq 0 ]
  [ "$output" = "$XDG_RUNTIME_DIR/anfs/sockets/dsmd.sock runtime.sockets" ]
  # no runtime directory (macOS): the state base's
  XDG_RUNTIME_DIR= in_paths 'anfs_path_reply socket runtime name=dsmd.sock; echo "$REPLY"'
  [ "$output" = "$HOME/.local/state/anfs/sockets/dsmd.sock" ]
  # the environment wins, as for every base; the root's own variable over it
  ANFS_RUNTIME_HOME="$T/rt" in_paths 'anfs_path_reply socket "" name=dsmd.sock; echo "$REPLY"'
  [ "$output" = "$T/rt/sockets/dsmd.sock" ]
  ANFS_RUNTIME_SOCKETS_HOME="$T/s" in_paths 'anfs_path_reply socket "" name=dsmd.sock; echo "$REPLY"'
  [ "$output" = "$T/s/dsmd.sock" ]
}

@test "paths.sh: the sources home, a space's and a job's directory, and a tool's four come from the register" {
  mkdir -p "$D/organizations/acme/jobs/navy"
  in_paths 'echo "$_ANFS_SOURCES_DIR"; anfs_space_dir acme/web; echo "$REPLY"; anfs_space_dir acme; echo "$REPLY"
    anfs_job_dir navy; echo "$REPLY"; anfs_job_org navy; echo "$REPLY"; anfs_job_dir nope || echo "none $REPLY"
    anfs_tool_paths pcm; echo "$ANFS_PCM_CONFIG_HOME $ANFS_PCM_DATA_HOME $ANFS_PCM_STATE_HOME $ANFS_PCM_CACHE_HOME"'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$D/sources" ]
  [ "${lines[1]}" = "$D/organizations/acme/spaces/web" ]
  [ "${lines[2]}" = "$D/organizations/acme/spaces" ]
  [ "${lines[3]}" = "$D/organizations/acme/jobs/navy" ]
  [ "${lines[4]}" = "acme" ]
  [ "${lines[5]}" = "none $D/organizations" ]
  [ "${lines[6]}" = "$HOME/.config/anfs/tools/pcm $D/tools/pcm $HOME/.local/state/anfs/tools/pcm $HOME/.cache/anfs/tools/pcm" ]
  # ANFS_<TOOL>_*_HOME stay as the environment's overrides
  ANFS_PCM_DATA_HOME="$T/elsewhere" in_paths 'anfs_tool_paths pcm; echo "$ANFS_PCM_DATA_HOME"'
  [ "$output" = "$T/elsewhere" ]
}

@test "anfs_space_path: a directory's space path, at or below an organisation's spaces/, through a link too" {
  mkdir -p "$D/organizations/acme/spaces/web/x" "$T/elsewhere"
  ln -s "$D/organizations/acme/spaces/web" "$T/elsewhere/w"
  run "$BASH" -c 'set -euo pipefail; source "$1/paths.sh"; for d in "$2/acme/spaces" "$2/acme/spaces/web/x" "$3/w" "$2/acme/jobs/j" "$2"; do
      if anfs_space_path "$d"; then echo "$REPLY"; else echo "-"; fi; done' _ "$LIB" "$D/organizations" "$T/elsewhere"
  [ "$status" -eq 0 ]
  [ "${lines[*]}" = "acme acme/web/x acme/web - -" ]
  mkdir -p "$D/organizations/b/spaces" "$D/organizations/c"
  in_paths 'anfs_spaces_dirs; anfs_orgs_dirs | cut -f1 | paste -sd" " -'
  [ "${lines[0]}" = "$(printf 'acme\t%s' "$D/organizations/acme/spaces")" ]
  [ "${lines[1]}" = "$(printf 'b\t%s' "$D/organizations/b/spaces")" ]
  [ "${lines[2]}" = "acme b c" ]
}

@test "precedence: the environment, then machine.yml's paths:, then the register; each says its layer" {
  printf 'organizations: {}\npaths:\n  data.organizations: ~/fast/orgs   # moved\n  data.tools: "%s/t d"\nupdates: {}\n' "$T" > "$MY"
  in_paths 'anfs_root data.organizations; echo "$REPLY $ANFS_ROOT_LAYER"; anfs_tool_paths pcm; echo "$ANFS_PCM_DATA_HOME"
    anfs_root data.sources; echo "$REPLY $ANFS_ROOT_LAYER"; anfs_space_dir a/b; echo "$REPLY"'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$HOME/fast/orgs machine" ]
  [ "${lines[1]}" = "$T/t d/pcm" ]
  [ "${lines[2]}" = "$D/sources register" ]
  [ "${lines[3]}" = "$HOME/fast/orgs/a/spaces/b" ]
  ANFS_DATA_ORGANIZATIONS_HOME="$T/env-orgs" in_paths 'anfs_root data.organizations; echo "$REPLY $ANFS_ROOT_LAYER"'
  [ "$output" = "$T/env-orgs environment" ]
  # a base set by the environment moves what the register puts under it, not machine.yml's roots
  ANFS_DATA_HOME="$T/d" in_paths 'anfs_root data.sources; echo "$REPLY"; anfs_root data.organizations; echo "$REPLY"'
  [ "${lines[0]}" = "$T/d/sources" ]
  [ "${lines[1]}" = "$HOME/fast/orgs" ]
}

@test "job.sh finds a job in its organisation under bash 3.2, before bash.sh, machine.yml's root too" {
  [ -x /bin/bash ] || skip "no /bin/bash"
  printf 'paths:\n  data.organizations: %s/o\n' "$T" > "$MY"
  mkdir -p "$T/o/acme/jobs/navy" && : > "$T/o/acme/jobs/navy/.job.yml"
  run /bin/bash -c '_ANFS_JOB_LOAD_ONLY=1; . "$1/job.sh"; anfs_job_dir navy; echo "$REPLY"; anfs_jobs_dirs' _ "$LIB"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$T/o/acme/jobs/navy" ]
  [ "${lines[1]}" = "$(printf 'acme\t%s' "$T/o/acme/jobs")" ]
  # the handover's lookup
  run /bin/bash -c '_ANFS_JOB_LOAD_ONLY=1; ANFS_JOB=navy; . "$1/job.sh"; anfs_job_find && echo "$REPLY"' _ "$LIB"
  [ "$output" = "$T/o/acme/jobs/navy" ]
  run /bin/bash -c '_ANFS_JOB_LOAD_ONLY=1; ANFS_JOB=nope; . "$1/job.sh"; anfs_job_find || echo "no $REPLY"' _ "$LIB"
  [ "$output" = "no $T/o" ]
}

@test "anfs_path_reply: a value not given ends the path; a job names its organisation; none fitting is refused" {
  mkdir -p "$D/organizations/acme/jobs/n"
  in_paths 'for a in "vm job=n name=deb" "vm job=n" "vm" "scratch job=n" "scratch name=x" "scratch" "source org=o label=l" "machine org=o name=m" "image org=anfs name=d arch=arm64" "space org=a path=b/c"; do
      set -- $a; anfs_path_reply $1 "" "${@:2}"; echo "${REPLY#"$HOME"/} ${ANFS_PATH_ROOT}"; done'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = ".local/share/anfs/organizations/acme/jobs/n/machines/deb data.organizations" ]
  [ "${lines[1]}" = ".local/share/anfs/organizations/acme/jobs/n/machines data.organizations" ]
  [ "${lines[2]}" = ".local/share/anfs/organizations data.organizations" ]
  [ "${lines[3]}" = ".cache/anfs/organizations/acme/jobs/n/scratch cache.organizations" ]
  [ "${lines[4]}" = ".cache/anfs/scratch/x cache.scratch" ]
  [ "${lines[5]}" = ".cache/anfs/scratch cache.scratch" ]
  [ "${lines[6]}" = ".local/share/anfs/sources/o/l data.sources" ]
  [ "${lines[7]}" = ".local/share/anfs/organizations/o/machines/m data.organizations" ]
  [ "${lines[8]}" = ".cache/anfs/images/anfs/d/arm64 cache.images" ]
  [ "${lines[9]}" = ".local/share/anfs/organizations/a/spaces/b/c data.organizations" ]
  in_paths 'anfs_path_reply vm "" org=o name=x || echo "$? $ANFS_PATH_ERROR"; anfs_path_reply scratch "" job=j name=x || echo "$?"
    anfs_path_reply job "" "org=o" "job=../x" || echo "$?"; anfs_path_reply source state || echo "$? $ANFS_PATH_ERROR"; anfs_path_reply nope "" || echo "$?"
    anfs_path_reply vm "" job=gone name=x || echo "$? $ANFS_PATH_ERROR"'
  [ "${lines[0]}" = "3 vm's name needs job first (organizations/<org>/jobs/<job>/machines/<name>)" ]
  [ "${lines[1]}" = "3" ]
  [ "${lines[2]}" = "3" ]
  [ "${lines[3]}" = "2 source is in data, not state" ]
  [ "${lines[4]}" = "1" ]
  [ "${lines[5]}" = "3 no job 'gone' in any organisation (agm job list)" ]
}

@test "anfs path list: each activity's row, its root, layer and path" {
  printf 'paths:\n  cache.scratch: %s/s\n' "$T" > "$MY"
  run --separate-stderr "$ANFS" path list </dev/null
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 21 ]
  [ "${lines[0]}" = "$(printf 'tool\tconfig\tANFS_CONFIG_TOOLS_HOME\tregister\t~/.config/anfs/tools/<tool>')" ]
  [[ "$output" == *"$(printf 'vm\tdata\tANFS_DATA_ORGANIZATIONS_HOME\tregister\t~/.local/share/anfs/organizations/<org>/jobs/<job>/machines/<name>')"* ]]
  [[ "$output" == *"$(printf 'scratch\tcache\tANFS_CACHE_SCRATCH_HOME\tmachine\t%s/s/<name>' "$T")"* ]]
  [[ "$output" == *"$(printf 'image\tcache\tANFS_CACHE_IMAGES_HOME\tregister\t~/.cache/anfs/images/<org>/<name>/<arch>')"* ]]
  _ANFS_TABLE= run "$ANFS" path ls --json </dev/null
  [ "$(jq -r '.[] | select(.root == "data.organizations" and .activity == "job") | [.dir, .env, .template] | join(" ")' <<< "$output")" = \
    "$D/organizations ANFS_DATA_ORGANIZATIONS_HOME organizations/<org>/jobs/<job>" ]
  # the runtime base: a socket's root, XDG_RUNTIME_DIR's
  [ "$(jq -r '.[] | select(.activity == "socket") | [.base, .dir, .env] | join(" ")' <<< "$output")" = \
    "runtime $XDG_RUNTIME_DIR/anfs/sockets ANFS_RUNTIME_SOCKETS_HOME" ]
}

@test "anfs path show: the directory; -p makes it; --json its root and layer; usage errors are 64" {
  mkdir -p "$D/organizations/acme/jobs/navy"
  run --separate-stderr "$ANFS" path show vm --job navy deb </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "$D/organizations/acme/jobs/navy/machines/deb" ]
  run "$ANFS" path show tool pcm --data </dev/null
  [ "$output" = "$D/tools/pcm" ]
  run "$ANFS" path show tool --tool pcm --cache </dev/null
  [ "$output" = "$HOME/.cache/anfs/tools/pcm" ]
  run "$ANFS" path show source anfs/kernel </dev/null
  [ "$output" = "$D/sources/anfs/kernel" ]
  run "$ANFS" path show space acme/web/x </dev/null
  [ "$output" = "$D/organizations/acme/spaces/web/x" ]
  run "$ANFS" path show space acme </dev/null
  [ "$output" = "$D/organizations/acme/spaces" ]
  run "$ANFS" path show job navy </dev/null
  [ "$output" = "$D/organizations/acme/jobs/navy" ]
  run "$ANFS" path show machine --org acme vm-mac/mac </dev/null
  [ "$output" = "$D/organizations/acme/machines/vm-mac/mac" ]
  run "$ANFS" path show image anfs/debian-13/arm64 </dev/null
  [ "$output" = "$HOME/.cache/anfs/images/anfs/debian-13/arm64" ]
  run "$ANFS" path show organization </dev/null
  [ "$output" = "$D/organizations" ]
  [ ! -e "$HOME/.cache/anfs/organizations/acme/jobs/navy/scratch" ]
  run "$ANFS" path show scratch --job navy -p --json </dev/null
  [ "$status" -eq 0 ]
  [ -d "$HOME/.cache/anfs/organizations/acme/jobs/navy/scratch" ]
  [ "$(jq -r '[.activity, .root, .base, .layer, .template, .env, .exists] | join(" ")' <<< "$output")" = \
    "scratch cache.organizations cache register organizations/<org>/jobs/<job>/scratch ANFS_CACHE_ORGANIZATIONS_HOME true" ]
  run --separate-stderr "$ANFS" path show scratch --job gone </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"no job 'gone' in any organisation"* ]]
  run --separate-stderr "$ANFS" path show nope </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"no activity 'nope' in the paths register (tool source organization space job scratch vm machine container image iso updater socket credential feeds)"* ]]
  run --separate-stderr "$ANFS" path show scratch x --job navy </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"no template of scratch takes"* ]]
  run --separate-stderr "$ANFS" path show tool pcm --data --cache </dev/null
  [ "$status" -eq 64 ]
}

@test "anfs path: the methods' grants (show a read, -p a write; update a write), help and completion" {
  [ "$("$ANFS" __grant path show tool </dev/null | tr '\0' '\n' | head -1)" = read ]
  [ "$("$ANFS" __grant path show tool -p </dev/null | tr '\0' '\n' | head -1)" = write ]
  [ "$("$ANFS" __grant path update data.organizations=/x </dev/null | tr '\0' '\n' | head -1)" = write ]
  run "$ANFS" __complete path show "" </dev/null
  [[ "$output" == *tool*vm*image* ]]
  run "$ANFS" __complete path update "" </dev/null
  [[ "$output" == *"data.organizations="* && "$output" == *"cache.scratch="* ]]
  run "$ANFS" path update -h </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"<root>=<dir>"* ]]
}

# A source's clone with a job's worktree, and a link into the job (as a tool's would be)
job_tree() {
  git init -q "$D/sources/o/r"
  git -C "$D/sources/o/r" commit -q --allow-empty -m init
  mkdir -p "$D/organizations/o/jobs/j1"
  git -C "$D/sources/o/r" worktree add -q -b j1 "$D/organizations/o/jobs/j1/r"
  : > "$D/organizations/o/jobs/j1/.job.yml"
  ln -s ../share/anfs/organizations/o/jobs/j1/r "$HOME/.local/bin/jl"
}

@test "anfs path update: -n changes nothing; then the content moves, machine.yml says so, links and worktrees follow" {
  job_tree
  run --separate-stderr "$ANFS" path update -n "data.organizations=$T/fast/orgs" </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"move"*"$T/fast/orgs"* && "$output" == *"paths: data.organizations: $T/fast/orgs"* ]]
  [ -d "$D/organizations/o/jobs/j1/r" ] && [ ! -e "$T/fast" ] && [ ! -e "$MY" ]
  run --separate-stderr "$ANFS" path update -y "data.organizations=$T/fast/orgs" </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$D/organizations" ] && [ -d "$T/fast/orgs/o/jobs/j1/r" ]
  [ "$(yq -r '.paths["data.organizations"]' "$MY")" = "$T/fast/orgs" ]
  [ "$(cd -P "$HOME/.local/bin/jl" && pwd -P)" = "$(cd -P "$T/fast/orgs/o/jobs/j1/r" && pwd -P)" ]
  [ "$(git -C "$T/fast/orgs/o/jobs/j1/r" rev-parse --abbrev-ref HEAD)" = j1 ]
  [[ "$(git -C "$D/sources/o/r" worktree list)" == *"$T/fast/orgs/o/jobs/j1/r"* ]]
  run "$ANFS" path show job j1 </dev/null
  [ "$output" = "$T/fast/orgs/o/jobs/j1" ]
  # back to the register's place: <root>= ; machine.yml's line goes, the parent it was in stays
  run --separate-stderr "$ANFS" path update -y "data.organizations=" </dev/null
  [ "$status" -eq 0 ]
  [ -d "$D/organizations/o/jobs/j1/r" ] && [ ! -e "$T/fast/orgs" ] && [ -d "$T/fast" ]
  [ "$(yq -r '.paths["data.organizations"] // "none"' "$MY")" = none ]
  [[ "$(git -C "$D/sources/o/r" worktree list)" == *"$D/organizations/o/jobs/j1/r"* ]]
}

@test "anfs path update refuses: a target not empty (73), the environment's root, two roots' word, no root (64)" {
  job_tree
  mkdir -p "$T/full" && : > "$T/full/x"
  run --separate-stderr "$ANFS" path update -y "data.organizations=$T/full" </dev/null
  [ "$status" -eq 73 ]
  [[ "$stderr" == *"is not empty"* ]]
  [ -d "$D/organizations/o/jobs/j1/r" ] && [ ! -e "$MY" ]
  run --separate-stderr env ANFS_DATA_ORGANIZATIONS_HOME="$D/organizations" "$ANFS" path update -y "data.organizations=$T/new" </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"ANFS_DATA_ORGANIZATIONS_HOME"*"unset"* ]]
  run --separate-stderr "$ANFS" path update -y "organizations=$T/new" </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"'organizations' is 2 roots' word: data.organizations cache.organizations"* ]]
  run --separate-stderr "$ANFS" path update -y "nope=$T/new" </dev/null
  [ "$status" -eq 64 ]
  # the updater's place never moves (migrate.sh's ANFS_MIGRATE_NEVER: its units name it)
  run --separate-stderr "$ANFS" path update -y "lib.updater=$T/new" </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"lib.updater never moves"* ]] && [ ! -e "$T/new" ]
  run --separate-stderr "$ANFS" path update -y "data.organizations=$D/organizations/inside" </dev/null
  [ "$status" -eq 64 ]
  run --separate-stderr "$ANFS" path update -y "data.organizations=relative" </dev/null
  [ "$status" -eq 64 ]
  # an empty directory is a place to move into; a word one base alone has is its root
  mkdir -p "$T/empty"
  run --separate-stderr "$ANFS" path update -y "data.organizations=$T/empty" </dev/null
  [ "$status" -eq 0 ]
  [ -d "$T/empty/o/jobs/j1/r" ]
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
