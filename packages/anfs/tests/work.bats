#!/usr/bin/env bats
# lib/anfs/work.sh and paths.sh's library directories: ANFS_WORK=<job> runs the job's copy of an
# installed tool, with the job's libraries, against the live install. The install here is a temp
# HOME laid out as a developer's (anfs setup --dev): ~/.local/bin/anfs a link to the source core's
# distro/bin/anfs, whose distro/lib/anfs is the code under test (found beside the anfs on PATH);
# tools linked into the sources, lib/pcm one link, lib/ppm.d a link per contributing package) and
# a job ~/work/j with a copy of core only.
# Run: bats packages/anfs/tests/work.bats

unset ANFS_WORK ANFS_WORK_SAID ANFS_WORK_HOME
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd -P)"
  NEW="$BASH"
  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME ANFS_BASH_CANDIDATES
  SRC="$HOME/.local/share/anfs/sources"
  JOB="$HOME/work/j"

  # core: lib/anfs (the code under test), two tools, lib/pcm, lib/ppm; ppm's extensions from
  # anfs-dev/dev and stack/ruby
  mkdir -p "$SRC/core/packages/anfs/home/.local/lib" "$SRC/core/packages/pcm/home/.local/lib/pcm" \
    "$SRC/core/distro/lib/ppm" "$SRC/anfs-dev/packages/dev/home/.local/lib/ppm.d/dev" \
    "$SRC/stack/packages/ruby/home/.local/lib/ppm.d/ruby"
  ln -s "$LIB" "$SRC/core/distro/lib/anfs"
  mkdir -p "$SRC/core/distro/bin"
  printf '#!/bin/sh\n' > "$SRC/core/distro/bin/anfs"
  chmod +x "$SRC/core/distro/bin/anfs"
  tool "$SRC/core/packages/pcm/home/.local/bin/pcm"
  tool "$SRC/core/packages/psm/home/.local/bin/psm"
  tool "$SRC/stack/packages/ventoy/home/.local/bin/ventoy"
  echo installed > "$SRC/core/packages/pcm/home/.local/lib/pcm/x.sh"
  echo installed > "$SRC/core/distro/lib/ppm/core.sh"
  echo installed > "$SRC/core/distro/lib/ppm/sources.sh"
  echo installed > "$SRC/anfs-dev/packages/dev/home/.local/lib/ppm.d/dev/container.sh"
  echo installed > "$SRC/stack/packages/ruby/home/.local/lib/ppm.d/ruby/ruby.sh"

  # linked as ppm links them: relative, from ~/.local/bin and ~/.local/lib
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib/ppm.d"
  for t in core/pcm/pcm core/psm/psm stack/ventoy/ventoy; do
    ln -s "../../.local/share/anfs/sources/${t%%/*}/packages/$(cut -d/ -f2 <<< "$t")/home/.local/bin/${t##*/}" "$HOME/.local/bin/${t##*/}"
  done
  ln -s ../../.local/share/anfs/sources/core/distro/bin/anfs "$HOME/.local/bin/anfs"
  export PATH="$HOME/.local/bin:$PATH"
  ln -s ../../.local/share/anfs/sources/core/packages/pcm/home/.local/lib/pcm "$HOME/.local/lib/pcm"
  ln -s ../../share/anfs/sources/anfs-dev/packages/dev/home/.local/lib/ppm.d/dev "$HOME/.local/lib/ppm.d/dev"
  ln -s ../../share/anfs/sources/stack/packages/ruby/home/.local/lib/ppm.d/ruby "$HOME/.local/lib/ppm.d/ruby"

  # the job: a copy of core (lib/anfs a real copy of the code under test), no stack, no anfs-dev
  mkdir -p "$JOB"
  echo 'branch: j' > "$JOB/.job.yml"
  cp -R "$SRC/core" "$JOB/core"
  rm "$JOB/core/distro/lib/anfs"
  cp -R "$LIB" "$JOB/core/distro/lib/anfs"
  echo job > "$JOB/core/packages/pcm/home/.local/lib/pcm/x.sh"
}

# tool <path>: a fake tool with the preamble; prints its own path, its arguments and lib/anfs,
# then runs the installed tool $NEXT
tool() {
  mkdir -p "${1%/*}"
  cat > "$1" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
# lib/anfs: ANFS_LIB when set, else the installed anfs's: <prefix>/lib/anfs beside the anfs on PATH,
# <prefix>/bin/anfs, its links followed until one has it (core AGENTS.md, "Where the library is")
_anfs_lib=${ANFS_LIB:-}
if [ -z "$_anfs_lib" ] && _anfs_lib=$(command -v anfs); then
  while [ ! -d "${_anfs_lib%/*/*}/lib/anfs" ] && [ -L "$_anfs_lib" ]; do
    _anfs_l=$(readlink "$_anfs_lib"); case $_anfs_l in /*) _anfs_lib=$_anfs_l ;; *) _anfs_lib=${_anfs_lib%/*}/$_anfs_l ;; esac
  done
  _anfs_lib=${_anfs_lib%/*/*}/lib/anfs
fi
# A job's copy of this tool runs instead when ANFS_WORK names one (lib/anfs/work.sh)
[ -z "${ANFS_WORK:-}" ] || [ ! -f "$_anfs_lib/work.sh" ] || . "$_anfs_lib/work.sh"
source "$_anfs_lib/bash.sh"
source "$_anfs_lib/paths.sh"
printf 'ran %s' "$0"; [ $# -eq 0 ] || printf ' <%s>' "$@"; printf ' lib=%s\n' "$ANFS_LIB_DIR"
[ -z "${NEXT:-}" ] || NEXT= "$HOME/.local/bin/$NEXT"
SH
  chmod +x "$1"
}

said() { grep -c '^anfs: running job j$' <<< "$output" || true; }

@test "ANFS_WORK unset: the installed copy runs, nothing said" {
  run "$HOME/.local/bin/pcm" a
  [ "$status" -eq 0 ]
  [ "$output" = "ran $HOME/.local/bin/pcm <a> lib=$SRC/core/distro/lib/anfs" ]
}

@test "ANFS_WORK=j: the job's copy runs with its arguments intact and the job's lib/anfs; said once" {
  ANFS_WORK=j run "$HOME/.local/bin/pcm" "two words" "" -x
  [ "$status" -eq 0 ]
  [ "$(said)" -eq 1 ]
  [ "${lines[0]}" = "anfs: running job j" ]
  [ "${lines[1]}" = "ran $JOB/core/packages/pcm/home/.local/bin/pcm <two words> <> <-x> lib=$JOB/core/distro/lib/anfs" ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "a tool whose source the job lacks runs as installed, with the job's lib/anfs; said once" {
  ANFS_WORK=j run "$HOME/.local/bin/ventoy"
  [ "$status" -eq 0 ]
  [ "$(said)" -eq 1 ]
  [ "${lines[1]}" = "ran $HOME/.local/bin/ventoy lib=$JOB/core/distro/lib/anfs" ]
}

@test "the job without core: lib/anfs is the installed one" {
  rm -rf "$JOB/core"
  mkdir -p "$JOB/stack"
  cp -R "$SRC/stack/packages" "$JOB/stack/packages"
  ANFS_WORK=j run "$HOME/.local/bin/ventoy"
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "ran $JOB/stack/packages/ventoy/home/.local/bin/ventoy lib=$SRC/core/distro/lib/anfs" ]
}

@test "the job's copy run by path does not hand over (no loop), and says nothing" {
  ANFS_WORK=j run "$JOB/core/packages/pcm/home/.local/bin/pcm" a
  [ "$status" -eq 0 ]
  [ "$(said)" -eq 0 ]
  [ "$output" = "ran $JOB/core/packages/pcm/home/.local/bin/pcm <a> lib=$JOB/core/distro/lib/anfs" ]
  # a checkout run by path does not either
  ANFS_WORK=j run "$SRC/core/packages/pcm/home/.local/bin/pcm"
  [[ "$output" == "ran $SRC/core/packages/pcm/home/.local/bin/pcm "* ]]
}

@test "a job that does not exist, or a name that is a path: 64, and nothing runs" {
  ANFS_WORK=nosuch run "$HOME/.local/bin/pcm"
  [ "$status" -eq 64 ]
  [ "$output" = "anfs: no job nosuch in ~/work (anfs work list)" ]
  ANFS_WORK=../x run "$HOME/.local/bin/pcm"
  [ "$status" -eq 64 ]
  [ "$output" = "anfs: no job ../x in ~/work (anfs work list)" ]
  ANFS_WORK=.hidden run "$HOME/.local/bin/pcm"
  [ "$status" -eq 64 ]
  # ANFS_WORK_HOME moves the jobs (a leading ~/ is $HOME)
  mv "$HOME/work" "$HOME/jobs"
  local tilde='~'
  ANFS_WORK=j ANFS_WORK_HOME="$tilde/jobs" run "$HOME/.local/bin/pcm"
  [ "$status" -eq 0 ]
  [[ "${lines[1]}" == "ran $HOME/jobs/j/core/packages/pcm/home/.local/bin/pcm "* ]]
}

@test "nested: the job's tool runs another installed one, which hands over too, unsaid" {
  ANFS_WORK=j NEXT=psm run "$HOME/.local/bin/pcm"
  [ "$status" -eq 0 ]
  [ "$(said)" -eq 1 ]
  [[ "${lines[1]}" == "ran $JOB/core/packages/pcm/"* ]]
  [[ "${lines[2]}" == "ran $JOB/core/packages/psm/"* ]]
  [ "${#lines[@]}" -eq 3 ]
  # a new run from the shell says it again; one for another job too
  ANFS_WORK=j ANFS_WORK_SAID=j run "$HOME/.local/bin/pcm"
  [ "$(said)" -eq 0 ]
  ANFS_WORK=j ANFS_WORK_SAID=other run "$HOME/.local/bin/pcm"
  [ "$(said)" -eq 1 ]
}

@test "the installed tool reached through a canonical HOME hands over too" {
  mkdir -p "$BATS_TEST_TMPDIR/alias"
  ln -s "$HOME" "$BATS_TEST_TMPDIR/alias/home"
  HOME="$BATS_TEST_TMPDIR/alias/home" ANFS_WORK=j run "$HOME/.local/bin/pcm"
  [ "$status" -eq 0 ]
  [[ "${lines[1]}" == "ran $BATS_TEST_TMPDIR/alias/home/work/j/core/packages/pcm/"* ]]
}

# paths.sh under ANFS_WORK, sourced as a tool does (by its installed path)
in_paths() {
  run "$NEW" -c 'set -euo pipefail; source "$2/paths.sh"; eval "$1"' _ "$1" "$SRC/core/distro/lib/anfs"
}

@test "paths.sh: ANFS_LIB_DIR and anfs_lib_dir are the job's under ANFS_WORK, the installed ones without" {
  in_paths 'echo "$ANFS_LIB_DIR"; anfs_lib_dir pcm; anfs_lib_dir tsm'
  [ "${lines[0]}" = "$SRC/core/distro/lib/anfs" ]
  [ "${lines[1]}" = "$HOME/.local/lib/pcm" ]
  [ "${lines[2]}" = "$HOME/.local/lib/tsm" ]
  ANFS_WORK=j in_paths 'echo "$ANFS_LIB_DIR"; anfs_lib_dir pcm; anfs_lib_dir tsm; echo "$ANFS_LIB_ROOT"'
  [ "${lines[0]}" = "$JOB/core/distro/lib/anfs" ]
  [ "${lines[1]}" = "$JOB/core/packages/pcm/home/.local/lib/pcm" ]
  [ "${lines[2]}" = "$HOME/.local/lib/tsm" ]
  [ "${lines[3]}" = "$HOME/.local/lib" ]
  # a job without core: the installed ones
  mv "$JOB/core" "$JOB/other"
  ANFS_WORK=j in_paths 'echo "$ANFS_LIB_DIR"; anfs_lib_dir pcm'
  [ "${lines[0]}" = "$SRC/core/distro/lib/anfs" ]
  [ "${lines[1]}" = "$HOME/.local/lib/pcm" ]
}

@test "paths.sh: the job's paths.sh is the one that ran (its own variables)" {
  echo 'ANFS_FROM_JOB=yes' >> "$JOB/core/distro/lib/anfs/paths.sh"
  ANFS_WORK=j in_paths 'echo "${ANFS_FROM_JOB:-no}"'
  [ "$output" = yes ]
  in_paths 'echo "${ANFS_FROM_JOB:-no}"'
  [ "$output" = no ]
}

@test "anfs_lib_ext ppm: each contributor's directory in lib/ppm.d, the job's copy where the job has its source" {
  in_paths 'anfs_lib_ext ppm'
  [ "$output" = "$HOME/.local/lib/ppm.d/dev
$HOME/.local/lib/ppm.d/ruby" ]
  # the job has core and anfs-dev, not stack
  cp -R "$SRC/anfs-dev" "$JOB/anfs-dev"
  ANFS_WORK=j in_paths 'anfs_lib_ext ppm'
  [ "$output" = "$JOB/anfs-dev/packages/dev/home/.local/lib/ppm.d/dev
$HOME/.local/lib/ppm.d/ruby" ]
  # no extensions: nothing
  rm -r "$HOME/.local/lib/ppm.d"
  in_paths 'anfs_lib_ext ppm'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "work.sh and the preamble run under the older bash and hand over before bash.sh" {
  [[ -x /bin/bash ]] || skip "no /bin/bash"
  /bin/bash -c '[ "${BASH_VERSINFO[0]}" -lt 5 ]' || skip "/bin/bash meets the floor"
  # bash.sh would stop this run (no newer bash to re-exec under) if it came first; the job's
  # copy starts under the bash on PATH
  ANFS_BASH_CANDIDATES=/nonexistent PATH="$HOME/.local/bin:${NEW%/*}:/usr/bin:/bin" ANFS_WORK=j run /bin/bash "$HOME/.local/bin/pcm" a
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "anfs: running job j" ]
  [[ "${lines[1]}" == "ran $JOB/core/packages/pcm/home/.local/bin/pcm <a> "* ]]
  ANFS_BASH_CANDIDATES=/nonexistent ANFS_WORK=nosuch run /bin/bash "$HOME/.local/bin/pcm"
  [ "$status" -eq 64 ]
}

# --- every entry script ---------------------------------------------------------------------------

# The preamble: the library's lookup (ANFS_LIB, else beside the anfs on PATH: the block above, in
# fake_tool), then the hand-over, right after the script's first `set -euo pipefail`
WORKLINE='[ -z "${ANFS_WORK:-}" ] || [ ! -f "$_anfs_lib/work.sh" ] || . "$_anfs_lib/work.sh"'
has_preamble() {
  local after
  after=$(grep -n -m1 '^set -euo pipefail$' "$1" | cut -d: -f1)
  [[ -n "$after" ]] || { echo "$1: no set -euo pipefail"; return 1; }
  [[ "$(sed -n "$((after + 1))p" "$1")" == "# lib/anfs: ANFS_LIB when set, else "* &&
     "$(sed -n "$((after + 3))p" "$1")" == '_anfs_lib=${ANFS_LIB:-}' &&
     "$(sed -n "$((after + 10))p" "$1")" == "# A job's copy of this tool runs instead when ANFS_WORK names one (lib/anfs/work.sh)" &&
     "$(sed -n "$((after + 11))p" "$1")" == "$WORKLINE" ]] || { echo "$1: no preamble after set -euo pipefail"; return 1; }
}

@test "ANFS_LIB names the library a tool runs on, as RUBYLIB does; unset, the one beside the anfs on PATH" {
  local repo copy
  repo="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  copy="$BATS_TEST_TMPDIR/elsewhere/lib/anfs"
  mkdir -p "${copy%/*}"
  cp -R "$LIB" "$copy"
  echo 'ANFS_FROM_COPY=yes' >> "$copy/paths.sh"
  tool "$BATS_TEST_TMPDIR/t"
  echo 'echo "$ANFS_LIB_DIR ${ANFS_FROM_COPY:-no}"' >> "$BATS_TEST_TMPDIR/t"
  run "$BATS_TEST_TMPDIR/t"
  [ "${lines[1]}" = "$SRC/core/distro/lib/anfs no" ]
  # Homebrew's layout: <prefix>/bin/anfs a link into the Cellar, <prefix>/lib/anfs beside it
  mkdir -p "$BATS_TEST_TMPDIR/brew/bin" "$BATS_TEST_TMPDIR/brew/Cellar/anfs/1/bin" "$BATS_TEST_TMPDIR/brew/lib"
  printf '#!/bin/sh\n' > "$BATS_TEST_TMPDIR/brew/Cellar/anfs/1/bin/anfs"
  chmod +x "$BATS_TEST_TMPDIR/brew/Cellar/anfs/1/bin/anfs"
  ln -s ../Cellar/anfs/1/bin/anfs "$BATS_TEST_TMPDIR/brew/bin/anfs"
  ln -s "$copy" "$BATS_TEST_TMPDIR/brew/lib/anfs"
  PATH="$BATS_TEST_TMPDIR/brew/bin:$PATH" run "$BATS_TEST_TMPDIR/t"
  [ "${lines[1]}" = "$BATS_TEST_TMPDIR/brew/lib/anfs yes" ]
  # no anfs on PATH and no ANFS_LIB: the tool says so
  rm "$HOME/.local/bin/anfs"
  # (and none further along the PATH: an anfs installed on this machine would be found)
  local d noanfs=""
  while IFS= read -r -d: d; do [ -x "$d/anfs" ] || noanfs="$noanfs$d:"; done <<< "$PATH:"
  PATH="${noanfs%:}" run "$BATS_TEST_TMPDIR/t"
  [ "$status" -ne 0 ]
  ANFS_LIB="$copy" run "$BATS_TEST_TMPDIR/t"
  [ "${lines[1]}" = "$copy yes" ]
  # a real one: anfs itself
  ANFS_LIB="$copy" run "$repo/distro/bin/anfs" --version
  [ "$status" -eq 0 ]
}

@test "every core entry script has the preamble, and finds lib/anfs only one way, only to start" {
  local repo f line n=0
  repo="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  for f in "$repo"/packages/{anfs,pcm,pmm,psm,wsm}/home/.local/bin/* "$repo"/packages/*/home/.local/bin/anfs-*; do
    [[ -f "$f" ]] || continue
    n=$((n + 1))
    has_preamble "$f"
    ! grep -nE '^[[:space:]]*(export[[:space:]]+|local[[:space:]]+)?ANFS_LIB=' "$f" || { echo "$f assigns ANFS_LIB"; return 1; }
    # the lookup's own line is the one ANFS_LIB is read in; no ~/.local/lib/anfs anywhere
    [[ "$(grep -c 'ANFS_LIB:-' "$f")" == 1 ]] || { echo "$f: ANFS_LIB read outside the lookup"; return 1; }
    ! grep -n '\.local/lib/anfs[^.]' "$f" | grep -v '^[0-9]*:[[:space:]]*#' || { echo "$f names ~/.local/lib/anfs"; return 1; }
  done
  # the installed anfs's own commands take their own library (ANFS_LIB when set)
  for f in "$repo"/distro/bin/*; do
    n=$((n + 1))
    grep -q '^  case $0 in /\*) _anfs_lib=$0' "$f" || { echo "$f: no lookup from its own path"; return 1; }
  done
  (( n >= 6 ))
}

@test "stack's, anfs-dev's and user's pjm entry scripts have the preamble (each repo beside core, when there)" {
  local root f n=0
  root="$(cd "$BATS_TEST_DIRNAME/../../../.." && pwd)"
  for f in stack/packages/{op/home/.local/bin/opm,remotefs/home/.local/bin/remotefs,ssh/home/.local/bin/ssh-key} \
           stack/packages/{pikvm/home/.local/bin/pikvm,ventoy/home/.local/bin/ventoy} \
           core/packages/tsm/home/.local/bin/tsm \
           stack/packages/{obsidian/home/.local/bin/ovm,ruby/home/.local/bin/gem-local,git/home/.local/bin/git-account} \
           stack/packages/{rpi-imager/home/.local/bin/rpi-imager,firstmate/home/.local/bin/firstmate} \
           user/packages/pjm/home/.local/bin/pjm; do
    [[ -f "$root/$f" ]] || continue
    n=$((n + 1))
    has_preamble "$root/$f"
  done
  (( n > 0 )) || skip "no stack, anfs-dev or user beside core"
}
