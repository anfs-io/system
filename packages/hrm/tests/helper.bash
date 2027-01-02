# Shared setup for hrm's tests.
#
# Every test runs hrm and wsm straight out of this checkout, linked into a HOME in the per-test
# temp directory with every XDG_* directory inside it; anfs's libraries are this checkout's
# (../../distro/lib/anfs), else ANFS_TEST_LIB's. The organisation is the made-up one in
# fixtures/acme (nobody real), copied into the temp directory and registered as the source acme,
# so a test that writes changes the copy only. PATH: the temp HOME's tools, bash's, git's, yq's
# and the system's.

_HRM_REAL_HOME="${_HRM_REAL_HOME:-$HOME}"

hrm_setup() {
  PKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
  local lib="${ANFS_TEST_LIB:-$PKG/../../distro/lib/anfs}"
  [[ -f "$lib/bash.sh" && -f "$lib/table.sh" ]] || skip "anfs's libraries are not at $lib"
  lib=$(cd -P "$lib" && pwd -P)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  # checked before anything is set or written (vjrs9p6vf0): a setup stopped here leaves the caller's as they were
  [[ "$T/home" != "$_HRM_REAL_HOME" && "$T/home" != "$_HRM_REAL_HOME"/* ]] || { echo "HOME is not a temp dir" >&2; return 1; }
  mkdir -p "$T/home"
  HOME="$T/home"
  # nothing of the caller's: its settings, its directories, its colour, its containers' settings
  unset "${!ANFS_HRM_@}" "${!ANFS_@}" "${!ANFS_WSM_@}" "${!ANFS_PCM_@}" "${!ANFS_DSM_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR
  unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
  unset AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a harness's
  export HOME XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80 GIT_CONFIG_NOSYSTEM=1
  export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs/tools/hrm" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources"
  export ANFS_LIB="$(cd "$lib" && pwd)"
  ln -s "$PKG/home/.local/bin/hrm" "$HOME/.local/bin/hrm"
  ln -s "$PKG/home/.config/anfs/tools/hrm/hrm.env" "$HOME/.config/anfs/tools/hrm/hrm.env"
  ln -s "$PKG/../wsm/home/.local/bin/wsm" "$HOME/.local/bin/wsm"
  PATH="$HOME/.local/bin:$(dirname "$(command -v bash)"):$(dirname "$(command -v git)"):$(dirname "$(command -v yq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH
  HRM="$HOME/.local/bin/hrm"
  ACME=$(mksource acme)
  cp -R "$PKG/tests/fixtures/acme/." "$ACME/"
  cd "$HOME" || return 1
}

hrm() { "$HRM" "$@"; }

# An anfs organisation <org> (resolve: auto), its default source a directory under the temp dir,
# in the HOME's machine.yml (in the order made: the first is the highest priority, and the
# person's own)
# and linked where anfs checks it out (sources/<org>/anfs). Prints its path.
mksource() {
  local dir="$T/srcs/$1"
  mkdir -p "$dir" "$HOME/.local/share/anfs/sources/$1"
  ln -sfn "$dir" "$HOME/.local/share/anfs/sources/$1/anfs"
  { [[ -s "$HOME/.config/anfs/machine.yml" ]] || echo organizations: > "$HOME/.config/anfs/machine.yml"; printf '  %s: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$1" "$dir" >> "$HOME/.config/anfs/machine.yml"; }
  printf '%s\n' "$dir"
}

# A record: <source dir> <handle>, the YAML from stdin
person() { mkdir -p "$1/people/$2"; cat > "$1/people/$2/person.yml"; }

# A space.yml: <source dir> <path below spaces/, "" the root>, the YAML from stdin
space() { mkdir -p "$1/spaces${2:+/$2}"; cat > "$1/spaces${2:+/$2}/space.yml"; }

# The JSON value at <yq path> of $output
jq_() { yq -p json -r "$1" <<< "$output"; }
