#!/usr/bin/env bash
# The implode command: remove everything ppm has put on this machine
#
# Removes every installed package the way `ppm remove` would (hooks, unlinking, the brew formulas and
# casks ppm installed), dependents before their dependencies. anfs/core
# depends on ppm, so it goes first; ppm keeps running from what it already loaded.
# Then deletes ppm's own directories. Left alone:
#   - the bootstrap software: Homebrew, anfs's formulas (anfs-core, a door's) and their dependencies (yq, jq, mise, bash)
#   - system packages (apt/dnf), which ppm never removes
#   - what other tools manage (pcm containers, psm skills, wsm spaces); run their implode first,
#     or `anfs implode`, which does. A pcm with running containers refuses removal in its
#     pre_remove hook, which stops this run.
#   - the sources under ~/.local/share/anfs: they are anfs's (anfs implode deletes them)
# -n (dry_run) prints the plan and changes nothing: each package as `ppm remove -n` plans it
# (whoever asked for it), brew's cascade, the links no tracker knew, the directories; without -y
# the same plan comes before the question.

cmd_implode() {
  local yes="${yes:-false}" dry_run="${dry_run:-false}"

  local -a installed=()
  local tracker repo pkg
  for tracker in "$_PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$tracker" ]] || continue
    repo=$(basename "$(dirname "$tracker")")
    pkg=$(basename "$tracker" .yml)
    installed+=("$repo/$pkg")
  done

  if $dry_run; then echo "Plan for ppm implode; nothing is changed (-n):"
  else echo "ppm implode removes:"; fi
  echo "  packages     ${#installed[@]} installed (${installed[*]:-none})"
  local dir
  for dir in "$ANFS_PPM_STATE_HOME" "$ANFS_PPM_DATA_HOME" "$ANFS_PPM_CONFIG_HOME" "$ANFS_PPM_CACHE_HOME" "$PPM_EXT_DIR"; do
    [[ -e "$dir" ]] && echo "  directory    ${dir/#$HOME/~}"
  done
  echo "Kept: Homebrew, anfs's formulas and their dependencies (yq, jq, mise), and system packages"

  local -a order=()
  collect_repos
  _implode_order "${installed[@]}"

  if $dry_run || ! $yes; then
    _implode_plan
    if $dry_run; then echo "Nothing is changed (-n)"; return 0; fi
  fi
  $yes || anfs_confirm "implode deletes everything ppm installed" "Implode ppm?"

  # remover reads these through dynamic scoping; force stays false so a refusing pre_remove
  # (pcm with containers running) stops the run instead of being overridden. ignore_by: everything
  # goes, whoever asked for it (remover skips by.sh's decision)
  local force=false keep_tracker=false ignore_by=true
  local qualified rel tracked_dirs=""
  # Every directory a tracked file sits in: linking made them real, and unlinking leaves them
  # behind empty
  for qualified in "${order[@]}"; do
    while IFS= read -r rel; do
      [[ "$rel" == */* ]] && tracked_dirs="$tracked_dirs${rel%/*}"$'\n'
    done < <(meta_installed_files "${qualified%%/*}" "${qualified#*/}")
  done
  for qualified in "${order[@]}"; do
    repo="${qualified%%/*}" pkg="${qualified#*/}"
    if find_package_dir "$qualified" >/dev/null 2>&1; then
      remover "$qualified"
    fi
    # The package's repo is gone, or remover found no layer: undo what the tracker recorded
    meta_is_installed "$repo" "$pkg" && _implode_orphan "$repo" "$pkg"
  done
  # What -f moved aside and no package removal put back (its package is gone, or the path was
  # still taken then): the backup dir goes with the state dir below, so it all goes home now
  _PPM_CURRENT_PACKAGE=""
  _backup_restore "" .pre-ppm
  flush_user_messages

  # Links into the sources that no tracker knew about (a tracker lost, a file moved by hand)
  _implode_sweep_links
  _implode_prune_dirs "$tracked_dirs"
  # and every other directory ppm made that is empty now (a stack's package removed before, whose
  # directory still held something then: anfs-ii85)
  if [[ -f "$ANFS_PPM_STATE_HOME/dirs" ]] && declare -F ppm_prune_dirs >/dev/null; then
    local -a made=()
    while IFS= read -r rel; do [[ -z "$rel" ]] || made+=("$rel"); done < <(sort -r "$ANFS_PPM_STATE_HOME/dirs")
    [[ ${#made[@]} -eq 0 ]] || ppm_prune_dirs "${made[@]}"
  fi

  for dir in "$ANFS_PPM_STATE_HOME" "$ANFS_PPM_DATA_HOME" "$ANFS_PPM_CACHE_HOME" "$ANFS_PPM_CONFIG_HOME" "$PPM_EXT_DIR"; do
    [[ -e "$dir" ]] || continue
    echo "Deleting ${dir/#$HOME/~}"
    rm -rf "${dir:?}"
  done
  # ppm's own link, as paths.sh places it (_ANFS_BIN_DIR): never $BIN_DIR, which a shell's rc exports
  # as the real ~/.local/bin and a test sourcing this file inherits (anfs-ycgo)
  # (in the home's layout only). An extension root goes too once nothing is left in it
  if [[ "$_PPM_ROOT" == "$HOME" ]]; then
    rm -f "$HOME/.local/bin/ppm"
  elif [[ -d "$_PPM_ROOT" ]]; then
    find "$_PPM_ROOT" -depth -type d -empty -delete 2>/dev/null || true
    [[ ! -d "$_PPM_ROOT" ]] || echo "Left in $_PPM_ROOT_DISP (not ppm's): $(find "$_PPM_ROOT" -mindepth 1 -maxdepth 3 ! -type d | head -3 | tr '\n' ' ')"
  fi
  rm -f "${TMPDIR:-/tmp}"/ppm-messages.* 2>/dev/null || true
  echo "ppm imploded. Open a new shell: this one still has ppm's functions loaded."
}

# The plan of an implode, nothing changed: each package in `order` as remover plans it (dry_run,
# ignore_by: whoever asked), one whose package no source has as its tracker's links, then brew's
# cascade (remover's), the leftover links into the sources, and ppm's own link
_implode_plan() {
  local qualified repo pkg rel link
  local -a present=()
  for qualified in "${order[@]}"; do
    if find_package_dir "$qualified" >/dev/null 2>&1; then
      present+=("$qualified")
    else
      repo="${qualified%%/*}" pkg="${qualified#*/}"
      echo "Remove $qualified (package gone; unlinking recorded files)"
      while IFS= read -r rel; do
        [[ -n "$rel" && -L "$_PPM_ROOT/$rel" ]] && echo "  unlink   $_PPM_ROOT_DISP/$rel"
      done < <(meta_installed_files "$repo" "$pkg")
    fi
  done
  if [[ ${#present[@]} -gt 0 ]]; then
    local dry_run=true ignore_by=true force=false keep_tracker=false
    remover "${present[@]}"
  fi
  while IFS= read -r link; do
    [[ -n "$link" ]] && echo "Remove leftover link $_PPM_ROOT_DISP${link#"$_PPM_ROOT"}"
  done < <(_implode_leftover_links)
  [[ "$_PPM_ROOT" != "$HOME" || ! -L "$HOME/.local/bin/ppm" ]] || echo "Remove ~/.local/bin/ppm"
  return 0
}

# Order installed packages for removal into `order`: a package goes only once no package still
# waiting depends on it by name
_implode_order() {
  local -a pending=("$@") next=()
  local qualified other dep dir blocked progress

  while [[ ${#pending[@]} -gt 0 ]]; do
    next=()
    progress=false
    for qualified in "${pending[@]}"; do
      blocked=false
      for other in "${pending[@]}"; do
        [[ "$other" == "$qualified" ]] && continue
        dir=$(find_package_dir "$other" 2>/dev/null) || continue
        dir=$(cut -f3 <<< "$dir")
        while IFS= read -r dep; do
          [[ -n "$dep" ]] || continue
          [[ "$dep" == "$qualified" || "$dep" == "${qualified#*/}" ]] && blocked=true
        done < <(meta_depends "$dir")
        $blocked && break
      done
      if $blocked; then
        next+=("$qualified")
      else
        order+=("$qualified")
        progress=true
      fi
    done
    # A dependency cycle among what is left: remove the rest in any order
    $progress || { order+=("${next[@]}"); break; }
    pending=("${next[@]}")
  done
}

# A tracker with no package to remove it through: unlink its recorded files, drop the tracker
_implode_orphan() {
  local repo="$1" pkg="$2" rel
  echo "Remove $repo/$pkg (package gone; unlinking recorded files)"
  while IFS= read -r rel; do
    [[ -n "$rel" && -L "$_PPM_ROOT/$rel" ]] && rm -f "$_PPM_ROOT/$rel"
  done < <(meta_installed_files "$repo" "$pkg")
  _ppm_event_log_removed "$repo" "$pkg" meta_mark_removed "$repo" "$pkg"
}

# Remove the directories linking created that are now empty, deepest first, up to the root ($HOME)
_implode_prune_dirs() {
  local rel dir
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    dir="$_PPM_ROOT/$rel"
    while [[ "$dir" != "$_PPM_ROOT" && "$dir" == "$_PPM_ROOT"/* ]]; do
      rmdir "$dir" 2>/dev/null || break
      dir="${dir%/*}"
    done
  done < <(printf '%s' "$1" | sort -ru)
}

# Remove every symlink under the root ($HOME) that points into $_ANFS_SOURCES_DIR (anfs_link_owner,
# live or dangling). find narrows to the links whose text names the sources dir's last two parts
# (anfs/sources), which every relative link into it has, however deep it sits. Under $HOME the
# anfs data dir is skipped (the sources, and an extension root, are not the home's links)
_implode_sweep_links() {
  local link
  while IFS= read -r link; do
    [[ -n "$link" ]] || continue
    echo "Removing leftover link ${link/#$HOME/~}"
    rm -f "$link"
  done < <(_implode_leftover_links)
}

# Those links, one per line (the sweep's, and the plan's)
_implode_leftover_links() {
  local tail="${_ANFS_SOURCES_DIR%/}" link skip="$ANFS_DATA_HOME"
  tail="${tail#"${tail%/*/*}"/}"
  [[ "$_PPM_ROOT" == "$HOME" ]] || skip="$_PPM_ROOT/.local/share/anfs"
  while IFS= read -r link; do
    [[ -n "$link" ]] || continue
    anfs_link_owner "$link" >/dev/null || continue
    printf '%s\n' "$link"
  done < <(find "$_PPM_ROOT" \( -name .git -o -name node_modules -o -name Library -o -path "$skip" \) -prune \
             -o -type l -lname "*$tail/*" -print 2>/dev/null)
}
