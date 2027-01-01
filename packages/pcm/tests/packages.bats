#!/usr/bin/env bats
# container.yml depends: (lib/anfs/tools/pcm/packages.sh): the packages a service needs on the host, under the
# dependency rule; ppm installs them (claim container:<id>) before up and run validate and start,
# and remove and implode let go of them. ppm and podman are stubbed.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/packages.bats

load helper

setup() {
  pcm_setup
  add_source a   # higher priority
  add_source b
  mkdir -p "$T/src/a/packages/high" "$T/src/b/packages/nats" "$T/src/b/packages/anfsd"
  for p in a/packages/high b/packages/nats b/packages/anfsd; do echo "version: 0.1.0" > "$T/src/$p/package.yml"; done
  define "$T/src/b/containers" ui
  export _ANFS_TABLE=tsv
  PPM_CALLS="$T/ppm.calls" PPM_JSON="[]"
  : > "$PPM_CALLS"
}

# ppm: records each call; list prints PPM_JSON; install runs PPM_ON_INSTALL (what the package makes)
ppm() {
  echo "ppm $*" >> "$PPM_CALLS"
  case "$1" in
    list) echo "$PPM_JSON" ;;
    install) [[ -z "${PPM_ON_INSTALL:-}" ]] || eval "$PPM_ON_INSTALL" ;;
  esac
}

manifest() { printf 'version: 0.1.0\n%s\n' "$2" > "$T/src/$1/containers/${3:-ui}/container.yml"; }

validate() {
  load_sources
  run validate_services "$@"
}

# What this host has for it (pcm installation validate's rules, up's preflight): the allowed mounts
validate_host() {
  load_sources
  run validate_host_services "$@"
}

# --- validate -----------------------------------------------------------------

@test "validate: depends: in the service's own source or a lower one, bare or source/name" {
  manifest b "depends: [nats, b/anfsd]"
  validate b/ui
  [ "$status" -eq 0 ]
  [[ "$output" != *"fail"* ]]
}

@test "validate: depends: an unknown package, one only a higher source has, a missing source, not a list" {
  manifest b "depends: [ghost, high, zz/nats]"
  validate b/ui
  [ "$status" -ne 0 ]
  [[ "$output" == *"depends: unknown package 'ghost'"* ]]
  [[ "$output" == *"depends: 'high' is a/high, above b: a dependency is in the service's own organisation or a lower-priority one"* ]]
  [[ "$output" == *"depends: 'zz/nats': no organisation 'zz' (anfs source list)"* ]]

  manifest b "depends: nats"
  validate b/ui
  [ "$status" -ne 0 ]
  [[ "$output" == *"depends: is a list of packages"* ]]
}

@test "validate: a local resource may depend on any source's package" {
  define "$_PCM_CONTAINERS_DIR" mine
  printf 'version: 0.1.0\ndepends: [high, nats]\n' > "$_PCM_CONTAINERS_DIR/mine/container.yml"
  validate local/mine
  [ "$status" -eq 0 ]
}

# A checkout of b with a package new on its branch (doors) and a container that depends on it:
# $T/co, a git repository, nothing committed
checkout() {
  mkdir -p "$T/co/packages/doors"
  echo "version: 0.1.0" > "$T/co/packages/doors/package.yml"
  define "$T/co/containers" door
  printf 'version: 0.1.0\ndepends: [%s]\n' "$1" > "$T/co/containers/door/container.yml"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$T/co" init -q
}

@test "validate: a checkout's container finds a package new in its own checkout; one nowhere is still refused (report f2034728)" {
  checkout "nats, doors, b/doors"
  load_sources
  run pcm_validate container "$T/co/containers/door"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"$T/co/containers/door"$'\t'"depends"$'\t'"ok"* ]]

  checkout "doors, ghost, zz/doors"
  run pcm_validate container "$T/co/containers/door"
  [ "$status" -eq 1 ]
  [[ "$output" == *"depends: unknown package 'ghost'"* ]]
  [[ "$output" == *"depends: 'zz/doors': no organisation 'zz' (anfs source list)"* ]]
  [[ "$output" != *"'doors'"* ]]
}

@test "check pre-commit: a staged container finds a package the index holds beside it; one only in the work tree is refused (report f2034728)" {
  checkout "nats, b/doors"
  load_sources
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  cd "$T/co"
  git add -A
  run cli_run "git check" pre-commit
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -z "$output" ]
  git reset -q -- packages/doors
  run cli_run "git check" pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"depends: unknown package 'b/doors'"* ]] || { echo "$output"; return 1; }
}

# --- ensure_packages ----------------------------------------------------------

@test "ensure: ppm installs what is missing, claimed by the container" {
  manifest b "depends: [nats, anfsd]"
  load_sources
  run ensure_packages b/ui
  [ "$status" -eq 0 ]
  grep -qxF "ppm list --json --status=installed,outdated,gone" "$PPM_CALLS"
  grep -qxF "ppm install -y --if-missing --by container:b/ui nats anfsd" "$PPM_CALLS"
}

@test "ensure: no ppm install when each is installed and already claimed; only the unclaimed one otherwise" {
  manifest b "depends: [nats, anfsd]"
  load_sources
  PPM_JSON='[{"package":"b/nats","by":["stack:b/bus","container:b/ui"]},{"package":"b/anfsd","by":["container:b/ui"]}]'
  run ensure_packages b/ui
  [ "$status" -eq 0 ]
  not grep -q "ppm install" "$PPM_CALLS"

  PPM_JSON='[{"package":"b/nats","by":["stack:b/bus"]},{"package":"b/anfsd","by":["container:b/ui"]}]'
  run ensure_packages b/ui
  grep -qxF "ppm install -y --if-missing --by container:b/ui nats" "$PPM_CALLS"
}

@test "ensure: a service with no depends: runs no ppm; a bad name or a failed install starts nothing" {
  manifest b ""
  load_sources
  run ensure_packages b/ui
  [ "$status" -eq 0 ]
  [ ! -s "$PPM_CALLS" ]

  manifest b "depends: [ghost]"
  run ensure_packages b/ui
  [ "$status" -eq 1 ]
  [[ "$output" == *"not starting b/ui: container.yml depends: unknown package 'ghost'"* ]]

  manifest b "depends: [nats]"
  ppm() { [[ "$1" != install ]] || return 1; echo "[]"; }
  run ensure_packages b/ui
  [ "$status" -eq 1 ]
  [[ "$output" == *"not starting b/ui: installing what it depends on failed (ppm install nats)"* ]]
}

# --- up, remove, implode ------------------------------------------------------

@test "up: the packages are installed before validate, so a file one makes is there to mount" {
  manifest b "depends: [nats]"
  define "$T/src/b/containers" ui "x-pcm:
  allow_mounts:
    - $T/state/nats/users/reader
services:
  ui:
    image: docker.io/library/alpine:3
    volumes:
      - $T/state/nats/users/reader:/run/secrets/anfs-bus-reader:ro"
  load_sources
  pcm_podman_ready() { return 0; }
  export_podman_socket() { :; }
  PPM_ON_INSTALL="mkdir -p '$T/state/nats/users' && echo pw > '$T/state/nats/users/reader'"
  validate_services() { echo "validate: $( [[ -f "$T/state/nats/users/reader" ]] && echo there || echo missing)"; return 1; }
  run compose_command up b/ui
  [[ "$output" == *"validate: there"* ]]
  grep -qxF "ppm install -y --if-missing --by container:b/ui nats" "$PPM_CALLS"
}

@test "installation validate: a missing allowed mount of a service with depends: says up installs them" {
  OSTYPE=linux-gnu   # macOS does not check allowed mounts on the host (they are in the VM)
  manifest b "depends: [nats]"
  define "$T/src/b/containers" ui "x-pcm:
  allow_mounts:
    - $T/nope/reader
services:
  ui:
    image: docker.io/library/alpine:3
    volumes:
      - $T/nope/reader:/r:ro"
  # nats not installed yet (an upgrade from before core/ui's depends:): a warning, valid
  validate_host b/ui
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"does not exist yet: it depends on nats, not installed (pcm up ui installs them first)"* ]]

  # nats installed and still no file: an error
  PPM_JSON='[{"package":"b/nats","by":["container:b/ui"]}]'
  validate_host b/ui
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not exist, though nats (what it depends on) are installed"* ]]
  [[ "$output" == *"next: ppm install -r nats"* ]]
  # the definition alone is valid: whether the file is there is this host's
  validate b/ui
  [ "$status" -eq 0 ]
}

@test "installation validate: a missing allowed mount of a service with no depends: is an error" {
  OSTYPE=linux-gnu
  define "$T/src/b/containers" ui "x-pcm:
  allow_mounts:
    - $T/nope/reader
services:
  ui:
    image: docker.io/library/alpine:3
    volumes:
      - $T/nope/reader:/r:ro"
  validate_host b/ui
  [ "$status" -ne 0 ]
  [[ "$output" == *"allowed mount '$T/nope/reader' ($T/nope/reader) does not exist"* ]]
}

@test "installation validate: a missing allowed mount under the service's own volumes is up's to make, not an error" {
  OSTYPE=linux-gnu
  define "$T/src/b/containers" ui "x-pcm:
  allow_mounts:
    - \${ANFS_PCM_VOLUMES_DIR}/ui/dashboards
services:
  ui:
    image: docker.io/library/alpine:3
    volumes:
      - \${ANFS_PCM_VOLUMES_DIR}/ui/dashboards:/d:ro"
  [ ! -e "$ANFS_PCM_VOLUMES_DIR/ui/dashboards" ]
  validate_host b/ui
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"does not exist"* ]]
}

@test "remove: lets go of the packages the container claimed, and says so first" {
  manifest b "depends: [nats, anfsd]"
  load_sources
  PPM_JSON='[{"package":"b/nats","by":["stack:b/bus","container:b/ui"]},{"package":"b/anfsd","by":["container:b/ui"]},{"package":"b/other","by":["manual"]}]'
  project_objects_rm() { return 0; }
  compose_flags() { FLAGS=(); }
  CLI_OPT[yes]=true
  run cmd_remove b/ui
  [ "$status" -eq 0 ]
  [[ "$output" == *"packages     b/nats b/anfsd  (let go of: each removed once nobody else asks for it)"* ]]
  grep -qxF "ppm remove -y --by container:b/ui b/nats b/anfsd" "$PPM_CALLS"
}

@test "remove -n: the plan, ppm's plan for its packages, and nothing removed" {
  manifest b "depends: [nats, anfsd]"
  load_sources
  PPM_JSON='[{"package":"b/nats","by":["stack:b/bus","container:b/ui"]},{"package":"b/anfsd","by":["container:b/ui"]}]'
  project_objects_rm() { echo "project_objects_rm $*" >> "$PPM_CALLS"; }
  compose_run() { echo "compose_run $*" >> "$PPM_CALLS"; }
  compose_flags() { FLAGS=(); }
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/ui"
  CLI_OPT[dry-run]=true
  run cmd_remove b/ui </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"packages     b/nats b/anfsd"*"Nothing is changed (-n)"* ]]
  grep -qxF "ppm remove -n --by container:b/ui b/nats b/anfsd" "$PPM_CALLS"
  not grep -q "ppm remove -y\|project_objects_rm\|compose_run" "$PPM_CALLS"
  [ -d "$ANFS_PCM_VOLUMES_DIR/ui" ]
}

@test "implode: lets go of every container's claim" {
  load_sources
  PPM_JSON='[{"package":"b/nats","by":["container:b/ui","container:local/x"]},{"package":"b/anfsd","by":["container:b/ui"]},{"package":"b/other","by":["manual"]}]'
  CLI_OPT[yes]=true
  run cmd_implode
  [[ "$output" == *"packages     b/anfsd b/nats"* ]]
  grep -qxF "ppm remove -y --by container:b/ui b/nats b/anfsd" "$PPM_CALLS"
  grep -qxF "ppm remove -y --by container:local/x b/nats" "$PPM_CALLS"
  not grep -q "b/other" < <(grep "ppm remove" "$PPM_CALLS")
}
