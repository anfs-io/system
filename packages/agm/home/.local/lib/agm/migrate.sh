#!/usr/bin/env bash
# agm's step of `anfs migrate` (core's lib/anfs/migrate.sh; anfs-384f5, planet): the jobs from the
# old jobs home to their organisations. `agm __migrate [-n] [--check]` (plumbing; package.yml
# meta: migrate, order 20, after wsm's spaces):
#
#   ~/.local/share/anfs/jobs/<job>/           -> organizations/<org>/jobs/<job>/   (vms/ -> machines/)
#   ~/.cache/anfs/jobs/<job>/                 -> the cache's organizations/<org>/jobs/<job>/
#
# A job's organisation: its .job.yml's org:, else its first repo's origin (a source's clone,
# sources/<org>/..., or a space's: spaces/<org>/... before the move, organizations/<org>/spaces/...
# after), else (a directory with no .job.yml, an older job's worktrees) the clone its first
# worktree's .git names. An empty directory with no .job.yml goes (rmdir, said); one with content
# whose organisation cannot be found is refused, said, and left. .job.yml gets org:, and the origins
# naming a clone that moved (a space's, wsm's step before this one) are rewritten from the map.
# A scratch whose job has no directory is left, said (anfs validate warns: a cache).
# The worktrees' .git and gitdir files and the links are core's passes, after every step.
# --check: 75 when an agent works in a job (agm's notes, anfsd's headless sessions), each said.

# The organisation of an old job's directory <dir>, into REPLY; 1 when none is found
_agm_mig_org() {
  local dir="$1" f o g old="$ANFS_DATA_HOME/spaces"
  REPLY=""
  if [[ -f "$dir/.job.yml" ]]; then
    o=$(yq -r '.org // ""' "$dir/.job.yml" 2>/dev/null) || o=""
    [[ -z "$o" ]] || { REPLY="$o"; return 0; }
    while IFS= read -r o; do
      _agm_mig_org_of "$o" && return 0
    done < <(yq -r '.repos[].origin // ""' "$dir/.job.yml" 2>/dev/null)
  fi
  # a worktree's .git file: gitdir: <clone>/.git/worktrees/<name>
  for f in "$dir"/*/.git; do
    [[ -f "$f" ]] || continue
    g=$(sed -n 's/^gitdir: //p' "$f" | head -n 1)
    [[ -n "$g" ]] || continue
    _agm_mig_org_of "${g%%/.git/*}" && return 0
  done
  return 1
}

# The organisation a clone <path> is of, into REPLY: sources/<org>/..., the old spaces/<org>/...,
# or an installed space's organizations/<org>/spaces/...
_agm_mig_org_of() {
  local p="$1" r
  case "$p/" in
    "$_ANFS_SOURCES_DIR"/*/*) r="${p#"$_ANFS_SOURCES_DIR"/}"; REPLY="${r%%/*}"; return 0 ;;
    "$ANFS_DATA_HOME/spaces"/*/*) r="${p#"$ANFS_DATA_HOME/spaces"/}"; REPLY="${r%%/*}"; return 0 ;;
  esac
  if anfs_space_path "$p"; then REPLY="${REPLY%%/*}"; return 0; fi
  REPLY=""
  return 1
}

cmd___migrate() {
  local check=false a old="$ANFS_DATA_HOME/jobs" oldc="$ANFS_CACHE_HOME/jobs" d job org new rc=0 f
  export _ANFS_MIGRATE_DRY="${_ANFS_MIGRATE_DRY:-false}"
  for a in "$@"; do
    case "$a" in
      -n|--dry-run) _ANFS_MIGRATE_DRY=true ;;
      --check) check=true ;;
      *) echo "agm: usage: agm __migrate [-n] [--check]" >&2; return 64 ;;
    esac
  done
  declare -F anfs_migrate_move >/dev/null || source "$_ANFS_LIB_DIR/migrate.sh"
  _aj_require_yq
  if $check; then
    local name kind idle where
    for d in "$old"/*/; do
      [[ -d "$d" ]] || continue
      d="${d%/}" job="${d##*/}"
      while IFS=$'\t' read -r name kind idle where; do
        [[ -n "$name" ]] || continue
        echo "stop: $name, working in the job $job ($where) (end that session)" >&2
        rc=75
      done < <(_aj_sandbox_agents "$job" 2>/dev/null)
    done
    return "$rc"
  fi
  for d in "$old"/*/ "$old"/.[!.]*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}" job="${d##*/}"
    [[ "$job" != .numbers.lock ]] || { anfs_migrate_dry || rm -rf -- "$d"; continue; }
    if [[ ! -f "$d/.job.yml" ]] && anfs_migrate_empty "$d"; then
      if anfs_migrate_dry; then anfs_item "$(anfs_display "$d")" remove "empty, no job: it goes"
      else anfs_migrate_rmdir "$d" && anfs_item "$(anfs_display "$d")" removed "empty, no job"; fi
      continue
    fi
    if ! _agm_mig_org "$d"; then
      anfs_item "$(anfs_display "$d")" refused "its organisation is not found (no .job.yml org: or origin, no worktree of a clone): move it by hand"
      rc=1
      continue
    fi
    org="$REPLY"
    anfs_path_reply job data "org=$org" "job=$job"; new="$REPLY"
    anfs_migrate_move "$d" "$new" "job $job's worktrees, organisation $org" || { rc=1; continue; }
    # its own place now: -n reads it where it is
    anfs_migrate_dry && f="$d" || f="$new"
    if [[ -d "$f/vms" ]]; then
      if [[ -e "$f/machines" ]]; then
        anfs_item "$(anfs_display "$f/vms")" refused "$(anfs_display "$f/machines") is there already: move one into the other"
        rc=1
      else
        if anfs_migrate_dry; then anfs_item "$(anfs_display "$new/vms")" rename "-> machines/ (its test VMs' pmm projects)"
        else mv -- "$f/vms" "$f/machines" && anfs_item "$(anfs_display "$new/vms")" renamed "-> machines/" || { rc=1; continue; }
        fi
        # both spellings of the old place: a record names the job's old vms/ (a machine's
        # project's file), a later one the moved job's
        _anfs_migrate_map_add "$d/vms" "$new/machines"
        _anfs_migrate_map_add "$new/vms" "$new/machines"
      fi
    fi
    if [[ -f "$f/.job.yml" ]]; then
      if anfs_migrate_dry; then
        anfs_item "$(anfs_display "$new/.job.yml")" rewrite "org: $org, the origins that moved"
      else
        O="$org" yq -i '.org = strenv(O)' "$f/.job.yml" || rc=1
        anfs_migrate_rewrite "$f/.job.yml" || true
        anfs_item "$(anfs_display "$new/.job.yml")" rewritten "org: $org, the origins that moved"
      fi
    fi
    if [[ -d "$oldc/$job" ]]; then
      anfs_path_reply scratch cache "org=$org" "job=$job"
      anfs_migrate_move "$oldc/$job" "${REPLY%/scratch}" "job $job's scratch" || rc=1
    fi
  done
  # a scratch no job has: left (a cache), said
  for d in "$oldc"/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}" job="${d##*/}"
    anfs_job_dir "$job" && continue
    [[ -d "$old/$job" ]] && continue
    anfs_item "$(anfs_display "$d")" kept "no job has it: a cache, remove it when it is not wanted"
  done
  anfs_migrate_dry || anfs_migrate_rmdir "$old" "$oldc" || true
  return "$rc"
}
