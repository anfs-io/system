# Shared setup for quire's tests.
#
# Every test runs quire linked into a HOME in the per-test temp directory, as ppm links it
# (~/.local/bin/quire, ~/.local/share/anfs/tools/quire: its document types' files, one link), with
# every XDG_* directory inside it. anfs's libraries are this checkout's (../../distro/lib/anfs),
# else ANFS_TEST_LIB's. PATH is bash's, yq's, jq's and the system's: quire calls no other tool.

_QUIRE_REAL_HOME="${_QUIRE_REAL_HOME:-$HOME}"

quire_setup() {
  PKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
  local lib="${ANFS_TEST_LIB:-$PKG/../../distro/lib/anfs}"
  [[ -f "$lib/bash.sh" && -f "$lib/table.sh" ]] || skip "anfs's libraries are not at $lib"
  lib=$(cd -P "$lib" && pwd -P)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  # checked before anything is set or written (vjrs9p6vf0): a setup stopped here leaves the caller's as they were
  [[ "$T/home" != "$_QUIRE_REAL_HOME" && "$T/home" != "$_QUIRE_REAL_HOME"/* ]] || { echo "HOME is not a temp dir" >&2; return 1; }
  mkdir -p "$T/home"
  HOME="$T/home"
  # nothing of the caller's: its settings, its directories, its colour, a run's, a harness's
  unset "${!ANFS_QUIRE_@}" "${!ANFS_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR
  unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
  unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's
  export HOME XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/share/anfs/tools" "$HOME/.config/anfs/tools/quire"
  export ANFS_LIB="$lib"
  ln -s "$PKG/home/.local/bin/quire" "$HOME/.local/bin/quire"
  ln -s "$PKG/home/.local/share/anfs/tools/quire" "$HOME/.local/share/anfs/tools/quire"
  ln -s "$PKG/home/.config/anfs/tools/quire/quire.env" "$HOME/.config/anfs/tools/quire/quire.env"
  PATH="$HOME/.local/bin:$(dirname "$(command -v bash)"):$(dirname "$(command -v yq)"):$(dirname "$(command -v jq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH
  QUIRE="$HOME/.local/bin/quire"
  DATA="$PKG/home/.local/share/anfs/tools/quire"
  cd "$HOME" || return 1
}

quire() { "$QUIRE" "$@"; }

# The schema and the standard type of <type> as JSON, from their files (the tests' own read)
schema_json() { yq -o json -I0 '.' "$DATA/$1.schema.yml"; }
type_json() { yq -o json -I0 '.' "$DATA/$1.yml"; }
