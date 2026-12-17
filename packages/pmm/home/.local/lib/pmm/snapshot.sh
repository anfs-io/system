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
    _tart_names | sed -n "s/^$(tart_vm "$1")-snap-//p" || true
    return 0
  fi
  for d in "$(snap_dir "$1")"/*/; do
    [[ -f "${d}disk.qcow2" ]] && basename "$d"
  done
  return 0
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

# `pmm snapshot list <machine>`: NAME BUILD (the build the snapshot is on; a tart one has none)
cmd_snapshot_list() {
  local name snap
  mach_find "$1"
  name="$M_NAME"
  while IFS= read -r snap; do
    [[ -n "$snap" ]] || continue
    anfs_row "$snap" "$(state_get "$name" .key "$(snap_dir "$name")/$snap/state.yml")"
  done < <(mach_snapshots "$name") | anfs_table
}

# `pmm snapshot create <machine> [name]`: save the machine's disk (shut down first, restarted
# after). With no name it is named for the time.
cmd_snapshot_create() {
  local name snap="${2:-}" was=false d s vm
  mach_find "$1"
  name="$M_NAME"
  [[ -n "$snap" ]] || snap=$(date +%Y%m%d-%H%M%S)
  snap_ok "$snap" || die "snapshot names are lowercase letters, digits, . _ -"
  mach_exists "$name" || anfs_die_next "pmm up $name" "$name is not made yet"
  [[ ! -d "$(snap_dir "$name")/$snap" ]] || confirm "snapshot $snap of $name exists; this replaces it" "Replace snapshot $snap?"
  mach_running "$name" && { was=true; mach_stop "$name"; }
  if [[ "$(state_get "$name" .backend)" == tart ]]; then
    vm=$(tart_vm "$name")
    tart delete "$vm-snap-$snap" >/dev/null 2>&1 || true
    tart clone "$vm" "$vm-snap-$snap"
    # Recreated from the snapshot rather than restarted: a restarted original has been seen to
    # come back without the writes the clone captured
    if $was; then
      tart delete "$vm" >/dev/null
      tart clone "$vm-snap-$snap" "$vm"
    fi
  else
    # Freeze the disk as a layer (moved, never copied); the machine goes on over it
    local ld id parent=""
    snap_migrate "$name"
    d=$(mdir "$name") s="$(snap_dir "$name")/$snap" ld=$(layer_dir "$name")
    id="$snap-$(date -u +%Y%m%dT%H%M%S)-$$-$RANDOM"
    [[ ! -s "$d/layer" ]] || parent=$(cat "$d/layer")
    rm -rf "$s"
    mkdir -p "$s" "$ld"
    mv "$d/disk.qcow2" "$ld/$id.qcow2"
    printf '%s' "$parent" > "$ld/$id.parent"
    ln -s "../.layers/$id.qcow2" "$s/disk.qcow2"
    cp "$d/state.yml" "$s/"
    [[ ! -f "$d/efivars.fd" ]] || cp "$d/efivars.fd" "$s/"
    snap_overlay "$name" "$id"
    snap_disks_freeze "$name" "$id" "$s"
    snap_gc "$name"
  fi
  echo "Saved snapshot $snap of $name (pmm reset $name $snap)"
  ! $was || cli_call up "$name"
}

# `pmm snapshot remove [-y] <machine> <snapshot>`: delete one; with it goes what it kept of its
# image's build
cmd_snapshot_remove() {
  local name snap="$2"
  mach_find "$1"
  name="$M_NAME"
  grep -qx "$snap" <<< "$(mach_snapshots "$name")" || anfs_die_next "pmm snapshot list $name" "$name has no snapshot '$snap'"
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

# `pmm reset [-y] <machine> [snapshot]`: recreate the machine from a snapshot, or from its
# image's current build
cmd_reset() {
  local name id snap="${2:-}" was=false d s vm
  mach_find "$1"
  name="$M_NAME" id="$M_ID"
  [[ -z "$snap" ]] || grep -qx "$snap" <<< "$(mach_snapshots "$name")" || anfs_die_next "pmm snapshot list $name" "$name has no snapshot '$snap'"
  [[ -n "$snap" || -n "$id" ]] || die "$name's definition is gone: it can only be reset to a snapshot"
  confirm "reset replaces the machine's disk" "Reset $name${snap:+ to $snap}?"
  mach_running "$name" && { was=true; mach_stop "$name"; }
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
  echo "Reset $name${snap:+ to $snap}"
  ! $was || cli_call up "$name"
}
