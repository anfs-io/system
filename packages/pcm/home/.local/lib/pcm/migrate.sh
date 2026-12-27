#!/usr/bin/env bash
# pcm library: `pcm __migrate`, pcm's step of `anfs migrate` (lib/anfs/migrate.sh; anfs-384f5,
# planet): each container's data, $PCM_DATA_HOME/volumes/<name> (tools/pcm/volumes), moves to the
# organisation that runs it, this host's own (pcm_org: one organisation runs a shared service, the
# others name it by its address, anfs-384f5 Q11 b): $PCM_ORGS_HOME/<org>/containers/<name>/
# volumes/<name>, the definition it runs (its address, <org>/<name>, as the catalog resolves the
# name) recorded in state.yml beside it. Nothing moves when the setting PCM_VOLUMES_HOME names
# a tree of this host's own (it stays the person's). Refused (--check, 75) while a container of one
# runs: its binds name the old place. Sourced by ~/.local/bin/pcm; functions only.

# The old place
_pcm_mig_old() { REPLY="$PCM_DATA_HOME/volumes"; }

# Usage: pcm __migrate [-n] [--check]
cmd___migrate() {
  local check=false a
  for a in "$@"; do
    case "$a" in
      -n|--dry-run) ANFS_MIGRATE_DRY=true ;;
      --check) check=true ;;
      *) echo "pcm: usage: pcm __migrate [-n] [--check]" >&2; return 64 ;;
    esac
  done
  export ANFS_MIGRATE_DRY="${ANFS_MIGRATE_DRY:-false}"
  declare -F anfs_migrate_move >/dev/null || source "$ANFS_LIB_DIR/migrate.sh"
  # a tree of the person's own: theirs, not moved (said, so a leftover export is seen in the plan)
  if [[ -n "${PCM_VOLUMES_HOME:-}" ]]; then
    _pcm_mig_old
    $check || [[ -z "$(ls -A -- "$REPLY" 2>/dev/null)" ]] || anfs_item "$(anfs_display "$PCM_VOLUMES_HOME")" kept "PCM_VOLUMES_HOME names it: the person's own tree, not moved (unset it to move each container's to its organisation)"
    return 0
  fi
  if $check; then _pcm_mig_check; return; fi
  local old d name org new id rc=0
  _pcm_mig_old; old="$REPLY"
  [[ -d "$old" ]] || return 0
  pcm_org; org="$REPLY"
  for d in "$old"/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}" name="${d##*/}"
    new="$PCM_ORGS_HOME/$org/containers/$name"
    id=$(canon "$name" 2>/dev/null) || id=""
    anfs_migrate_move "$d" "$new/volumes/$name" "$name's data, run by $org${id:+, the definition $id}" || { rc=1; continue; }
    if anfs_migrate_dry; then
      [[ -z "$id" ]] || anfs_item "$(anfs_display "$new/state.yml")" write "definition: $id"
    elif [[ -n "$id" ]]; then
      D="$id" yq -n '.definition = strenv(D)' > "$new/state.yml" ||
        { anfs_item "$(anfs_display "$new/state.yml")" failed "could not write it"; rc=1; }
    else
      anfs_item "$(anfs_display "$new")" kept "no source defines $name: its definition is not recorded (pcm up records it)"
    fi
  done
  anfs_migrate_dry || rmdir -- "$old" 2>/dev/null || true
  # the records naming the old place (the snapshots' and upgrades' manifests)
  local f n=0
  if [[ -s "${ANFS_MIGRATE_MAP:-/nonexistent}" ]]; then
    while IFS= read -r f; do
      anfs_migrate_rewrite "$f" && n=$((n + 1))
    done < <(find -P "$PCM_DATA_HOME" "$PCM_STATE_HOME" \( -name '*.yml' -o -name '*.json' -o -name '*.env' \) -type f -size -1M 2>/dev/null)
    (( n == 0 )) || anfs_item "pcm's records" "$(anfs_migrate_dry && echo rewrite || echo rewritten)" "$n naming a moved place"
  fi
  return "$rc"
}

# 75 when a container of one of the old volumes runs, each said with the command that stops it.
# podman not reachable: nothing can be running here
_pcm_mig_check() {
  local old d name rc=0 up
  _pcm_mig_old; old="$REPLY"
  [[ -d "$old" ]] || return 0
  command -v podman >/dev/null 2>&1 || return 0
  for d in "$old"/*/; do
    [[ -d "$d" ]] || continue
    name=$(basename "$d")
    up=$(project_containers "$name" 2>/dev/null) || up=""
    [[ -n "$up" ]] || continue
    echo "stop: the container $name (pcm down $name)" >&2
    rc=75
  done
  return "$rc"
}
