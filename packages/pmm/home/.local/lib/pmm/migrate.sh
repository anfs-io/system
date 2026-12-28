#!/usr/bin/env bash
# pmm library: `pmm __migrate`, pmm's step of `anfs migrate` (lib/anfs/migrate.sh; anfs-384f5,
# planet): what pmm kept under $ANFS_PMM_DATA_HOME (tools/pmm) moves to where the paths register puts
# it. Sourced by ~/.local/bin/pmm; functions only.
#
#   images/<name>/<arch>/     -> $_PMM_IMAGE_BUILDS/<org>/<name>/<arch>/ (the cache), <org> its
#                                definition's (meta.yml's id; a local one's: this host's own, pmm_org)
#   keys/<image>/             -> beside that image's builds, <org>/<image>/.key/; each machine made
#                                from it gets a copy in its own directory (ssh/), its state.yml's
#                                sshkey naming it
#   machines/<name>/          -> the organisation that runs it (mach_place's rule, its project's
#                                file as the map moved it: a job's test VM into the job's
#                                machines/, a space's project to the space's organisation, the rest
#                                this host's own)
#   snapshots/<name>/         -> inside its machine's directory, snapshots/
# Then each qcow2 that stands on a moved disk (a machine's overlay on its build, a snapshot's
# layers, a child image's build on its parent's) is pointed at the new place (qemu-img rebase -u:
# its header only), and the records naming the old places (state.yml, meta.yml) are rewritten. A
# tart machine's disks are in tart's store: only its record moves. Refused (--check, 75) while a
# machine runs: a running qemu holds its disk by its path.

# The old places (tools/pmm's)
_pmm_mig_old() { REPLY="$ANFS_PMM_DATA_HOME/$1"; }

# The old machines' names, one a line (a project's <project>/<name>)
_pmm_mig_old_names() {
  local f old
  _pmm_mig_old machines; old="$REPLY"
  for f in "$old"/*/state.yml "$old"/*/*/state.yml; do
    [[ -f "$f" ]] || continue
    f="${f%/state.yml}"
    printf '%s\n' "${f#"$old/"}"
  done
}

# Usage: pmm __migrate [-n] [--check]
cmd___migrate() {
  local check=false a
  for a in "$@"; do
    case "$a" in
      -n|--dry-run) _ANFS_MIGRATE_DRY=true ;;
      --check) check=true ;;
      *) echo "pmm: usage: pmm __migrate [-n] [--check]" >&2; return 64 ;;
    esac
  done
  export _ANFS_MIGRATE_DRY="${_ANFS_MIGRATE_DRY:-false}"
  declare -F anfs_migrate_move >/dev/null || source "$_ANFS_LIB_DIR/migrate.sh"
  if $check; then _pmm_mig_check; return; fi
  local rc=0
  _pmm_mig_images || rc=1
  _pmm_mig_keys || rc=1
  _pmm_mig_machines || rc=1
  _pmm_mig_rebase || rc=1
  _pmm_mig_records || rc=1
  if ! anfs_migrate_dry; then
    for a in snapshots machines keys images; do
      _pmm_mig_old "$a"
      find "$REPLY" -depth -type d -empty -delete 2>/dev/null || true
    done
  fi
  return "$rc"
}

# 75 when a machine of the old places runs, each said with the command that stops it
_pmm_mig_check() {
  local n rc=0
  while IFS= read -r n; do
    [[ -n "$n" ]] || continue
    if mach_running "$n"; then
      echo "stop: the machine $n (pmm down $n)" >&2
      rc=75
    fi
  done < <(_pmm_mig_old_names)
  return "$rc"
}

# The organisation an old build directory's records are for: meta.yml's id (any arch), else a
# meta@<org>.yml's, else this host's own
_pmm_mig_image_org() {
  local d="$1" f id=""
  for f in "$d"/*/meta.yml "$d"/*/meta@*.yml; do
    [[ -f "$f" ]] || continue
    id=$(yq -r '.id // ""' "$f" 2>/dev/null) || id=""
    [[ "$id" != */* ]] || break
    id=""
  done
  REPLY="${id%%/*}"
  [[ -n "$id" && "$REPLY" != "$PMM_LOCAL_SOURCE" ]] || { pmm_org; }
}

_pmm_mig_images() {
  local old d name org f o rc=0
  _pmm_mig_old images; old="$REPLY"
  for d in "$old"/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}" name="${d##*/}"
    _pmm_mig_image_org "$d"; org="$REPLY"
    for f in "$d"/*/meta@*.yml; do
      [[ -f "$f" ]] || continue
      o="${f##*/meta@}" o="${o%.yml}"
      [[ "$o" == "$org" ]] || anfs_item "$(anfs_display "$f")" kept "a shadowed record of $o's: it moves with $org/$name's builds (pmm image build $o/$name makes it again in its own place)"
    done
    anfs_migrate_move "$d" "$_PMM_IMAGE_BUILDS/$org/$name" "the builds of $org/$name" || rc=1
  done
  return "$rc"
}

# The image's key beside its builds (where _pmm_mig_images put them; none: this host's own
# organisation's); kept at the old place too while a machine still has to take its copy
# (_pmm_mig_machines takes it from the new place)
_pmm_mig_keys() {
  local old d name org rc=0 b
  _pmm_mig_old keys; old="$REPLY"
  for d in "$old"/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}" name="${d##*/}" org=""
    _pmm_mig_old images
    if [[ -d "$REPLY/$name" ]]; then _pmm_mig_image_org "$REPLY/$name"; org="$REPLY"
    else
      for b in "$_PMM_IMAGE_BUILDS"/*/"$name"; do [[ -d "$b" ]] && { org="${b%/*}" org="${org##*/}"; break; }; done
    fi
    [[ -n "$org" ]] || { pmm_org; org="$REPLY"; }
    anfs_migrate_move "$d" "$_PMM_IMAGE_BUILDS/$org/$name/.key" "the ssh key of $org/$name" || rc=1
  done
  return "$rc"
}

# Where an old machine goes: its project's file as the map moved it decides (mach_place's rule)
_pmm_mig_place() {
  local name="$1" st="$2" file="" d
  file=$(yq -r '.file // ""' "$st" 2>/dev/null) || file=""
  if [[ "$name" == */* && -n "$file" ]]; then
    anfs_migrate_mapped "$file"; file="$REPLY"
    d="${file%/*}"
    _PMM_PROJECT_DIR="$d" mach_place "$name"
    return
  fi
  _PMM_PROJECT_DIR="" mach_place "$name"
}

_pmm_mig_machines() {
  local old name st new key k nk rc=0 sold
  _pmm_mig_old machines; old="$REPLY"
  _pmm_mig_old snapshots; sold="$REPLY"
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    st="$old/$name/state.yml"
    new=$(_pmm_mig_place "$name" "$st")
    anfs_migrate_move "$old/$name" "$new" "the machine $name" || { rc=1; continue; }
    [[ "$name" != */* ]] || rmdir "$old/${name%%/*}" 2>/dev/null || true
    if [[ -d "$sold/$name" ]]; then
      anfs_migrate_move "$sold/$name" "$new/snapshots" "$name's snapshots" || rc=1
      [[ "$name" != */* ]] || rmdir "$sold/${name%%/*}" 2>/dev/null || true
    fi
    # its own copy of its image's key, from where the key moved
    key=$(yq -r '.sshkey // ""' "$( anfs_migrate_dry && echo "$st" || echo "$new/state.yml")" 2>/dev/null) || key=""
    [[ -n "$key" && "$key" != "$new/ssh/id_ed25519" ]] || continue
    anfs_migrate_mapped "$key"; k="$REPLY"
    nk="$new/ssh/id_ed25519"
    if anfs_migrate_dry; then
      anfs_item "machine $name" copy "its image's key -> $(anfs_display "$nk") (state.yml's sshkey)"
      continue
    fi
    if [[ ! -f "$k" ]]; then
      anfs_item "machine $name" kept "its key $(anfs_display "$k") is not there: state.yml's sshkey left"
      continue
    fi
    mkdir -p "$new/ssh" && chmod 700 "$new/ssh" && cp "$k" "$nk" && chmod 600 "$nk" &&
      { [[ ! -f "$k.pub" ]] || cp "$k.pub" "$nk.pub"; } &&
      K="$nk" yq -i '.sshkey = strenv(K)' "$new/state.yml" ||
      { anfs_item "machine $name" failed "could not copy its key"; rc=1; continue; }
    anfs_item "machine $name" copied "its image's key -> $(anfs_display "$nk")"
  done < <(_pmm_mig_old_names)
  return "$rc"
}

# Every qcow2 pmm keeps (machines' disks and layers, the builds), one a line; -n: at their old
# places, else at the new
_pmm_mig_disks() {
  local -a roots=()
  if anfs_migrate_dry; then
    _pmm_mig_old machines; roots+=("$REPLY")
    _pmm_mig_old snapshots; roots+=("$REPLY")
    _pmm_mig_old images; roots+=("$REPLY")
  else
    roots+=("$_PMM_ORGS_DIR" "$_PMM_IMAGE_BUILDS")
  fi
  local r
  for r in "${roots[@]}"; do
    [[ -d "$r" ]] && find -P "$r" -name '*.qcow2' -type f 2>/dev/null
  done
  return 0
}

# A disk whose backing file the map moved: rebase -u onto its new place (the header only)
_pmm_mig_rebase() {
  local f b n=0 rc=0
  [[ -s "${_ANFS_MIGRATE_MAP:-/nonexistent}" ]] || return 0
  command -v qemu-img >/dev/null 2>&1 || return 0
  while IFS= read -r f; do
    b=$(disk_backing "$f")
    [[ -n "$b" && "$b" == /* ]] || continue
    anfs_migrate_mapped "$b" || continue
    n=$((n + 1))
    anfs_migrate_dry && continue
    qemu-img rebase -q -u -F qcow2 -b "$REPLY" "$f" ||
      { anfs_item "$(anfs_display "$f")" failed "could not point it at $(anfs_display "$REPLY")"; rc=1; }
  done < <(_pmm_mig_disks)
  if (( n )); then
    if anfs_migrate_dry; then anfs_item "disks" rebase "$n qcow2 standing on a moved disk (qemu-img rebase -u: their headers)"
    else anfs_item "disks" rebased "$n qcow2 standing on a moved disk"
    fi
  fi
  return "$rc"
}

# The records naming an old place: each machine's state.yml (its build's disk, its key, its
# project's file), each snapshot's, each build's meta.yml (a parent's disk)
_pmm_mig_records() {
  local f n=0
  [[ -s "${_ANFS_MIGRATE_MAP:-/nonexistent}" ]] || return 0
  while IFS= read -r f; do
    anfs_migrate_rewrite "$f" && n=$((n + 1))
  done < <(
    if anfs_migrate_dry; then
      local r
      for r in machines snapshots images; do
        _pmm_mig_old "$r"; [[ -d "$REPLY" ]] && find -P "$REPLY" \( -name state.yml -o -name 'meta*.yml' \) -type f 2>/dev/null
      done
    else
      mach_state_files; snap_state_files
      [[ -d "$_PMM_IMAGE_BUILDS" ]] && find -P "$_PMM_IMAGE_BUILDS" -name 'meta*.yml' -type f 2>/dev/null
    fi
    true)
  if (( n )); then
    if anfs_migrate_dry; then anfs_item "pmm's records" rewrite "$n state.yml and meta.yml naming a moved place"
    else anfs_item "pmm's records" rewritten "$n state.yml and meta.yml naming a moved place"
    fi
  fi
  return 0
}
