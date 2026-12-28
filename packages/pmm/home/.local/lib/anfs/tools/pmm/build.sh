#!/usr/bin/env bash
# pmm library: building images; the image build command. Sourced by ~/.local/bin/pmm; functions only.
#
# A root image (no from:) is installed from its ISO: the kernel and initrd are read out of the ISO,
# the rendered answer file (and the image's public key) are appended to the initrd as one more
# cpio archive — the kernel unpacks every archive it is given — and the installer runs unattended
# until it powers the VM off. A Proxmox VE root (distro: proxmox) boots a derived ISO with its
# answer embedded instead (proxmox.sh). A root with installer: <kind> boots the ISO as it is and
# its kind does the install (install.sh); it has no login of pmm's, so its build ends there: no
# ssh, no steps, no finalize. A root from a distro's cloud image (cloud_image:) starts as a copy
# of it, and every boot of it and of what is built on it has a NoCloud seed with pmm's login
# (cloudinit.sh). A child image (from:) starts as a qcow2 overlay on its parent's build instead. Both then boot from disk, have each provision step run by its provisioner
# (provision.sh), run pmm's finalize step, shut down, and are registered under a key hashing
# everything that went into them.

PMM_IMAGE_BUILD_VERSION=pmm-image-build-v1

# The cache key of <id>'s build for <arch> (its parent must be built: its key is part of this one).
# Of image.yml it leaves out what this arch's build does not read, or reads another way:
# description, machine:, timeouts:, the arch list, and iso: and cloud_image: (the ids; this arch's
# ISO or cloud image is in the key by its pinned sum, so another arch's, or a renamed id, changes
# nothing). A step is in it
# as what its provisioner's fingerprint names (key_steps). Fails with 1 when the parent has no
# build, with 2 (and why, on stderr) when a step has no provisioner or its fingerprint fails.
build_key() { _image_key "$1" "$2" build; }

# The resource key of <id> for <arch>: what build_key hashes, but with the parent's resource
# key where build_key has its build's. It needs no build, so two hosts with the same resources
# (the whole from: chain) agree on it whatever each has built: `image export` writes it in the
# manifest and `image import` compares it with its own (image-transfer.sh). A root's is its
# build key. Fails with 2 when a step has no provisioner or a from: does not resolve.
def_key() { _image_key "$1" "$2" def; }

_image_key() {
  local id="$1" arch="$2" mode="$3" dir parent pkey steps f
  dir=$(img_dir "$id")
  parent=$(img_parent "$id" 2>/dev/null) || parent=""
  if [[ -n "$parent" && "$mode" == def ]]; then
    [[ "$parent" != \?* ]] || return 2
    pkey=$(def_key "$parent" "$arch") || return $?
  elif [[ -n "$parent" ]]; then
    pkey=$(meta_get "$(img_bname "$parent")" "$arch" .cache_key)
    [[ -n "$pkey" ]] || return 1
  fi
  steps=$(key_steps "$id" "$arch") || return 2
  local inst=""
  if [[ -z "$parent" && -n "$(img_installer "$id")" ]]; then
    inst=$(key_installer "$id" "$arch") || return 2
  fi
  {
    echo "$PMM_IMAGE_BUILD_VERSION"
    yq -o=json -I0 'del(.description, .machine, .iso, .cloud_image, .arch, .timeouts) | sort_keys(..)' "$dir/image.yml"
    echo "arch $arch"
    if [[ -z "$parent" ]] && img_cloud "$id"; then
      echo "cloud_image $(iso_sha256 "$(img_cloud_id "$id" "$arch")" "$arch")"
    elif [[ -z "$parent" ]]; then
      echo "iso $(iso_sha256 "$(img_iso_id "$id" "$arch")" "$arch")"
      f=$(img_answer_file "$id") && [[ -f "$f" ]] && echo "answer $(_sha256 < "$f")"
      # a proxmox root's login is pmm's first-boot script, on its ISO
      [[ "$(img_get "$id" .distro)" != proxmox ]] || echo "first-boot $(_sha256 < "$(proxmox_first_boot)")"
      # an installer root's kind, and what its fingerprint names
      [[ -z "$inst" ]] || printf '%s\n' "$inst"
    elif [[ "$mode" == def ]]; then
      echo "parent-definition $pkey"
    else
      echo "parent $pkey"
    fi
    [[ -z "$steps" ]] || printf '%s\n' "$steps"
    if [[ -d "$dir/files" ]]; then
      # a link is copied as one (push is tar), so it is its target's name
      (cd "$dir/files" && find . \( -type f -o -type l \) | LC_ALL=C sort | while IFS= read -r f; do
        if [[ -L "$f" ]]; then echo "file $f -> $(readlink "$f")"; else echo "file $f $(_sha256 < "$f")"; fi
      done)
    fi
    # an installer image has no finalize step: it is never booted over ssh
    [[ -n "$inst" ]] || echo "finalize $(_sha256 < "$(img_finalize)")"
  } | _sha256 | cut -c1-16
}

# The kernel and initrd inside an installer ISO, and the kernel command line
# Usage: installer_paths <distro> <arch>   (sets INST_KERNEL, INST_INITRD)
installer_paths() {
  case "$1:$2" in
    debian:arm64) INST_KERNEL=install.a64/vmlinuz INST_INITRD=install.a64/initrd.gz ;;
    debian:amd64) INST_KERNEL=install.amd/vmlinuz INST_INITRD=install.amd/initrd.gz ;;
    fedora:*)     INST_KERNEL=images/pxeboot/vmlinuz INST_INITRD=images/pxeboot/initrd.img ;;
    *) die "no installer for distro '$1' on $2" ;;
  esac
}

# The ISO's volume label (the ISO 9660 primary descriptor, sector 16, offset 40), escaped for
# Anaconda's inst.stage2=hd:LABEL=
iso_label() {
  dd if="$1" bs=1 skip=$((16 * 2048 + 40)) count=32 2>/dev/null | sed 's/ *$//; s/ /\\x20/g'
}

installer_append() {
  local distro="$1" arch="$2" iso="$3" con
  con=$(qemu_console "$arch")
  case "$distro" in
    debian) echo "auto=true priority=critical preseed/file=/preseed.cfg console=$con,115200n8 ---" ;;
    fedora) echo "inst.ks=file:/ks.cfg inst.stage2=hd:LABEL=$(iso_label "$iso") inst.text console=$con" ;;
  esac
}

# What a build boots with, and its disk's size (image.yml's build:): its own value, else its
# root's, else the default
# Usage: img_setting <id> <.build.cpus|.build.memory|.build.disk> <default>
img_setting() {
  local id="$1" path="$2" def="$3" v
  v=$(img_get "$id" "$path")
  [[ -n "$v" ]] || v=$(img_get "$(img_root "$id")" "$path" "$def")
  echo "$v"
}

# --- the build ----------------------------------------------------------------------------------

BUILD_PID="" BUILD_W="" BUILD_PART=""

_build_cleanup() {
  [[ -n "$BUILD_PID" ]] && pid_alive "$BUILD_PID" && { kill "$BUILD_PID" 2>/dev/null; sleep 1; kill -9 "$BUILD_PID" 2>/dev/null; }
  [[ -n "$BUILD_PART" ]] && rm -f "$BUILD_PART"
  [[ -n "$BUILD_W" ]] && rm -rf "$BUILD_W"
  BUILD_PID="" BUILD_W="" BUILD_PART=""
}

cmd_image_build() {
  local force=${CLI_OPT[force]:-false} arch="${CLI_OPT[arch]:-}" console=${CLI_OPT[console]:-false}
  local test=${CLI_OPT[test]:-false} arg
  ANFS_PMM_IMAGE_VERBOSE=${CLI_OPT[verbose]:-false}
  ! anfs_verbose || ANFS_PMM_IMAGE_VERBOSE=true
  local -a specs=("$@")
  local id a
  ! plan_dry || plan_head "$(plan_cmd "$@")"
  for arg in "${specs[@]}"; do
    id=$(img_canon_or_die "$arg")
    validate_image_quiet "$id" || anfs_die_next "pmm image validate $id" "$id does not validate"
    a=$(img_pick_arch "$id" "$arch")
    if plan_dry; then
      plan_title "Build $id ($a)"
      plan_build "$id" "$a" "$force"
      ! $test || plan_line test "$id ($a): test.sh on the result, in a throwaway copy of the build"
      continue
    fi
    build_one "$id" "$a" "$force" "$console"
    $test && test_one "$id" "$a"
  done
  ! plan_dry || plan_tail
  return 0
}

# Build <id> for <arch> unless its build is current; parents first
# Usage: build_one <id> <arch> <force> <console>
build_one() {
  local id="$1" arch="$2" force="$3" console="$4"
  local name parent key on rc=0
  name=$(img_bname "$id")
  parent=$(img_parent "$id") || parent=""
  # an imported build of this resource is current: its parents need no build here
  if ! $force && build_imported_current "$id" "$arch"; then
    echo "$id ($arch) is up to date ($(meta_get "$name" "$arch" .cache_key), imported)"
    return 0
  fi
  [[ -z "$parent" ]] || build_one "$parent" "$arch" false "$console"

  key=$(build_key "$id" "$arch") || rc=$?
  case $rc in
    0) ;;
    1) die "$id: its parent has no $arch build" ;;
    *) anfs_die_next "pmm image validate $id" "$id: no build key" ;;
  esac
  if ! $force && build_present "$name" "$arch" "$key" "$(img_backend "$id")"; then
    # the build is there, whichever record names it: the key is everything that went into it
    if [[ "$(meta_get "$name" "$arch" .cache_key)" != "$key" || "$(meta_get "$name" "$arch" .id)" != "$id" ]]; then
      build_adopt "$id" "$arch" "$key" "$parent"
    fi
    echo "$id ($arch) is up to date ($key)"
    return 0
  fi
  # -f builds the same key again, and the new disk takes the place of the one that is there:
  # never under a machine or another image's build, which are overlays on it
  if [[ "$(img_backend "$id")" == qemu && -f "$(meta_dir "$name" "$arch")/$key.qcow2" ]]; then
    on=$( { holders_of "$(img_name "$id")" "$arch" "$key"; dependents_of_disk "$(meta_dir "$name" "$arch")/$key.qcow2"; } | paste -sd' ' -)
    [[ -z "$on" ]] || die "$id ($arch): $on built on, or running from, its build $key; remove them first (-f replaces the disk)"
  fi

  case "$(img_backend "$id")" in
    qemu) qemu_accel_warn "$arch"
          _build_qemu "$id" "$arch" "$key" "$parent" "$console" ;;
    tart) tart_build "$id" "$arch" "$key" ;;
  esac
}

_build_qemu() {
  local id="$1" arch="$2" key="$3" parent="$4" console="$5"
  local bname user sshkey="" cpus mem size dir logs port sock vars start rc=0 distro iso timeout grow
  local nologin=false
  bname=$(img_bname "$id")
  user=$(img_user "$id")
  # an installer image has no login of pmm's: no key is made for it
  [[ -n "$(img_installer "$id")" ]] && nologin=true || sshkey=$(img_key "$id")
  cpus=$(img_setting "$id" .build.cpus 2)
  mem=$(img_setting "$id" .build.memory 2048)
  size=$(img_setting "$id" .build.disk 20G)
  dir=$(meta_dir "$bname" "$arch")
  logs="$ANFS_PMM_STATE_HOME/logs/$bname-$arch"
  mkdir -p "$dir" "$logs" "$ANFS_PMM_STATE_HOME/build"

  BUILD_W="$ANFS_PMM_STATE_HOME/build/$bname-$arch"
  if [[ -f "$BUILD_W/pid" ]] && pid_alive "$(cat "$BUILD_W/pid")"; then
    BUILD_W=""
    die "$id ($arch) is already being built"
  fi
  rm -rf "$BUILD_W"
  mkdir -p "$BUILD_W"
  BUILD_PART="$dir/$key.qcow2.part"
  anfs_on_exit _build_cleanup
  trap 'exit 130' INT TERM
  port=$(free_port)
  echo "$port" > "$BUILD_W/port"
  sock="$(sock_dir)/.build-$bname-$arch.qmp"
  vars="$BUILD_W/efivars.fd"
  start=$(date +%s)

  echo "Building $id ($arch): $key"
  if [[ -z "$parent" ]] && img_cloud "$id"; then
    # A distro's cloud image: a copy of it is the disk (the store's file is never a backing
    # file), grown to the build's size; cloud-init grows the filesystem at its first boot
    local src
    src=$(cloud_fetch "$id" "$arch")
    echo "From $(basename "$src")"
    qemu-img convert -q -O qcow2 "$src" "$BUILD_PART" || die "could not copy $(tilde "$src")"
    qemu-img resize -q "$BUILD_PART" "$size" || die "could not grow the disk to $size"
    efivars_new "$arch" "$vars"
  elif [[ -z "$parent" ]] && $nologin; then
    # installer: <kind>: the ISO as it is, and the kind does the install (install.sh)
    inst_build "$id" "$arch" "$cpus" "$mem" "$size" "$vars" "$port" "$sock" "$logs" "$console"
  elif [[ -z "$parent" && "$(img_distro "$id")" == proxmox ]]; then
    # Proxmox VE: a derived ISO with the answer and pmm's first-boot script in it, booted as a CD
    local piso
    iso=$(iso_fetch "$id" "$arch")
    tpl_load "$id" "$arch" "$sshkey.pub"
    piso=$(proxmox_iso "$id" "$arch" "$iso" "$BUILD_W") || die "could not prepare the installer ISO"
    [[ -f "$piso" ]] || die "the installer ISO is not a file: $piso"
    disk_create "$BUILD_PART" "$size"
    efivars_new "$arch" "$vars"
    qemu_argv "$arch" "$cpus" "$mem" "$BUILD_PART" "$vars" "$port"
    qemu_argv_cd "$piso"
    qemu_argv_io "$console" "$logs/install.log" "$sock"
    timeout=$(img_get "$id" .timeouts.install "$ANFS_PMM_IMAGE_INSTALL_TIMEOUT")
    echo "Installing proxmox ($(qemu_accel "$arch")); log: $(tilde "$logs/install.log")"
    "${QEMU_ARGV[@]}" &
    BUILD_PID=$!
    echo "$BUILD_PID" > "$BUILD_W/pid"
    _wait_installer "$BUILD_PID" "$timeout" "$logs/install.log" "$console" || rc=$?
    BUILD_PID=""
    [[ $rc -eq 0 ]] || die "the installer failed (exit $rc); see $(tilde "$logs/install.log")"
    echo "Installed in $(( $(date +%s) - start ))s"
  elif [[ -z "$parent" ]]; then
    distro=$(img_distro "$id")
    iso=$(iso_fetch "$id" "$arch")
    installer_paths "$distro" "$arch"
    bsdtar -xf "$iso" -C "$BUILD_W" "$INST_KERNEL" "$INST_INITRD"
    chmod -R u+w "$BUILD_W"
    mkdir -p "$BUILD_W/inject/pmm"
    tpl_load "$id" "$arch" "$sshkey.pub"
    case "$distro" in
      debian) render "$(img_answer_file "$id")" > "$BUILD_W/inject/preseed.cfg" ;;
      fedora) render "$(img_answer_file "$id")" > "$BUILD_W/inject/ks.cfg" ;;
    esac
    cp "$sshkey.pub" "$BUILD_W/inject/pmm/authorized_keys"
    ( cd "$BUILD_W/inject" && find . -mindepth 1 | COPYFILE_DISABLE=1 \
        bsdtar --format newc --uid 0 --gid 0 --uname root --gname root -cf - -T - ) | gzip -9n > "$BUILD_W/inject.cpio.gz"
    cat "$BUILD_W/$INST_INITRD" "$BUILD_W/inject.cpio.gz" > "$BUILD_W/initrd"

    disk_create "$BUILD_PART" "$size"
    efivars_new "$arch" "$vars"
    qemu_argv "$arch" "$cpus" "$mem" "$BUILD_PART" "$vars" "$port"
    qemu_argv_installer "$iso" "$BUILD_W/$INST_KERNEL" "$BUILD_W/initrd" "$(installer_append "$distro" "$arch" "$iso")"
    qemu_argv_io "$console" "$logs/install.log" "$sock"
    timeout=$(img_get "$id" .timeouts.install "$ANFS_PMM_IMAGE_INSTALL_TIMEOUT")
    echo "Installing $distro ($(qemu_accel "$arch")); log: $(tilde "$logs/install.log")"
    "${QEMU_ARGV[@]}" &
    BUILD_PID=$!
    echo "$BUILD_PID" > "$BUILD_W/pid"
    _wait_installer "$BUILD_PID" "$timeout" "$logs/install.log" "$console" || rc=$?
    BUILD_PID=""
    [[ $rc -eq 0 ]] || die "the installer failed (exit $rc); see $(tilde "$logs/install.log")"
    echo "Installed in $(( $(date +%s) - start ))s"
  else
    local pdisk
    pdisk=$(build_disk "$(img_bname "$parent")" "$arch") || die "$parent has no $arch build"
    disk_overlay "$BUILD_PART" "$pdisk"
    [[ "$arch" == arm64 ]] && { cp "${pdisk%.qcow2}-efivars.fd" "$vars"; chmod u+w "$vars"; }
    # its own build.disk grows the overlay (anfs-bc22); none is its parent's size. A cloud image's
    # cloud-init grows the root partition and filesystem at the boot below (growpart, every boot);
    # one installed from an ISO has its partitions grown by a provision step, if at all
    grow=$(img_get "$id" .build.disk)
    if [[ -n "$grow" ]]; then
      qemu-img resize -q "$BUILD_PART" "$grow" ||
        die "could not grow the disk to $grow (build.disk): a disk does not shrink below its parent's ($parent)"
      echo "Disk grown to $grow"
      img_cloud "$id" || echo "note: $id installs from an ISO: its partitions are not grown (a provision step grows them)"
    fi
  fi

  # Boot the installed disk and provision it. A cloud image's gets pmm's login from a seed, as
  # every boot of it does (cloudinit.sh); this build's own instance. An installer image has no
  # login of pmm's: its build is the install (install.sh)
  if ! $nologin; then
    qemu_argv "$arch" "$cpus" "$mem" "$BUILD_PART" "$vars" "$port"
    if img_cloud "$id"; then
      img_seed "$id" "$BUILD_W" "pmm-build-$(seed_hostname "$bname")-$arch-$key" "$sshkey.pub"
      qemu_argv_seed "$BUILD_W/seed.iso" "$BUILD_PART"
    fi
    qemu_argv_io false "$logs/boot.log" "$sock"
    "${QEMU_ARGV[@]}" &
    BUILD_PID=$!
    echo "$BUILD_PID" > "$BUILD_W/pid"
    echo "Booting; waiting for ssh"
    wait_ssh "$sshkey" "$port" "$user" "$(img_get "$id" .timeouts.ssh "$ANFS_PMM_IMAGE_SSH_TIMEOUT")" "$BUILD_PID" ||
      die "no ssh; see $(tilde "$logs/boot.log")"

    # From here to the shutdown the guest is reached the way a provisioner reaches it
    guest_ssh_qemu "$BUILD_W/guest" "$sshkey" "$port" "$user"
    prov_image_env "$id" "$arch"
    PROV_ENV+=("${GUEST_ENV[@]}")
    if [[ -z "$parent" ]] && ! img_cloud "$id"; then
      local extra
      extra=$(img_list "$id" .user.authorized_keys)
      [[ -z "$extra" ]] || printf '%s\n' "$extra" | "$GUEST_DIR/exec" sh -c "cat >> ~$user/.ssh/authorized_keys"
    fi
    : > "$logs/provision.log"
    provision_steps "$id" "$logs/provision.log"
    _provision "$logs/provision.log" finalize prov_run "$(img_finalize)"

    echo "Shutting down"
    if img_cloud "$id"; then qemu_stop "$BUILD_PID" "$sock" ssh_poweroff_unkey "$sshkey" "$port" "$user"
    else qemu_stop "$BUILD_PID" "$sock" ssh_poweroff "$sshkey" "$port" "$user"
    fi
    wait "$BUILD_PID" 2>/dev/null || true
    BUILD_PID=""
  fi

  mv "$BUILD_PART" "$dir/$key.qcow2"
  BUILD_PART=""
  [[ -f "$vars" ]] && mv "$vars" "$dir/$key-efivars.fd"
  meta_write_build "$id" "$arch" "$key" "$parent"
  _build_cleanup
  anfs_on_exit ''; trap - INT TERM
  rm -f "$sock" "$(qemu_serial_sock "$sock")"
  echo "Built $id ($arch) in $(( $(date +%s) - start ))s: $(tilde "$dir/$key.qcow2")"
}

# Run one provisioning step (a command that runs it against the guest): its output goes to <log>
# (and the terminal with -v); on failure the end of the log is shown and the build stops
# Usage: _provision <log> <label> <command...>
_provision() {
  local log="$1" label="$2" start rc=0
  shift 2
  start=$(date +%s)
  printf '  %s' "$label"
  echo "== $label" >> "$log"
  if [[ "${ANFS_PMM_IMAGE_VERBOSE:-false}" == true ]]; then
    echo
    set +e; "$@" | tee -a "$log"; rc=${PIPESTATUS[0]}; set -e
  else
    "$@" >> "$log" 2>&1 || rc=$?
  fi
  if [[ $rc -ne 0 ]]; then
    echo " failed (exit $rc)"
    tail -n 10 "$log" | sed 's/^/    /' >&2
    die "$label failed; the whole output is in $(tilde "$log")"
  fi
  [[ "${ANFS_PMM_IMAGE_VERBOSE:-false}" == true ]] || echo " ($(( $(date +%s) - start ))s)"
}

# Wait for the installer VM to power off; progress every minute. 124 on timeout.
_wait_installer() {
  local pid="$1" timeout="$2" log="$3" console="$4" start elapsed last=0 rc=0 progress=false
  start=$(date +%s)
  while pid_alive "$pid"; do
    elapsed=$(( $(date +%s) - start ))
    if (( elapsed >= timeout )); then
      warn "the installer is still running after ${timeout}s; stopping it"
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      return 124
    fi
    if [[ "$console" != true ]] && (( elapsed - last >= 60 )); then
      last=$elapsed
      if [[ "${ANFS_PMM_IMAGE_VERBOSE:-false}" == true ]]; then
        # -v: the end of the log too; the installer draws with cursor movements: each escape
        # sequence starts a new line
        (( elapsed > 0 )) && echo "  installing, $((elapsed / 60))m: $(tail -c 4000 "$log" 2>/dev/null | tr '\033\r' '\n\n' |
          sed -E 's/^\[[0-9;?]*[A-Za-z]//' | tr -cd '[:print:]\n' | sed 's/^ *//; s/ *$//' | grep -E '[A-Za-z]{3,}.{9,}' | tail -n1 | cut -c1-70)"
      elif [[ -t 1 ]] && (( elapsed > 0 )); then
        # one line, rewritten in place, on a terminal only (06's A6); never on a pipe
        printf '\r  installing, %sm' "$((elapsed / 60))"
        progress=true
      fi
    fi
    sleep 5
  done
  ! $progress || printf '\r\033[K'
  wait "$pid" || rc=$?
  return $rc
}
