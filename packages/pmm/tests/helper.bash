# Shared setup for pmm's bats suites: an isolated HOME, anfs sources made of plain directories,
# pmm's libraries sourced directly, and stubs (tests/stubs) first on PATH so nothing boots a VM or
# touches the network: qemu, qemu-img, ssh, bsdtar, socat, tart, virsh. Stubs log each call to
# $PMM_CALLS.

load ../../core/tests/not  # not <command>: tests/not.bash

# Off until further notice (2026-10-19): pmm's suites are too slow to run on every change. The
# person runs them by hand (ROADMAP.md, "Last"); ANFS_TESTS_PMM_PCM=1 turns them back on.
setup_file() {
  [[ "${ANFS_TESTS_PMM_PCM:-}" == 1 ]] || skip "pmm tests are off (ANFS_TESTS_PMM_PCM=1 runs them)"
}
#
# There is one catalog per process (lib/anfs/resolve.sh), so a suite is set up for machines
# (setup_pmm) or for images (setup_images). What a machine suite needs of an image is a build:
# fake_build leaves what `pmm image build` would.

_setup_home() {
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export ANFS_LOG=off ANFS_EVENT_LOG=off   # no log file, no event log from tests (lib/anfs/log.sh, events.sh)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON ANFS_CACHE_ISOS_HOME ANFS_PMM_DISPLAY DISPLAY WAYLAND_DISPLAY
  unset ANFS_PMM_CONFIG_HOME ANFS_PMM_DATA_HOME ANFS_PMM_STATE_HOME ANFS_PMM_CACHE_HOME _PMM_MACHINES_DIR _PMM_NETWORKS_FILE _PMM_IMAGES_DIR _PMM_FILE _PMM_ORGS_DIR _PMM_IMAGE_BUILDS
  unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
  unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
  unset _PMM_KVM_DEV
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" "$HOME/.local/lib"
  export _PMM_HOST_OS=darwin _PMM_HOST_ARCH=arm64
  # never the default: a pmm really running machines on this host has their sockets there, and
  # implode deletes the directory. Short, for macOS's limit on a socket's path. Under `agm job
  # run` the job has a directory of its own, and the suites use one inside it.
  if [[ -n "${_PMM_SOCK_DIR:-}" ]]; then
    export _PMM_SOCK_DIR="${_PMM_SOCK_DIR%/}/bats"
  else
    export _PMM_SOCK_DIR="/tmp/pmm-bats-$(id -u)"
  fi
  # The ports: from the run's ANFS_PMM_SSH_PORT_BASE when it has one (a job's own range), else 42300.
  # A machine suite's start there, an image suite's 50 above (setup_images): never below, which
  # under a job would be the range of the job before it or the live default, 2222.
  PORT_BASE="${ANFS_PMM_SSH_PORT_BASE:-42300}"
  export PMM_CALLS="$T/calls"
  : > "$PMM_CALLS"
  export TART_STUB="$T/tart"
  mkdir -p "$TART_STUB"
  export PATH="$BATS_TEST_DIRNAME/stubs:$PATH"

  local lib="$BATS_TEST_DIRNAME/../home/.local/lib/anfs/tools/pmm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  # a pmm run as a command finds anfs's libraries under $HOME
  export ANFS_LIB="$(cd "$anfs" && pwd)"
  PMM="$BATS_TEST_DIRNAME/../home/.local/bin/pmm"
  # shellcheck source=/dev/null
  source "$anfs/paths.sh"; source "$anfs/log.sh"; source "$anfs/sources.sh"; source "$anfs/resolve.sh"; source "$anfs/iso.sh"; source "$anfs/cli.sh"; source "$anfs/config.sh"; source "$anfs/table.sh"
  CLI_TOOL=pmm
  anfs_tool_paths pmm
  anfs_gitsrc_env
  # where an instance's data is (the paths register, anfs-384f5): the organisations', the cache's
  anfs_root data.organizations; export _PMM_ORGS_DIR="$REPLY"
  anfs_root cache.images; export _PMM_IMAGE_BUILDS="$REPLY"
  unset _PMM_ORG
  # the organisation pmm acts in, t (ANFS_SPACE's first segment, anfs-0zvi6): a machine's
  # directory is $MACHINES/<name> (its snapshots in it), a local image's build $BUILDS/<name> (its
  # key in .key/)
  mkdir -p "$_PMM_ORGS_DIR/t"
  export ANFS_SPACE=t MACHINES="$_PMM_ORGS_DIR/t/machines" BUILDS="$_PMM_IMAGE_BUILDS/t"
  _PMM_MACHINES_DIR="$ANFS_PMM_CONFIG_HOME/machines" PMM_LOCAL_SOURCE=local
  export ANFS_PMM_LIB_HOME="$lib"
  export ANFS_PMM_SSH_PORT_BASE="$PORT_BASE"
  ANFS_PMM_SSH_TIMEOUT=5 ANFS_PMM_INSTALL=up _PMM_MACOS_LIMIT=2
  _PMM_IMAGES_DIR="$ANFS_PMM_CONFIG_HOME/images" ANFS_PMM_IMAGE_INSTALL_TIMEOUT=60 ANFS_PMM_IMAGE_SSH_TIMEOUT=5
  # Networks: no backend, as on macOS, until a suite asks for libvirt (setup_net)
  _PMM_NETWORKS_FILE="$ANFS_PMM_CONFIG_HOME/networks.yml" _PMM_NET_BACKEND=none _PMM_NET_CHECK=true
  ANFS_PMM_LIBVIRT_URI=qemu:///system _PMM_BRIDGE_CONF="$T/etc/pmm-bridge.conf" _PMM_BRIDGE_HELPER="$T/etc/helper"
  _PMM_SYS_NET="$T/sys" _PMM_SSH_CONFIG="$ANFS_PMM_STATE_HOME/ssh_config"
  export VIRSH_STUB="$T/virsh"
  mkdir -p "$T/etc" "$T/sys" "$VIRSH_STUB"
  local f
  for f in "$lib"/*.sh; do source "$f"; done
  mkdir -p "$_PMM_MACHINES_DIR" "$_PMM_IMAGES_DIR" "$T/fw"
  iso_catalog
  : > "$T/fw/code.fd"; : > "$T/fw/vars.fd"
  export _PMM_FW_CODE="$T/fw/code.fd" _PMM_FW_VARS="$T/fw/vars.fd"
}

# A machine suite: the machines' catalog, and no VM boots. ssh answers at once, a stop is a
# kill, and the build a create asks for is only logged
# pmm <kind> validate as the command line runs it (the validate family's: core's validate.sh): every
# row, tab-separated (no terminal), exit 1 on a fail. Usage: run pmm_validate machine|image|network [name...]
pmm_validate() {
  local subject="$1"
  shift
  case "$subject" in
    machine) CLI_COMMAND=validate ;;
    installed) CLI_COMMAND="installation validate" ;;
    *) CLI_COMMAND="$subject validate" ;;
  esac
  [[ -n "${CLI_TABLE[$CLI_COMMAND]:-}" ]] || _cli_table_declare "$CLI_COMMAND" "$_CLI_VALIDATE_TABLE"
  case "$subject" in installed|config) ;; *) subject="kind:$subject" ;; esac
  _cli_validate "$subject" "$@"
}

# How many of pmm_validate's rows have status <ok|warn|fail|skip>. Usage: [ "$(nrows fail)" -eq 2 ]
nrows() { grep -c $'\t'"$1"$'\t' <<< "$output" || true; }

setup_pmm() {
  _setup_home
  wait_ssh() { return 0; }
  qemu_stop() { kill "$1" 2>/dev/null || true; }
  _tart_shutdown() { kill "$2" 2>/dev/null || true; sleep 0.2; }
  image_ensure_built() { echo "image build --arch $2 $1" >> "$PMM_CALLS"; }
  load_machines
}

# An image suite: the images' catalog, and the build's own waiting and stopping against the
# stubs. Call load_images again after adding a source.
setup_images() {
  _setup_home
  export ANFS_PMM_SSH_PORT_BASE=$((PORT_BASE + 50))
  load_images
}

# A Linux host set up for networks (what pmm-network does): libvirt (the virsh stub), a setuid
# bridge helper and a writable allow list. host_bridge <name> is a bridge the host has.
setup_net() {
  _PMM_NET_BACKEND=libvirt
  : > "$_PMM_BRIDGE_CONF"
  : > "$_PMM_BRIDGE_HELPER"
  chmod u+s "$_PMM_BRIDGE_HELPER"
}
host_bridge() { mkdir -p "$_PMM_SYS_NET/$1/bridge"; }

# network <name> <yaml>: the host network <name> in pmm's config ($_PMM_NETWORKS_FILE)
network() {
  mkdir -p "$(dirname "$_PMM_NETWORKS_FILE")"
  [[ -f "$_PMM_NETWORKS_FILE" ]] || : > "$_PMM_NETWORKS_FILE"
  N="$1" V="$2" yq -i '.[strenv(N)] = (strenv(V) | from_yaml)' "$_PMM_NETWORKS_FILE"
}

# Organisation <org> in machine.yml, resolve: auto, its default source at
# <origin> (a path or a URL)
list_org() {
  local f="$HOME/.config/anfs/machine.yml"
  mkdir -p "${f%/*}"
  [[ -s "$f" ]] || echo organizations: > "$f"
  printf '  %s: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$1" "$2" >> "$f"
}

# An organisation <org>'s default source holding machines/ and images/, listed and linked like
# `anfs source pull` does (at sources/<org>/anfs)
add_source() {
  mkdir -p "$T/srcs/$1/machines" "$T/srcs/$1/images" "$HOME/.local/share/anfs/sources/$1"
  ln -sfn "$T/srcs/$1" "$HOME/.local/share/anfs/sources/$1/anfs"
  list_org "$1" "$T/srcs/$1"
}

# machine <dir> <yaml>: write machines/<name>/machine.yml under a source dir (or $_PMM_MACHINES_DIR)
machine() {
  mkdir -p "$1"
  printf '%s\n' "$2" > "$1/machine.yml"
}

# image <dir> <yaml>: write images/<name>/image.yml under a source dir (or
# $_PMM_IMAGES_DIR). A Debian root image gets the answer file it has to have, a one-line one
image() {
  mkdir -p "$1"
  printf '%s\n' "$2" > "$1/image.yml"
  [[ "$2" != *"distro: debian"* ]] || printf '%s\n' 'd-i passwd/username string ${USER}' 'd-i netcfg/get_hostname string ${HOSTNAME}' > "$1/preseed.cfg"
}

# The ISOs the test images name, in the person's own catalog ($ANFS_CONFIG_HOME/isos.yml):
# t-arm64 is a.iso and t-amd64 is b.iso, both pinned to $SHA
SHA=6e93fa1759bd9d4b0fc11e938987de6967ee7de5297dac1be27c3a75cc17024b
iso_catalog() {
  printf -- '- {id: t-arm64, url: https://x/a.iso, checksum: "sha256:%s"}\n- {id: t-amd64, url: https://x/b.iso, checksum: "sha256:%s"}\n' \
    "$SHA" "$SHA" > "$HOME/.config/anfs/isos.yml"
}
deb_yml() {
  printf 'distro: debian\narch: [arm64, amd64]\niso: {arm64: t-arm64, amd64: t-amd64}\n%s\n' "${1:-}"
}

# This repo as the default source of an organisation `core` (a fixture's name, not the tool's
# own): the shipped images, and the catalog their ISOs are in
core_source() {
  mkdir -p "$HOME/.local/share/anfs/sources/core"
  ln -sfn "$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)" "$HOME/.local/share/anfs/sources/core/anfs"
  list_org core "$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
}

# An image <name> (a local resource) with a build <key> for arm64, as `pmm image build` leaves
# it: the resource, the disk, its UEFI vars, meta.yml and the image's key. [yaml] is added to
# image.yml.
fake_build() {
  local name="$1" key="${2:-aaaaaaaaaaaaaaaa}" d="$BUILDS/$1/arm64"
  mkdir -p "$_PMM_IMAGES_DIR/$name" "$d" "$BUILDS/$name/.key"
  image "$_PMM_IMAGES_DIR/$name" "$(printf 'distro: debian\narch: [arm64]\niso: {arm64: t-arm64}\n%s' "${3:-}")"
  : > "$d/$key.qcow2"; : > "$d/$key-efivars.fd"
  echo key > "$BUILDS/$name/.key/id_ed25519"
  printf 'id: local/%s\nname: %s\narch: arm64\nbackend: qemu\ncache_key: %s\ndisk: %s.qcow2\nuser: pmm\n' \
    "$name" "$name" "$key" "$key" > "$d/meta.yml"
}

# The same for a tart image: its build is a VM in tart's store (the stub's)
fake_tart_build() {
  local name="$1" key="${2:-bbbbbbbbbbbbbbbb}" d="$BUILDS/$1/arm64"
  mkdir -p "$_PMM_IMAGES_DIR/$name" "$d" "$BUILDS/$name/.key"
  printf 'backend: tart\ndistro: macos\narch: [arm64]\nbase: ghcr.io/x/macos:latest\nuser: {name: owner, bootstrap: {name: admin, password: admin}}\n' > "$_PMM_IMAGES_DIR/$name/image.yml"
  echo key > "$BUILDS/$name/.key/id_ed25519"
  printf 'id: local/%s\nname: %s\narch: arm64\nbackend: tart\ncache_key: %s\ndisk: pmm-image-%s-%s\nuser: owner\n' \
    "$name" "$name" "$key" "$name" "$key" > "$d/meta.yml"
  echo stopped > "$TART_STUB/pmm-image-$name-$key"
}

# What is on <image>'s arm64 builds: the machines and snapshots, space-separated
held() { (load_images; holders_of "$1" arm64 | paste -sd' ' -); }
