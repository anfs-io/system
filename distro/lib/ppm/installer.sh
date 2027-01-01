#!/usr/bin/env bash
# Installing and removing packages: the install/remove commands, the hook lifecycle, and linking
# a package's files into $HOME (lib/anfs/link.sh)
#
# The bash floor (5.2: lib/anfs/bash.sh).

# The root packages are placed under (bin/ppm: ANFS_PACKAGE_ROOT), $HOME when none is given; how a
# message shows it (~ for $HOME); and the root relative to $HOME with a trailing / ("" for $HOME;
# unset for a root outside the home: the directories linking makes there are not recorded)
: "${_PPM_ROOT:=$HOME}"
_PPM_ROOT_DISP="${_PPM_ROOT_DISP:-"~"}"
if [[ "$_PPM_ROOT" == "$HOME" ]]; then _PPM_ROOT_REL=""
elif [[ "$_PPM_ROOT" == "$HOME"/* ]]; then _PPM_ROOT_REL="${_PPM_ROOT#"$HOME"/}/"
else unset _PPM_ROOT_REL; fi

# Whether this run installs extensions: a root that is not $HOME (anfs's, ANFS_PACKAGE_ROOT). Then
# the software a package declares is shown and asked for before it is installed (-y: not asked),
# the system packages it installed are recorded and removed with it, and a remove takes the
# packages only it brought (the dependencies nobody else asks for) with it
ppm_extensions() { [[ "$_PPM_ROOT" != "$HOME" ]]; }

# Under a root, the places in the home another program reads (podman its containers.conf.d, ssh
# its config.d, mise its conf.d, systemd its user units, macOS its Library): a package's file there
# is placed in the root, then linked from the home to it, so that program finds it (recorded as
# the tracker's home:, unlinked by the remove). Nothing else of a package reaches the home.
ANFS_PPM_HOME_PLACES="${ANFS_PPM_HOME_PLACES:-.ssh/ .config/containers/ .config/mise/ .config/systemd/ .config/environment.d/ Library/}"
STOWED_HOME=""

# The home's links to the root's files in ANFS_PPM_HOME_PLACES, for <files> a layer placed: made (one in
# the way is said and left), and the ones an earlier install made that are gone removed
# Usage: _ppm_home_places <repo> <pkg> <files>
_ppm_home_places() {
  local repo="$1" pkg="$2" rel place text old
  STOWED_HOME=""
  ppm_extensions || return 0
  old=$(meta_installed_home "$repo" "$pkg")
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    for place in $ANFS_PPM_HOME_PLACES; do
      [[ "$rel" == "$place"* ]] || continue
      mkdir -p "$(dirname "$HOME/$rel")"
      _ppm_home_text "$rel"; text="$REPLY"
      if [[ -L "$HOME/$rel" && "$(readlink "$HOME/$rel")" == "$text" ]]; then :
      elif [[ -e "$HOME/$rel" || -L "$HOME/$rel" ]]; then
        user_message "Not linked: ~/$rel is in the way ($repo/$pkg's is $_PPM_ROOT_DISP/$rel)"
        break
      else
        ln -s "$text" "$HOME/$rel"
      fi
      STOWED_HOME+="$rel"$'\n'
      break
    done
  done <<< "$3"
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    grep -qxF -- "$rel" <<< "$STOWED_HOME" || _ppm_home_unlink "$rel"
  done <<< "$old"
}

# The text of ~/<rel>'s link to the root's file: relative, as link.sh writes (REPLY); 1 when a
# directory on either side is missing
_ppm_home_text() {
  local from to
  from=$(cd -P "$(dirname "$HOME/$1")" 2>/dev/null && pwd -P) || return 1
  to=$(cd -P "$(dirname "$_PPM_ROOT/$1")" 2>/dev/null && pwd -P) || return 1
  _anfs_link_text "$from" "$to/${1##*/}"
  REPLY="$_ANFS_P"
}

# Remove ~/<rel> when it is the link to the root's file (_ppm_home_places), and the directories it
# leaves empty (never ~/.config or ~/.local)
_ppm_home_unlink() {
  local rel="$1" d
  [[ -L "$HOME/$rel" ]] || return 0
  _ppm_home_text "$rel" || return 0
  [[ "$(readlink "$HOME/$rel")" == "$REPLY" ]] || return 0
  rm -f -- "$HOME/$rel"
  d="${rel%/*}"
  while [[ "$d" != "$rel" && "$d" != .config && "$d" != .local* ]] && rmdir "$HOME/$d" 2>/dev/null; do
    [[ "$d" == */* ]] || break
    d="${d%/*}"
  done
}

# The files to skip, one per line (a temp file, for lib/anfs/link.sh). Layers of the same package
# name (e.g. user/git, anfs/git) add to one list so lower-priority layers skip files linked by
# higher ones. cmd_install starts it again when moving on to a different package name.
_PPM_SKIP_FILE=""
# Who each layer-made entry of _PPM_SKIP_FILE is for, "<rel><TAB><source>" per line (a temp file
# next to it): the layer that placed it, or the higher or installed layer whose link a lower one
# left. A layer of the name installed later in the same run takes back its own and a lower one's
# (_skip_release): the run's order is not always highest first (anfs-ymo3)
_PPM_SKIP_BY=""

# The mise tomls the current run linked (absolute, newline-separated): _mise_install_declared
# installs what they name, and nothing a layer left unlinked (another platform's, a lower layer's)
PPM_MISE_TOMLS=""

# Brew formulas, casks and (an extension's) system packages installed by the current run
# (newline-separated), for the trackers
PPM_NEW_BREW=""
PPM_NEW_CASK=""
PPM_NEW_SYSTEM=""
PPM_NEW_SYSTEM_BROUGHT=""

# Packages remover() actually removed this run (repo/pkg), for the post-run callbacks
PPM_REMOVED=()

# --- Commands ---

# The planned packages that need a newer anfs than this one (meta.anfs.min, against the installed
# anfs's version: lib/anfs/version.sh) stop the install, naming each, before anything changes. An
# anfs whose version is unknown checks nothing. ppm offers the upgrade (lib/ppm/anfs.sh:
# ppm_anfs_min_unmet) and runs again on the new anfs; install.sh, which has no anfs.sh, stops.
_install_check_anfs_min() {
  local have i min old="" top=""
  local -a files=() mins=()
  [[ ${#RESOLVE_DIRS[@]} -gt 0 ]] && declare -F anfs_installed_version >/dev/null || return 0
  anfs_installed_version; have="$REPLY"
  [[ -n "$have" ]] || return 0
  for i in "${!RESOLVE_DIRS[@]}"; do files+=("${RESOLVE_DIRS[$i]}/package.yml"); done
  mapfile -t mins < <(yq -r '.meta.anfs.min // ""' "${files[@]}" 2>/dev/null)
  for i in "${!RESOLVE_DIRS[@]}"; do
    min="${mins[$i]:-}"
    [[ -n "$min" && "$min" != null ]] || continue
    _ppm_version_cmp "$have" "$min"
    [[ "$REPLY" == -1 ]] || continue
    old="$old"$'\n'"  ${RESOLVE_ORDER[$i]} needs anfs $min or later (meta.anfs.min)"
    [[ -z "$top" ]] || _ppm_version_cmp "$top" "$min"
    [[ -n "$top" && "$REPLY" != -1 ]] || top="$min"
  done
  [[ -n "$old" ]] || return 0
  ! declare -F ppm_anfs_min_unmet >/dev/null || ppm_anfs_min_unmet "$have" "$top" "$old"
  anfs_die "this anfs is $have:$old"
}

# anfs_version_cmp <a> <b> into REPLY, failing closed: anything but -1, 0 or 1 (a subshell that
# died: Homebrew's bash 5.3 on macOS segfaults now and then in a subshell's setlocale with no
# locale set) stops the run, so a min check never passes on a compare that gave nothing
_ppm_version_cmp() {
  REPLY=$(anfs_version_cmp "$1" "$2" 2>/dev/null) || REPLY=""
  case "$REPLY" in -1|0|1) return 0 ;; esac
  anfs_die "could not compare anfs versions $1 and $2 (the compare gave '${REPLY}'); nothing was changed: run it again"
}

# Install one or more packages as requested by the user
cmd_install() {
  # -n: the plan, and nothing else (no pull, no brew, no hooks, no links, no tracker)
  local dry=${dry_run:-false}
  PPM_MISE_TOMLS=""
  $dry || update_ppm_if_needed
  $dry || update_brew_if_needed
  expand_packages "install" "$@"
  collect_repos

  if ! $skip_deps; then
    resolve_deps "${EXPANDED_PACKAGES[@]}"
    # who asks for what (by.sh): planned before the satisfied are dropped, which keep their claims
    $dry || ! declare -F _ppm_by_plan >/dev/null || _ppm_by_plan
    $reinstall || _drop_satisfied_deps
  else
    # Skip deps mode: just resolve the requested packages, no transitive deps
    RESOLVE_ORDER=()
    RESOLVE_DIRS=()
    local pkg matches repo_index repo_name pkg_dir
    for pkg in "${EXPANDED_PACKAGES[@]}"; do
      matches=$(find_package_dirs "$pkg") || anfs_die_next "ppm list --all '${pkg##*/}*'" "package '$pkg' not found"
      while IFS=$'\t' read -r repo_index repo_name pkg_dir; do
        RESOLVE_ORDER+=("$repo_name/${pkg##*/}")
        RESOLVE_DIRS+=("$pkg_dir")
      done <<< "$matches"
    done
    $dry || ! declare -F _ppm_by_plan >/dev/null || _ppm_by_plan
  fi

  local i unsupported=""
  for i in "${!RESOLVE_DIRS[@]}"; do
    if ! meta_supported "${RESOLVE_DIRS[$i]}"; then
      unsupported="$unsupported"$'\n'"  ${RESOLVE_ORDER[$i]} (platforms: $(echo $(meta_platforms "${RESOLVE_DIRS[$i]}")))"
    fi
  done
  if [[ -n "$unsupported" ]]; then
    anfs_die "not supported on $(platform):$unsupported"
  fi
  _install_check_anfs_min

  if $dry; then
    _install_plan
    return
  fi

  # 06's A: what is about to happen in a line, a line per package, a summary; what brew, mise and
  # the hooks print goes to the run's log (-v shows it)
  local deps=$(( ${#RESOLVE_ORDER[@]} - ${#EXPANDED_PACKAGES[@]} ))
  if (( deps > 0 )); then
    anfs_info "Installing ${EXPANDED_PACKAGES[*]} and $deps $( ((deps == 1)) && echo dependency || echo dependencies)"
  else
    anfs_info "Installing ${RESOLVE_ORDER[*]}"
  fi
  anfs_item_width "${RESOLVE_ORDER[@]}"
  PPM_DONE=0 PPM_FAILED=()
  local _ANFS_RUN_DEFER=true

  # Declared dependencies first, so hooks can rely on them
  if ! ${config:-false}; then
    _install_declared_deps || { flush_user_messages; exit 1; }
  fi

  # Install in topological order
  local idx=0 prev_name="" spec _PPM_STOPPED=false
  local -a again
  for qualified in "${RESOLVE_ORDER[@]}"; do
    local package_name="${qualified##*/}"

    # Layers of the same package name share one skip list
    if [[ "$package_name" != "$prev_name" ]]; then
      # -r: a package asked for is unlinked right before it is linked again, not at the start, so
      # a run that stops earlier (a dependency's link in the way) leaves it as it was (report
      # 7c7e22a7). Reinstall only re-stows files: bypass pre_remove guards, and keep trackers
      if $reinstall; then
        again=()
        for spec in "${EXPANDED_PACKAGES[@]}"; do
          [[ "${spec##*/}" != "$package_name" ]] || again+=("$spec")
        done
        [[ ${#again[@]} -eq 0 ]] || force=true keep_tracker=true remover "${again[@]}"
      fi
      _reset_skip_file
      prev_name="$package_name"
    fi

    install_single_package "${qualified%%/*}" "$package_name" "${RESOLVE_DIRS[$idx]}"
    if $_PPM_STOPPED; then
      echo "Not installed: ${RESOLVE_ORDER[*]:idx}" >&2
      flush_user_messages
      exit 1
    fi
    idx=$((idx + 1))
  done

  ! declare -F _ppm_by_apply_kept >/dev/null || _ppm_by_apply_kept
  ${config:-false} || _mise_install_declared
  _ppm_callback_invoke package.installed "${RESOLVE_ORDER[@]}"
  local n=${#RESOLVE_ORDER[@]} word=packages cb_failed=${_ANFS_CALLBACK_FAILED:-0}
  (( n != 1 )) || word=package
  if [[ ${#PPM_FAILED[@]} -gt 0 ]]; then
    anfs_summary "Installed $PPM_DONE of $n $word"
  elif (( n > 1 )); then
    anfs_summary "Installed $n $word"
  fi
  flush_user_messages
  # any package failed is the run failed (anfs-eokn): pmm apply and a stack read the exit; so is a
  # callback that failed (psm's sync: anfs-8fwow), its own line having said what to run
  if [[ ${#PPM_FAILED[@]} -gt 0 ]]; then
    anfs_next "ppm install -v ${PPM_FAILED[0]}"
    return 1
  fi
  (( cb_failed == 0 )) || return 1
  return 0
}

# Run a command in $HOME (mise reads the global config there)
_ppm_in_home() { (cd "$HOME" && "$@"); }

# Run a package's hook functions, in one subshell with its install.sh sourced (anfs_run's
# child). Usage: _ppm_hooks <install.sh> <function>...
_ppm_hooks() {
  (
    local f
    source "$1"
    shift
    for f in "$@"; do
      if type "$f" &>/dev/null; then "$f"; fi
    done
  )
}

# Take out of RESOLVE_ORDER/RESOLVE_DIRS the dependencies already satisfied: a name none of
# EXPANDED_PACKAGES names whose every resolved layer is installed and current (the tracker's
# version is the source's). Its links, hooks and tracker are left as they are; -r installs it again.
# A name whose layers are not all installed, or one of them outdated or failed (its hooks), is
# installed whole.
# --if-missing (if_missing) leaves a name asked for as it is too when every layer is installed, at
# any version: the caller asks for it to be there, and its claim is recorded (by.sh) as for a
# satisfied dependency.
_drop_satisfied_deps() {
  local i j name spec named layer dir have want satisfied kept="" claimed="" ensure=${if_missing:-false}
  local -a order=() dirs=()
  i=0
  while [[ $i -lt ${#RESOLVE_ORDER[@]} ]]; do
    name="${RESOLVE_ORDER[$i]##*/}"
    # the run of this name's layers (resolve puts them next to each other)
    j=$i
    while [[ $j -lt ${#RESOLVE_ORDER[@]} && "${RESOLVE_ORDER[$j]##*/}" == "$name" ]]; do j=$((j + 1)); done
    named=false
    for spec in "${EXPANDED_PACKAGES[@]}"; do
      [[ "${spec##*/}" == "$name" ]] && named=true
    done
    satisfied=true
    $named && ! $ensure && satisfied=false
    layer=$i
    while $satisfied && [[ $layer -lt $j ]]; do
      dir="${RESOLVE_DIRS[$layer]}"
      have=$(_installed_version "$_PPM_INSTALLED_DIR/${RESOLVE_ORDER[$layer]}.yml")
      want=$(_installed_version "$dir/package.yml")
      if $named; then [[ -n "$have" ]] || satisfied=false
      else [[ -n "$have" && "$have" == "$want" ]] || satisfied=false; fi
      # a layer whose hooks failed is not there yet (anfs-2y2l): installed again
      ! _tracker_failed "$_PPM_INSTALLED_DIR/${RESOLVE_ORDER[$layer]}.yml" || satisfied=false
      layer=$((layer + 1))
    done
    if $satisfied && $named; then
      claimed="$claimed $name"
    elif $satisfied; then
      kept="$kept $name"
    else
      for ((layer = i; layer < j; layer++)); do
        order+=("${RESOLVE_ORDER[$layer]}")
        dirs+=("${RESOLVE_DIRS[$layer]}")
      done
    fi
    i=$j
  done
  RESOLVE_ORDER=("${order[@]}")
  RESOLVE_DIRS=("${dirs[@]}")
  [[ -z "$kept" ]] || ppm_say "Installed and current, left as is (-r installs them again):$kept"
  [[ -z "$claimed" ]] || ppm_say "Installed, left as is, now asked for by ${_PPM_CLAIM:-manual} too:$claimed"
}

# `ppm install -n`: each resolved layer's plan, as an install would carry it out (lib/anfs/link.sh),
# changing nothing. Exits 1 when the install would stop on something in the way.
_install_plan() {
  local idx=0 prev_name="" qualified package_name failed=false
  echo "Plan for ${#RESOLVE_ORDER[@]} package(s); nothing is changed (-n):"
  for qualified in "${RESOLVE_ORDER[@]}"; do
    package_name="${qualified##*/}"
    if [[ "$package_name" != "$prev_name" ]]; then
      _reset_skip_file
      prev_name="$package_name"
    fi
    echo "Install $qualified"
    _PPM_CURRENT_PACKAGE="$qualified"
    plan_package "${RESOLVE_DIRS[$idx]}" || failed=true
    idx=$((idx + 1))
  done
  if $failed; then
    echo "The install would stop: something is in the way (-f moves what it can aside)"
    exit 1
  fi
}

# Remove one or more packages as requested by the user. The plan comes first (-n: only the plan;
# without -y: the plan, then the question): remover's decisions and each layer's part of it,
# changing nothing. The run ends saying how to put back what it took (ppm install).
cmd_remove() {
  local -a also=()
  expand_packages "remove" "$@"
  ${dry_run:-false} || ! ${yes:-false} || ppm_say "About to remove: ${EXPANDED_PACKAGES[*]}"
  # An extension goes with what only it brought: the packages it depends on that nobody else asks
  # for, and the software ppm installed for them all (by.sh), said before it is asked
  if ppm_extensions && declare -F _ppm_cascade_plan >/dev/null; then
    local spec layer line
    local -a named=()
    collect_repos
    for spec in "${EXPANDED_PACKAGES[@]}"; do
      while IFS=$'\t' read -r layer _ _; do
        [[ -z "$layer" ]] || ! meta_is_installed "$layer" "${spec##*/}" || named+=("$layer/${spec##*/}")
      done < <(_remove_layers "$spec")
    done
    if [[ ${#named[@]} -gt 0 ]]; then
      _ppm_cascade_plan "${named[@]}"
      also=("${PPM_CASCADE[@]}")
      [[ ${#also[@]} -eq 0 ]] || ppm_say "And what only they brought: ${also[*]}"
      while IFS= read -r line; do
        [[ -z "$line" ]] || ppm_say "  software: $line"
      done < <(_ppm_software_going "${named[@]}" "${also[@]}")
    fi
  fi
  if ${dry_run:-false} || ! ${yes:-false}; then
    _remove_plan "${EXPANDED_PACKAGES[@]}" "${also[@]}"
    if ${dry_run:-false}; then
      echo "Nothing is changed (-n)"
      return "${_PPM_REMOVE_RC:-0}"
    fi
  fi
  anfs_confirm "remove takes away ${EXPANDED_PACKAGES[*]} and the software ppm installed for them" "Remove?"
  remover "${EXPANDED_PACKAGES[@]}" "${also[@]}"
  _ppm_callback_invoke package.removed "${PPM_REMOVED[@]}"
  _remove_undo_say
  flush_user_messages
  return "${_PPM_REMOVE_RC:-0}"
}

# A remove's plan (cmd_remove, cmd_prune): remover with dry_run, under a heading, changing nothing
# Usage: _remove_plan <package_spec>...
_remove_plan() {
  local was="${dry_run:-false}" rc
  if $was; then echo "Plan for ppm remove $*; nothing is changed (-n):"
  else echo "ppm remove $* will:"; fi
  dry_run=true
  remover "$@"
  rc="${_PPM_REMOVE_RC:-0}"
  dry_run=$was
  PPM_REMOVED=()
  $was || [[ $rc -eq 0 ]] || _PPM_REMOVE_RC=0
  return 0
}

# How to put back what this run removed: ppm install of the layers it took, with the run's claim
# (--by) when it is not manual. Their links come back, and the software they declare (brew_missing:
# what the remove uninstalled is missing again); a version the source has moved past does not.
_remove_undo_say() {
  [[ ${#PPM_REMOVED[@]} -gt 0 ]] || return 0
  local by=""
  [[ "${_PPM_CLAIM:-manual}" == manual ]] || by=" --by $_PPM_CLAIM"
  ppm_say "To put it back: ppm install$by ${PPM_REMOVED[*]}"
}

# --- Lifecycle ---

# Install a single resolved package: pre_install, stow, install_<os>, post_install, track
# Hooks are skipped with -c (config only). A package whose package.yml is invalid (links:, files:)
# is not installed, every error said; the run goes on. Something in the way (said) sets
# _PPM_STOPPED: the run stops there.
# Arguments: repo_name package_name package_dir
install_single_package() {
  local repo_name="$1" pkg_name="$2" pkg_dir="$3"
  local hook="$pkg_dir/install.sh" run_hooks=true
  [[ -f "$hook" ]] && ! ${config:-false} || run_hooks=false

  _PPM_CURRENT_PACKAGE="$repo_name/$pkg_name"
  debug "Install $repo_name/$pkg_name from $pkg_dir"
  local was hook_rc=0 why=""
  was=$(meta_installed_version "$repo_name" "$pkg_name" 2>/dev/null) || was=""
  # The version installed before, for package.installed's from (read only when it is logged)
  local ppm_ev_from=""
  ! _ppm_event_log_on || ppm_ev_from=$(meta_installed_version "$repo_name" "$pkg_name")
  if ! _pkg_manifest "$pkg_dir"; then
    _ppm_event_log failed "$repo_name" "$pkg_name" step=manifest "error=invalid package.yml"
    ppm_fail "invalid package.yml, not installed:$(_pkg_manifest_errors)" 2>/dev/null || true
    anfs_item "$repo_name/$pkg_name" failed "invalid package.yml"
    PPM_FAILED+=("$repo_name/$pkg_name")
    return 0
  fi

  if $run_hooks; then
    anfs_run "pre_install $repo_name/$pkg_name" -- _ppm_hooks "$hook" pre_install ||
      { hook_rc=$?; why="pre_install exited $hook_rc"; }
  fi

  # something in the way stops the run (stow_package said what): no hook, no tracker;
  # _PPM_STOPPED tells cmd_install, which says what is not installed
  if ! stow_package "$pkg_dir" read; then
    _ppm_event_log failed "$repo_name" "$pkg_name" step=link "error=something is in the way"
    _PPM_STOPPED=true
    return 0
  fi
  meta_cleanup_stale "$repo_name" "$pkg_name" "$pkg_dir" "$STOWED_FILES" "$STOWED_SRCS"
  _ppm_home_places "$repo_name" "$pkg_name" "$STOWED_FILES"
  _reload_stowed_libs "$STOWED_FILES"

  if $run_hooks && (( hook_rc == 0 )); then
    anfs_run "install $repo_name/$pkg_name" -- _ppm_hooks "$hook" "install_$(os)" post_install ||
      { hook_rc=$?; why="its install hooks exited $hook_rc"; }
  fi

  # Write tracker after all phases succeed. Record each declared formula/cask that ppm installed,
  # in this run or earlier for another package, so it is removed only when its last package goes.
  # Software the user installed themselves is never recorded.
  # An extension's system packages too (ppm_extensions): removed with the last package declaring them
  local manager name new="" new_brew="" new_cask="" new_system="" installed_now managers="brew cask"
  ! ppm_extensions || managers="brew cask system"
  for manager in $managers; do
    new=""
    case "$manager" in
      brew) installed_now="$PPM_NEW_BREW" ;;
      cask) installed_now="$PPM_NEW_CASK" ;;
      system) installed_now="$PPM_NEW_SYSTEM" ;;
    esac
    for name in $(meta_deps "$pkg_dir" "$manager" 2>/dev/null); do
      if grep -qxF -- "$name" <<< "$installed_now" || _dep_recorded_by_ppm "$manager" "$name"; then
        new="$new $name"
      fi
    done
    case "$manager" in
      brew) new_brew="$new" ;;
      cask) new_cask="$new" ;;
      system) new_system="$new" ;;
    esac
  done
  # what the distro installed with this run's system packages: each package whose own were among them
  local new_brought=""
  for name in $new_system; do
    if grep -qxF -- "$name" <<< "$PPM_NEW_SYSTEM"; then new_brought="$PPM_NEW_SYSTEM_BROUGHT"; break; fi
  done
  meta_mark_installed "$repo_name" "$pkg_name" "$pkg_dir" "$STOWED_FILES" "$new_brew" "$new_cask" "$STOWED_SRCS" "$new_system" "$new_brought"
  (( hook_rc == 0 )) || meta_mark_failed "$repo_name" "$pkg_name" "$why"
  _ppm_event_log_installed "$repo_name" "$pkg_name" "$ppm_ev_from"
  # its line: what happened, the version (a hook that failed: the tracker is written as before,
  # and the line says so, with the hook's last lines and the log)
  local now
  now=$(meta_version "$pkg_dir" 2>/dev/null) || now=""
  if (( hook_rc != 0 )); then
    anfs_item "$repo_name/$pkg_name" failed "$why"
    PPM_FAILED+=("$repo_name/$pkg_name")
  elif [[ -z "$was" ]]; then
    anfs_item "$repo_name/$pkg_name" installed "$now"
    PPM_DONE=$((PPM_DONE + 1))
  elif [[ "$was" != "$now" ]]; then
    anfs_item "$repo_name/$pkg_name" updated "$was → $now"
    PPM_DONE=$((PPM_DONE + 1))
  else
    anfs_item "$repo_name/$pkg_name" reinstalled "$now"
    PPM_DONE=$((PPM_DONE + 1))
  fi
}

# Remove packages by name: "pkg" every layer of it that is installed, "repo/pkg" that one (its
# hooks run even when it is not installed, as they always have); a layer installed whose package no
# source has any more is undone from its tracker. Who asks decides (by.sh): the run's claim
# (_PPM_CLAIM) is dropped, and a layer goes only when nobody else asks for it; one refused because
# other packages depend on it is tried again once the rest are gone (`ppm remove app base`, in any
# order). _PPM_REMOVE_RC is 1 when one was refused. A reinstall (keep_tracker) only re-links;
# implode (ignore_by) removes whoever asked. With dry_run (-n) each layer that would go is planned
# instead (_remove_layer_plan), the same decisions taken in the same order, nothing changed; the
# layers planned so far count as gone (_PPM_PLAN_GONE). After a brew uninstall, what brew's
# autoremove would take now is said (it is off: platform.sh).
# Arguments: package_spec [package_spec ...]
remover() {
  collect_repos
  local pkg found layers="" pending next progress repo_name pkg_name pkg_dir
  _PPM_REMOVE_RC=0 _PPM_BREW_UNINSTALLED=false _PPM_PLAN_GONE=" " _PPM_PLAN_BREW="" _PPM_PLAN_CASK=""

  for pkg in "$@"; do
    found=$(_remove_layers "$pkg")
    if [[ -z "$found" ]]; then
      ${keep_tracker:-false} || ppm_say "Not installed: $pkg"
      continue
    fi
    layers="$layers$found"$'\n'
  done

  pending="$layers"
  while [[ -n "$pending" ]]; do
    next="" progress=false
    # fd 3 keeps hooks that read stdin from consuming the list
    while IFS=$'\t' read -r -u 3 repo_name pkg_name pkg_dir; do
      [[ -n "$repo_name" ]] || continue
      if ! ${keep_tracker:-false} && ! ${ignore_by:-false} && declare -F _ppm_remove_decide >/dev/null &&
         meta_is_installed "$repo_name" "$pkg_name"; then
        _ppm_remove_decide "$repo_name" "$pkg_name"
        case "$REPLY" in
          keep) ppm_say "$PPM_DECIDE_MSG"; continue ;;
          refuse) next="$next$repo_name"$'\t'"$pkg_name"$'\t'"$pkg_dir"$'\n'; continue ;;
        esac
        [[ -z "$PPM_DECIDE_MSG" ]] || ppm_say "$PPM_DECIDE_MSG"
      fi
      if ${dry_run:-false}; then
        _remove_layer_plan "$repo_name" "$pkg_name" "$pkg_dir"
        _PPM_PLAN_GONE+="$repo_name/$pkg_name "
      else
        _remove_layer "$repo_name" "$pkg_name" "$pkg_dir"
      fi
      progress=true
    done 3<<< "$pending"
    [[ -n "$next" ]] || break
    if ! $progress; then
      while IFS=$'\t' read -r repo_name pkg_name pkg_dir; do
        [[ -n "$repo_name" ]] || continue
        _ppm_remove_decide "$repo_name" "$pkg_name"
        echo "$PPM_DECIDE_MSG" >&2
      done <<< "$next"
      _PPM_REMOVE_RC=1
      break
    fi
    pending="$next"
  done
  if ${dry_run:-false}; then _remove_brew_plan
  elif $_PPM_BREW_UNINSTALLED; then _ppm_brew_autoremove_note
  fi
  return 0
}

# What brew's autoremove would take now that ppm uninstalled formulae with it off (platform.sh):
# said, as a notice, and left to the person (brew autoremove)
_ppm_brew_autoremove_note() {
  [[ "${ANFS_PPM_BREW_AUTOREMOVE:-false}" != true ]] || return 0
  local names
  brew_autoremovable
  names="$_PPM_BREW_AUTOREMOVABLE"
  [[ -n "$names" ]] || return 0
  _PPM_CURRENT_PACKAGE="" user_notice "brew autoremove would take: ${names// /, } (nothing installed needs them now; ppm leaves them: brew autoremove takes them)"
}

# --- ppm remove -n: the plan --------------------------------------------------------------------

# One layer's part of a remove's plan (remover with dry_run): what _remove_layer would do, changing
# nothing. Its links, its hooks, the software ppm installed for it and what of it goes or stays
# (and why), the mise tools its config names, the backups it restores. The brew formulas and casks
# that go are added to _PPM_PLAN_BREW / _PPM_PLAN_CASK for _remove_brew_plan.
# Usage: _remove_layer_plan <repo> <pkg> [package_dir]
_remove_layer_plan() {
  local repo="$1" pkg="$2" dir="${3:-}" q="$1/$2" rel dest hooks="" f m name kept uninstall tools
  if [[ -z "$dir" ]]; then
    echo "Remove $q (no source has it any more: undone from its tracker)"
  else
    echo "Remove $q"
  fi
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    if [[ -L "$_PPM_ROOT/$rel" ]]; then echo "  unlink   $_PPM_ROOT_DISP/$rel"
    elif [[ -e "$_PPM_ROOT/$rel" ]]; then echo "  keep     $_PPM_ROOT_DISP/$rel: not ppm's link any more"
    fi
  done < <(meta_installed_files "$repo" "$pkg"; meta_installed_links "$repo" "$pkg" | cut -f1)
  if ppm_extensions; then
    while IFS= read -r dest; do
      [[ -z "$dest" || ! -L "$HOME/$dest" ]] || echo "  unlink   ~/$dest"
    done < <(meta_installed_home "$repo" "$pkg")
  fi
  if [[ -n "$dir" && -f "$dir/install.sh" ]] && ! ${config:-false}; then
    for f in pre_remove "remove_$(os)" post_remove; do
      ! grep -qE "^[[:space:]]*(function[[:space:]]+)?$f[[:space:]]*\(\)" "$dir/install.sh" || hooks+=" $f"
    done
    [[ -z "$hooks" ]] || echo "  run      its hooks:$hooks (install.sh: what they change is the package's own)"
  fi

  # the software: what ppm installed for it goes unless another installed layer asks for it
  local -a managers=(brew cask)
  ! ppm_extensions || managers=(system system_brought brew cask)
  for m in "${managers[@]}"; do
    uninstall="" kept=""
    for name in $(meta_installed_deps "$repo" "$pkg" "$m"); do
      if _dep_needed_elsewhere "$m" "$name" "$q" "$_PPM_PLAN_GONE$q "; then
        echo "  keep     $(_remove_plan_kind "$m") $name: $REPLY asks for it too"
      elif [[ "$m" == brew || "$m" == cask ]] && ! brew_is_owner; then
        echo "  keep     $(_remove_plan_kind "$m") $name: Homebrew is owned by $(brew_owner 2>/dev/null || echo nobody), who removes it"
      else
        uninstall+=" $name"
      fi
    done
    if [[ -n "$uninstall" ]]; then
      echo "  remove   $(_remove_plan_kind "$m")$uninstall: ppm installed it for $q, and no other installed package asks for it"
      case "$m" in
        brew) _PPM_PLAN_BREW+="$uninstall" ;;
        cask) _PPM_PLAN_CASK+="$uninstall" ;;
      esac
    fi
    # what the package declares that ppm did not install: it was here before, and stays
    [[ -n "$dir" && "$m" != system_brought ]] || continue
    for name in $(meta_deps "$dir" "$m" 2>/dev/null); do
      grep -qxF -- "$name" <<< "$(meta_installed_deps "$repo" "$pkg" "$m")" ||
        kept+=" $name"
    done
    if [[ -n "$kept" ]]; then
      if [[ "$m" == system ]] && ! ppm_extensions; then
        echo "  keep     $(_remove_plan_kind "$m")$kept: ppm never removes the home's system packages"
      else
        echo "  keep     $(_remove_plan_kind "$m")$kept: not installed by ppm (here before)"
      fi
    fi
  done
  if ! ppm_extensions && [[ -n "$dir" ]]; then
    kept=$(meta_deps "$dir" system 2>/dev/null | paste -sd ' ' -) || kept=""
    [[ -z "$kept" ]] || echo "  keep     $(system_pkg_manager) $kept: ppm never removes the home's system packages"
  fi
  # mise tools: never uninstalled; the config that names them goes with the links
  local PPM_MISE_TOMLS=""
  [[ -z "$dir" ]] || _collect_mise_tomls "$dir/home" "$(meta_installed_files "$repo" "$pkg")"
  tools=""
  while IFS= read -r f; do
    [[ -n "$f" && -f "$f" ]] || continue
    tools=$(_list_add "$tools" $(yq -p toml -oy -r '.tools // {} | keys | .[]' "$f" 2>/dev/null))
  done <<< "$PPM_MISE_TOMLS"
  [[ -z "$tools" ]] || echo "  keep     mise $(echo $tools): installed by mise, which ppm does not uninstall (mise prune takes them once no config names them)"
  # the person's originals ppm moved aside, put back
  local manifest="$ANFS_PPM_STATE_HOME/backup/manifest" owner
  if [[ -f "$manifest" ]]; then
    while IFS=$'\t' read -r owner rel; do
      [[ "$owner" == "$q" && -n "$rel" ]] || continue
      if [[ -e "$_PPM_ROOT/$rel" && ! -L "$_PPM_ROOT/$rel" ]]; then
        echo "  keep     the backup of $_PPM_ROOT_DISP/$rel: something is there"
      else
        echo "  restore  $_PPM_ROOT_DISP/$rel: your original, from ppm's backup"
      fi
    done < "$manifest"
  fi
  return 0
}

_remove_plan_kind() {
  case "$1" in
    cask) echo "brew cask" ;;
    system) system_pkg_manager ;;
    system_brought) echo "$(system_pkg_manager) (installed with them)" ;;
    *) echo "$1" ;;
  esac
}

# The end of a remove's plan: what brew would refuse of what goes, and what its autoremove would
# take after it: brew's own dry run (brew uninstall --dry-run). It is off for ppm's brew
# (platform.sh), so those stay, said; ANFS_PPM_BREW_AUTOREMOVE=true: brew takes them.
_remove_brew_plan() {
  local names=" " line
  [[ -n "$_PPM_PLAN_BREW$_PPM_PLAN_CASK" ]] || return 0
  if [[ -n "$_PPM_PLAN_BREW" ]]; then
    _remove_brew_plan_add $_PPM_PLAN_BREW
  fi
  if [[ -n "$_PPM_PLAN_CASK" ]]; then
    _remove_brew_plan_add --cask $_PPM_PLAN_CASK
  fi
  names="${names# }" names="${names% }"
  [[ -n "$names" ]] || return 0
  if [[ "${ANFS_PPM_BREW_AUTOREMOVE:-false}" == true ]]; then
    echo "brew's autoremove then takes: ${names// /, } (no longer needed; ANFS_PPM_BREW_AUTOREMOVE=true)"
  else
    echo "brew autoremove would then take: ${names// /, } (no longer needed); ppm leaves them installed: brew autoremove takes them"
  fi
}

# _remove_brew_plan's: brew's dry run of uninstalling <name>..., its refusals said, what its
# autoremove would take added to the caller's names (" name ... ")
_remove_brew_plan_add() {
  local line
  brew_autoremovable "$@"
  for line in $_PPM_BREW_AUTOREMOVABLE; do
    [[ "$names" == *" $line "* ]] || names+="$line "
  done
  while IFS= read -r line; do
    [[ -z "$line" ]] || echo "  brew says: $line"
  done <<< "$_PPM_BREW_REFUSED"
}

# The layers a remove of <spec> touches, "repo<TAB>pkg<TAB>dir" each (dir empty: the source has no
# such package any more, only the tracker is left)
# Usage: _remove_layers <spec>
_remove_layers() {
  local spec="$1" name="${1##*/}" matches idx repo dir t seen=" "
  matches=$(find_package_dirs "$spec" 2>/dev/null) || matches=""
  while IFS=$'\t' read -r idx repo dir; do
    [[ -n "$repo" ]] || continue
    seen="$seen$repo "
    if [[ "$spec" != */* ]] && ! meta_is_installed "$repo" "$name"; then continue; fi
    printf '%s\t%s\t%s\n' "$repo" "$name" "$dir"
  done <<< "$matches"
  for t in "$_PPM_INSTALLED_DIR"/*/"$name".yml; do
    [[ -f "$t" ]] || continue
    repo="${t%/*}"
    repo="${repo##*/}"
    case "$seen" in *" $repo "*) continue ;; esac
    [[ "$spec" != */* || "${spec%%/*}" == "$repo" ]] || continue
    printf '%s\t%s\t\n' "$repo" "$name"
  done
  return 0
}

# Remove one layer: pre_remove (a refusal stops the run unless -f), unlink, remove_<os> and
# post_remove (none of them with -c: a reinstall's remove half re-links only, anfs-k0ski: a
# post_remove that removes a clone took the person's), then (not for a reinstall) the software
# ppm installed for it, the
# backups, the tracker and its callback. A layer whose package is gone (no <dir>) is undone from
# its tracker alone: its links that still point where the package was, its links out of the tree.
# Usage: _remove_layer <repo> <pkg> [package_dir]
_remove_layer() {
  local repo_name="$1" pkg_name="$2" pkg_dir="${3:-}" has_hook=false rel
  _PPM_CURRENT_PACKAGE="$repo_name/$pkg_name"

  if [[ -z "$pkg_dir" ]]; then
    ppm_say "Remove $repo_name/$pkg_name (no source has it any more: undone from its tracker)"
    _remove_gone_links "$repo_name" "$pkg_name"
    for rel in "${PPM_GONE_LEFT[@]}"; do
      ppm_say "  left $_PPM_ROOT_DISP/$rel: not a link into where $repo_name/$pkg_name was"
    done
  else
    ppm_say "Remove $repo_name/$pkg_name"
    [[ -f "$pkg_dir/install.sh" ]] && ! ${config:-false} && has_hook=true

    # Phase 1: pre_remove hook — a non-zero return aborts the removal unless -f
    if $has_hook; then
      if ! ( source "$pkg_dir/install.sh"; ! type pre_remove &>/dev/null || pre_remove ); then
        if ${force:-false}; then
          echo "Warning: pre_remove failed for $repo_name/$pkg_name; continuing (-f)"
        else
          echo "Aborted: $repo_name/$pkg_name not removed (use -f to force)"
          _ppm_event_log failed "$repo_name" "$pkg_name" step=pre_remove "error=pre_remove refused"
          exit 1
        fi
      fi
    fi

    # Phase 2: unstow
    unstow_package "$pkg_dir"

    # Phase 3: OS-specific remove + post_remove
    if $has_hook; then
      (
        source "$pkg_dir/install.sh"
        func_name="remove_$(os)"
        type $func_name &>/dev/null && $func_name || true
        type post_remove &>/dev/null && post_remove || true
      )
    fi
  fi

  # Phase 4: dependencies ppm installed that nothing else needs, then the tracker
  # (skipped by reinstall, which installs the package again right away)
  if ! ${keep_tracker:-false}; then
    _remove_installed_deps "$repo_name" "$pkg_name" "$pkg_dir"
    _backup_restore "$repo_name/$pkg_name"
    _ppm_prune_layer_dirs "$repo_name" "$pkg_name"
    _ppm_event_log_removed "$repo_name" "$pkg_name" meta_mark_removed "$repo_name" "$pkg_name"
    ! declare -F anfs_callback_unregister >/dev/null || anfs_callback_unregister ppm "$repo_name/$pkg_name"
    ! declare -F _ppm_by_drop_dep >/dev/null || _ppm_by_drop_dep "$repo_name/$pkg_name"
    PPM_REMOVED+=("$repo_name/$pkg_name")
  fi
}

# A layer whose package is gone (no source has it): the paths its tracker records (its files and
# its links out of the tree), each removed only when it is a link that still points into where the
# package was (<source>/packages/<pkg> of any of the organisation's sources, dangling or not) and
# no other installed layer's tracker
# records that path now. Nothing else is touched: a file, a directory, a link elsewhere is left,
# its path (relative to ~) into PPM_GONE_LEFT; PPM_GONE_REMOVED counts the links removed. A path
# another layer claims is neither. No hook runs: the package's install.sh is gone with it.
# Usage: _remove_gone_links <repo> <pkg>
PPM_GONE_LEFT=() PPM_GONE_REMOVED=0
_remove_gone_links() {
  local q="$1/$2" old rel t other i into
  local -a olds=()
  local -A claimed=()
  PPM_GONE_LEFT=() PPM_GONE_REMOVED=0
  # where it was: packages/<pkg> of each of the organisation's sources
  declare -F gitsrc_collect >/dev/null && gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_ORGS[$i]:-${GITSRC_NAMES[$i]%%/*}}" == "$1" ]] || continue
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    _anfs_link_canon "$REPLY/packages/$2"; olds+=("$_ANFS_P")
  done
  for t in "$_PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$t" ]] || continue
    other="${t#"$_PPM_INSTALLED_DIR"/}"
    [[ "${other%.yml}" != "$q" ]] || continue
    while IFS= read -r rel; do
      [[ -z "$rel" ]] || claimed[$rel]=1
    done < <(yq -r '(.files[]? // ""), (.links[]?.dest // "")' "$t" 2>/dev/null)
  done
  while IFS= read -r rel; do
    [[ -n "$rel" && -z "${claimed[$rel]:-}" ]] || continue
    [[ -e "$_PPM_ROOT/$rel" || -L "$_PPM_ROOT/$rel" ]] || continue
    into=false
    if [[ -L "$_PPM_ROOT/$rel" ]] && _anfs_link_resolve "$_PPM_ROOT/$rel"; then
      for old in "${olds[@]}"; do [[ "$_ANFS_P" != "$old"/* ]] || { into=true; break; }; done
    fi
    if $into; then
      rm -f -- "$_PPM_ROOT/$rel" && PPM_GONE_REMOVED=$((PPM_GONE_REMOVED + 1))
    else
      PPM_GONE_LEFT+=("$rel")
    fi
  done < <(meta_installed_files "$1" "$2"; meta_installed_links "$1" "$2" | cut -f1)
}

# The directories ppm made that a removed layer's links sat in, now empty: gone (ppm_prune_dirs,
# lib/ppm/core.sh; anfs-ii85). Read from its tracker, before it is dropped.
_ppm_prune_layer_dirs() {
  declare -F ppm_prune_dirs >/dev/null && [[ -n "${_PPM_ROOT_REL+x}" ]] || return 0
  local rel
  local -a dirs=()
  while IFS= read -r rel; do
    [[ "$rel" != */* ]] || dirs+=("$_PPM_ROOT_REL${rel%/*}")
  done < <(meta_installed_files "$1" "$2"; meta_installed_links "$1" "$2" | cut -f1)
  [[ ${#dirs[@]} -eq 0 ]] || ppm_prune_dirs "${dirs[@]}"
}

# --- Events (lib/anfs/events.sh's anfs_event_log, when ppm sourced it; install.sh does not) ---
#
# Into the machine scope, one per package layer (a tracker), subject <source>/<package>, data
# package and source and:
#   package.installed  version (as the tracker records it), from (the version before; "" when new).
#                      A reinstall (-r) is one, from its own version
#   package.removed    version (the one removed). Only a layer that was installed
#   package.failed     step (manifest, link, pre_remove), error. The run stops after link and
#                      pre_remove; a failing hook stops it with no event
# Nothing for -n. Logging an event never fails ppm: anfs_event_log only warns.

# True when an event would be recorded: events.sh is loaded and ANFS_EVENT_LOG is not off
_ppm_event_log_on() {
  declare -F anfs_event_log >/dev/null && [[ "${ANFS_EVENT_LOG:-on}" != off ]]
}

# Usage: _ppm_event_log <verb> <repo> <pkg> [key=value...]
_ppm_event_log() {
  _ppm_event_log_on || return 0
  local verb="$1" repo="$2" pkg="$3"
  shift 3
  anfs_event_log --machine "package.$verb" "$repo/$pkg" "package=$pkg" "source=$repo" "$@"
}

# package.installed, once the tracker is written
# Usage: _ppm_event_log_installed <repo> <pkg> <from>
_ppm_event_log_installed() {
  _ppm_event_log_on || return 0
  _ppm_event_log installed "$1" "$2" "version=$(meta_installed_version "$1" "$2")" "from=$3"
}

# Run <cmd...> (what drops the tracker), then package.removed when the layer was installed
# Usage: _ppm_event_log_removed <repo> <pkg> <cmd...>
_ppm_event_log_removed() {
  local repo="$1" pkg="$2" was=false version=""
  shift 2
  if _ppm_event_log_on && meta_is_installed "$repo" "$pkg"; then
    was=true version=$(meta_installed_version "$repo" "$pkg")
  fi
  "$@"
  ! $was || _ppm_event_log removed "$repo" "$pkg" "version=$version"
}

# --- Post-run callbacks (lib/anfs/callbacks.sh; see core.sh) ---

# Call every registered callback once with the packages this run installed or removed. The loop is
# anfs's (anfs_callback_invoke): one that fails is reported and the rest still run, and counted in
# _ANFS_CALLBACK_FAILED (an install run with one is a failed run: anfs-8fwow). Skipped with -c,
# like hooks.
# Usage: _ppm_callback_invoke <package.installed|package.removed> <repo/pkg>...
_ppm_callback_invoke() {
  local event="$1"
  shift
  _ANFS_CALLBACK_FAILED=0
  ${config:-false} && return 0
  [[ $# -gt 0 ]] || return 0
  declare -F anfs_callback_invoke >/dev/null || return 0
  anfs_callback_invoke ppm "$event" "$@"
}

# How ppm runs a handler (anfs_callback_invoke calls this in a subshell): the handler is a function
# of the registering package's install.sh, sourced like a hook with _PPM_CURRENT_PACKAGE set to
# that package. A package that is not installed any more is skipped.
# Usage: ppm_callback_run <repo/pkg> <function> <event> <repo/pkg>...
ppm_callback_run() {
  local qualified="$1" fn="$2" dir
  shift 2
  dir=""
  ! ppm_pkg_dir_reply "$qualified" 2>/dev/null || dir="$REPLY"
  if [[ -z "$dir" || ! -f "$(_tracker_path "${qualified%%/*}" "${qualified#*/}")" || ! -f "$dir/install.sh" ]]; then
    debug "Skipping $qualified's callback $fn: not installed, or no install.sh"
    return 0
  fi
  _PPM_CURRENT_PACKAGE="$qualified"
  debug "Calling $qualified's $fn $1 ($(( $# - 1 )) package(s))"
  source "$dir/install.sh"
  if ! declare -f "$fn" >/dev/null; then
    ppm_fail "registered callback '$fn' is not defined in install.sh" || true
    return 0
  fi
  # a handler that fails is the callback's failure (anfs_callback_invoke counts it: anfs-8fwow)
  ( "$fn" "$@" ) || { ppm_fail "callback '$fn' failed" || true; return 1; }
  return 0
}

# Re-source the extensions a package just linked into PPM_EXT_DIR (.local/lib/ppm.d/<package>/,
# one directory link, or a file in it).
#
# `ppm` sources them once at startup, so a package installed in this very run — the usual case
# for `ppm install <thing that depends on its commands>` — would otherwise contribute none of its
# commands until the next invocation.
# Usage: _reload_stowed_libs <newline-separated stowed files>
_reload_stowed_libs() {
  local rel lib libs
  [[ -n "$1" ]] || return 0
  while IFS= read -r rel; do
    case "$rel" in
      .local/lib/ppm.d/*/*.sh) libs=("$_PPM_ROOT/$rel") ;;
      .local/lib/ppm.d/*/*) continue ;;
      .local/lib/ppm.d/?*) libs=("$_PPM_ROOT/$rel"/*.sh) ;;
      *) continue ;;
    esac
    for lib in "${libs[@]}"; do
      [[ -f "$lib" ]] || continue
      debug "Sourcing newly linked library: ${lib#"$_PPM_ROOT"/}"
      source "$lib"
    done
  done <<< "$1"
}

# --- Declared dependencies (package.yml brew, cask, system) ---

# Install what the resolved packages declare, one batch per manager, only what is missing.
# System packages first (one sudo prompt), then brew formulas and casks (Homebrew owner only).
# Sets PPM_NEW_BREW / PPM_NEW_CASK to what this run installed.
_install_declared_deps() {
  local dir names system_all="" brew_all="" cask_all="" missing i
  local sys_missing brew_missing_now cask_missing_now
  PPM_NEW_BREW=""
  PPM_NEW_CASK=""
  PPM_NEW_SYSTEM=""
  PPM_NEW_SYSTEM_BROUGHT=""

  for i in "${!RESOLVE_DIRS[@]}"; do
    dir="${RESOLVE_DIRS[$i]}"
    if ! names=$(meta_deps "$dir" system); then
      ppm_fail "${RESOLVE_ORDER[$i]} declares system packages, but none for $(platform)"
      return 1
    fi
    system_all=$(_list_add "$system_all" $names)
    brew_all=$(_list_add "$brew_all" $(meta_deps "$dir" brew))
    cask_all=$(_list_add "$cask_all" $(meta_deps "$dir" cask))
  done
  debug "Declared system: $(echo $system_all) | brew: $(echo $brew_all) | cask: $(echo $cask_all)"
  # anfs's own formulas (a door's, lib/ppm/anfs.sh): only where this anfs is Homebrew's
  if [[ -n "$brew_all" ]] && declare -F ppm_anfs_brew_own >/dev/null; then
    ppm_anfs_brew_own $brew_all
    brew_all="$REPLY"
    [[ -z "$PPM_ANFS_LEFT" ]] ||
      user_message "Not brewed: $PPM_ANFS_LEFT. This anfs runs from $(anfs_display "${_ANFS_DISTRO_BIN%/bin}"), not Homebrew: its setup files are there already"
  fi

  sys_missing=$(system_pkg_missing $system_all)
  brew_missing_now=$(brew_missing $brew_all)
  cask_missing_now=$(cask_missing $cask_all)
  # An extension's software is shown, and asked for, before anything is installed (-y: not asked)
  if ppm_extensions && [[ -n "$sys_missing$brew_missing_now$cask_missing_now" ]]; then
    ppm_say "Software to install first:"
    [[ -z "$sys_missing" ]] || ppm_say "  $(system_pkg_manager): $(echo $sys_missing)"
    [[ -z "$brew_missing_now" ]] || ppm_say "  brew: $(echo $brew_missing_now)"
    [[ -z "$cask_missing_now" ]] || ppm_say "  brew cask: $(echo $cask_missing_now)"
    anfs_confirm "installing them needs your yes" "Install them?"
  fi

  missing="$sys_missing"
  if [[ -n "$missing" ]]; then
    echo "System packages to install: $(echo $missing)"
    # an extension's: what the distro installs with them is recorded too, so the remove takes it
    local sys_before=""
    ! ppm_extensions || sys_before=$(system_pkg_installed)
    system_pkg_install $missing || { ppm_fail "Failed to install system packages: $(echo $missing)"; return 1; }
    PPM_NEW_SYSTEM="$missing"
    if ppm_extensions; then
      PPM_NEW_SYSTEM_BROUGHT=$(comm -13 <(printf '%s\n' "$sys_before") <(system_pkg_installed) |
        grep -vxF -f <(printf '%s\n' $missing) | sed '/^$/d' || true)
    fi
  fi

  missing="$brew_missing_now"
  if [[ -n "$missing" ]]; then
    brew_require_owner "brew install $(echo $missing)" || return 1
    debug "Brew formulas to install: $(echo $missing)"
    brew_trust_taps $missing
    anfs_run "brew install" -- brew install --yes $missing </dev/null ||
      { ppm_fail "brew install failed: $(echo $missing)"; anfs_run_report; return 1; }
    PPM_NEW_BREW="$missing"
  fi

  missing="$cask_missing_now"
  if [[ -n "$missing" ]]; then
    brew_require_owner "brew install --cask $(echo $missing)" || return 1
    debug "Casks to install: $(echo $missing)"
    brew_trust_taps $missing
    anfs_run "brew install --cask" -- brew install --yes --cask $missing </dev/null ||
      { ppm_fail "brew install --cask failed: $(echo $missing)"; anfs_run_report; return 1; }
    PPM_NEW_CASK="$missing"
  fi
}

# Install the mise tools named in the mise config (.config/mise/**/*.toml) the run's layers linked
# (PPM_MISE_TOMLS, stow_package): another platform's toml, or a lower layer's that a higher one
# replaced, is not read. One call from $HOME so a project's config in the current directory doesn't
# interfere.
_mise_install_declared() {
  local file tools=""
  while IFS= read -r file; do
    [[ -n "$file" && -f "$file" ]] || continue
    tools=$(_list_add "$tools" $(yq -p toml -oy -r '.tools // {} | keys | .[]' "$file" 2>/dev/null))
  done <<< "$PPM_MISE_TOMLS"
  [[ -n "$tools" ]] || return 0

  # Core needs no mise (anfs-k61py): a package whose tools mise installs depends on the package
  # that brings mise (a common one: mise), so it is there by now; when it is not, say what to do
  if ! command -v mise >/dev/null 2>&1; then
    ppm_fail "mise is not installed, so these tools were not: $(echo $tools). A package that ships a mise config depends on the package that installs mise: ppm install mise (or brew install mise), then install again"
    return 0
  fi
  debug "mise install $(echo $tools)"
  anfs_run "mise install" -- _ppm_in_home mise install $tools </dev/null ||
    { ppm_fail "mise install failed for: $(echo $tools)"; anfs_run_report; }
}

# Uninstall the brew formulas and casks ppm installed for a package, unless another installed
# package also installed or declares them. System packages are never removed.
_remove_installed_deps() {
  local repo="$1" pkg="$2" pkg_dir="$3" manager name uninstall system_names
  _PPM_CURRENT_PACKAGE="$repo/$pkg"

  # An extension's own system packages (recorded when it installed them) go with it once no other
  # installed package declares them; the rest, and every package in the home's, are left
  if ppm_extensions; then
    uninstall=""
    for name in $(meta_installed_deps "$repo" "$pkg" system); do
      _dep_needed_elsewhere system "$name" "$repo/$pkg" || uninstall="$uninstall $name"
    done
    if [[ -n "$uninstall" ]]; then
      ppm_say "Uninstalling $(system_pkg_manager):$uninstall"
      system_pkg_remove $uninstall || user_message "Could not uninstall:$uninstall"
    fi
    # and what came with them, unless another installed package's install brought it too
    local brought=""
    for name in $(meta_installed_deps "$repo" "$pkg" system_brought); do
      _dep_needed_elsewhere system_brought "$name" "$repo/$pkg" || _dep_needed_elsewhere system "$name" "$repo/$pkg" ||
        brought="$brought $name"
    done
    [[ -z "$brought" ]] || system_pkg_remove_brought $brought || user_message "Could not uninstall:$brought"
    system_names=$(meta_deps "$pkg_dir" system 2>/dev/null) || system_names=""
    [[ -z "$uninstall" ]] ||
      system_names=$(printf '%s\n' $system_names | grep -vxF -f <(printf '%s\n' $uninstall) || true)
  else
    system_names=$(meta_deps "$pkg_dir" system 2>/dev/null) || system_names=""
  fi
  [[ -z "$system_names" ]] || user_message "System packages were left installed: $(echo $system_names)"

  for manager in brew cask; do
    uninstall=""
    for name in $(meta_installed_deps "$repo" "$pkg" "$manager"); do
      if _dep_needed_elsewhere "$manager" "$name" "$repo/$pkg"; then
        debug "Keeping $name: another installed package needs it"
      else
        uninstall="$uninstall $name"
      fi
    done
    [[ -n "$uninstall" ]] || continue

    if ! brew_is_owner; then
      user_message "Not removed (Homebrew is owned by $(brew_owner 2>/dev/null || echo nobody)):$uninstall"
      continue
    fi
    ppm_say "Uninstalling $manager:$uninstall"
    _PPM_BREW_UNINSTALLED=true
    if [[ "$manager" == "cask" ]]; then
      brew uninstall --cask $uninstall </dev/null || user_message "Could not uninstall cask:$uninstall"
    else
      brew uninstall $uninstall </dev/null || user_message "Could not uninstall:$uninstall (another formula may depend on it)"
    fi
  done
}

# True when any tracker records <name> as installed by ppm
# Usage: _dep_recorded_by_ppm <brew|cask> <name>
_dep_recorded_by_ppm() {
  local manager="$1" name="$2" tracker qualified
  for tracker in "$_PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$tracker" ]] || continue
    qualified="${tracker#$_PPM_INSTALLED_DIR/}"
    qualified="${qualified%.yml}"
    grep -qxF -- "$name" <<< "$(meta_installed_deps "${qualified%%/*}" "${qualified#*/}" "$manager")" && return 0
  done
  return 1
}

# True when another installed package recorded or declares <name> for <manager>; REPLY is that
# package. <gone> (" repo/pkg ... "): layers that count as removed already (a remove's plan, -n)
# Usage: _dep_needed_elsewhere <brew|cask> <name> <repo/pkg to ignore> [gone]
_dep_needed_elsewhere() {
  local manager="$1" name="$2" self="$3" gone="${4:- }" tracker qualified repo pkg dir
  for tracker in "$_PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$tracker" ]] || continue
    qualified="${tracker#$_PPM_INSTALLED_DIR/}"
    qualified="${qualified%.yml}"
    [[ "$qualified" == "$self" || "$gone" == *" $qualified "* ]] && continue
    repo="${qualified%%/*}"
    pkg="${qualified#*/}"

    grep -qxF -- "$name" <<< "$(meta_installed_deps "$repo" "$pkg" "$manager")" && { REPLY="$qualified"; return 0; }
    ppm_pkg_dir_reply "$qualified" 2>/dev/null && dir="$REPLY" || dir=""
    [[ -n "$dir" && -d "$dir" ]] && grep -qxF -- "$name" <<< "$(meta_deps "$dir" "$manager" 2>/dev/null)" && { REPLY="$qualified"; return 0; }
  done
  REPLY=""
  return 1
}

# Remove the links a previous install of this layer made that it no longer ships: the tracker's
# files that are not in the new list, when they still point into the package, and its links out of
# the tree whose dest is gone, while they still point at their src (lib/anfs/link.sh)
# Usage: meta_cleanup_stale <repo_name> <package_name> <package_dir> <new_files> [new_srcs]
meta_cleanup_stale() {
  local repo_name="$1" pkg_name="$2" pkg_dir="$3" new_files="$4" new_srcs="${5:-}" old_files old_srcs dest src
  old_files=$(meta_installed_files "$repo_name" "$pkg_name")
  if [[ -n "$old_files" ]]; then
    anfs_unlink "$pkg_dir" "$_PPM_ROOT" <(printf '%s\n' "$old_files" | grep -vxF -f <(printf '%s\n' "$new_files") || true)
  fi
  old_srcs=$(meta_installed_links "$repo_name" "$pkg_name")
  new_srcs=$'\n'$(printf '%s' "$new_srcs" | cut -f1)$'\n'
  while IFS=$'\t' read -r dest src; do
    [[ -n "$dest" ]] || continue
    case "$new_srcs" in *$'\n'"$dest"$'\n'*) ;; *) anfs_unlink_src "$_PPM_ROOT/$dest" "$src" ;; esac
  done <<< "$old_srcs"
}

# --- Linking (lib/anfs/link.sh, manifest.sh, files.sh) ---
#
# A package says how its files are placed in package.yml (lib/anfs/manifest.sh): home/ is linked
# file by file unless links: makes a directory one link, limits a path to some platforms or links a
# path outside the tree (src:), and files: are copied when missing (then they are the user's).
# home/ is the only directory linked: a macos/ or linux/ beside it is not.

# The manifest of <package_dir> for this platform (ANFS_MF_*, lib/anfs/manifest.sh). 2 when it is
# invalid: ANFS_MF_ERR lists why.
# Usage: _pkg_manifest <package_dir>
_pkg_manifest() {
  local rows="" rc=0
  [[ ! -f "$1/package.yml" ]] || rows=$(anfs_manifest_read "$1/package.yml")
  anfs_manifest_plan "$rows" "$1/home" "$(platform)" || rc=$?
  # the keys (packages.sh; install.sh's bootstrap has no packages.sh, and links only anfs and ppm)
  ! declare -F _pkg_key_errors >/dev/null || _pkg_key_errors "$1" || rc=2
  return "$rc"
}

# ANFS_MF_ERR as the lines of a message
_pkg_manifest_errors() {
  local e
  while IFS= read -r e; do
    [[ -z "$e" ]] || printf '\n  - %s' "$e"
  done <<< "$ANFS_MF_ERR"
}

# The paths a package links (one per line; a directory link is one), from its manifest; every file
# of home/ when the manifest is invalid
_pkg_links() {
  if _pkg_manifest "$1"; then printf '%s' "$ANFS_MF_LINKS"; else package_links "$1/home"; fi
}

# The whole plan of the current manifest (ANFS_MF_*) of <package_dir>, against _PPM_SKIP_FILE: the
# links (anfs_link_plan), the copies (anfs_files_plan) and the links out of the tree
# (anfs_link_src_state), as "<kind><TAB><class><TAB><path>[<TAB><detail>]" lines in _PPM_PLAN, kind
# link, copy or src (a src line's detail is its src). Returns 2 when the link plan refuses.
_pkg_plan() {
  local home="$1/home" out rc=0 dest src st
  _PPM_PLAN=""
  if [[ -n "$ANFS_MF_LINKS" && -d "$home" ]]; then
    out=$(anfs_link_plan "$home" "$_PPM_ROOT" <(printf '%s' "$ANFS_MF_LINKS") "$_PPM_SKIP_FILE") || rc=$?
    [[ $rc -ne 2 ]] || return 2
    [[ -z "$out" ]] || _PPM_PLAN+=$(printf '%s\n' "$out" | sed 's/^/link	/')$'\n'
  fi
  if [[ -n "$ANFS_MF_COPIES" ]]; then
    rc=0
    out=$(anfs_files_plan "$home" "$_PPM_ROOT" <(printf '%s' "$ANFS_MF_COPIES") "$_PPM_SKIP_FILE") || rc=$?
    [[ $rc -ne 2 ]] || return 2
    [[ -z "$out" ]] || _PPM_PLAN+=$(printf '%s\n' "$out" | sed 's/^/copy	/')$'\n'
  fi
  while IFS=$'\t' read -r dest src; do
    [[ -n "$dest" ]] || continue
    if grep -qxF -- "$dest" "$_PPM_SKIP_FILE"; then
      st=skip
    else
      st=$(anfs_link_src_state "$_PPM_ROOT/$dest" "$src")
    fi
    _PPM_PLAN+="src"$'\t'"$st"$'\t'"$dest"$'\t'"$src"$'\n'
  done <<< "$ANFS_MF_SRCS"
  # a src: entry wrong on its own (an unset variable...): invalid, skipped; the rest is placed
  local why
  while IFS=$'\t' read -r dest src why; do
    [[ -z "$dest" ]] || _PPM_PLAN+="src"$'\t'"invalid"$'\t'"$dest"$'\t'"$why (src: $src)"$'\n'
  done <<< "$ANFS_MF_INVALID"
  return 0
}

# Whether a plan line's detail is an obstacle on the way, or another package's links: never
# cleared, -f or not
_pkg_blocked() {
  case "$1" in
    *" on the way: "*|*"where a directory goes: "*|"inside a directory link: "*|*"with links into another package: "*) return 0 ;;
  esac
  return 1
}

# Whether <why>, the owner of a link in the way (link.sh's other: "<org>/<path in its source>"), is the
# same path <rel> of another layer of the package being installed (_PPM_CURRENT_PACKAGE): REPLY is
# lower (this layer replaces it: a higher layer replaces a file whole), higher (this layer leaves
# it) or installed (left too). The order is the sources listed in this run (find_package_dirs);
# when they do not place that layer (its source not listed now: a list being converted, an
# explicit source; or install.sh's bootstrap, which reads no lists), what is installed decides:
# a layer whose tracker holds <rel> owns its link, and is never replaced, -f or not (anfs-d7ro).
# An installed layer (it has a tracker) whose live link this is owns it too, though its tracker
# lost the path: a lower layer never drops a link a higher installed layer provides, and the path
# goes back into that layer's tracker, as for a higher layer the lists place (anfs-ymo3: neither
# tracker held anfs.env, and the link went). False for anything else, and outside an install.
# This is the shared skip list's rule when the layers are not installed in one run together.
# Usage: _pkg_layer_link <why> <rel>
_pkg_layer_link() {
  local why="$1" rel="$2" src cur_repo cur_pkg r seen_cur=false seen_src=false tracker
  REPLY=""
  [[ -n "${_PPM_CURRENT_PACKAGE:-}" ]] || return 1
  cur_repo="${_PPM_CURRENT_PACKAGE%%/*}" cur_pkg="${_PPM_CURRENT_PACKAGE#*/}"
  src="${why%%/*}"
  [[ "$src" != "$cur_repo" && "$why" == "$src/packages/$cur_pkg/home/$rel" ]] || return 1
  if declare -F find_package_dirs >/dev/null; then
    while IFS=$'\t' read -r _ r _; do
      if [[ "$r" == "$cur_repo" ]]; then
        $seen_src && { REPLY=higher; _pkg_layer_keep "$src" "$cur_pkg" "$rel"; return 0; }
        seen_cur=true
      elif [[ "$r" == "$src" ]]; then
        $seen_cur && { REPLY=lower; return 0; }
        seen_src=true
      fi
    done < <(find_package_dirs "$cur_pkg" 2>/dev/null)
  fi
  tracker="${_PPM_INSTALLED_DIR:-}/$src/$cur_pkg.yml"
  [[ -n "${_PPM_INSTALLED_DIR:-}" && -f "$tracker" ]] || return 1
  # <why> is where the live link points: that layer's own file of <rel>
  REPLY=installed
  _pkg_layer_keep "$src" "$cur_pkg" "$rel"
}

# A higher or installed layer keeps its link of <rel>: back into its tracker when the tracker lost
# it (anfs-ymo3), so its remove takes the link and nothing else's install drops it.
# Usage: _pkg_layer_keep <repo> <pkg> <rel>
_pkg_layer_keep() {
  local tracker="${_PPM_INSTALLED_DIR:-}/$1/$2.yml"
  [[ -n "${_PPM_INSTALLED_DIR:-}" && -f "$tracker" ]] || return 0
  ! R="$3" yq -e '.files[]? | select(. == strenv(R))' "$tracker" >/dev/null 2>&1 || return 0
  ! ${dry_run:-false} || return 0
  declare -F _tracker_add_file >/dev/null || return 0
  _tracker_add_file "$1" "$2" "" "$3" || true
}

# Whether the link at <rel>, which resolves elsewhere than its src: entry says (link.sh's wrong), is
# ppm's to take over with no -f (report 7c7e22a7): one the current layer's tracker holds among its
# links (an earlier install made it: to another install of anfs, a keg brew has upgraded since),
# or one whose target is gone (nothing there to lose). A live link no tracker holds stays the
# person's, as a file there does (-f moves it aside). REPLY says which, for the plan.
# Usage: _pkg_src_ours <rel>
_pkg_src_ours() {
  local l="$_PPM_ROOT/$1" t gone="" dest
  REPLY=""
  [[ -L "$l" ]] || return 1
  t=$(readlink -- "$l") || return 1
  [[ -e "$l" ]] && gone=", an earlier install's" || gone=", which is gone"
  if [[ -n "${_PPM_CURRENT_PACKAGE:-}" ]] && declare -F meta_installed_links >/dev/null; then
    while IFS=$'\t' read -r dest _; do
      if [[ "$dest" == "$1" ]]; then
        REPLY="ppm's link to $t$gone"
        return 0
      fi
    done < <(meta_installed_links "${_PPM_CURRENT_PACKAGE%%/*}" "${_PPM_CURRENT_PACKAGE#*/}")
  fi
  [[ ! -e "$l" ]] || return 1
  REPLY="a link to $t$gone"
}

# Whether the link at <rel>, right today (link.sh's ok), is pinned: its src is reached through a link
# (anfs_link_src_alias: brew's <prefix>/lib/anfs) and the link names where that pointed when it was
# made (the keg), not the src as given, so the next upgrade leaves it dangling. REPLY: its text.
# Usage: _pkg_src_pinned <rel> <src>
_pkg_src_pinned() {
  local t
  anfs_link_src_alias "$2" || return 1
  t=$(readlink -- "$_PPM_ROOT/$1") || return 1
  [[ "$t" != "$REPLY" ]] || return 1
  REPLY="$t"
}

# Whether <why>, the owner of a live link in the way (link.sh's other: "<org>/<path in its source>"), is
# the same path <rel> of a package <pkg_dir>'s package.yml `replaces:` names: a file that moved
# here from that package (anfs-7834 was the first: anfs-work, from anfs-dev/dev). An entry is a
# package's name (any source's) or <org>/<name>. REPLY is "<org>\t<name>": the link is taken
# over with no -f, and the path comes off that package's tracker, so its next install (the version
# without the file) has nothing to clear and `ppm installation validate` nothing to miss. False for anything else.
# Usage: _pkg_replaces <pkg_dir> <why> <rel>
_pkg_replaces() {
  local why="$2" rel="$3" src name e
  REPLY=""
  [[ -f "$1/package.yml" ]] || return 1
  src="${why%%/*}"
  [[ "$why" == "$src"/packages/*/home/"$rel" ]] || return 1
  name="${why#"$src"/packages/}"
  name="${name%%/home/"$rel"}"
  [[ "$name" != */* ]] || return 1
  [[ "$src/$name" != "${_PPM_CURRENT_PACKAGE:-}" ]] || return 1
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    if [[ "$e" == "$name" || "$e" == "$src/$name" ]]; then
      REPLY="$src"$'\t'"$name"
      return 0
    fi
  done < <(yq -r '.replaces // [] | .[]' "$1/package.yml" 2>/dev/null)
  return 1
}

# Take <rel> off the tracker of <source> <name>: _tracker_remove_file, or the same edit where it is
# not loaded (install.sh's bootstrap sources installer.sh without packages.sh)
# Usage: _pkg_tracker_drop <source> <name> <rel>
_pkg_tracker_drop() {
  if declare -F _tracker_remove_file >/dev/null; then
    _tracker_remove_file "$1" "$2" "$3"
    return
  fi
  local tracker="${_PPM_INSTALLED_DIR:-}/$1/$2.yml"
  [[ -n "${_PPM_INSTALLED_DIR:-}" && -f "$tracker" ]] || return 0
  F="$3" yq -i 'del(.files[] | select(. == strenv(F)))' "$tracker"
}

# Link a package into $HOME as its manifest says, after one plan over everything it places:
# home/'s files and directory links, its links out of the tree (links: {src}) and its copies
# (files:). Everything in the way is listed in one block and nothing is touched unless nothing is
# in the way, or -f cleared it: a link into the sources deleted, anything else moved to the backup
# dir (_backup_file). A copy that differs is the user's and never cleared. Files in _PPM_SKIP_FILE
# (a higher layer's, or protected) are skipped. A link of a lower layer of the same package (an
# earlier run's) is replaced, and dropped from that layer's tracker; a higher layer's, or an
# installed layer's whose source is not listed now, is left (_pkg_layer_link).
# Sets STOWED_FILES (the links, a directory link as one path) and STOWED_SRCS ("<dest>\t<src>"),
# globals for the tracker (stow_package must add to _PPM_SKIP_FILE in this shell), and adds the mise
# tomls it linked to PPM_MISE_TOMLS. Returns 1 when something is in the way, 2 when the manifest is
# invalid (said with ppm_fail). <read>: the manifest is read already (install_single_package).
# Usage: stow_package <package_dir> [read]
stow_package() {
  local pkg_dir="$1" home="$1/home" kind class rel why bad="" made="" over="" retake=""
  STOWED_FILES="" STOWED_SRCS="" STOWED_HOME=""
  [[ -n "${_PPM_SKIP_FILE:-}" ]] || _reset_skip_file
  if [[ "${2:-}" != read ]] && ! _pkg_manifest "$pkg_dir"; then
    ppm_fail "invalid package.yml, not installed:$(_pkg_manifest_errors)" || true
    return 2
  fi
  debug "Linking $pkg_dir"
  _skip_release
  _pkg_plan "$pkg_dir" || return 1

  while IFS=$'\t' read -r kind class rel why; do
    [[ -n "$kind" ]] || continue
    case "$kind:$class" in
      link:other)
        if _pkg_blocked "$why"; then bad+="  * $why: $rel"$'\n'
        elif _pkg_layer_link "$why" "$rel"; then
          if [[ "$REPLY" == lower ]]; then over+="$rel"$'\t'"${why%%/*}"$'\t'"${_PPM_CURRENT_PACKAGE#*/}"$'\n'
          else _skip_add "${why%%/*}" "$rel"; fi
        elif _pkg_replaces "$pkg_dir" "$why" "$rel"; then over+="$rel"$'\t'"$REPLY"$'\n'
        elif ${force:-false}; then rm -f -- "$_PPM_ROOT/$rel"
        else bad+="  * existing target is stowed to a different package: $rel => $why"$'\n'; fi
        ;;
      link:conflict|"copy:in the way")
        if _pkg_blocked "$why"; then bad+="  * $why: $rel"$'\n'
        elif ${force:-false}; then _backup_file "$rel"
        else bad+="  * existing target is in the way ($why): $rel"$'\n'; fi
        ;;
      src:wrong|"src:in the way")
        if ${force:-false}; then _backup_file "$rel"
        elif [[ "$class" == wrong ]] && _pkg_src_ours "$rel"; then retake+="$rel"$'\n'
        else bad+="  * existing target is in the way ($class; a link to $why goes there): $rel"$'\n'; fi
        ;;
    esac
  done <<< "$_PPM_PLAN"
  if [[ -n "$bad" ]]; then
    printf 'WARNING! stowing %s would cause conflicts:\n%sAll operations aborted. (ppm install -f moves them aside)\n' \
      "${_PPM_CURRENT_PACKAGE:-$pkg_dir}" "$bad" >&2
    return 1
  fi
  # The directories placing these will make, recorded as ppm's once made (ppm_dirs_made)
  local parents="" made=""
  while IFS=$'\t' read -r kind class rel why; do
    [[ "$rel" == */* && "$class" != skip ]] || continue
    parents="$parents${rel%/*}"$'\n'
  done <<< "$_PPM_PLAN"
  if [[ -n "$parents" && -n "${_PPM_ROOT_REL+x}" ]] && declare -F ppm_dirs_missing >/dev/null; then
    while IFS= read -r rel; do
      [[ -z "$rel" ]] || made="$made$(ppm_dirs_missing "$_PPM_ROOT_REL$rel")"$'\n'
    done < <(printf '%s' "$parents" | sort -u)
  fi
  # A lower layer's links this one replaces, and a package's that replaces: names: no longer theirs
  local name
  while IFS=$'\t' read -r rel why name; do
    [[ -n "$rel" ]] || continue
    rm -f -- "$_PPM_ROOT/$rel"
    _pkg_tracker_drop "$why" "$name" "$rel"
  done <<< "$over"

  if [[ -n "$ANFS_MF_LINKS" && -d "$home" ]]; then
    anfs_link_apply "$home" "$_PPM_ROOT" <(printf '%s' "$ANFS_MF_LINKS") "$_PPM_SKIP_FILE" >/dev/null || return 1
  fi
  if [[ -n "$ANFS_MF_COPIES" ]]; then
    anfs_files_apply "$home" "$_PPM_ROOT" <(printf '%s' "$ANFS_MF_COPIES") "$_PPM_SKIP_FILE" >/dev/null || return 1
  fi
  while IFS=$'\t' read -r kind class rel why; do
    [[ "$kind" == src && "$class" != skip ]] || continue
    if [[ "$class" == invalid ]]; then
      ppm_fail "invalid link $_PPM_ROOT_DISP/$rel, skipped: $why" || true
      continue
    fi
    STOWED_SRCS+="$rel"$'\t'"$why"$'\n'
    case "$class" in
      ok)
        # one an earlier install pinned to where an alias pointed then (_pkg_src_pinned)
        ! _pkg_src_pinned "$rel" "$why" || { rm -f -- "$_PPM_ROOT/$rel"; anfs_link_src_one "$why" "$_PPM_ROOT/$rel" || return 1; }
        ;;
      "missing src") echo "  missing src $_PPM_ROOT_DISP/$rel -> $why (not linked)" ;;
      *)
        ! grep -qxF -- "$rel" <<< "$retake" || rm -f -- "$_PPM_ROOT/$rel"
        anfs_link_src_one "$why" "$_PPM_ROOT/$rel" || return 1
        ;;
    esac
  done <<< "$_PPM_PLAN"

  if [[ -n "${made//$'\n'/}" ]] && declare -F ppm_dirs_made >/dev/null; then
    while IFS= read -r rel; do [[ -z "$rel" ]] || ppm_dirs_made "$rel"; done <<< "$made"
  fi

  # What this layer placed, for the tracker and for the layers below it
  STOWED_FILES=$(printf '%s' "$ANFS_MF_LINKS" | grep -vxF -f "$_PPM_SKIP_FILE" || true)
  _skip_add_placed
  _collect_mise_tomls "$home" "$STOWED_FILES"
}

# The mise tomls (.config/mise/**/*.toml) among the paths a layer linked, a directory link's
# included, into PPM_MISE_TOMLS (absolute, the package's files): what _mise_install_declared reads
# Usage: _collect_mise_tomls <home> <linked paths>
_collect_mise_tomls() {
  local home="$1" f
  while IFS= read -r f; do
    case "$f" in
      .config/mise/*.toml) PPM_MISE_TOMLS+="$home/$f"$'\n' ;;
      .config/mise|.config/mise/*|.config|.)
        [[ -d "$home/$f" && ! -L "$home/$f" ]] || continue
        PPM_MISE_TOMLS+=$(find "$home/$f" -name '*.toml' 2>/dev/null | grep -F "$home/.config/mise/" || true)$'\n'
        ;;
    esac
  done <<< "$2"
}

# Unlink a package from $HOME: the tracker's files (a directory link is one of them) and its links
# out of the tree, each only while it still points into the package (its home/, there or not) or
# at its src; without a tracker, what the manifest links; with neither, every file under home/.
# Copies (files:) stay: they are the user's.
unstow_package() {
  local pkg_dir="$1" files="" srcs="" repo pkg dest src
  pkg="${pkg_dir##*/}"
  # its organisation: sources/<org>/<source dir>/packages/<pkg>
  if declare -F ppm_pkg_id_reply >/dev/null && ppm_pkg_id_reply "$pkg_dir"; then
    repo="${REPLY%%/*}"
  else
    repo="${pkg_dir%/packages/*}" repo="${repo%/*}" repo="${repo##*/}"
  fi
  if meta_is_installed "$repo" "$pkg" 2>/dev/null; then
    files=$(meta_installed_files "$repo" "$pkg")
    srcs=$(meta_installed_links "$repo" "$pkg")
  elif _pkg_manifest "$pkg_dir"; then
    files="$ANFS_MF_LINKS" srcs="$ANFS_MF_SRCS"
  elif [[ -d "$pkg_dir/home" ]]; then
    anfs_unlink_tree "$pkg_dir/home" "$_PPM_ROOT"
  fi
  # the tracker's files even when the package ships no home/ any more (a version emptied to its
  # install.sh): its links into where home/ was still go, dangling as they are
  if [[ -n "$files" ]]; then
    anfs_unlink "$pkg_dir/home" "$_PPM_ROOT" <(printf '%s\n' "$files")
  fi
  while IFS=$'\t' read -r dest src; do
    [[ -z "$dest" ]] || anfs_unlink_src "$_PPM_ROOT/$dest" "$src"
  done <<< "$srcs"
  # the home's links to the root's files (_ppm_home_places)
  if ppm_extensions; then
    while IFS= read -r dest; do
      [[ -z "$dest" ]] || _ppm_home_unlink "$dest"
    done < <(meta_installed_home "$repo" "$pkg")
  fi
  return 0
}

# Start _PPM_SKIP_FILE again from the user-protected baseline (files `ppm file protect` detached).
# stow_package skips what it lists, under -f too, so protected files are never touched. Each layer
# adds what it placed, so a lower layer of the same name skips what a higher one linked.
_reset_skip_file() {
  if [[ -z "${_PPM_SKIP_FILE:-}" ]]; then
    _PPM_SKIP_FILE=$(mktemp "${TMPDIR:-/tmp}/ppm-skip.XXXXXX")
  fi
  _protected_list > "$_PPM_SKIP_FILE"
  if [[ -z "${_PPM_SKIP_BY:-}" ]]; then
    _PPM_SKIP_BY=$(mktemp "${TMPDIR:-/tmp}/ppm-skip-by.XXXXXX")
  fi
  : > "$_PPM_SKIP_BY"
}

# Skip <rel> for the rest of the name's layers, as <source>'s (a higher or installed layer's link
# the current one leaves). Usage: _skip_add <source> <rel>
_skip_add() {
  printf '%s\n' "$2" >> "$_PPM_SKIP_FILE"
  [[ -z "${_PPM_SKIP_BY:-}" ]] || printf '%s\t%s\n' "$2" "$1" >> "$_PPM_SKIP_BY"
}

# What the current manifest (ANFS_MF_*) placed, not skipped: skipped by the layers after it, as the
# current layer's (_PPM_CURRENT_PACKAGE)
_skip_add_placed() {
  local placed rel src="${_PPM_CURRENT_PACKAGE%%/*}"
  placed=$({ printf '%s' "$ANFS_MF_LINKS$ANFS_MF_COPIES"; printf '%s' "$ANFS_MF_SRCS" | cut -f1; } |
    grep -vxF -f "$_PPM_SKIP_FILE" || true)
  [[ -n "$placed" ]] || return 0
  printf '%s\n' "$placed" >> "$_PPM_SKIP_FILE"
  [[ -n "${_PPM_SKIP_BY:-}" && -n "$src" ]] || return 0
  while IFS= read -r rel; do
    [[ -z "$rel" ]] || printf '%s\t%s\n' "$rel" "$src" >> "$_PPM_SKIP_BY"
  done <<< "$placed"
}

# Before the current layer (_PPM_CURRENT_PACKAGE) plans: the skip list's entries that are its own
# (a lower layer installed before it in this run left its link) or a lower layer's (one placed
# before it: the lists place that layer below) come off, so the plan keeps its own link and
# replaces a lower one's (_pkg_layer_link). Resolve puts the layers of a name highest first, but
# a layer named alone (anfs/core) comes before the ones a bare dependency adds later (anfs/podman's
# `anfs`: lcuser/anfs): the lower layer's skip then hid the higher's own link, its tracker lost it
# and the stale-link cleanup removed it (anfs-ymo3, anfs-khyn's run 4). Protected paths stay.
_skip_release() {
  [[ -n "${_PPM_SKIP_BY:-}" && -s "$_PPM_SKIP_BY" && -n "${_PPM_CURRENT_PACKAGE:-}" ]] || return 0
  local cur="${_PPM_CURRENT_PACKAGE%%/*}" pkg="${_PPM_CURRENT_PACKAGE#*/}" rel src r seen=false
  local lower=" " drop="" keep=""
  # the sources below the current one, in the lists' order (none placed: only its own come off)
  if declare -F find_package_dirs >/dev/null; then
    while IFS=$'\t' read -r _ r _; do
      [[ -n "$r" ]] || continue
      if [[ "$r" == "$cur" ]]; then seen=true
      elif $seen; then lower="$lower$r "; fi
    done < <(find_package_dirs "$pkg" 2>/dev/null)
  fi
  while IFS=$'\t' read -r rel src; do
    [[ -n "$rel" ]] || continue
    if [[ "$src" == "$cur" || "$lower" == *" $src "* ]]; then drop="$drop$rel"$'\n'
    else keep="$keep$rel"$'\t'"$src"$'\n'; fi
  done < "$_PPM_SKIP_BY"
  [[ -n "$drop" ]] || return 0
  # what is protected, or another layer still holds, stays skipped
  drop=$(printf '%s' "$drop" | grep -vxF -f <(_protected_list; printf '%s' "$keep" | cut -f1) || true)
  [[ -n "$drop" ]] || return 0
  local tmp
  tmp=$(grep -vxF -f <(printf '%s\n' "$drop") "$_PPM_SKIP_FILE" || true)
  printf '%s\n' "$tmp" | sed '/^$/d' > "$_PPM_SKIP_FILE"
  printf '%s' "$keep" > "$_PPM_SKIP_BY"
}

# The plan stow_package would carry out, for `ppm install -n`: one line per path (links, copies,
# links out of the tree, and what this platform leaves out), and what -f would do with what is in
# the way. Adds to _PPM_SKIP_FILE as an install would. Returns 1 when the install would stop, or
# the manifest is invalid.
plan_package() {
  local pkg_dir="$1" kind class rel why word stop=false p plats
  [[ -n "${_PPM_SKIP_FILE:-}" ]] || _reset_skip_file
  if ! _pkg_manifest "$pkg_dir"; then
    printf '  invalid package.yml: not installed%s\n' "$(_pkg_manifest_errors)"
    return 1
  fi
  _skip_release
  _pkg_plan "$pkg_dir" || return 1
  while IFS=$'\t' read -r kind class rel why; do
    [[ -n "$kind" ]] || continue
    word="$class"
    case "$kind:$class" in
      link:other|link:conflict|"copy:in the way")
        if _pkg_blocked "$why"; then stop=true
        elif [[ "$class" == other ]] && _pkg_layer_link "$why" "$rel"; then
          if [[ "$REPLY" == lower ]]; then word=replace why="${why%%/*}'s layer of it, a lower one"
          elif [[ "$REPLY" == higher ]]; then _skip_add "${why%%/*}" "$rel"; word=skip why="${why%%/*}'s layer of it, a higher one"
          else _skip_add "${why%%/*}" "$rel"; word=skip why="${why%%/*}'s layer of it, installed (its source is not listed now)"; fi
        elif [[ "$class" == other ]] && _pkg_replaces "$pkg_dir" "$why" "$rel"; then
          word=replace why="${REPLY%%$'\t'*}/${REPLY#*$'\t'}'s, which this package replaces"
        else
          [[ "$class" == other ]] && why="$why; -f removes the link" || why="$why; -f moves it aside"
          ${force:-false} || stop=true
        fi
        ;;
      copy:missing) word=copy ;;
      copy:differs) why="yours; left as is" ;;
      src:ok)
        word=keep
        if _pkg_src_pinned "$rel" "$why"; then word=relink why="-> $why; was a link to $REPLY"
        else why="-> $why"; fi
        ;;
      src:missing) word=link why="-> $why" ;;
      "src:missing src") why="-> $why; not linked" ;;
      src:wrong|"src:in the way")
        if ! ${force:-false} && [[ "$class" == wrong ]] && _pkg_src_ours "$rel"; then
          word=relink why="-> $why; $REPLY"
        else
          why="a link to $why goes there; -f moves it aside"
          ${force:-false} || stop=true
        fi
        ;;
      src:skip) why="" ;;
      src:invalid) why="$why; skipped" ;;
    esac
    printf '  %-9s %s%s\n' "$word" "$_PPM_ROOT_DISP/$rel" "${why:+  ($why)}"
  done <<< "$_PPM_PLAN"
  while IFS=$'\t' read -r p plats; do
    [[ -z "$p" ]] || printf '  %-9s %s  (%s)\n' off "$_PPM_ROOT_DISP/$p" "$plats"
  done <<< "$ANFS_MF_OFF"
  _plan_install_check "$pkg_dir"
  _skip_add_placed
  ! $stop
}

# What a layer's post_install would change beyond its files (a stack, another package), in the
# plan: its install.sh's install_check, optional and read-only like upgrade_check (it runs for
# -n), one line per change, each shown as a `hook` line. A non-zero exit shows nothing more.
# None with -c: no hook runs, so none is planned (install.sh is not even sourced).
_plan_install_check() {
  local line
  [[ -f "$1/install.sh" ]] && ! ${config:-false} || return 0
  while IFS= read -r line; do
    [[ -z "$line" ]] || printf '  %-9s %s\n' hook "$line"
  done < <( source "$1/install.sh"; ! type install_check >/dev/null 2>&1 || install_check 2>/dev/null )
}

# List the files of a package directory, relative to it (.DS_Store is never linked)
package_links() {
  local path="$1"
  (cd "$path" && find . \( -type f -o -type l \) ! -name .DS_Store | sed 's|^\./||')
}

# Move ~/<rel> into $ANFS_PPM_STATE_HOME/backup/files, recorded in the manifest ("repo/pkg<TAB>rel")
# against the package being installed.
_backup_file() {
  local rel="$1" dir="$ANFS_PPM_STATE_HOME/backup" dest n=1
  dest="$dir/files/$rel"
  # The first backup of a path is the file that was there before ppm, and the one a restore
  # puts back: a later one is kept beside it, never over it
  while [[ -e "$dest" || -L "$dest" ]]; do
    dest="$dir/files/$rel.$n"
    n=$((n + 1))
  done
  mkdir -p "${dest%/*}"
  mv "$_PPM_ROOT/$rel" "$dest"
  [[ "$dest" != "$dir/files/$rel" ]] ||
    printf '%s\t%s\n' "${_PPM_CURRENT_PACKAGE:-}" "$rel" >> "$dir/manifest"
  user_message "Moved your existing $_PPM_ROOT_DISP/$rel aside (-f) to $(_backup_disp "$dest"); removing the package puts it back"
}

# <path> with $HOME as ~ (a literal ~: ${p/#$HOME/~} expands it again in bash 5)
_backup_disp() {
  case "$1" in
    "$HOME"/*) printf '~%s\n' "${1#"$HOME"}" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

# Where a link at ~/<rel> points, as an absolute path with . and .. taken out (lexically: what
# was at ~/<rel> may be gone, so nothing on the way is asked of the filesystem)
# Usage: _backup_link_target <link> <rel>   (into REPLY)
_backup_link_target() {
  local to part out="" parts=()
  to=$(readlink "$1")
  case "$to" in
    /*) ;;
    *) to="$_PPM_ROOT/$2"; to="${to%/*}/$(readlink "$1")" ;;
  esac
  IFS=/ read -r -a parts <<< "$to"
  for part in "${parts[@]}"; do
    case "$part" in
      ""|.) ;;
      ..) out="${out%/*}" ;;
      *) out="$out/$part" ;;
    esac
  done
  REPLY="${out:-/}"
}

# True when the backup of ~/<rel> is no original of the person's: a link that points nowhere
# from ~/<rel> (into a clone that is gone, a pre-anfs ppm's), or into the sources (ppm's own
# link, which -f deletes rather than backs up now). REPLY: why, for the note.
# Usage: _backup_stale <backup> <rel>
_backup_stale() {
  [[ -L "$1" ]] || return 1
  _backup_link_target "$1" "$2"
  local to="$REPLY"
  if [[ -n "${_ANFS_SOURCES_DIR:-}" && "$to" == "$_ANFS_SOURCES_DIR"/* ]]; then
    REPLY="a link into the sources ($(_backup_disp "$to")), ppm's own"
  elif [[ ! -e "$to" ]]; then
    REPLY="a link to $(_backup_disp "$to"), which is not there"
  else
    return 1
  fi
}

# Put backed-up files back where they were: those recorded against <repo/pkg>, or all of them
# when it is empty. A path something else occupies keeps its backup for a later run — unless a
# suffix is given (implode, which is about to delete the backup dir): then it lands at
# <path><suffix> instead, so nothing of the user's is ever dropped.
# Usage: _backup_restore [repo/pkg] [suffix]
_backup_restore() {
  local owner="${1:-}" suffix="${2:-}" dir="$ANFS_PPM_STATE_HOME/backup"
  local manifest="$dir/manifest" kept="" pkg rel src target n
  [[ -f "$manifest" ]] || return 0

  while IFS=$'\t' read -r pkg rel; do
    [[ -n "$rel" ]] || continue
    if [[ -n "$owner" && "$pkg" != "$owner" ]]; then
      kept="$kept$pkg"$'\t'"$rel"$'\n'
      continue
    fi
    src="$dir/files/$rel"
    [[ -e "$src" || -L "$src" ]] || continue
    if _backup_stale "$src" "$rel"; then
      rm -f "$src"
      user_message "Dropped the backup of $_PPM_ROOT_DISP/$rel, not restored: $REPLY"
      continue
    fi
    target="$_PPM_ROOT/$rel"
    if [[ -e "$target" || -L "$target" ]]; then
      if [[ -z "$suffix" ]]; then
        kept="$kept$pkg"$'\t'"$rel"$'\n'
        continue
      fi
      target="$_PPM_ROOT/$rel$suffix" n=1
      while [[ -e "$target" || -L "$target" ]]; do
        target="$_PPM_ROOT/$rel$suffix.$n"
        n=$((n + 1))
      done
    fi
    mkdir -p "${target%/*}"
    mv "$src" "$target"
    user_message "Restored your original $(_backup_disp "$target")"
  done < "$manifest"

  if [[ -n "$kept" ]]; then
    printf '%s' "$kept" > "$manifest"
  else
    rm -f "$manifest"
  fi
}
