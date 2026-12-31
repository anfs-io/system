#!/usr/bin/env bash
# pmm library: the qemu backend — command lines, firmware, disks, QMP, stopping a VM.
# Sourced by ~/.local/bin/pmm; functions only.
#
# Acceleration: hvf on macOS and kvm on Linux, only for a guest of the host's own architecture
# (neither can run a foreign one); anything else is TCG emulation, which works but is slow.
# arm64 guests boot UEFI from pflash (code read-only, a per-disk copy of the vars); amd64 guests
# boot SeaBIOS. Networking is user-mode with ssh forwarded on 127.0.0.1 only.

qemu_bin() { echo "qemu-system-$(arch_qemu "$1")"; }

# hvf|kvm|tcg for a guest of <arch> on this host
qemu_accel() {
  local arch="$1"
  if [[ "$arch" == "$(host_arch)" ]]; then
    case "$(host_os)" in
      darwin) echo hvf; return ;;
      linux) [[ -w "${_PMM_KVM_DEV:-/dev/kvm}" ]] && { echo kvm; return; } ;;
    esac
  fi
  echo tcg
}

# Say, once, why a guest of the host's own arch is emulated. qemu_accel falls back to TCG when
# the accelerator cannot be used, which on Linux is /dev/kvm missing or not writable (a user
# outside the kvm group), and a build then takes ten times as long with only "(tcg)" to say so.
# A guest of another arch is TCG by design and is not mentioned.
QEMU_ACCEL_WARNED=false
qemu_accel_warn() {
  local arch="$1" dev="${_PMM_KVM_DEV:-/dev/kvm}"
  [[ "$arch" == "$(host_arch)" && "$(qemu_accel "$arch")" == tcg ]] || return 0
  ! $QEMU_ACCEL_WARNED || return 0
  QEMU_ACCEL_WARNED=true
  if [[ -e "$dev" ]]; then
    warn "$dev is not writable by $(id -un), so this $arch guest is emulated (tcg): about ten times slower. Join the kvm group (ppm install anfs/pmm-network, or: sudo usermod -aG kvm $(id -un)) and log in again"
  else
    warn "$dev is missing, so this $arch guest is emulated (tcg): about ten times slower. Turn virtualization on in the firmware, or nested virtualization in the hypervisor this host runs under"
  fi
}

# Set FW_CODE and FW_VARS (the vars template) for an arm64 guest; fails when none is installed.
# QEMU 11 names the vars template edk2-aarch64-vars.fd (before: edk2-arm-vars.fd)
qemu_firmware() {
  local share
  share="$(cd "$(dirname "$(command -v qemu-system-aarch64 2>/dev/null || echo /usr/bin/x)")/.." 2>/dev/null && pwd)/share/qemu"
  local pair
  for pair in \
      "${_PMM_FW_CODE:-}|${_PMM_FW_VARS:-}" \
      "$share/edk2-aarch64-code.fd|$share/edk2-aarch64-vars.fd" \
      "$share/edk2-aarch64-code.fd|$share/edk2-arm-vars.fd" \
      "/usr/share/AAVMF/AAVMF_CODE.fd|/usr/share/AAVMF/AAVMF_VARS.fd" \
      "/usr/share/edk2/aarch64/QEMU_EFI-pflash.raw|/usr/share/edk2/aarch64/vars-template-pflash.raw" \
      "/usr/share/qemu/edk2-aarch64-code.fd|/usr/share/qemu/edk2-aarch64-vars.fd" \
      "/usr/share/qemu/edk2-aarch64-code.fd|/usr/share/qemu/edk2-arm-vars.fd"; do
    FW_CODE="${pair%%|*}" FW_VARS="${pair#*|}"
    [[ -n "$FW_CODE" && -f "$FW_CODE" && -f "$FW_VARS" ]] && return 0
  done
  return 1
}

# A fresh UEFI vars file for an arm64 disk (nothing for amd64)
# Usage: efivars_new <arch> <dest>
efivars_new() {
  [[ "$1" == arm64 ]] || return 0
  qemu_firmware || die "no aarch64 UEFI firmware found (ppm install anfs/qemu)"
  cp "$FW_VARS" "$2"
  chmod u+w "$2"
}

# The console device of a guest's kernel
qemu_console() { [[ "$1" == arm64 ]] && echo ttyAMA0 || echo ttyS0; }

# Fill QEMU_ARGV with the machine for a guest: accel, cpu, memory, firmware, the disk, rng, nics.
# The user-mode nic forwards 127.0.0.1:<ssh port> to the guest's 22; with no port there is none.
# QEMU_NESTED=true gives the guest virtualization of its own (nested:, nested_check says whether
# the host can): an arm64 guest's machine gets EL2 (virtualization=on); an amd64 guest's -cpu host,
# which every kvm guest has, carries VMX or SVM through when kvm's nested is on. QEMU_MAC, when
# set, is its MAC. QEMU_NICS, when set, holds more nics (qemu_nic_bridge), which
# follow it: with no user-mode nic the first of them is the guest's first interface.
# Usage: qemu_argv <arch> <cpus> <memory MB> <disk> <efivars|""> <ssh port|""> [hostfwd host:guest...]
qemu_argv() {
  local arch="$1" cpus="$2" mem="$3" disk="$4" vars="$5" port="$6" accel cpu fwd f
  shift 6
  accel=$(qemu_accel "$arch")
  [[ "$accel" == tcg ]] && cpu=max || cpu=host
  QEMU_ARGV=("$(qemu_bin "$arch")")
  case "$arch" in
    arm64) QEMU_ARGV+=(-machine "virt,highmem=on$([[ "${QEMU_NESTED:-}" != true ]] || echo ,virtualization=on)") ;;
    amd64) QEMU_ARGV+=(-machine q35) ;;
  esac
  if [[ "$accel" == tcg ]]; then QEMU_ARGV+=(-accel tcg,thread=multi)
  else QEMU_ARGV+=(-accel "$accel")
  fi
  QEMU_ARGV+=(-cpu "$cpu" -smp "$cpus" -m "$mem")
  if [[ "$arch" == arm64 ]]; then
    qemu_firmware || die "no aarch64 UEFI firmware found (ppm install anfs/qemu)"
    QEMU_ARGV+=(-drive "if=pflash,format=raw,readonly=on,file=$FW_CODE"
                -drive "if=pflash,format=raw,file=$vars")
  fi
  QEMU_ARGV+=(-drive "file=$disk,format=qcow2,if=virtio"
              -device virtio-rng-pci)
  if [[ -n "$port" ]]; then
    fwd="hostfwd=tcp:127.0.0.1:$port-:22"
    for f in "$@"; do fwd+=",hostfwd=tcp:127.0.0.1:${f%%:*}-:${f#*:}"; done
    QEMU_ARGV+=(-netdev "user,id=net0,$fwd" -device "virtio-net-pci,netdev=net0${QEMU_MAC:+,mac=$QEMU_MAC}")
  fi
  QEMU_ARGV+=("${QEMU_NICS[@]}" -display none)
}

# --- nested virtualization ----------------------------------------------------------------------
# A machine with nested: true runs hypervisors of its own (a Proxmox node, anfs-whxu's lab). What
# the host needs:
#   Linux, amd64 (kvm): -cpu host, and kvm_intel's or kvm_amd's nested parameter on
#     (/sys/module/kvm_*/parameters/nested: Y or 1; the default on current kernels, AMD's for long)
#   Linux, arm64 (kvm): the kernel booted with kvm-arm.mode=nested (Linux 6.16+, a CPU with
#     FEAT_NV2: Armv8.4 and later; not an RPi 5's Cortex-A76), and virtualization=on
#   macOS (hvf): QEMU 11.1 or later (hvf's nested virtualization and vGIC landed in 11.1,
#     2026-08), macOS 15 (Apple's EL2 API) and an M3 or later; virtualization=on. An Intel Mac's
#     hvf has none
#   tcg (an emulated guest): refused; nested guests under emulation are of no use
# _PMM_SYS_MODULE, _PMM_PROC_CMDLINE, _PMM_HOST_CPU and _PMM_MACOS_VERSION stand in for the host's
# own (tests).

# The host's CPU, as the OS names it (Apple M3 Max)
host_cpu() {
  if [[ -n "${_PMM_HOST_CPU:-}" ]]; then echo "$_PMM_HOST_CPU"; return; fi
  case "$(host_os)" in
    darwin) sysctl -n machdep.cpu.brand_string 2>/dev/null || echo unknown ;;
    *) sed -n 's/^model name[[:space:]]*:[[:space:]]*//p' /proc/cpuinfo 2>/dev/null | head -n 1 ;;
  esac
}

# macOS's version (15.5)
macos_version() {
  if [[ -n "${_PMM_MACOS_VERSION:-}" ]]; then echo "$_PMM_MACOS_VERSION"; return; fi
  sw_vers -productVersion 2>/dev/null || echo 0
}

# The version of the qemu that runs <arch> guests (11.1.4)
qemu_version() {
  "$(qemu_bin "$1")" --version 2>/dev/null | sed -n 's/^QEMU emulator version \([0-9][0-9.]*\).*/\1/p' | head -n 1
}

# True when version <a> is at least <b> (major.minor)
ver_ge() {
  local a="$1" b="$2" am an bm bn
  am=${a%%.*}; an=${a#*.}; an=${an%%.*}; [[ "$a" == *.* ]] || an=0
  bm=${b%%.*}; bn=${b#*.}; bn=${bn%%.*}; [[ "$b" == *.* ]] || bn=0
  [[ "$am" =~ ^[0-9]+$ && "$an" =~ ^[0-9]+$ ]] || return 1
  (( am > bm || (am == bm && an >= bn) ))
}

# Whether this host can give an <arch> guest nested virtualization. Prints why not (and the fix)
# and fails; prints nothing when it can.
nested_check() {
  local arch="$1" dev="${_PMM_KVM_DEV:-/dev/kvm}" sys="${_PMM_SYS_MODULE:-/sys/module}" m f v chip n
  case "$(qemu_accel "$arch")" in
    tcg)
      if [[ "$arch" != "$(host_arch)" ]]; then
        echo "an $arch guest on an $(host_arch) host is emulated (tcg), and nested virtualization needs the host's own (kvm or hvf)"
      else
        echo "this $arch guest would be emulated (tcg): $dev is missing or not writable, and nested virtualization needs kvm"
      fi
      return 1 ;;
    kvm)
      if [[ "$arch" == arm64 ]]; then
        grep -qw 'kvm-arm.mode=nested' "${_PMM_PROC_CMDLINE:-/proc/cmdline}" 2>/dev/null && return 0
        echo "the host's kernel was not booted with kvm-arm.mode=nested: add it to the kernel's command line (GRUB_CMDLINE_LINUX in /etc/default/grub, then sudo update-grub) and reboot. It needs Linux 6.16 or later and a CPU with FEAT_NV2 (Armv8.4+; an RPi 5's Cortex-A76 has none)"
        return 1
      fi
      for m in kvm_intel kvm_amd; do
        f="$sys/$m/parameters/nested"
        [[ -f "$f" ]] || continue
        v=$(cat "$f" 2>/dev/null)
        case "$v" in Y|y|1) return 0 ;; esac
        echo "$m's nested is off ($f is $v): echo 'options $m nested=1' | sudo tee /etc/modprobe.d/kvm.conf, then reload it with no VMs running (sudo modprobe -r $m && sudo modprobe $m) or reboot"
        return 1
      done
      echo "neither kvm_intel nor kvm_amd is loaded ($sys): is virtualization (VT-x, or AMD's SVM Mode) on in the firmware?"
      return 1 ;;
    hvf)
      if [[ "$arch" != arm64 ]]; then
        echo "hvf on an Intel Mac has no nested virtualization"
        return 1
      fi
      chip=$(host_cpu)
      n=""
      [[ "$chip" =~ Apple\ M([0-9]+) ]] && n="${BASH_REMATCH[1]}"
      if [[ -z "$n" ]] || (( n < 3 )); then
        echo "hvf's nested virtualization needs an M3 or later (Apple's EL2 support), and this is $chip"
        return 1
      fi
      v=$(macos_version)
      ver_ge "$v" 15 || { echo "hvf's nested virtualization needs macOS 15 or later, and this is $v"; return 1; }
      v=$(qemu_version "$arch")
      ver_ge "${v:-0}" 11.1 || { echo "hvf's nested virtualization needs QEMU 11.1 or later, and this is ${v:-unknown} (brew upgrade qemu)"; return 1; }
      return 0 ;;
  esac
}

# --- extra disks ---------------------------------------------------------------------------------

# Attach <name>'s extra disks (disks:, made by mach_disks_ensure) as virtio disks, each with its
# name as its serial: the guest finds it at /dev/disk/by-id/virtio-<name>, whatever its order
# Usage: qemu_argv_disks <name> <id>
qemu_argv_disks() {
  local n size fmt f i any=false
  while IFS=$'\t' read -r n _; do [[ -z "$n" ]] || any=true; done < <(mach_disks "$2")
  # The system disk boots first: SeaBIOS boots the first virtio disk by PCI slot, and the extra
  # disks' -device lands before the system disk's -drive if=virtio, so pve1 booted its empty osd
  # disk (anfs-whxu, node2). Unless media or a seed already gave it a bootindex, it gets 0 here.
  if $any; then
    for i in "${!QEMU_ARGV[@]}"; do
      if [[ "${QEMU_ARGV[$i]}" == *",format=qcow2,if=virtio" && "${QEMU_ARGV[$((i - 1))]}" == -drive ]]; then
        QEMU_ARGV[i]="${QEMU_ARGV[$i]%,if=virtio},if=none,id=disk0"
        QEMU_ARGV+=(-device "virtio-blk-pci,drive=disk0,bootindex=0")
        break
      fi
    done
  fi
  while IFS=$'\t' read -r n size fmt; do
    [[ -n "$n" ]] || continue
    f=$(disk_file "$1" "$n" "$fmt")
    [[ -f "$f" ]] || continue
    QEMU_ARGV+=(-drive "file=${f//,/,,},format=$(disk_fmt "$f"),if=none,id=xdisk-$n"
                -device "virtio-blk-pci,drive=xdisk-$n,serial=$n")
  done < <(mach_disks "$2")
}

# Add a nic on a host bridge to QEMU_NICS, through qemu's bridge helper (which must be allowed
# the bridge: /etc/qemu/bridge.conf)
# Usage: qemu_nic_bridge <bridge> <mac>
qemu_nic_bridge() {
  local n=$(( ${#QEMU_NICS[@]} / 4 + 1 ))
  QEMU_NICS+=(-netdev "bridge,id=net$n,br=$1" -device "virtio-net-pci,netdev=net$n,mac=$2")
}

# Add the installer: the ISO as a CD, direct kernel boot with the injected initrd, no reboot
# Usage: qemu_argv_installer <iso> <kernel> <initrd> <append>
qemu_argv_installer() {
  QEMU_ARGV+=(-device virtio-scsi-pci,id=scsi0
              -drive "file=$1,media=cdrom,if=none,id=cd0,readonly=on"
              -device scsi-cd,drive=cd0,bus=scsi0.0
              -kernel "$2" -initrd "$3" -append "$4" -no-reboot)
}

# Add a volume, a virtio-9p share mounted at <guest> once the guest is up (SHARE_TAGS and
# SHARE_GUESTS, in step). Its tag is the guest path's last part (at most 31 characters), made
# unique with a number.
# Usage: qemu_argv_share <host dir> <guest path> <ro: true|false>
qemu_argv_share() {
  local path="$1" guest="$2" ro="" n="${#QEMU_ARGV[@]}" tag base i=1
  [[ "$3" != true ]] || ro=",readonly=on"
  [[ -d "$path" ]] || die "volume: $path is not a directory"
  base=$(vol_tag "$guest")
  tag="$base"
  while [[ " ${SHARE_TAGS[*]-} " == *" $tag "* ]]; do i=$((i + 1)); tag="${base:0:28}$i"; done
  QEMU_ARGV+=(-fsdev "local,id=fs$n,path=${path//,/,,},security_model=none$ro"
              -device "virtio-9p-pci,fsdev=fs$n,mount_tag=$tag")
  SHARE_TAGS+=("$tag") SHARE_GUESTS+=("$guest")
}

# A volume's tag, from its guest path: the last part, what a tag may hold, at most 31 characters
vol_tag() {
  local t
  t=$(basename "$1" | tr -c 'A-Za-z0-9_.\n-' '_')
  [[ -n "$t" && "$t" != / && "$t" != _ ]] || t=root
  echo "${t:0:31}"
}

# The serial console (and the monitor off), or the terminal with --console. The console is a
# socket beside the QMP one (qemu_serial_sock: <name>.serial for <name>.qmp) whose output qemu
# also writes to <serial log>, so the log is kept as it was and something can type into the
# console (an installer kind: ANFS_INSTALL_SERIAL). Nobody connected, the output still reaches
# the log (anfs-3oay).
# Usage: qemu_argv_io <console:true|false> <serial log> <qmp socket>
qemu_argv_io() {
  local ser
  if [[ "$1" == true ]]; then QEMU_ARGV+=(-serial mon:stdio)
  else
    ser=$(qemu_serial_sock "$3")
    rm -f "$ser"
    QEMU_ARGV+=(-monitor none
                -chardev "socket,id=ser0,path=${ser//,/,,},server=on,wait=off,logfile=${2//,/,,}"
                -serial chardev:ser0)
  fi
  QEMU_ARGV+=(-qmp "unix:$3,server=on,wait=off")
}

# The serial console's socket of the VM whose QMP socket is <qmp socket>
qemu_serial_sock() { echo "${1%.qmp}.serial"; }

# Send one QMP command; prints the reply
qmp() {
  local sock="$1" cmd="$2"
  [[ -S "$sock" ]] || return 1
  printf '{"execute":"qmp_capabilities"}\n{"execute":"%s"}\n' "$cmd" | socat -t2 - "UNIX-CONNECT:$sock" 2>/dev/null
}

# Run QMP commands (each a JSON line) in one session, in order. The replies (not the greeting, not
# events) go into QMP_OUT, one per line, the capabilities' first. Fails when the socket is not
# there, a reply is an error (its desc in QMP_ERR), or one is missing
# Usage: qmp_do <qmp socket> <json>...
qmp_do() {
  local sock="$1" out
  shift
  QMP_OUT="" QMP_ERR=""
  [[ -S "$sock" ]] || { QMP_ERR="no QMP socket"; return 1; }
  out=$({ printf '{"execute":"qmp_capabilities"}\n'; printf '%s\n' "$@"; } |
        socat -t5 - "UNIX-CONNECT:$sock" 2>/dev/null) || true
  QMP_OUT=$(grep -E '^\{"(return|error)"' <<< "$out" || true)
  if grep -q '^{"error"' <<< "$QMP_OUT"; then
    QMP_ERR=$(grep -m1 '^{"error"' <<< "$QMP_OUT" | yq -p json -r '.error.desc // "error"' 2>/dev/null) || QMP_ERR=error
    return 1
  fi
  [[ "$(grep -c . <<< "$QMP_OUT")" -eq $(($# + 1)) ]] || { QMP_ERR="no reply from qemu"; return 1; }
}

# A JSON string of <text>
json_str() {
  local s="${1//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '"%s"' "$s"
}

# Wait up to <secs> for <pid> to exit
wait_exit() {
  local pid="$1" secs="$2" i
  for ((i = 0; i < secs; i++)); do
    pid_alive "$pid" || return 0
    sleep 1
  done
  ! pid_alive "$pid"
}

# Stop a VM: the guest's own poweroff over ssh (when <ssh-fn> is given), then ACPI powerdown
# through QMP, then QMP quit, then SIGKILL — each only if the one before didn't end it. The waits
# are PMM_DOWN_TIMEOUT's (the poweroff: 60 s unless set) and PMM_DOWN_ACPI_TIMEOUT's (ACPI: 30 s),
# a machine's down: (mach_down_limits)
# Usage: qemu_stop <pid> <qmp socket> [ssh-poweroff function and args...]
qemu_stop() {
  local pid="$1" sock="$2"
  shift 2
  pid_alive "$pid" || return 0
  if [[ $# -gt 0 ]]; then
    "$@" >/dev/null 2>&1 || true
    wait_exit "$pid" "${PMM_DOWN_TIMEOUT:-60}" && return 0
  fi
  qmp "$sock" system_powerdown >/dev/null || true
  wait_exit "$pid" "${PMM_DOWN_ACPI_TIMEOUT:-30}" && return 0
  qmp "$sock" quit >/dev/null || true
  wait_exit "$pid" 5 && return 0
  kill -9 "$pid" 2>/dev/null || true
  wait_exit "$pid" 5 || true
}

# Create a qcow2 disk, or a raw one (or an overlay on <backing>)
# Usage: disk_create <path> <size> [qcow2|raw] | disk_overlay <path> <backing>
disk_create()  { qemu-img create -q -f "${3:-qcow2}" "$1" "$2"; }
disk_overlay() { qemu-img create -q -f qcow2 -b "$2" -F qcow2 "$1"; }
