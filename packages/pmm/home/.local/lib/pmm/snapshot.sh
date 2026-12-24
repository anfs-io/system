#!/usr/bin/env bash
# pmm library: snapshots of a machine, and reset. Sourced by ~/.local/bin/pmm; functions only.
#
# A qemu snapshot costs what a tart one does: nothing is copied (qcow2's own copy-on-write, as
# tart's clones are APFS's). Taking one freezes the machine's disk as a layer and the machine goes
# on, on a new empty overlay over it; resetting to one is a new empty overlay over its layer. The
# layers are $PMM_DATA_HOME/snapshots/<name>/.layers/<id>.qcow2, never written again once frozen
# (each names the one under it by its path, as qcow2 does: a move re-points them, snap_repath),
# each beside <id>.parent (the layer it stands on, empty: on the build, or on nothing for a blank
# machine). A snapshot, $PMM_DATA_HOME/snapshots/<name>/<snapshot>/, is disk.qcow2 (a link to its
# layer), its UEFI vars and its copy of the record, which says which build it is on: that keeps
# the build (holders_of, registry.sh, lists it as <name>@<snapshot>). The machine's directory
# says which layer its disk stands on in `layer` (none: on the build). Removing a snapshot
# removes its link; a layer goes when no snapshot and no machine disk stands on it, through
# any chain (snap_gc), so no chain is ever broken and nothing is rebased.
#
# Why overlays and not qcow2's internal snapshots (qemu-img snapshot -c/-a): internal ones live
# inside the machine's disk, so `pmm reset` onto a newer build, which makes a new disk, would
# take them with it, and a snapshot on an old build would have to keep that whole disk; a layer
# is a file that keeps only what changed, stays on its own build, and is dropped by itself.
#
# Snapshots before pmm 0.8 were full copies (a disk.qcow2 file in the snapshot): the first
# snapshot command on the machine makes each one a layer by moving it, at no cost (snap_migrate).
# A tart snapshot is a clone, pmm-<name>-snap-<snapshot>.
#
# A machine's extra disks (disks:, settings.sh) are in its snapshots, so a reset brings back the
# disks a guest's state was taken with (a Ceph OSD or a ZFS pool that disagrees with its node's
# root disk is a broken one). A qcow2 disk is frozen with the root disk, as a layer of the same id,
# <id>+<disk>.qcow2 beside <id>.qcow2, and goes on over a new overlay: free, and gone with its
# layer (snap_gc). A raw disk has no layers: it is copied into the snapshot, disk-<disk>.raw (a
# clone where the filesystem has them: APFS, btrfs, XFS), and copied back by a reset.

# Copy <src> to <dst>, a clone (copy-on-write) where the filesystem can, sparse otherwise
file_clone() {
  if [[ "$(host_os)" == darwin ]]; then cp -c "$1" "$2" 2>/dev/null || cp "$1" "$2"
  else cp --reflink=auto --sparse=always "$1" "$2"
  fi
}

# What a qcow2 file stands on (its backing file), or nothing
disk_backing() {
  qemu-img info --output=json "$1" 2>/dev/null | yq -p json -r '.["backing-filename"] // ""' 2>/dev/null || true
}

# Freeze <name>'s extra disks with its disk, as the layer <id>, into the snapshot <dir>
# Usage: snap_disks_freeze <name> <id> <snapshot dir>
snap_disks_freeze() {
  local name="$1" id="$2" s="$3" f n ld
  ld=$(layer_dir "$name")
  for f in "$(mdir "$name")"/disk-*.qcow2; do
    [[ -f "$f" ]] || continue
    n=${f##*/disk-}; n=${n%.qcow2}
    mv "$f" "$ld/$id+$n.qcow2"
    disk_overlay "$f" "$ld/$id+$n.qcow2" || die "could not make $name's disk $n over its snapshot"
  done
  for f in "$(mdir "$name")"/disk-*.raw; do
    [[ -f "$f" ]] || continue
    file_clone "$f" "$s/${f##*/}" || die "could not copy $name's disk ${f##*/} into its snapshot"
  done
  return 0
}

# <name>'s extra disks as its snapshot (the layer <id>, the snapshot <dir>) has them
# Usage: snap_disks_thaw <name> <id> <snapshot dir>
snap_disks_thaw() {
  local name="$1" id="$2" s="$3" f n d
  d=$(mdir "$name")
  for f in "$(layer_dir "$name")/$id+"*.qcow2; do
    [[ -f "$f" ]] || continue
    n=${f##*/"$id+"}; n=${n%.qcow2}
    disk_overlay "$d/disk-$n.qcow2" "$f" || die "could not make $name's disk $n over its snapshot"
  done
  for f in "$s"/disk-*.raw; do
    [[ -f "$f" ]] || continue
    file_clone "$f" "$d/${f##*/}" || die "could not copy $name's disk ${f##*/} back from its snapshot"
  done
  return 0
}

snap_ok() { [[ "$1" =~ ^[a-z0-9][a-z0-9_.-]*$ ]]; }

# The snapshots of <name>, one per line
mach_snapshots() {
  local d
  if [[ "$(state_get "$1" .backend)" == tart ]]; then
    command -v tart >/dev/null 2>&1 || return 0
    local vms vm base
    base="$(tart_vm "$1")-snap-"
    vms=$(tart_machine_vms "$1") || return 1
    while IFS= read -r vm; do [[ "$vm" != "$base"* ]] || echo "${vm#"$base"}"; done <<< "$vms"
    return 0
  fi
  for d in "$(snap_dir "$1")"/*/; do
    [[ -f "${d}disk.qcow2" ]] && basename "$d"
  done
  return 0
}

# True when <name> has the snapshot <snap>; a listing that failed (tart's) stops pmm, not "no"
snap_has() {
  local snaps
  snaps=$(mach_snapshots "$1") || exit 1
  grep -qx -- "$2" <<< "$snaps"
}

layer_dir() { echo "$(snap_dir "$1")/.layers"; }

# The layer <name>'s snapshot <snap> is (its id), into REPLY
snap_layer() {
  REPLY=$(readlink "$(snap_dir "$1")/$2/disk.qcow2" 2>/dev/null) || REPLY=""
  REPLY=${REPLY##*/}
  REPLY=${REPLY%.qcow2}
}

# Make each of <name>'s snapshots from before pmm 0.8 (a full copy of the disk) a layer: moved,
# not copied, so it costs nothing, and read as every other from then on
snap_migrate() {
  local name="$1" d id ld
  ld=$(layer_dir "$name")
  for d in "$(snap_dir "$name")"/*/; do
    [[ -f "${d}disk.qcow2" && ! -L "${d}disk.qcow2" ]] || continue
    id="$(basename "$d")-$(date -u +%Y%m%dT%H%M%S)-$$-$RANDOM"
    mkdir -p "$ld"
    mv "${d}disk.qcow2" "$ld/$id.qcow2"
    : > "$ld/$id.parent"
    ln -s "../.layers/$id.qcow2" "${d}disk.qcow2"
  done
  return 0
}

# Delete <name>'s layers nothing stands on: neither a snapshot, nor its disk, nor (through
# .parent) a layer one of them stands on. The snapshots' directory goes when it is empty
snap_gc() {
  local name="$1" ld d id f
  local -A keep=()
  local -a todo=()
  ld=$(layer_dir "$name")
  if [[ -d "$ld" ]]; then
    for d in "$(snap_dir "$name")"/*/; do
      [[ -L "${d}disk.qcow2" ]] || continue
      snap_layer "$name" "$(basename "$d")"
      [[ -z "$REPLY" ]] || todo+=("$REPLY")
    done
    [[ ! -s "$(mdir "$name")/layer" ]] || todo+=("$(cat "$(mdir "$name")/layer")")
    while (( ${#todo[@]} )); do
      id=${todo[0]}
      todo=("${todo[@]:1}")
      [[ -n "$id" && -z "${keep[$id]:-}" ]] || continue
      keep[$id]=1
      [[ ! -s "$ld/$id.parent" ]] || todo+=("$(cat "$ld/$id.parent")")
    done
    for f in "$ld"/*.qcow2; do
      [[ -e "$f" ]] || continue
      id=${f##*/}
      id=${id%.qcow2}
      id=${id%%+*}      # an extra disk's layer, <id>+<disk>, goes with its layer <id>
      [[ -n "${keep[$id]:-}" ]] || rm -f "$f" "$ld/$id.parent"
    done
    rmdir "$ld" 2>/dev/null || true
  fi
  rmdir "$(snap_dir "$name")" 2>/dev/null || true
  [[ "$name" != */* ]] || rmdir "$PMM_DATA_HOME/snapshots/${name%%/*}" 2>/dev/null || true
}

# Point <name>'s disk and layers at the layers' paths again, after they moved (mach_rename): a
# qcow2 names what it stands on by its full path. Only the header changes (rebase -u)
snap_repath() {
  local name="$1" ld f id parent
  ld=$(layer_dir "$name")
  for f in "$ld"/*.parent; do
    [[ -f "$f" ]] || continue
    parent=$(cat "$f")
    [[ -n "$parent" ]] || continue
    id=${f##*/}
    qemu-img rebase -q -u -F qcow2 -b "$ld/$parent.qcow2" "$ld/${id%.parent}.qcow2" ||
      die "could not point $name's layer ${id%.parent} at its new place"
  done
  if [[ -s "$(mdir "$name")/layer" ]]; then
    qemu-img rebase -q -u -F qcow2 -b "$ld/$(cat "$(mdir "$name")/layer").qcow2" "$(mdir "$name")/disk.qcow2" ||
      die "could not point $name's disk at its snapshot's layer"
  fi
  # the extra disks' layers and overlays: each on its disk's layer of the id below, when it stands
  # on one at all (a disk added after a snapshot stands on nothing)
  local n under
  for f in "$ld"/*+*.qcow2 "$(mdir "$name")"/disk-*.qcow2; do
    [[ -f "$f" && -n "$(disk_backing "$f")" ]] || continue
    if [[ "$f" == "$ld/"* ]]; then
      id=${f##*/}; n=${id#*+}; n=${n%.qcow2}; id=${id%%+*}
      under=$(cat "$ld/$id.parent" 2>/dev/null)
    else
      n=${f##*/disk-}; n=${n%.qcow2}
      under=$(cat "$(mdir "$name")/layer" 2>/dev/null)
    fi
    [[ -n "$under" && -f "$ld/$under+$n.qcow2" ]] || continue
    qemu-img rebase -q -u -F qcow2 -b "$ld/$under+$n.qcow2" "$f" || die "could not point $name's disk $n at its new place"
  done
  return 0
}

# A new, empty disk for <name> over the layer <id>, which it then stands on. qemu-img takes the
# layer's size, so a disk grown with disk: stays grown
snap_overlay() {
  local name="$1" id="$2" d
  d=$(mdir "$name")
  disk_overlay "$d/disk.qcow2" "$(layer_dir "$name")/$id.qcow2" || die "could not make $name's disk over its snapshot"
  printf '%s\n' "$id" > "$d/layer"
}

# --- taking one ---------------------------------------------------------------------------------
#
# A running qemu machine can be snapshotted running (pmm 0.18, anfs-74nh): paused (QMP stop,
# which drains and flushes its disks), each qcow2 disk given its layer's name as a second name
# (a hard link: nothing is copied, nothing renamed), a new empty overlay made at a new path,
# live/<id>/ in the machine's directory (qemu-img create -u: the running qemu holds the disk's
# lock, so the size is qemu's), and qemu told to write there from now on (blockdev-add, then one
# transaction of blockdev-snapshot: every disk or none), then resumed (cont). The guest sees a
# pause of a moment, no reboot. What is saved is crash-consistent: the disks as a power cut at
# that instant would leave them (with --all, every machine's at the same instant); --stop shuts
# the machines down for it instead, for a clean disk. A tart machine, or a qemu one without a
# QMP socket (or socat), is always stopped and started again.
#
# No file qemu has open is ever renamed while it runs (anfs-zi1pp): blockdev-snapshot reopens the
# old top read-only by its file name, so a file moved away and an overlay put at its name (0.18)
# had qemu read the new empty overlay as the old disk, and the guest lost what it wrote between
# the layer below and the snapshot (pve2's ZFS pool on node2). Here the old top keeps its name
# until qemu is gone: the overlay is live/<id>/disk.qcow2 (live/current names the newest), and
# disk_settle, once the machine is stopped, makes it disk.qcow2 again (the names it drops are the
# layers' second names).

# A machine's newest file of its disks: live/<id>/ while one taken running is not settled yet,
# else the machine's directory
disk_dir() {
  local d
  d=$(mdir "$1")
  if [[ -s "$d/live/current" ]]; then echo "$d/live/$(cat "$d/live/current")"; else echo "$d"; fi
}

# How many names a file has
file_links() {
  if [[ "$(host_os)" == darwin ]]; then stat -f %l "$1"; else stat -c %h "$1"; fi
}

# A stopped machine's disks back at their names after snapshots taken running (above): the newest
# overlay of each disk becomes disk.qcow2 (disk-<n>.qcow2), pointed at its layer's path. Every
# name dropped must be a layer's too (two names), or nothing is changed. Nothing when the machine
# runs or none was taken running
disk_settle() {
  local name="$1" d ld cur f n l
  d=$(mdir "$name")
  [[ -d "$d/live" ]] || return 0
  ! mach_running "$name" || return 0
  ld=$(layer_dir "$name")
  if [[ -s "$d/live/current" ]]; then
    cur=$(cat "$d/live/current")
    for f in "$d"/disk.qcow2 "$d"/disk-*.qcow2 "$d"/live/*/*.qcow2; do
      [[ -f "$f" && "$f" != "$d/live/$cur/"* ]] || continue
      (( $(file_links "$f") > 1 )) || die "$name: ${f#"$d/"} is no layer's (one name only); its disks are left as they are, under $(tilde "$d")"
    done
    for f in "$d/live/$cur"/*.qcow2; do
      [[ -f "$f" ]] || continue
      n=${f##*/}
      if [[ "$n" == disk.qcow2 ]]; then l="$ld/$cur.qcow2"
      else l=${n#disk-}; l="$ld/$cur+${l%.qcow2}.qcow2"
      fi
      [[ -f "$l" ]] || die "$name: the layer $(tilde "$l") is not there; its disks are left as they are"
      qemu-img rebase -q -u -F qcow2 -b "$l" "$f" || die "could not point $name's ${n%.qcow2} at its snapshot's layer"
      mv -f "$f" "$d/$n"
    done
  fi
  rm -rf "$d/live"
}

# True when <name> runs and can be snapshotted running.
# OFF unless PMM_SNAPSHOT_LIVE=1 (pmm 0.18.1, anfs-zi1pp): on node2 the 0.18 running path
# corrupted nested Proxmox guests' disks (above). The path is fixed (no open file is renamed) and
# proven on a plain qemu (snapshot-project.bats, the real qemu's test); it stays opt-in until a
# nested guest on a real host proves it too.
snap_live_ok() {
  [[ "${PMM_SNAPSHOT_LIVE:-0}" == 1 ]] || return 1
  [[ "$(state_get "$1" .backend)" != tart ]] && mach_running "$1" && [[ -S "$(mach_sock "$1")" ]] &&
    command -v socat >/dev/null 2>&1
}

snap_pause()  { qmp_do "$(mach_sock "$1")" '{"execute":"stop"}' || { warn "could not pause $1: $QMP_ERR"; return 1; }; }
snap_resume() { qmp_do "$(mach_sock "$1")" '{"execute":"cont"}' || warn "could not resume $1 (pmm down $1; pmm up $1): $QMP_ERR"; }

# A new snapshot's layer id, and the snapshot's directory made empty (a replaced one goes)
snap_new() {
  SNAP_ID="$2-$(date -u +%Y%m%dT%H%M%S)-$$-$RANDOM"
  SNAP_DIR="$(snap_dir "$1")/$2"
  rm -rf "$SNAP_DIR"
  mkdir -p "$SNAP_DIR" "$(layer_dir "$1")"
}

# What a snapshot keeps beside its disk's layer: the layer it stands on, the link, the record and
# the UEFI vars; the machine's disk then stands on the new layer
# Usage: snap_record <name> <id> <snapshot dir> <parent layer>
snap_record() {
  local name="$1" id="$2" s="$3" d
  d=$(mdir "$name")
  printf '%s' "$4" > "$(layer_dir "$name")/$id.parent"
  ln -s "../.layers/$id.qcow2" "$s/disk.qcow2"
  cp "$d/state.yml" "$s/"
  [[ ! -f "$d/efivars.fd" ]] || cp "$d/efivars.fd" "$s/"
}

# Freeze a stopped qemu machine's disk as the snapshot <snap> (moved, never copied); the machine
# goes on over it
snap_freeze() {
  local name="$1" snap="$2" d parent=""
  disk_settle "$name"
  snap_migrate "$name"
  d=$(mdir "$name")
  [[ ! -s "$d/layer" ]] || parent=$(cat "$d/layer")
  snap_new "$name" "$snap"
  mv "$d/disk.qcow2" "$(layer_dir "$name")/$SNAP_ID.qcow2"
  snap_record "$name" "$SNAP_ID" "$SNAP_DIR" "$parent"
  snap_overlay "$name" "$SNAP_ID"
  snap_disks_freeze "$name" "$SNAP_ID" "$SNAP_DIR"
  snap_gc "$name"
}

# The same for a paused qemu machine, its disks switched to their new overlays by QMP (above).
# Fails (returns 1, with why) with every file back where it was
snap_freeze_live() {
  local name="$1" snap="$2" sock d ld id parent="" blocks f n devs x l node size tag i ok=true src
  local -a files=() layers=() nodes=() sizes=() tags=() adds=() acts=() news=()
  sock=$(mach_sock "$name") d=$(mdir "$name") ld=$(layer_dir "$name")
  snap_migrate "$name"
  [[ ! -s "$d/layer" ]] || parent=$(cat "$d/layer")
  id="$snap-$(date -u +%Y%m%dT%H%M%S)-$$-$RANDOM"
  # the files qemu writes now: the machine's, or the newest overlays of a snapshot taken running
  src=$(disk_dir "$name")
  qmp_do "$sock" '{"execute":"query-block"}' || { warn "$name: query-block: $QMP_ERR"; return 1; }
  blocks=$(tail -n1 <<< "$QMP_OUT")
  # each qcow2 disk's drive: the system disk is virtio0 (disk0 beside extra disks, or with a
  # seed), an extra disk xdisk-<name> (qemu.sh). Its node is the top one, whatever qemu calls it
  for f in "$src/disk.qcow2" "$src"/disk-*.qcow2; do
    [[ -f "$f" ]] || continue
    if [[ "$f" == "$src/disk.qcow2" ]]; then devs="disk0 virtio0" l="$ld/$id.qcow2"
    else n=${f##*/disk-}; n=${n%.qcow2}; devs="xdisk-$n" l="$ld/$id+$n.qcow2"
    fi
    node="" size=""
    for x in $devs; do
      node=$(D="$x" yq -p json -r '.return[] | select(.device == strenv(D)) | .inserted."node-name" // ""' <<< "$blocks" 2>/dev/null) || node=""
      [[ -z "$node" ]] || { size=$(D="$x" yq -p json -r '.return[] | select(.device == strenv(D)) | .inserted.image."virtual-size" // ""' <<< "$blocks" 2>/dev/null); break; }
    done
    [[ -n "$node" && -n "$size" ]] || { warn "$name: qemu has no drive for ${f##*/}"; return 1; }
    tag="pmm$(date +%s)$RANDOM${#files[@]}"
    files+=("$f") layers+=("$l") nodes+=("$node") sizes+=("$size") tags+=("$tag")
    news+=("$d/live/$id/${f##*/}")
    adds+=("{\"execute\":\"blockdev-add\",\"arguments\":{\"driver\":\"qcow2\",\"node-name\":\"$tag\",\"file\":{\"driver\":\"file\",\"filename\":$(json_str "$d/live/$id/${f##*/}")},\"backing\":null}}")
    acts+=("{\"type\":\"blockdev-snapshot\",\"data\":{\"node\":$(json_str "$node"),\"overlay\":\"$tag\"}}")
  done
  mkdir -p "$ld" "$d/live/$id"
  # the layer is a second name of the file qemu has open (a hard link, never a move: qemu
  # reopens it by its own name), the overlay a new file of its own
  for i in "${!files[@]}"; do
    ln "${files[$i]}" "${layers[$i]}" &&
      qemu-img create -q -f qcow2 -u -b "${layers[$i]}" -F qcow2 "${news[$i]}" "${sizes[$i]}" || { ok=false; break; }
  done
  if $ok && ! qmp_do "$sock" "${adds[@]}" "{\"execute\":\"transaction\",\"arguments\":{\"actions\":[$(IFS=,; echo "${acts[*]}")]}}"; then
    warn "$name: $QMP_ERR"
    ok=false
  fi
  if ! $ok; then
    for tag in "${tags[@]}"; do qmp_do "$sock" "{\"execute\":\"blockdev-del\",\"arguments\":{\"node-name\":\"$tag\"}}" || true; done
    # the disks were never touched: their second names and the overlays go
    rm -f "${layers[@]}"
    rm -rf "${d:?}/live/$id"
    rmdir "$d/live" 2>/dev/null || true
    return 1
  fi
  printf '%s\n' "$id" > "$d/live/current"
  SNAP_ID="$id"
  SNAP_DIR="$(snap_dir "$name")/$snap"
  rm -rf "$SNAP_DIR"
  mkdir -p "$SNAP_DIR"
  snap_record "$name" "$id" "$SNAP_DIR" "$parent"
  printf '%s\n' "$id" > "$d/layer"
  # a raw disk has no layers: copied while the machine is paused
  for f in "$d"/disk-*.raw; do
    [[ -f "$f" ]] || continue
    file_clone "$f" "$SNAP_DIR/${f##*/}" || warn "could not copy $name's disk ${f##*/} into its snapshot"
  done
  snap_gc "$name"
}

# A tart machine's snapshot, a clone; one that ran is recreated from it, not restarted: a
# restarted original has been seen to come back without the writes the clone captured
# Usage: snap_tart <name> <snap> <was running: true|false>
snap_tart() {
  local vm
  vm=$(tart_vm "$1")
  tart delete "$vm-snap-$2" >/dev/null 2>&1 || true
  tart clone "$vm" "$vm-snap-$2"
  if $3; then
    tart delete "$vm" >/dev/null
    tart clone "$vm-snap-$2" "$vm"
  fi
}

# Stop machines together: each one's shutdown at once, all waited for. Prints which
mach_stop_all() {
  local n
  for n; do
    anfs_json_on || echo "Stopping $n"
    mach_stop "$n" >/dev/null 2>&1 &
  done
  wait
  ssh_config_write
}

# --- a project's machines, together (--all) -----------------------------------------------------

# The current project's machines, each after what it depends on: SNAP_SPECS (as the file names
# them) and SNAP_NAMES (<project>/<name>), in step. Every one must be made
snap_project() {
  local s
  SNAP_SPECS=() SNAP_NAMES=()
  project_specs "--all is a project's machines"
  project_order "${PROJECT_SPECS[@]}"
  for s in "${PROJECT_ORDER[@]}"; do
    mach_find "$s"
    mach_exists "$M_NAME" || anfs_die_next "pmm up" "$s is not made yet: --all is every machine of $(tilde "$PMM_PROJECT_FILE")"
    SNAP_SPECS+=("$s") SNAP_NAMES+=("$M_NAME")
  done
}

# Start the machines <spec>... again, each after what it depends on (up's order)
snap_restart() {
  [[ $# -gt 0 ]] || return 0
  if anfs_json_on; then cli_run up "$@" >&2; else cli_run up "$@"; fi
}

# `pmm snapshot list <machine>`: SNAPSHOT BUILD (the build the snapshot is on; a tart one has none).
# --all: the project's snapshots, SNAPSHOT MACHINES MISSING (which machines have it, which do not)
cmd_snapshot_list() {
  local name snap i
  if ${CLI_OPT[all]:-false}; then
    [[ $# -eq 0 ]] || cli_usage_err "--all takes no machine"
    snap_project
    local -A has=()
    local -a order=()
    local snaps
    for i in "${!SNAP_NAMES[@]}"; do
      snaps=$(mach_snapshots "${SNAP_NAMES[$i]}") || exit 1
      while IFS= read -r snap; do
        [[ -n "$snap" ]] || continue
        [[ -n "${has[$snap]+set}" ]] || order+=("$snap")
        has[$snap]="${has[$snap]:+${has[$snap]} }${SNAP_SPECS[$i]}"
      done <<< "$snaps"
    done
    for snap in ${order[@]+"${order[@]}"}; do
      local missing=""
      for i in "${!SNAP_SPECS[@]}"; do
        [[ " ${has[$snap]} " == *" ${SNAP_SPECS[$i]} "* ]] || missing+="${missing:+ }${SNAP_SPECS[$i]}"
      done
      anfs_row "$snap" "${has[$snap]}" "$missing"
    done | anfs_table "SNAPSHOT MACHINES MISSING" "name machines[] missing[]"
    return 0
  fi
  [[ $# -ge 1 ]] || cli_usage_err "a machine, or --all for the project's"
  mach_find "$1"
  name="$M_NAME"
  local snaps
  snaps=$(mach_snapshots "$name") || exit 1
  while IFS= read -r snap; do
    [[ -n "$snap" ]] || continue
    anfs_row "$snap" "$(state_get "$name" .key "$(snap_dir "$name")/$snap/state.yml")"
  done <<< "$snaps" | anfs_table
}

# `pmm snapshot create [--stop] <machine> [name]`: save the machine's disk. A running qemu machine
# is paused for it, not restarted (above); --stop, a tart machine, or no QMP: shut down first,
# started after. With no name it is named for the time. --all [name]: every machine of the
# project, at the same instant
cmd_snapshot_create() {
  local name snap was=false stop=${CLI_OPT[stop]:-false}
  if ${CLI_OPT[all]:-false}; then
    [[ $# -le 1 ]] || cli_usage_err "--all takes a snapshot's name, no machine"
    snap_create_all "${1:-}"
    return
  fi
  [[ $# -ge 1 ]] || cli_usage_err "a machine, or --all for the project's"
  snap="${2:-}"
  mach_find "$1"
  name="$M_NAME"
  [[ -n "$snap" ]] || snap=$(date +%Y%m%d-%H%M%S)
  snap_ok "$snap" || die "snapshot names are lowercase letters, digits, . _ -"
  mach_exists "$name" || anfs_die_next "pmm up $name" "$name is not made yet"
  # the plan: -n's, and before the question (a snapshot of that name is replaced)
  if plan_dry || { [[ -d "$(snap_dir "$name")/$snap" ]] && ! ${CLI_OPT[yes]:-false}; }; then
    plan_head "$(plan_cmd "$@")"
    plan_snapshot "$name" "$snap" "$(! $stop && snap_live_ok "$name" && echo true || echo false)"
    if plan_dry; then plan_tail; return 0; fi
  fi
  [[ ! -d "$(snap_dir "$name")/$snap" ]] || confirm "snapshot $snap of $name exists; this replaces it" "Replace snapshot $snap?"
  if ! $stop && snap_live_ok "$name"; then
    snap_pause "$name" || die "$name could not be paused: pmm snapshot create --stop $name $snap shuts it down for it"
    trap 'snap_resume "$name"' INT TERM
    if snap_freeze_live "$name" "$snap"; then was=ok; fi
    snap_resume "$name"
    trap - INT TERM
    [[ "$was" == ok ]] || die "could not snapshot $name running (nothing changed): pmm snapshot create --stop $name $snap shuts it down for it"
    echo "Saved snapshot $snap of $name (pmm reset $name $snap)"
    return 0
  fi
  mach_running "$name" && { was=true; mach_stop "$name"; }
  if [[ "$(state_get "$name" .backend)" == tart ]]; then snap_tart "$name" "$snap" "$was"
  else snap_freeze "$name" "$snap"
  fi
  echo "Saved snapshot $snap of $name (pmm reset $name $snap)"
  ! $was || cli_run up "$name"
}

# `pmm snapshot create --all [name]`: every machine of the project. Running ones are all paused
# first and resumed after (every disk saved at the same instant); with --stop, or when one cannot
# be (a tart machine, no QMP), they are all shut down together and started again in depends_on
# order: a cluster restarted one node at a time is worse than all at once
snap_create_all() {
  local snap="$1" i n live=true ok=true
  local -a running=() paused=() taken=() restart=()
  snap_project
  [[ -n "$snap" ]] || snap=$(date +%Y%m%d-%H%M%S)
  snap_ok "$snap" || die "snapshot names are lowercase letters, digits, . _ -"
  _snap_all_plan "$snap" || return 0
  for n in "${SNAP_NAMES[@]}"; do
    [[ ! -d "$(snap_dir "$n")/$snap" ]] || { confirm "snapshot $snap exists; this replaces it on every machine" "Replace snapshot $snap?"; break; }
  done
  ! ${CLI_OPT[stop]:-false} || live=false
  for i in "${!SNAP_NAMES[@]}"; do
    n=${SNAP_NAMES[$i]}
    mach_running "$n" || continue
    running+=("$i")
    snap_live_ok "$n" || live=false
  done
  if $live; then
    trap 'for n in ${paused[@]+"${paused[@]}"}; do snap_resume "$n"; done' INT TERM
    for i in ${running[@]+"${running[@]}"}; do
      snap_pause "${SNAP_NAMES[$i]}" || { ok=false; break; }
      paused+=("${SNAP_NAMES[$i]}")
    done
    if $ok; then
      for i in "${!SNAP_NAMES[@]}"; do
        n=${SNAP_NAMES[$i]}
        if [[ " ${paused[*]-} " == *" $n "* ]]; then snap_freeze_live "$n" "$snap" || { ok=false; break; }
        elif [[ "$(state_get "$n" .backend)" == tart ]]; then snap_tart "$n" "$snap" false
        else snap_freeze "$n" "$snap"
        fi
        taken+=("$n")
      done
    fi
    for n in ${paused[@]+"${paused[@]}"}; do snap_resume "$n"; done
    trap - INT TERM
    if ! $ok; then
      # a checkpoint is every machine's or none: the ones taken go (their disks stay where they are)
      for n in ${taken[@]+"${taken[@]}"}; do
        if [[ "$(state_get "$n" .backend)" == tart ]]; then tart delete "$(tart_vm "$n")-snap-$snap" >/dev/null 2>&1 || true
        else rm -rf "$(snap_dir "$n")/$snap"; snap_gc "$n"
        fi
      done
      die "could not snapshot the project's machines running (none was taken): pmm snapshot create --all --stop $snap shuts them down for it"
    fi
  else
    local -a stopping=()
    for i in ${running[@]+"${running[@]}"}; do stopping+=("${SNAP_NAMES[$i]}") restart+=("${SNAP_SPECS[$i]}"); done
    [[ ${#stopping[@]} -eq 0 ]] || mach_stop_all "${stopping[@]}"
    for i in "${!SNAP_NAMES[@]}"; do
      n=${SNAP_NAMES[$i]}
      if [[ "$(state_get "$n" .backend)" == tart ]]; then
        snap_tart "$n" "$snap" "$([[ " ${stopping[*]-} " == *" $n "* ]] && echo true || echo false)"
      else snap_freeze "$n" "$snap"
      fi
      taken+=("$n")
    done
  fi
  if ! anfs_json_on; then
    for n in "${SNAP_SPECS[@]}"; do echo "Saved snapshot $snap of $n"; done
    echo "Saved snapshot $snap of $PMM_PROJECT's ${#SNAP_SPECS[@]} machines$($live || [[ ${#restart[@]} -eq 0 ]] || echo ", stopped for it") (pmm reset --all $snap)"
  fi
  snap_restart ${restart[@]+"${restart[@]}"}
  anfs_result project "$PMM_PROJECT" snapshot "$snap" "machines[]" "$(printf '%s\n' "${SNAP_SPECS[@]}")" \
    "running?" "$([[ ${#running[@]} -gt 0 ]] && $live && echo true || echo false)" \
    "restarted[]" "$(printf '%s\n' ${restart[@]+"${restart[@]}"})"
}

# snapshot create --all's plan: -n's, and before the question (a snapshot of that name is
# replaced). Running machines are paused together, or stopped together when one cannot be (or
# --stop). Fails (1) under -n: nothing more is done
# Usage: _snap_all_plan <snap>
_snap_all_plan() {
  local snap="$1" n live=true replaces=false
  for n in "${SNAP_NAMES[@]}"; do [[ ! -d "$(snap_dir "$n")/$snap" ]] || replaces=true; done
  plan_dry || { $replaces && ! ${CLI_OPT[yes]:-false}; } || return 0
  ! ${CLI_OPT[stop]:-false} || live=false
  for n in "${SNAP_NAMES[@]}"; do
    ! mach_running "$n" || snap_live_ok "$n" || live=false
  done
  plan_head "snapshot create --all $snap"
  for n in "${SNAP_NAMES[@]}"; do
    plan_title "Snapshot $n"
    plan_snapshot "$n" "$snap" "$live"
  done
  $live || plan_line note "the running ones are stopped together and started again in depends_on order"
  if plan_dry; then plan_tail; return 1; fi
  return 0
}

# `pmm snapshot remove [-y] <machine> <snapshot>`: delete one; with it goes what it kept of its
# image's build
cmd_snapshot_remove() {
  local name snap="$2"
  mach_find "$1"
  name="$M_NAME"
  snap_has "$name" "$snap" || anfs_die_next "pmm snapshot list $name" "$name has no snapshot '$snap'"
  # the plan: -n's, and before the question
  if plan_dry || ! ${CLI_OPT[yes]:-false}; then
    plan_head "$(plan_cmd "$@")"
    if [[ "$(state_get "$name" .backend)" == tart ]]; then
      plan_line delete "tart VM $(tart_vm "$name")-snap-$snap (snapshot $snap of $name)"
    else
      plan_line delete "$(tilde "$(snap_dir "$name")/$snap") (snapshot $snap of $name)"
      plan_line delete "its layer, once no other snapshot and not $name's disk stands on it"
    fi
    if plan_dry; then plan_tail; return 0; fi
  fi
  confirm "remove deletes the snapshot" "Delete $name's snapshot $snap?"
  if [[ "$(state_get "$name" .backend)" == tart ]]; then
    tart delete "$(tart_vm "$name")-snap-$snap" >/dev/null 2>&1 || true
  else
    # Its link goes; its layer only when nothing else stands on it (snap_gc)
    snap_migrate "$name"
    rm -rf "$(snap_dir "$name")/$snap"
    snap_gc "$name"
  fi
  echo "Removed snapshot $snap of $name"
}

# Recreate a stopped machine <name> (its resource <id>) from its snapshot <snap>, or from its
# image's current build when <snap> is empty
# Usage: snap_reset <name> <id> [snap]
snap_reset() {
  local name="$1" id="$2" snap="${3:-}" d s vm
  if [[ "$(state_get "$name" .backend)" == tart ]]; then
    vm=$(tart_vm "$name")
    if [[ -n "$snap" ]]; then
      tart delete "$vm" >/dev/null 2>&1 || true
      tart clone "$vm-snap-$snap" "$vm"
    else
      machine_create "$name" "$id"
    fi
  elif [[ -n "$snap" ]]; then
    # A new, empty disk over the snapshot's layer: nothing copied
    snap_migrate "$name"
    snap_layer "$name" "$snap"
    [[ -n "$REPLY" && -f "$(layer_dir "$name")/$REPLY.qcow2" ]] || die "$name's snapshot $snap has no disk"
    d=$(mdir "$name") s="$(snap_dir "$name")/$snap"
    rm -rf "$d"
    mkdir -p "$d"
    snap_overlay "$name" "$REPLY"
    snap_disks_thaw "$name" "$REPLY" "$s"
    cp "$s/state.yml" "$d/"
    [[ ! -f "$s/efivars.fd" ]] || cp "$s/efivars.fd" "$d/"
    snap_gc "$name"
  else
    machine_create "$name" "$id"
    snap_gc "$name"
  fi
}

# What snap_reset does to <name>: from its snapshot <snap>, or onto its image's current build
# (machine_create's plan); a running one is stopped first
# Usage: _reset_plan <name> <id> [snap]
_reset_plan() {
  local name="$1" id="$2" snap="${3:-}" vm
  ! mach_running "$name" || plan_line stop "$name (running) for it"
  if [[ "$(state_get "$name" .backend)" == tart ]]; then
    vm=$(tart_vm "$name")
    if [[ -n "$snap" ]]; then
      plan_line delete "tart VM $vm"
      plan_line clone "tart VM $vm of $vm-snap-$snap"
      return 0
    fi
    plan_line delete "tart VM $vm, made again from its image's build"
    plan_create "$name" "$id"
    return 0
  fi
  if [[ -n "$snap" ]]; then
    plan_line replace "$name's disk ($(tilde "$(mdir "$name")")): a new empty one over snapshot $snap's layer, nothing copied; its record and UEFI vars the snapshot's"
  else
    plan_line replace "$name's disk ($(tilde "$(mdir "$name")")): a fresh one on its image's current build; its user_data runs again at its first boot; its snapshots stay"
    plan_create "$name" "$id"
  fi
  plan_line delete "the snapshot layers nothing stands on any more"
}

# `pmm reset [-y] <machine> [snapshot]`: recreate the machine from a snapshot, or from its
# image's current build. --all <snapshot>: every machine of the project from that snapshot
cmd_reset() {
  local name id snap was=false
  if ${CLI_OPT[all]:-false}; then
    [[ $# -eq 1 ]] || cli_usage_err "--all takes a snapshot's name, no machine"
    reset_all "$1"
    return
  fi
  [[ $# -ge 1 ]] || cli_usage_err "a machine, or --all <snapshot> for the project's"
  snap="${2:-}"
  mach_find "$1"
  name="$M_NAME" id="$M_ID"
  [[ -z "$snap" ]] || snap_has "$name" "$snap" || anfs_die_next "pmm snapshot list $name" "$name has no snapshot '$snap'"
  [[ -n "$snap" || -n "$id" ]] || die "$name's resource is gone: it can only be reset to a snapshot"
  # the plan: -n's, and before the question
  if plan_dry || ! ${CLI_OPT[yes]:-false}; then
    plan_head "$(plan_cmd "$@")"
    plan_title "Reset $name"
    _reset_plan "$name" "$id" "$snap"
    ! mach_running "$name" || plan_line start "$name again after (it is running)"
    if plan_dry; then plan_tail; return 0; fi
  fi
  confirm "reset replaces the machine's disk" "Reset $name${snap:+ to $snap}?"
  mach_running "$name" && { was=true; mach_stop "$name"; }
  snap_reset "$name" "$id" "$snap"
  echo "Reset $name${snap:+ to $snap}"
  ! $was || cli_run up "$name"
}

# `pmm reset --all <snapshot>`: every machine of the project has it, or nothing is done. The
# running ones are stopped together and started again, after the reset, in depends_on order
reset_all() {
  local snap="$1" i n missing=""
  local -a stopping=() restart=()
  snap_project
  for i in "${!SNAP_NAMES[@]}"; do
    snap_has "${SNAP_NAMES[$i]}" "$snap" || missing+="${missing:+, }${SNAP_SPECS[$i]}"
  done
  [[ -z "$missing" ]] || anfs_die_next "pmm snapshot list --all" "not every machine has the snapshot '$snap': $missing"
  # the plan: -n's, and before the question
  if plan_dry || ! ${CLI_OPT[yes]:-false}; then
    plan_head "reset --all $snap"
    for i in "${!SNAP_NAMES[@]}"; do
      plan_title "Reset ${SNAP_SPECS[$i]}"
      _reset_plan "${SNAP_NAMES[$i]}" "" "$snap"
    done
    plan_line note "the running ones are stopped together, and started again after in depends_on order"
    if plan_dry; then plan_tail; return 0; fi
  fi
  confirm "reset replaces every machine's disk" "Reset $PMM_PROJECT's ${#SNAP_NAMES[@]} machines to $snap?"
  for i in "${!SNAP_NAMES[@]}"; do
    mach_running "${SNAP_NAMES[$i]}" || continue
    stopping+=("${SNAP_NAMES[$i]}") restart+=("${SNAP_SPECS[$i]}")
  done
  [[ ${#stopping[@]} -eq 0 ]] || mach_stop_all "${stopping[@]}"
  for i in "${!SNAP_NAMES[@]}"; do
    mach_find "${SNAP_SPECS[$i]}"
    snap_reset "${SNAP_NAMES[$i]}" "$M_ID" "$snap"
    anfs_json_on || echo "Reset ${SNAP_SPECS[$i]} to $snap"
  done
  snap_restart ${restart[@]+"${restart[@]}"}
  anfs_result project "$PMM_PROJECT" snapshot "$snap" "machines[]" "$(printf '%s\n' "${SNAP_SPECS[@]}")" \
    "restarted[]" "$(printf '%s\n' ${restart[@]+"${restart[@]}"})"
}
