# Shared setup for anfs/tool's suites: a temp HOME (every XDG directory inside it) and this
# checkout's core, the library the commands run on.

# not <command> [args...]: succeeds when the command fails. A bare `! command` fails a test only as
# its last line (bash's errexit ignores a negated command); a call to not fails it anywhere.
not() { ! "$@"; }

tool_setup() {
  CORE=$(cd -P "$BATS_TEST_DIRNAME/../../.." && pwd -P)
  TOOL_PKG="$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)"
  T=$(cd "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON
  unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
  export ANFS_LOG=off ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1 ANFS_MACHINE_DEFAULT=
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs"
  ln -s "$CORE/distro/lib/anfs" "$HOME/.local/lib/anfs"
  printf 'organizations:\n' > "$HOME/.config/anfs/machine.yml"
}
