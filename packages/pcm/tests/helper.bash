# Shared setup for pcm's bats tests: pcm's libs sourced from this checkout, every ANFS_PCM_* dir in
# the test temp dir, and podman stubbed out (tests never touch a real engine).

load ../../core/tests/not  # not <command>: tests/not.bash

# Off until further notice (2026-10-19): pcm's suites are too slow to run on every change. The
# person runs them by hand (ROADMAP.md, "Last"); ANFS_TESTS_PMM_PCM=1 turns them back on.
setup_file() {
  [[ "${ANFS_TESTS_PMM_PCM:-}" == 1 ]] || skip "pcm tests are off (ANFS_TESTS_PMM_PCM=1 runs them)"
}

PCM_PKG="$BATS_TEST_DIRNAME/.."
ANFS_LIB="${ANFS_LIB:-$PCM_PKG/../../distro/lib/anfs}"

pcm_setup() {
  T="$BATS_TEST_TMPDIR"
  export ANFS_PCM_CONFIG_HOME="$T/config" _PCM_CONTAINERS_DIR="$T/config/containers"
  # one tree for every container's volumes (the setting); migrate.bats unsets it for each
  # container's in its organisation
  export ANFS_PCM_DATA_HOME="$T/data" ANFS_PCM_VOLUMES_DIR="$T/data/volumes"
  export ANFS_CONFIG_HOME="$T/anfs/config" ANFS_DATA_HOME="$T/anfs/data" ANFS_CACHE_HOME="$T/anfs/cache"
  export _PCM_ORGS_DIR="$T/anfs/data/organizations"
  unset _PCM_VOLUMES_OF PCM_ORG _PCM_ORG
  export ANFS_PCM_CACHE_HOME="$T/cache" ANFS_PCM_STATE_HOME="$T/state"
  export ANFS_PCM_LIB_HOME="$PCM_PKG/home/.local/lib/anfs/tools/pcm"
  unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
  unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
  mkdir -p "$_PCM_CONTAINERS_DIR"

  # shellcheck source=/dev/null
  source "$ANFS_LIB/paths.sh"
  # shellcheck source=/dev/null
  source "$ANFS_LIB/sources.sh"
  # shellcheck source=/dev/null
  source "$ANFS_LIB/resolve.sh"
  # shellcheck source=/dev/null
  source "$ANFS_LIB/table.sh"
  # shellcheck source=/dev/null
  source "$ANFS_LIB/log.sh"
  export ANFS_LOG=off ANFS_EVENT_LOG=off   # no log file, no event log from tests
  # shellcheck source=/dev/null
  source "$ANFS_LIB/cli.sh"
  # shellcheck source=/dev/null
  source "$ANFS_LIB/config.sh"
  CLI_TOOL=pcm
  anfs_gitsrc_env
  # Local sources are read where they are, so tests need no `anfs source pull` to link them
  GITSRC_LINK_LOCAL=true
  PCM_LOCAL_SOURCE=local
  RUNNER=(podman compose)
  # endoflife.date is never asked: curl (below) serves $T/eol/<product>.json, at an address that
  # is no host's
  export ANFS_PCM_EOL_API=https://eol.invalid/api

  local f
  for f in "$PCM_PKG"/home/.local/lib/anfs/tools/pcm/*.sh; do
    # shellcheck source=/dev/null
    source "$f"
  done

  PRE=() PROVISIONED=() NAMED="" ORDER=() CLOSURE=() VALIDATE_ERRORS=0
}

# A rule's rows (validate.sh's check_* functions say what they find with anfs_finding): run
# <check> <svc...>, then the rows not ok on stderr, as up shows them. Usage: run v_rows check_x a/b
v_rows() {
  _pcm_v_lib
  _ANFS_V_ROWS=() _ANFS_V_N=() VALIDATE_ERRORS=0
  "$@"
  _pcm_v_said validate
  [[ $VALIDATE_ERRORS -eq 0 ]]
}

# pcm [<subject>] validate as the command line runs it (the validate family's: core's validate.sh):
# every row, tab-separated (no terminal). Usage: run pcm_validate container [svc...]
pcm_validate() {
  local subject="$1"
  shift
  case "$subject" in
    container) CLI_COMMAND=validate ;;
    installed) CLI_COMMAND="installation validate" ;;
    *) CLI_COMMAND="$subject validate" ;;
  esac
  [[ -n "${CLI_TABLE[$CLI_COMMAND]:-}" ]] || _cli_table_declare "$CLI_COMMAND" "$_CLI_VALIDATE_TABLE"
  case "$subject" in installed|config) ;; *) subject="kind:$subject" ;; esac
  _cli_validate "$subject" "$@"
}

# No container engine in tests: nothing runs, no image is pulled, no pod/network/volume exists
podman() {
  case "$1" in
    ps) return 0 ;;
    network|volume) [[ "$2" == ls ]] ;;
    *)  return 1 ;;
  esac
}

# No network in tests: curl answers $ANFS_PCM_EOL_API/<product>.json from $T/eol/<product>.json (none:
# 404; $T/eol/down: the service cannot be asked), as `curl -sSL -w '\n%{http_code}'` prints, and
# logs each URL to $T/curl.log; any other URL fails
curl() {
  local url="${*: -1}" p
  echo "$url" >> "$T/curl.log"
  [[ "$url" == "$ANFS_PCM_EOL_API/"*.json ]] || return 6
  [[ ! -e "$T/eol/down" ]] || return 7
  p="${url#"$ANFS_PCM_EOL_API/"}" p="${p%.json}"
  if [[ -f "$T/eol/$p.json" ]]; then cat "$T/eol/$p.json"; printf '\n200'; else printf 'Not Found\n404'; fi
}

# An organisation <org> (resolve: auto) whose default source is a local path, $T/src/<org>, in
# anfs's machine.yml (in call order)
add_source() {
  mkdir -p "$T/src/$1/containers" "$ANFS_CONFIG_HOME"
  [[ -s "$_ANFS_MACHINE_FILE" ]] || echo organizations: > "$_ANFS_MACHINE_FILE"
  printf '  %s: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$1" "$T/src/$1" >> "$_ANFS_MACHINE_FILE"
}

# A resource: define <dir> <name> [compose.yml content] [container.yml content]: a compose.yml
# (plain Compose) and its manifest, container.yml (default: version: 0.1.0 alone), where pcm's
# keys are
define() {
  local dir="$1/$2"
  mkdir -p "$dir"
  if [[ $# -ge 3 ]]; then
    printf '%s\n' "$3" > "$dir/compose.yml"
  else
    printf 'services:\n  app:\n    image: docker.io/library/alpine:3\n' > "$dir/compose.yml"
  fi
  printf '%s\n' "${4:-version: 0.1.0}" > "$dir/container.yml"
}
