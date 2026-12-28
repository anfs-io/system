# Shared setup for wsm's tests.
#
# Every test runs the script straight out of the package, with HOME, every XDG_* directory and the
# anfs and wsm homes inside the per-test temp directory (the spaces' home, SPACES, is XDG's, so it
# is too), so nothing reaches the real home: redirecting HOME alone is not enough when
# XDG_STATE_HOME is set (agents/05b's incident). wsm_guard fails the test if STATE would still
# resolve under the real home.

load ../../core/tests/not  # not <command>: tests/not.bash

# The home this test was started with, before wsm_setup moves it
_WSM_REAL_HOME="${_WSM_REAL_HOME:-$HOME}"

# Fail unless anfs's and wsm's directories, as paths.sh resolves them in this environment, are
# inside the test's temp directory (and so not under the real home)
wsm_guard() {
  local tmp out d
  tmp=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  out=$(bash -c 'source "$ANFS_LIB/paths.sh"; anfs_tool_paths() { :; }
    printf "%s\n" "$ANFS_STATE_HOME" "$ANFS_CONFIG_HOME" "$ANFS_DATA_HOME" "$ANFS_CACHE_HOME" "$_ANFS_SOURCES_DIR" \
      "${ANFS_WSM_STATE_HOME:-$XDG_STATE_HOME/anfs/tools/wsm}" "$XDG_STATE_HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" \
      "${XDG_RUNTIME_DIR:-}" "${ANFS_ANFSD_STATE_HOME:-$XDG_STATE_HOME/anfs/tools/anfsd}"') || { echo "wsm_guard: paths.sh failed" >&2; return 1; }
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    if [[ ( "$d" != "$tmp"/* && "$d" != "$BATS_TEST_TMPDIR"/* ) || "$d" == "$_WSM_REAL_HOME"/* ]]; then
      echo "wsm_guard: $d is outside the test's temp directory: refusing to run" >&2
      return 1
    fi
  done <<< "$out"
}

wsm_setup() {
  WSM="$BATS_TEST_DIRNAME/../home/.local/bin/wsm"
  mkdir -p "$BATS_TEST_TMPDIR/home" "$BATS_TEST_TMPDIR/state"
  # BATS_TEST_TMPDIR sits under /var on macOS, which is a symlink to /private/var. wsm
  # canonicalizes the targets it stores, so HOME has to be canonical too or nothing compares equal.
  HOME=$(cd "$BATS_TEST_TMPDIR/home" && pwd -P)
  XDG_STATE_HOME=$(cd "$BATS_TEST_TMPDIR/state" && pwd -P)
  # The rest of XDG under the test HOME, so anfs's paths never reach the real ones
  XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_CACHE_HOME="$HOME/.cache"
  XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  ANFS_CONFIG_HOME="$XDG_CONFIG_HOME/anfs" ANFS_DATA_HOME="$XDG_DATA_HOME/anfs"
  ANFS_CACHE_HOME="$XDG_CACHE_HOME/anfs" ANFS_STATE_HOME="$XDG_STATE_HOME/anfs"
  ANFS_WSM_CONFIG_HOME="$XDG_CONFIG_HOME/anfs/tools/wsm" ANFS_WSM_DATA_HOME="$XDG_DATA_HOME/anfs/tools/wsm"
  ANFS_WSM_CACHE_HOME="$XDG_CACHE_HOME/anfs/tools/wsm" ANFS_WSM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/wsm"
  # anfsd's STATE (its inbox summary)
  ANFS_ANFSD_STATE_HOME="$XDG_STATE_HOME/anfs/tools/anfsd" ANFS_ANFSD_CONFIG_HOME="$XDG_CONFIG_HOME/anfs/tools/anfsd"
  unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
  # Nothing of the session running the tests: no run's spool, no run, no claimed actor or role,
  # no harness's variables (_ANFS_TEST_UNSET), no machine default for agent sessions (ANFS_WSM_ANFS)
  unset ANFS_EVENT_SPOOL_DIR ANFS_RUN ANFS_ACTOR ANFS_SPACE AI_AGENT _ANFS_TEST _ANFS_LEASE_NOW ANFS_WSM_ANFS $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
  # where the spaces are, as wsm finds them (anfs-384f5: paths.sh's anfs_space_dir): the
  # organisations' root, each one's spaces/ in it (the space <org>/<rest> at
  # $ORGS/<org>/spaces/<rest>; sp <id> says it). SPACES is the root wsm installs under
  export ORGS="$ANFS_DATA_HOME/organizations"
  export SPACES="$ORGS"
  export HOME XDG_STATE_HOME XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_RUNTIME_DIR
  export ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME
  export ANFS_WSM_CONFIG_HOME ANFS_WSM_DATA_HOME ANFS_WSM_CACHE_HOME ANFS_WSM_STATE_HOME ANFS_ANFSD_STATE_HOME ANFS_ANFSD_CONFIG_HOME
  export ANFS_LOG=off   # no log file from tests (lib/anfs/log.sh)
  export ANFS_EVENT_LOG=off   # no event log either (lib/anfs/events.sh); a test about events turns it on
  WSM_STATE="$XDG_STATE_HOME/anfs/tools/wsm"
  # anfs's libraries, where wsm looks for them
  mkdir -p "$HOME/.local/lib"
  export ANFS_LIB="$(cd "$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)" && pwd)"
  wsm_guard || return 1
  cd "$HOME" || return 1
}

wsm() { "$WSM" "$@"; }

# A bare repo under $BATS_TEST_TMPDIR/bare, cloneable over file://. Prints its path.
# Usage: mkbare <name> [extra-branch]
mkbare() {
  local name="$1" branch="${2:-}" work="$BATS_TEST_TMPDIR/src/$1"
  mkdir -p "$work" "$BATS_TEST_TMPDIR/bare"
  git -C "$work" init -q
  git -C "$work" config user.email t@t
  git -C "$work" config user.name tester
  echo "$name" > "$work/README"
  git -C "$work" add -A
  git -C "$work" commit -q -m "init $name"
  if [[ -n "$branch" ]]; then
    git -C "$work" checkout -q -b "$branch"
    echo "on $branch" > "$work/BRANCH"
    git -C "$work" add -A
    git -C "$work" commit -q -m "$branch"
    git -C "$work" checkout -q -
  fi
  git clone -q --bare "$work" "$BATS_TEST_TMPDIR/bare/$name.git"
  printf '%s\n' "$BATS_TEST_TMPDIR/bare/$name.git"
}

# An anfs source <id> (a local directory) listed in the test HOME's machine.yml and linked
# into the sources dir where anfs keeps it: <org> is an organisation's default source, at
# sources/<org>/anfs; <org>/<label> another of its sources, at sources/<org>/<label>. Its
# organisation is resolve: auto. Prints its path (srcs/<id>).
# Usage: mksource <id>
# Source <id>'s directory made a git repository, what is there committed (--commit's tests)
# Usage: src_git <id>
src_git() {
  local d="$BATS_TEST_TMPDIR/srcs/$1"
  git -C "$d" init -q -b main
  git -C "$d" config user.name tester && git -C "$d" config user.email t@t
  git -C "$d" add -A && git -C "$d" commit -q -m init
}

mksource() {
  local dir="$BATS_TEST_TMPDIR/srcs/$1" at="$HOME/.local/share/anfs/sources/$1"
  [[ "$1" == */* ]] || at+=/anfs
  mkdir -p "$dir/spaces" "$HOME/.config/anfs" "${at%/*}"
  ln -sfn "$dir" "$at"
  local f="$HOME/.config/anfs/machine.yml" o="${1%%/*}" l=anfs
  [[ "$1" != */* ]] || l="${1#*/}"
  [[ -s "$f" ]] || echo 'organizations: {}' > "$f"
  O="$o" L="$l" D="$dir" yq -i '.organizations[strenv(O)].resolve = "auto" | .organizations[strenv(O)].sources[strenv(L)].origin = strenv(D)' "$f"
  printf '%s\n' "$dir"
}

# Where anfs keeps source <id>'s checkout, into REPLY (sources.sh's gitsrc_subdir)
srcdir() {
  REPLY="$HOME/.local/share/anfs/sources/$1"
  [[ "$1" == */* ]] || REPLY+=/anfs
}

# The directory of space <id> (<org>[/<rest>]): $ORGS/<org>/spaces[/<rest>]
sp() { local o="${1%%/*}" r=""; [[ "$1" != */* ]] || r="/${1#*/}"; printf '%s\n' "$ORGS/$o/spaces$r"; }

# Write a space resource, <source>/spaces/<path>/space.yml (any depth; an empty path is the
# source's root space), from stdin. It gets a fresh id: line first (a {} body becomes the id
# alone), as wsm create writes one, unless the body has one or NOID=1.
# Usage: space_def <source> [path]  < body
space_def() {
  local d="$BATS_TEST_TMPDIR/srcs/$1/spaces${2:+/$2}" body id
  mkdir -p "$d"
  body=$(cat)
  if [[ "${NOID:-}" != 1 ]] && ! grep -q '^id:' <<< "$body"; then
    id=$(LC_ALL=C tr -dc 'a-z2-7' < /dev/urandom | head -c 10 || true)
    if [[ "$body" == "{}" ]]; then body="id: $id"; else body="id: $id"$'\n'"$body"; fi
  fi
  printf '%s\n' "$body" > "$d/space.yml"
}

# Any other file below a source's spaces/: <source> <path> [content]
space_file() {
  mkdir -p "$(dirname "$BATS_TEST_TMPDIR/srcs/$1/spaces/$2")"
  printf '%s\n' "${3:-$2}" > "$BATS_TEST_TMPDIR/srcs/$1/spaces/$2"
}

# The installed spaces, as wsm ls says (a dir, and in the source), one id per line
installed() { wsm ls --json 2>/dev/null | yq -p json -r '.[] | select(.dir != null and .status != "not in the source") | .space'; }

# The number of installed spaces
ninstalled() { installed | grep -c . || true; }

# A column of `wsm ls` for one space: ls_field <id> <key>
ls_field() { wsm ls --json 2>/dev/null | yq -p json -r ".[] | select(.space == \"$1\") | .$2"; }

# The kernel's packages' blocks of space.yml, declared installed as ppm would give them (their
# package.yml's meta.section, its schema from this checkout; lib/anfs/sections.sh), with no
# command of theirs linked: wsm validate checks each block against its package's schema. After
# load ../../core/tests/sections and sections_setup (its stub ppm and $SEC_META).
# Usage: kernel_blocks <package>...
kernel_blocks() {
  local p d
  mkdir -p "$SEC_TRACKER/anfs"
  for p in "$@"; do
    d=$(cd "$BATS_TEST_DIRNAME/../../$p" && pwd)
    kernel_declared "$p" "$d"
    echo 'files: []' > "$SEC_TRACKER/anfs/$p.yml"
  done
  rm -f "$ANFS_STATE_HOME/sections/declared"
}

# A kernel package's meta.section added to $SEC_META as `ppm list --meta section --json` gives it
# (value: the map, as JSON). Usage: kernel_declared <package> <its directory>
kernel_declared() {
  P="anfs/$1" D="$2" V="$(yq -o json -I=0 '.meta.section' "$2/package.yml")" yq -i -p json -o json -I=0 \
    '. += [{"package": strenv(P), "status": "installed", "value": strenv(V), "dir": strenv(D)}]' "$SEC_META"
}

# A space's id, as wsm show --json says it (null: none)
space_id() { wsm show "$1" --json | yq -p json -r .id; }
