#!/usr/bin/env bash
# ppm: its records follow a source that moved: the relocation's ppm step (the engine is
# lib/anfs/rename.sh, anfs_src_relocate; anfs-y7xwg: ppm's records are its own, so the step that
# rewrites them is ppm's). Run in the engine's process, under ppm's lock (ppm_lock), with its
# variables and helpers: RN_IDS (the organisation's label changes), _RN_OLD, _RN_NEW, RN_DRY (-n),
# RN_FAILED, the yq filters ANFS_RN_ID and ANFS_RN_PATHS, and anfs_relocate_edit, _rn_item, _rn_disp.
#
#   ppm_relocate   (ids) installed/<old>/<pkg>.yml to installed/<new>/ (a record <new> has already
#                  is merged: who asks, files, links and software are the union, the rest the newer
#                  record's); in every record the by: labels naming <old>/ (dep:<old>/x,
#                  stack:<old>/x, container:<old>/x, any --by label); claims.yml's claimant and
#                  owner; the backup manifest's owner. (always) paths into the clone, in every record
#
# Functions only; the bash floor, yq and awk. Sourced by lib/anfs/rename.sh beside lib/ppm.
[[ -z "${_PPM_RELOCATE_SH:-}" ]] || return 0
_PPM_RELOCATE_SH=1
declare -F ppm_installed >/dev/null || source "${BASH_SOURCE[0]%/*}/installed.sh"

# One tracker merged into another (both ppm's): who asks, files, links and software are
# the union; the rest is <into>'s. -n: nothing. Usage: _ppm_relocate_merge <from> <into>
_ppm_relocate_merge() {
  local out
  $RN_DRY && return 0
  out=$(yq eval-all '
    select(fileIndex == 0) as $a | select(fileIndex == 1) as $b
    | ($a * $b)
    | .by = ((($a.by // []) + ($b.by // [])) | unique)
    | .files = ((($a.files // []) + ($b.files // [])) | unique)
    | .links = ((($a.links // []) + ($b.links // [])) | unique_by(.dest))
    | .installed_deps = (($a.installed_deps // {}) *+ ($b.installed_deps // {}) | map_values(unique))
    | with(select((.by | length) == 0); del(.by)) | with(select((.files | length) == 0); del(.files))
    | with(select((.links | length) == 0); del(.links))
    | with(select((.installed_deps | length) == 0); del(.installed_deps))
  ' "$1" "$2") || { RN_FAILED+=("$(_rn_disp "$2")"); return 1; }
  anfs_write_atomic "$2" "$out"$'\n' || { RN_FAILED+=("$(_rn_disp "$2")"); return 1; }
  rm -f -- "$1"
}

ppm_relocate() {
  local t pkg into moved=0 merged=0 n=0 m c RN_INST
  local -a names=()
  _ppm_state_reply; RN_INST="$REPLY/installed" m="$REPLY/backup/manifest"
  if ! $RN_IDS; then
    # only where the checkout is: the paths into it
    for t in "$RN_INST"/*/*.yml; do
      [[ -f "$t" ]] || continue
      anfs_relocate_edit "$t" "$ANFS_RN_PATHS" && n=$((n + 1))
    done
    (( n == 0 )) || _rn_item "$(_rn_disp "$RN_INST")/*/*.yml" rewrite rewritten "$n tracker$( ((n == 1)) || echo s): paths into the checkout"
    return 0
  fi
  # the trackers of <old>: to installed/<new>/
  for t in "$RN_INST/$_RN_OLD"/*.yml; do
    [[ -f "$t" ]] || continue
    pkg="${t##*/}" into="$RN_INST/$_RN_NEW/$pkg"
    if [[ -f "$into" ]]; then
      _ppm_relocate_merge "$t" "$into" && merged=$((merged + 1)) && names+=("${pkg%.yml}")
    else
      $RN_DRY || { mkdir -p -- "$RN_INST/$_RN_NEW" && mv -- "$t" "$into"; } || { RN_FAILED+=("$(_rn_disp "$t")"); continue; }
      moved=$((moved + 1))
    fi
  done
  $RN_DRY || rmdir -- "$RN_INST/$_RN_OLD" 2>/dev/null || true
  if (( moved + merged > 0 )); then
    _rn_item "$(_rn_disp "$RN_INST/$_RN_OLD")/" move moved \
      "$moved tracker$( ((moved == 1)) || echo s) -> installed/$_RN_NEW/$( ((merged == 0)) || echo ", $merged merged into the one $_RN_NEW has (${names[*]})")"
  fi
  # in every tracker: who asks, and paths into the clone
  for t in "$RN_INST"/*/*.yml; do
    [[ -f "$t" ]] || continue
    anfs_relocate_edit "$t" "(select(has(\"by\")) | .by[] | select(tag == \"!!str\")) |= $ANFS_RN_ID | $ANFS_RN_PATHS" && n=$((n + 1))
  done
  (( n == 0 )) || _rn_item "$(_rn_disp "$RN_INST")/*/*.yml" rewrite rewritten \
    "$n tracker$( ((n == 1)) || echo s): by: labels $_RN_OLD/... -> $_RN_NEW/..., paths into the clone"
  if anfs_relocate_edit "$RN_INST/claims.yml" "(.[] | select(has(\"claimant\")) | .claimant) |= $ANFS_RN_ID | (.[] | select(has(\"owner\")) | .owner) |= $ANFS_RN_ID"; then
    _rn_item "$(_rn_disp "$RN_INST/claims.yml")" rewrite rewritten "claimant and owner $_RN_OLD/... -> $_RN_NEW/..."
  fi
  if [[ -f "$m" ]]; then
    c=$(awk -F'\t' -v o="$_RN_OLD/" 'index($1, o) == 1 { n++ } END { print n + 0 }' "$m")
    if (( c > 0 )); then
      if ! $RN_DRY; then
        awk -F'\t' -v OFS='\t' -v o="$_RN_OLD/" -v n="$_RN_NEW/" 'index($1, o) == 1 { $1 = n substr($1, length(o) + 1) } { print }' "$m" > "$m.tmp" &&
          mv -- "$m.tmp" "$m" || RN_FAILED+=("$(_rn_disp "$m")")
      fi
      _rn_item "$(_rn_disp "$m")" rewrite rewritten "$c owner$( ((c == 1)) || echo s) $_RN_OLD/... -> $_RN_NEW/..."
    fi
  fi
}
