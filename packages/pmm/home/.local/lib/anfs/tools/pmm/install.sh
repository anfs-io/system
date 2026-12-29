#!/usr/bin/env bash
# pmm library: installer kinds — a root image installed from its ISO by an executable of its own,
# for an installer that reads no answer file (anfs-3oay; TrueNAS's, through its own API, is the
# first: its package declares meta.pmm.installers). Sourced by ~/.local/bin/pmm; functions only.
#
# `installer: <kind>` in a root's image.yml (with iso:, without an answer file) names an
# executable, the first of $ANFS_PMM_CONFIG_HOME/installers/<kind> (yours, or where a package stows
# one), the package root's (<root>/.config/anfs/tools/pmm/installers/<kind>: core's anfs_conf_dirs)
# and pmm's own installers/<kind> (pmm ships none). It is the provisioner pattern (provision.sh) one
# step earlier, called with a verb in the image's directory with an empty stdin:
#   check         prints what is missing on the host and fails; nothing printed is ready.
#                 Run by validate
#   fingerprint   prints, one per line, the files the install depends on (absolute, or from the
#                 image's directory; a directory is the tree under it). pmm hashes them into the
#                 build key with the kind's name; none is allowed. The kind's own file is not in
#                 the key unless it prints it (a kind whose change is another build prints $0).
#                 Failing, or naming what is not there, fails validate and the build
#   run           installs. pmm has booted the ISO as a CD on the empty disk (-no-reboot) on qemu's
#                 user-mode network; the kind does the rest, and ends the VM (the guest's reboot or
#                 poweroff: -no-reboot makes either end qemu). Its output is the install's log; a
#                 non-zero exit, or the VM still running at the install timeout, fails the build
# Every verb gets what a provisioner gets of what is being built (ANFS_PMM_IMAGE_NAME, _ARCH,
# _BACKEND, _DISTRO, _DIR; _USER is empty) and:
#   ANFS_INSTALL_KIND       the kind
#   ANFS_INSTALL_DIR        the image's directory
#   ANFS_INSTALL_ARCH       the arch being built
#   ANFS_INSTALL_WORK       an empty directory for the call, deleted after it
#   ANFS_INSTALL_VARS       a JSON file: image.yml's vars: (an object; {} with none)
#   ANFS_INSTALL_STATE      $ANFS_PMM_STATE_HOME/installs/<image>/ (0700): what the install generates and
#                           must be kept (an admin password, 0600), like the image's ssh key; kept
#                           across builds, so a kind reuses what it finds there
# and run also:
#   ANFS_INSTALL_QMP        the VM's QMP socket. QMP takes one client at a time: connect, send, close
#   ANFS_INSTALL_SERIAL     the serial console's socket (qemu_argv_io); empty with --console
#   ANFS_INSTALL_SERIAL_LOG the console's log (the build's install.log), written whether or not
#                           anything is connected to the socket
#   ANFS_INSTALL_FORWARD    a command: `$ANFS_INSTALL_FORWARD <guest port>` forwards a free port on
#                           127.0.0.1 to that port of the guest (its DHCP address on the user-mode
#                           network, 10.0.2.15) and prints the port. How a kind reaches an
#                           installer's network service with no libvirt network
#   ANFS_INSTALL_FIRMWARE   bios (amd64: SeaBIOS) or uefi (arm64)
#   ANFS_INSTALL_TIMEOUT    seconds the install may take (timeouts.install)
#
# What an installer image is not given: a login of pmm's. Its installer is not pmm's, so nothing
# puts the image's user or key in it: the build ends when the kind's VM does, with no boot over
# ssh, no provision steps and no finalize (validate refuses steps, warns about user:), nothing
# can be built on it (from:), its test.sh runs on the host (image-test.sh), and a machine run
# from it has no pmm login (pmm shell refuses; its own interfaces are the way in).

# The kind that installs <id>'s root (installer:); nothing when another way does
img_installer() {
  local root
  root=$(img_root "$1" 2>/dev/null) || return 0
  [[ -n "$root" ]] || return 0
  img_get "$root" .installer
}

# Path of installer kind <kind>: the config directories' (the home's, then the package root's:
# anfs_conf_dirs), then pmm's own
inst_bin() {
  local dir
  [[ "$1" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || return 1
  anfs_conf_dirs pmm installers
  for dir in "${ANFS_CONF_DIRS[@]}" "$ANFS_PMM_LIB_HOME/installers"; do
    [[ -f "$dir/$1" && -x "$dir/$1" ]] && { echo "$dir/$1"; return 0; }
  done
  return 1
}

# Where <id>'s install keeps what it generates; made (0700) when it is not there
inst_state() {
  local d
  d="$ANFS_PMM_STATE_HOME/installs/$(img_name "$(img_root "$1")")"
  mkdir -p "$d" && chmod 700 "$d"
  echo "$d"
}

# What every verb is told: sets PROV_ENV, PROV_DIR (prov_image_env) and INST_BIN
# Usage: inst_env <id> <arch>
inst_env() {
  local id="$1" arch="$2" kind
  kind=$(img_installer "$id")
  INST_BIN=$(inst_bin "$kind") || INST_BIN=""
  prov_image_env "$id" "$arch"
  PROV_ENV+=("ANFS_INSTALL_KIND=$kind" "ANFS_INSTALL_DIR=$PROV_DIR" "ANFS_INSTALL_ARCH=$arch"
             "ANFS_INSTALL_STATE=$(inst_state "$id")")
}

# Call the kind (INST_BIN) with <verb>, as PROV_ENV says, in the image's directory, with a work
# directory and the vars as JSON
# Usage: inst_call <verb>
inst_call() {
  local verb="$1" work vars rc=0
  [[ -n "${INST_BIN:-}" ]] || return 1
  work=$(mktemp -d "${TMPDIR:-/tmp}/pmm-install.XXXXXX")
  vars=$(mktemp "${TMPDIR:-/tmp}/pmm-install-vars.XXXXXX")
  yq -o=json -I0 '.vars // {}' "$PROV_DIR/image.yml" > "$vars" 2>/dev/null || echo '{}' > "$vars"
  ( cd "$PROV_DIR" &&
    env "${PROV_ENV[@]}" ANFS_INSTALL_WORK="$work" ANFS_INSTALL_VARS="$vars" "$INST_BIN" "$verb" < /dev/null ) || rc=$?
  rm -rf "$work" "$vars"
  return $rc
}

# The build key's lines for <id>'s installer: its kind, then the sha256 of each file its
# fingerprint names (a directory: each file under it with its path there; a link is its
# target's name). Fails with 2, saying why on stderr, when nothing provides the kind, its
# fingerprint fails, or it names what is not there.
# Usage: key_installer <id> <arch>
key_installer() {
  local id="$1" arch="$2" kind out p f
  kind=$(img_installer "$id")
  inst_env "$id" "$arch"
  [[ -n "$INST_BIN" ]] || { echo "installer: nothing provides the '$kind' installer (\$ANFS_PMM_CONFIG_HOME/installers/$kind): install the package that does" >&2; return 2; }
  out=$(inst_call fingerprint) || { echo "installer: the $kind installer's fingerprint failed" >&2; return 2; }
  echo "installer $kind"
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    [[ "$p" == /* ]] || p="$PROV_DIR/$p"
    if [[ -d "$p" ]]; then
      (cd "$p" && find . \( -type f -o -type l \) | LC_ALL=C sort | while IFS= read -r f; do
        if [[ -L "$f" ]]; then echo "$f -> $(readlink "$f")"; else echo "$f $(_sha256 < "$f")"; fi
      done)
    elif [[ -f "$p" ]]; then
      _sha256 < "$p"
    else
      echo "installer: the $kind installer's fingerprint names $p, which is not there" >&2
      return 2
    fi
  done <<< "$out"
}

# The base of the ports ANFS_INSTALL_FORWARD (and an installer image's test, _ANFS_TEST_FORWARD)
# hand out: above those free_port gives ssh. A port taken is skipped (qemu cannot bind it)
inst_port_base() { echo $(( ANFS_PMM_SSH_PORT_BASE + 600 )); }

# Write <file>: the forward command of the VM whose QMP socket is <qmp socket>. qemu's
# hostfwd_add (HMP, through QMP's human-monitor-command) on the user-mode netdev, net0
# (qemu_argv); hostfwd_add says nothing when it worked
# Usage: inst_forward_script <file> <qmp socket>
inst_forward_script() {
  local f="$1" sock="$2"
  {
    echo '#!/usr/bin/env bash'
    echo '# forward <guest port>: forwards a free port on 127.0.0.1 to the guest'"'"'s <guest port> (qemu'"'"'s'
    echo '# user-mode network, hostfwd_add through QMP) and prints it. Written by pmm for one boot'
    echo 'set -euo pipefail'
    printf 'sock=%q base=%q\n' "$sock" "$(inst_port_base)"
    cat <<'EOF'
g="${1:-}"
[[ "$g" =~ ^[0-9]+$ ]] || { echo "usage: forward <guest port>" >&2; exit 64; }
[[ -S "$sock" ]] || { echo "forward: the VM's QMP socket is gone ($sock)" >&2; exit 1; }
for ((p = base; p < base + 200; p++)); do
  ! (exec 3<>"/dev/tcp/127.0.0.1/$p") 2>/dev/null || continue
  out=$(printf '{"execute":"qmp_capabilities"}\n{"execute":"human-monitor-command","arguments":{"command-line":"hostfwd_add net0 tcp:127.0.0.1:%s-:%s"}}\n' "$p" "$g" |
        socat -t2 - "UNIX-CONNECT:$sock" 2>&1) || { echo "forward: QMP: $out" >&2; exit 1; }
  if grep -q '"return": *""' <<< "$out"; then echo "$p"; exit 0; fi
  grep -qi 'could not set up' <<< "$out" && continue
  echo "forward: qemu: $(grep -v '"QMP"' <<< "$out" | tail -n 1)" >&2
  exit 1
done
echo "forward: no free port from $base" >&2
exit 1
EOF
  } > "$f"
  chmod +x "$f"
}

# Run the kind's run (PROV_ENV and INST_BIN set) with its output in <log>, shown as it comes
# with -v; stopped at <timeout> seconds (124)
# Usage: inst_run <log> <timeout>
inst_run() {
  local log="$1" timeout="$2" pid start shown=0 n rc=0
  start=$(date +%s)
  inst_call run >> "$log" 2>&1 &
  pid=$!
  while pid_alive "$pid"; do
    if (( $(date +%s) - start >= timeout )); then
      warn "the installer is still running after ${timeout}s; stopping it"
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      return 124
    fi
    if [[ "${ANFS_PMM_IMAGE_VERBOSE:-false}" == true ]]; then
      n=$(wc -l < "$log")
      (( n <= shown )) || { sed -n "$((shown + 1)),${n}p" "$log" | sed 's/^/  | /'; shown=$n; }
    fi
    sleep 2
  done
  wait "$pid" || rc=$?
  [[ "${ANFS_PMM_IMAGE_VERBOSE:-false}" != true ]] || sed -n "$((shown + 1)),\$p" "$log" | sed 's/^/  | /'
  return $rc
}

# Install <id>'s root with its kind: the ISO as a CD on the build's empty disk (BUILD_PART), the
# kind's run, then the VM's end. BUILD_W, BUILD_PART and BUILD_PID are _build_qemu's
# Usage: inst_build <id> <arch> <cpus> <memory> <disk size> <efivars> <ssh port> <qmp socket> <logs> <console>
inst_build() {
  local id="$1" arch="$2" cpus="$3" mem="$4" size="$5" vars="$6" port="$7" sock="$8" logs="$9" console="${10}"
  local kind iso timeout start rc=0 ser="" fw=bios left
  kind=$(img_installer "$id")
  inst_env "$id" "$arch"
  [[ -n "$INST_BIN" ]] || anfs_die_next "pmm image validate $id" "$id: nothing provides the '$kind' installer (\$ANFS_PMM_CONFIG_HOME/installers/$kind)"
  iso=$(iso_fetch "$id" "$arch")
  disk_create "$BUILD_PART" "$size"
  efivars_new "$arch" "$vars"
  qemu_argv "$arch" "$cpus" "$mem" "$BUILD_PART" "$vars" "$port"
  qemu_argv_cd "$iso"
  qemu_argv_io "$console" "$logs/install.log" "$sock"
  [[ "$console" == true ]] || ser=$(qemu_serial_sock "$sock")
  [[ "$arch" != arm64 ]] || fw=uefi
  timeout=$(img_get "$id" .timeouts.install "$ANFS_PMM_IMAGE_INSTALL_TIMEOUT")
  inst_forward_script "$BUILD_W/forward" "$sock"
  PROV_ENV+=("ANFS_INSTALL_QMP=$sock" "ANFS_INSTALL_SERIAL=$ser" "ANFS_INSTALL_SERIAL_LOG=$logs/install.log"
             "ANFS_INSTALL_FORWARD=$BUILD_W/forward" "ANFS_INSTALL_FIRMWARE=$fw" "ANFS_INSTALL_TIMEOUT=$timeout")
  : > "$logs/installer.log"
  start=$(date +%s)
  echo "Installing with the $kind installer ($(qemu_accel "$arch")); log: $(tilde "$logs/installer.log"), console: $(tilde "$logs/install.log")"
  "${QEMU_ARGV[@]}" &
  BUILD_PID=$!
  echo "$BUILD_PID" > "$BUILD_W/pid"
  inst_run "$logs/installer.log" "$timeout" || rc=$?
  if [[ $rc -ne 0 ]]; then
    [[ "${ANFS_PMM_IMAGE_VERBOSE:-false}" == true ]] || tail -n 10 "$logs/installer.log" | sed 's/^/    /' >&2
    die "the $kind installer failed (exit $rc); the whole output is in $(tilde "$logs/installer.log")"
  fi
  # the kind ended the VM, or is ending it (a guest's reboot or shutdown takes a while)
  left=$(( timeout - ($(date +%s) - start) ))
  (( left >= 120 )) || left=120
  _wait_installer "$BUILD_PID" "$left" "$logs/install.log" "$console" || rc=$?
  BUILD_PID=""
  [[ $rc -eq 0 ]] || die "the VM did not end after the $kind installer (exit $rc); see $(tilde "$logs/install.log")"
  echo "Installed in $(( $(date +%s) - start ))s"
}

# What validate says of an installer root (validate_image): the kind is there and ready, its
# fingerprint names what is there, an ISO per arch, and nothing that cannot apply. The kind's being
# there and ready is this host's (_v_host: a warn of a tree's, --staged and the pre-commit hook)
_validate_installer() {
  local id="$1" dir yml kind distro out f arch
  dir=$(img_dir "$id")
  yml="$dir/image.yml"
  kind=$(img_get "$id" .installer)
  distro=$(img_get "$id" .distro)
  if [[ "$(yq -r '.installer | tag' "$yml")" != "!!str" || ! "$kind" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
    _v_err "installer: is the name of an installer kind (installer: truenas)"
    return 0
  fi
  case "$distro" in
    debian|fedora|proxmox) _v_err "installer: and distro: $distro are two installers: pmm's for $distro, or the $kind kind" ;;
  esac
  [[ "$(yq -r 'has("cloud_image")' "$yml")" != true ]] || _v_err "installer: and cloud_image: are two kinds of root: a cloud image is not installed"
  while IFS= read -r arch; do
    _validate_iso "$id" "$arch"
  done < <(img_arches "$id")
  for f in preseed.cfg kickstart.ks answer.toml; do
    [[ ! -f "$dir/$f" ]] || _v_warn "$f is ignored: the $kind installer reads no answer file of pmm's"
  done
  [[ "$(yq -r 'has("user")' "$yml")" != true ]] ||
    _v_warn "user: is ignored: an installer image has no pmm login (the $kind installer makes its own accounts)"
  for f in "$dir"/provision/*; do
    [[ -f "$f" ]] || continue
    _v_err "provision/$(basename "$f"): an installer image has no pmm login, so no step can run in it (the $kind installer configures the system)"
  done
  [[ ! -d "$dir/files" ]] || _v_warn "files/ is never copied: an installer image runs no steps"
  inst_env "$id" "$(img_arches "$id" | head -n1)"
  if [[ -z "$INST_BIN" ]]; then
    _v_host "installer: nothing provides the '$kind' installer (\$ANFS_PMM_CONFIG_HOME/installers/$kind): install the package that does (ppm ls --all --meta pmm.installers)"
    return 0
  fi
  out=$(inst_call check 2>&1) && [[ -z "$out" ]] || { _v_host "installer $kind: ${out:-its check failed}"; return 0; }
  if ! out=$(key_installer "$id" "$(img_arches "$id" | head -n1)" 2>&1 >/dev/null); then
    [[ -n "$out" ]] || out="installer: the fingerprint of the $kind installer failed"
    _v_err "$(paste -sd' ' - <<< "$out")"
  fi
  return 0
}
