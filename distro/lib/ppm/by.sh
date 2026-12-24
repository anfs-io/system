#!/usr/bin/env bash
# Who asked for each installed package: the tracker's `by:` list (plan catalog/05-records; the
# shared helpers and the vocabulary are lib/anfs/record.sh's), the dependents guard on remove, and
# `ppm prune`.
#
#   by: [manual]                        ppm install <pkg> by hand (and every tracker written before
#                                       by: existed: one with no by: reads as manual, so nothing
#                                       that was installed already is ever pruned unasked). `hand`,
#                                       manual's name before 2026-12-14, reads as manual and is
#                                       written back as manual
#   by: ["stack:anfs/system"]           whoever ran ppm install --by stack:anfs/system: a claim is an
#                                       opaque label, stored and matched on remove, never interpreted
#                                       (anfs's stacks pass stack:<id>; space:<id>, onboard, ...)
#   by: ["dep:anfs/app"]                anfs/app is installed and depends on it (depends:, a bare
#                                       name holding every layer of the name)
#
# - install adds the run's claim (PPM_CLAIM: manual, or --by's label) to each package it
#   was asked for, and dep:<layer> to each dependency of a layer it resolved, the ones already
#   installed and left as they are included.
# - remove drops the run's claim and removes a layer only when nobody else asks for it. A manual
#   remove of what other installed packages depend on is refused, naming them; -f removes it
#   anyway, saying what it breaks. A layer removed drops its dep: claims everywhere.
# - prune removes the layers nobody asks for (dep: claims of layers no longer installed do not
#   count), dependents first.
#
# Not the bootstrap set: bash 5 (ppm re-execs under it). Needs lib/anfs/record.sh and packages.sh.

# The claim this run makes on what it is asked to install or remove (bin/ppm: --by)
PPM_CLAIM="${PPM_CLAIM:-manual}"
[[ "$PPM_CLAIM" != hand ]] || PPM_CLAIM=manual

# What a tracker with no by: reads as when this run adds a claim to it: manual, or nobody when
# PPM_MISSING_BY=none: such a tracker is then the run's claim's alone (anfs's one-time migration of
# its stack records sets it, so what a stack installed itself is still removed with it).
_ppm_by_missing() { [[ "${PPM_MISSING_BY:-manual}" == none ]] || echo manual; }

# --- Reading --------------------------------------------------------------------------------------

# Every tracker's layer and who asks for it, in one yq call: PPM_BY_OF[<org>/<pkg>]="claim ...". A
# tracker with no by: is manual when it records a version (written before by: existed), else nobody
# (a seed an older ppm's declared-resource handler left; nothing writes one now).
_ppm_by_load() {
  declare -gA PPM_BY_OF=()
  local -a trackers=()
  local t file by
  for t in "$PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$t" && "${t%/*}" != "$PPM_INSTALLED_DIR" ]] && trackers+=("$t")
  done
  [[ ${#trackers[@]} -gt 0 ]] || return 0
  while IFS=$'\t' read -r file by; do
    [[ -n "$file" ]] || continue
    file="${file#"$PPM_INSTALLED_DIR"/}"
    PPM_BY_OF[${file%.yml}]="${by#=}"
  done < <(yq -N -r 'filename + "\t=" + ((.by // (select(has("version")) | ["manual"]) // []) | map(sub("^hand$"; "manual")) | unique | join(" "))' \
    "${trackers[@]}" 2>/dev/null)
  # A tracker yq could not read: as before by:, manual
  for t in "${trackers[@]}"; do
    file="${t#"$PPM_INSTALLED_DIR"/}" file="${file%.yml}"
    [[ -n "${PPM_BY_OF[$file]+x}" ]] || PPM_BY_OF[$file]=manual
  done
}

# What each installed layer's package.yml depends on: PPM_DEPS_OF[<org>/<pkg>]=" spec ... " (one yq
# call; a layer whose source is gone depends on nothing)
_ppm_deps_load() {
  declare -gA PPM_DEPS_OF=()
  local -a metas=()
  local -A id_of=()
  local q meta deps
  for q in "${!PPM_BY_OF[@]}"; do
    ppm_pkg_dir_reply "$q" 2>/dev/null || continue
    meta="$REPLY/package.yml"
    [[ -f "$meta" ]] && metas+=("$meta") id_of[$meta]="$q"
  done
  [[ ${#metas[@]} -gt 0 ]] || return 0
  while IFS=$'\t' read -r meta deps; do
    [[ -n "$meta" && -n "${id_of[$meta]:-}" ]] || continue
    PPM_DEPS_OF[${id_of[$meta]}]=" ${deps#=} "
  done < <(_yq_metas 'filename + "\t=" + ([.depends // []] | flatten | join(" "))' "${metas[@]}")
}

# Who asks for <org>/<pkg>, one per line (manual when its tracker has no by:)
# Usage: _ppm_by <org> <pkg>
_ppm_by() {
  local t
  t=$(_tracker_path "$1" "$2")
  [[ -f "$t" ]] || return 0
  if yq -e 'has("version")' "$t" >/dev/null 2>&1; then anfs_record_by "$t" . manual
  else anfs_record_by "$t"; fi
}

# The installed layers that depend on <org>/<pkg> and are not in <gone> (" q ... "): by its
# dep: claims and by their package.yml (a dependent installed before by: existed). After
# _ppm_by_load and _ppm_deps_load. One per line.
# Usage: _ppm_dependents <org>/<pkg> [gone]
_ppm_dependents() {
  local q="$1" gone="${2:- }" name="${1#*/}" d c
  local -A out=()
  for c in ${PPM_BY_OF[$q]:-}; do
    [[ "$c" == dep:* ]] || continue
    d="${c#dep:}"
    [[ -n "${PPM_BY_OF[$d]+x}" && "$gone" != *" $d "* && "$d" != "$q" ]] && out[$d]=1
  done
  for d in "${!PPM_DEPS_OF[@]}"; do
    [[ "$d" != "$q" && "$gone" != *" $d "* ]] || continue
    [[ "${PPM_DEPS_OF[$d]}" == *" $q "* || "${PPM_DEPS_OF[$d]}" == *" $name "* ]] && out[$d]=1
  done
  [[ ${#out[@]} -eq 0 ]] || printf '%s\n' "${!out[@]}" | sort
}

# Who asks for <org>/<pkg> that counts, after _ppm_by_load and _ppm_deps_load: its claims but
# <except> and dep: claims of layers not installed (or in <gone>), and dep:<d> for each installed
# dependent. Into PPM_LEFT (an array).
# Usage: _ppm_by_left <org>/<pkg> [except] [gone]
_ppm_by_left() {
  local q="$1" except="${2:-}" gone="${3:- }" c d
  PPM_LEFT=()
  for c in ${PPM_BY_OF[$q]:-}; do
    [[ "$c" != "$except" ]] || continue
    if [[ "$c" == dep:* ]]; then
      d="${c#dep:}"
      [[ -n "${PPM_BY_OF[$d]+x}" && "$gone" != *" $d "* ]] || continue
    fi
    PPM_LEFT+=("$c")
  done
  while IFS= read -r d; do
    [[ -n "$d" && " ${PPM_LEFT[*]} " != *" dep:$d "* ]] && PPM_LEFT+=("dep:$d")
  done < <(_ppm_dependents "$q" "$gone")
  return 0
}

# --- Installing -----------------------------------------------------------------------------------

# The claims this install makes, after resolve_deps and before _drop_satisfied_deps:
# PPM_BY_FOR[repo/pkg]=" claim ... ": PPM_CLAIM on each layer of what was asked for
# (EXPANDED_PACKAGES), dep:<layer> on each layer a resolved layer depends on.
_ppm_by_plan() {
  declare -gA PPM_BY_FOR=()
  PPM_BY_WRITTEN=" "
  local i j layer name spec d
  for i in "${!RESOLVE_ORDER[@]}"; do
    layer="${RESOLVE_ORDER[$i]}" name="${layer##*/}"
    for spec in ${EXPANDED_PACKAGES[@]+"${EXPANDED_PACKAGES[@]}"}; do
      if [[ "$spec" == "$layer" || ( "$spec" != */* && "$spec" == "$name" ) ]]; then
        _ppm_by_add "$layer" "$PPM_CLAIM"
      fi
    done
    while IFS= read -r d; do
      [[ -n "$d" ]] || continue
      for j in "${!RESOLVE_ORDER[@]}"; do
        [[ $j -ne $i ]] || continue
        if [[ "$d" == "${RESOLVE_ORDER[$j]}" || ( "$d" != */* && "$d" == "${RESOLVE_ORDER[$j]##*/}" ) ]]; then
          _ppm_by_add "${RESOLVE_ORDER[$j]}" "dep:$layer"
        fi
      done
    done < <(meta_depends "${RESOLVE_DIRS[$i]}")
  done
}

_ppm_by_add() {
  [[ "${PPM_BY_FOR[$1]:- }" == *" $2 "* ]] || PPM_BY_FOR[$1]="${PPM_BY_FOR[$1]:- }$2 "
}

# The claims this run adds to <org>/<pkg> (meta_mark_installed), one per line
_ppm_by_new() {
  [[ -n "${PPM_BY_FOR[$1]+x}" ]] || return 0
  PPM_BY_WRITTEN+="$1 "
  printf '%s\n' ${PPM_BY_FOR[$1]}
}

# The claims on layers this run left as they were (installed already): added to their trackers
_ppm_by_apply_kept() {
  local q t c
  [[ -n "${PPM_BY_FOR[*]+x}" ]] || return 0
  for q in "${!PPM_BY_FOR[@]}"; do
    [[ "${PPM_BY_WRITTEN:- }" != *" $q "* ]] || continue
    t=$(_tracker_path "${q%%/*}" "${q#*/}")
    [[ -f "$t" ]] || continue
    for c in ${PPM_BY_FOR[$q]}; do
      anfs_record_claim "$t" "$c" . "$(_ppm_by_missing)" || ppm_fail "could not record $c in $q's tracker" || true
    done
  done
}

# --- Removing -------------------------------------------------------------------------------------

# Whether <org>/<pkg> may go now, for a remove with PPM_CLAIM. REPLY:
#   remove  nobody else asks (or -f: PPM_DECIDE_MSG says who still asked and what it breaks)
#   keep    others still ask: the claim is dropped and the tracker says who is left; PPM_DECIDE_MSG
#   refuse  a manual remove of what installed packages depend on, nothing else asking: nothing
#           changed; PPM_DECIDE_MSG names them
# A plan (-n: dry_run) decides the same, the layers it has planned so far (PPM_PLAN_GONE, remover's)
# counted as gone, and writes nothing.
# Usage: _ppm_remove_decide <repo> <pkg>
_ppm_remove_decide() {
  local q="$1/$2" c deps="" others=false t
  PPM_DECIDE_MSG=""
  _ppm_by_load
  _ppm_deps_load
  _ppm_by_left "$q" "$PPM_CLAIM" "${PPM_PLAN_GONE:- }"
  if [[ ${#PPM_LEFT[@]} -eq 0 ]]; then REPLY=remove; return 0; fi
  for c in "${PPM_LEFT[@]}"; do
    if [[ "$c" == dep:* ]]; then deps+=" ${c#dep:}"; else others=true; fi
  done
  if ${force:-false}; then
    REPLY=remove
    PPM_DECIDE_MSG="Removing $q although it is asked for by $(_ppm_by_csv "${PPM_LEFT[@]}") (-f)"
    [[ -z "$deps" ]] || PPM_DECIDE_MSG+=$'\n'"  it breaks what depends on it:$deps"
    return 0
  fi
  if ! $others && [[ "$PPM_CLAIM" == manual ]]; then
    REPLY=refuse
    PPM_DECIDE_MSG="Not removed: $q is needed by$deps (ppm remove -f $q removes it anyway)"
    return 0
  fi
  REPLY=keep
  t=$(_tracker_path "$1" "$2")
  ${dry_run:-false} || anfs_record_set_by "$t" . "${PPM_LEFT[@]}" || ppm_fail "could not write $q's tracker" || true
  PPM_DECIDE_MSG="keep   $q: still asked for by $(_ppm_by_csv "${PPM_LEFT[@]}")"
}

_ppm_by_csv() { local IFS=,; echo "$*"; }

# <org>/<pkg> is gone: no tracker names it as a dependent any more
# Usage: _ppm_by_drop_dep <org>/<pkg>
_ppm_by_drop_dep() {
  local t
  for t in "$PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$t" ]] || continue
    grep -qF -- "dep:$1" "$t" 2>/dev/null || continue
    anfs_record_unclaim "$t" "dep:$1" . manual >/dev/null || ppm_fail "could not drop dep:$1 from $t" || true
  done
}

# ppm move: a dependent's dep: claims follow it to its new source
# Usage: _ppm_by_rename_dep <old repo/pkg> <new repo/pkg>
_ppm_by_rename_dep() {
  local t
  for t in "$PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$t" ]] || continue
    grep -qF -- "dep:$1" "$t" 2>/dev/null || continue
    anfs_record_claim "$t" "dep:$2" . manual && anfs_record_unclaim "$t" "dep:$1" . manual >/dev/null ||
      ppm_fail "could not rename dep:$1 in $t" || true
  done
}

# --- An extension's remove: what only it brought -----------------------------------------------

# The layers a remove of <layer>... takes with it (installer.sh's cmd_remove, ppm_extensions): each
# installed layer one of them depends on (a dep: claim) that nobody else asks for once they are
# gone, then theirs, into PPM_CASCADE in removal order (dependents first). A layer someone asked
# for themselves (manual, a stack's, a space's) stays.
# Usage: _ppm_cascade_plan <org>/<pkg>...
_ppm_cascade_plan() {
  local q c changed=true gone=" $* " from
  PPM_CASCADE=()
  _ppm_by_load
  _ppm_deps_load
  while $changed; do
    changed=false
    for q in $(printf '%s\n' "${!PPM_BY_OF[@]}" | sort); do
      [[ "$gone" != *" $q "* ]] || continue
      from=false
      for c in ${PPM_BY_OF[$q]:-}; do
        [[ "$c" != dep:* || "$gone" != *" ${c#dep:} "* ]] || from=true
      done
      $from || continue
      _ppm_by_left "$q" "" "$gone"
      [[ ${#PPM_LEFT[@]} -eq 0 ]] || continue
      PPM_CASCADE+=("$q")
      gone+="$q "
      changed=true
    done
  done
}

# The software ppm installed for <layer>... that no other installed layer records or declares,
# "<manager>: <name> ..." per manager (brew, cask, system; what the distro installed with the
# system ones, system_brought, as a count), for the line a remove says first
# Usage: _ppm_software_going <org>/<pkg>...
_ppm_software_going() {
  local gone=" $* " q m name t other dir keep
  for m in system system_brought brew cask; do
    local names=""
    for q in "$@"; do
      for name in $(meta_installed_deps "${q%%/*}" "${q#*/}" "$m"); do
        [[ " $names " == *" $name "* ]] && continue
        keep=false
        for t in "$PPM_INSTALLED_DIR"/*/*.yml; do
          [[ -f "$t" ]] || continue
          other="${t#"$PPM_INSTALLED_DIR"/}" other="${other%.yml}"
          [[ "$gone" != *" $other "* ]] || continue
          if grep -qxF -- "$name" <<< "$(meta_installed_deps "${other%%/*}" "${other#*/}" "$m")"; then keep=true; break; fi
          dir=""
          ! ppm_pkg_dir_reply "$other" 2>/dev/null || dir="$REPLY"
          if [[ -n "$dir" && -d "$dir" ]] && grep -qxF -- "$name" <<< "$(meta_deps "$dir" "$m" 2>/dev/null)"; then keep=true; break; fi
        done
        $keep || names+=" $name"
      done
    done
    [[ -z "$names" ]] || case "$m" in
      system) printf '%s:%s\n' "$(system_pkg_manager)" "$names" ;;
      system_brought) local n; n=$(printf '%s\n' $names | grep -c .); printf '%s: and %s it installed with them\n' "$(system_pkg_manager)" "$n" ;;
      cask) printf 'brew cask:%s\n' "$names" ;;
      *) printf '%s:%s\n' "$m" "$names" ;;
    esac
  done
}

# --- ppm prune ------------------------------------------------------------------------------------

# The layers nobody asks for, into PPM_PRUNE in removal order: those with no claim that counts,
# then those whose only askers are in the list already (dependents first)
_ppm_prune_plan() {
  local q changed=true gone=" "
  PPM_PRUNE=()
  _ppm_by_load
  _ppm_deps_load
  while $changed; do
    changed=false
    for q in $(printf '%s\n' "${!PPM_BY_OF[@]}" | sort); do
      [[ "$gone" != *" $q "* ]] || continue
      _ppm_by_left "$q" "" "$gone"
      [[ ${#PPM_LEFT[@]} -eq 0 ]] || continue
      PPM_PRUNE+=("$q")
      gone+="$q "
      changed=true
    done
  done
}

# ppm prune [-n] [-y]: remove the packages nobody asks for (by: empty)
cmd_prune() {
  collect_repos
  _ppm_prune_plan
  if [[ ${#PPM_PRUNE[@]} -eq 0 ]]; then
    ppm_say "Nothing to prune: every installed package is asked for"
    return 0
  fi
  local p
  ppm_say "Nobody asks for:"
  for p in "${PPM_PRUNE[@]}"; do ppm_say "  $p"; done
  # the plan: what each takes, as ppm remove -n says it (installer.sh)
  if ${dry_run:-false} || ! ${yes:-false}; then _remove_plan "${PPM_PRUNE[@]}"; fi
  if ${dry_run:-false}; then
    ppm_say "Nothing removed (-n)"
    return 0
  fi
  anfs_confirm "prune removes ${#PPM_PRUNE[@]} packages nobody asks for" "Remove them?"
  remover "${PPM_PRUNE[@]}"
  _ppm_callback_invoke package.removed ${PPM_REMOVED[@]+"${PPM_REMOVED[@]}"}
  _remove_undo_say
  flush_user_messages
  return "${PPM_REMOVE_RC:-0}"
}
