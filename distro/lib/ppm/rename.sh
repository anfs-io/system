#!/usr/bin/env bash
# ppm: a package its source renamed (anfs-mku3m: anfs/anfs is anfs/core, anfs/anfs-temp
# anfs/agents). The old name stays in its source for the transition, as a stub: a package.yml
# whose meta.renamed names the new one (a bare name: the same organisation's; or <org>/<name>),
# which it depends on, with nothing to link and no hook. An older ppm upgrades through the stub as
# through any package (the new one comes as its dependency; the links, dangling into where the
# old one was, are the plan's replace). This ppm's upgrade (ppm_tidy: ppm upgrade, ppm __tidy)
# folds an installed old name into the new one instead, once, a line each:
#
#   renamed  <org>/<old> is <org>/<new>: its tracker moves (merged into the new one's when that is
#            installed: who asks, files, links and software the union, the rest the new one's);
#            every record that names it names the new one (dep: claims in every tracker,
#            claims.yml, the callback registration, the backup manifest, anfs's stack records);
#            the claim the stub's own install made on the new one (dep:<org>/<old>) goes; its links
#            into where it was are made again from the new one's home/. No hook runs, nothing is
#            installed or removed: the content did not change, only its name. The new one's next
#            install (ppm upgrade's, its version newer) is an ordinary one. The event log keeps the
#            old name (history).
#
# Layers are by bare name, so a rename is the name's: a layer of the old name in another
# organisation (a person's settings over core's: <you>/anfs over anfs/anfs) is folded the same way
# once its own source renames it (packages/<old> to packages/<new>, the old one gone); until then
# it is named, every run, with the command that renames it.
#
# Sourced by ~/.local/bin/ppm with ppm's other libraries (installer.sh's _remove_gone_links,
# by.sh, move.sh's _move_rename); functions only.

# The renames the sources declare: PPM_RENAMED[<org>/<old>]=<org>/<new> (the stubs), and
# PPM_RENAMED_NAME[<old>]=<new> (the names, for the other organisations' layers)
declare -gA PPM_RENAMED=() PPM_RENAMED_NAME=() PPM_RENAMED_RANK=()

# The priority rank of organisation <org> (its first source's place in the priority order, 0 the
# highest) into REPLY; false when no source here is its
_ppm_org_rank() {
  local i
  for i in ${ANFS_SRC_NAMES[@]+"${!ANFS_SRC_NAMES[@]}"}; do
    if [[ "${ANFS_SRC_NAMES[$i]%%/*}" == "$1" ]]; then REPLY=$i; return 0; fi
  done
  return 1
}
ppm_renames_load() {
  local i f new id
  local -a metas=()
  PPM_RENAMED=() PPM_RENAMED_NAME=() PPM_RENAMED_RANK=()
  _ppm_repos_loaded
  for i in ${ANFS_SRC_NAMES[@]+"${!ANFS_SRC_NAMES[@]}"}; do
    for f in "${ANFS_SRC_KDIRS[$i]}"/*/package.yml; do
      if [[ -f "$f" ]]; then metas+=("$f"); fi
    done
  done
  (( ${#metas[@]} )) || return 0
  while IFS=$'\t' read -r f new; do
    [[ -n "$new" ]] || continue
    ppm_pkg_id_reply "$f" || continue
    id="$REPLY"
    [[ "$new" == */* ]] || new="${id%%/*}/$new"
    [[ "$new" != "$id" ]] || continue
    PPM_RENAMED[$id]="$new"
    PPM_RENAMED_NAME[${id#*/}]="${new#*/}"
    # the stub's place: the name's rename is a layer's only above it (a person's layer of core's
    # package, never core's package of the name a person's source renamed)
    if _ppm_org_rank "${id%%/*}"; then PPM_RENAMED_RANK[${id#*/}]=$REPLY; fi
  done < <(_yq_metas 'select(.meta.renamed != null) | filename + "\t" + (.meta.renamed | tostring)' "${metas[@]}")
}

# The fold each installed package needs, as the sources now say (ppm_tidy's renamed lines)
ppm_tidy_renamed() {
  local t q org pkg new dir rank
  ppm_renames_load
  (( ${#PPM_RENAMED_NAME[@]} )) || return 0
  for t in "$PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$t" ]] || continue
    q="${t#"$PPM_INSTALLED_DIR"/}" q="${q%.yml}" org="${q%%/*}" pkg="${q#*/}"
    new="${PPM_RENAMED[$q]:-}"
    if [[ -z "$new" ]]; then
      [[ -n "${PPM_RENAMED_NAME[$pkg]:-}" ]] || continue
      # only a layer above the stub's source (a higher priority) is a layer of the renamed one
      rank="${PPM_RENAMED_RANK[$pkg]:-}"
      [[ -n "$rank" ]] && _ppm_org_rank "$org" && (( REPLY < rank )) || continue
      new="$org/${PPM_RENAMED_NAME[$pkg]}"
      if ! ppm_pkg_gone "$q"; then
        # a layer of the old name its source still has: the person's to rename
        ppm_pkg_dir_reply "$q" && dir="${REPLY%/packages/*}" || dir=""
        anfs_item "$q" waits "a layer of $pkg, which is ${PPM_RENAMED_NAME[$pkg]} now: rename it in its source${dir:+ (git -C $(anfs_display "$dir") mv packages/$pkg packages/${PPM_RENAMED_NAME[$pkg]}, commit)}, then ppm upgrade"
        continue
      fi
      # gone: folded when its organisation has the new name
      ppm_pkg_dir_reply "$new" || continue
    fi
    ppm_pkg_fold "$q" "$new"
  done
  PPM_CURRENT_PACKAGE=""
}

# Fold the installed <old> into <new> (the file's header). Usage: ppm_pkg_fold <org>/<old> <org>/<new>
ppm_pkg_fold() {
  local old="$1" new="$2" ndir ot nt files rel had=false relinked="" n=0 out fact
  ppm_pkg_dir_reply "$new" || { anfs_item "$old" waits "renamed $new, which no source has"; return 1; }
  ndir="$REPLY"
  ot=$(_tracker_path "${old%%/*}" "${old#*/}") nt=$(_tracker_path "${new%%/*}" "${new#*/}")
  [[ -f "$ot" ]] || return 0
  [[ ! -f "$nt" ]] || had=true
  PPM_CURRENT_PACKAGE="$new"
  files=$(meta_installed_files "${old%%/*}" "${old#*/}")
  # its links into where it was (the old package's directories, the stub's now): gone, as a gone
  # package's (a path another installed package records, or anything else there, is left)
  _remove_gone_links "${old%%/*}" "${old#*/}"

  # the tracker: moved, or merged into the new one's
  if $had; then
    out=$(yq eval-all '
      select(fileIndex == 0) as $a | select(fileIndex == 1) as $b
      | ($a * $b)
      | .by = ((($a.by // []) + ($b.by // [])) | unique)
      | .files = ((($a.files // []) + ($b.files // [])) | unique)
      | .links = ((($a.links // []) + ($b.links // [])) | unique_by(.dest))
      | .installed_deps = (($a.installed_deps // {}) *+ ($b.installed_deps // {}) | map_values(unique))
      | with(select((.files | length) == 0); del(.files))
      | with(select((.links | length) == 0); del(.links))
      | with(select((.installed_deps | length) == 0); del(.installed_deps))
    ' "$ot" "$nt") && _tracker_write "$nt" "$out"$'\n' && rm -f -- "$ot" ||
      { ppm_fail "could not merge $old's tracker into $new's: left as they are" || true; return 1; }
  else
    mkdir -p "${nt%/*}" && mv -- "$ot" "$nt" || { ppm_fail "could not move $old's tracker to $new" || true; return 1; }
  fi
  rmdir -- "${ot%/*}" 2>/dev/null || true

  # who asks: the stub's own claim on the new one goes, every other dep:<old> is dep:<new>
  anfs_record_unclaim "$nt" "dep:$old" . manual >/dev/null 2>&1 || true
  ! declare -F _ppm_by_rename_dep >/dev/null || _ppm_by_rename_dep "$old" "$new"
  # claims.yml, the callback registration, the backup manifest (move.sh's, as ppm move renames them)
  ! declare -F _move_rename >/dev/null || _move_rename "$old" "$new"
  _ppm_fold_stacks "$old" "$new"

  # the links: the old one's files the new one has, made again from its home/
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    [[ ! -e "$PPM_ROOT/$rel" && ! -L "$PPM_ROOT/$rel" ]] || continue
    [[ -e "$ndir/home/$rel" ]] || continue
    relinked+="$rel"$'\n'
  done <<< "$files"
  if [[ -n "$relinked" ]]; then
    if anfs_link_apply "$ndir/home" "$PPM_ROOT" <(printf '%s' "$relinked") >/dev/null; then
      n=$(grep -c . <<< "$relinked")
    else
      ppm_fail "$old is $new, but its links are not all made again: ppm install -f $new" || true
    fi
  fi
  # the tracker's files: the new one's own (merged) and those made again; a path left or not the
  # new one's any more is no file of it
  out=$(R="$relinked" H=$($had && echo true || echo false) yq '
      .files = ((if strenv(H) == "true" then (.files // []) else [] end) + (strenv(R) | split("\n") | map(select(. != ""))) | unique)
      | with(select((.files | length) == 0); del(.files))' "$nt") && _tracker_write "$nt" "$out"$'\n' ||
    ppm_fail "could not write $new's tracker" || true
  # (no command substitution whose status is a test: under set -e an assignment fails with it)
  fact="-> $new: its record"
  if (( n == 1 )); then fact+=", 1 link made again"
  elif (( n > 1 )); then fact+=", $n links made again"
  fi
  if $had; then fact+=" (merged into the one installed)"; fi
  if (( ${#PPM_GONE_LEFT[@]} )); then
    fact+="; left (not its links):"
    for rel in "${PPM_GONE_LEFT[@]}"; do fact+=" ~/$rel"; done
  fi
  anfs_item "$old" renamed "$fact"
}

# anfs's stack records (stm's: $ANFS_STATE_HOME/stacks/<org>/<name>.yml): a package resource
# <old> is <new> (once, when a record has both)
_ppm_fold_stacks() {
  local f out
  for f in "${ANFS_STATE_HOME:-/nonexistent}"/stacks/*/*.yml; do
    [[ -f "$f" ]] || continue
    O="$1" yq -e '.resources[]? | select(.kind == "packages" and .resource == strenv(O))' "$f" >/dev/null 2>&1 || continue
    out=$(O="$1" N="$2" yq '
        (.resources[] | select(.kind == "packages" and .resource == strenv(O)) | .resource) = strenv(N)
        | .resources |= unique_by(.kind + " " + .resource)' "$f") &&
      _tracker_write "$f" "$out"$'\n' || ppm_fail "could not rename $1 in $(anfs_display "$f")" || true
  done
}
