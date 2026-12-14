#!/usr/bin/env bash
# ppm upgrade [-n] [--greedy] [--system] [package...]: what the installed packages brought in,
# brought up to date (units/ppm/01-upgrade). ppm knows which package brought what; `brew upgrade`
# does not. With no names every installed package; with names, theirs and their installed
# dependencies'. In this order:
#
#   package  a layer whose source has a newer version (ppm list's outdated): installed again
#            (cmd_install, so its declared software, links, hooks and callbacks come with it)
#   brew     the formulas the packages declare: brew outdated, then one brew upgrade (Homebrew's
#   cask     owner only; pinned formulas stay pinned; casks that update themselves only with
#            --greedy, as brew does)
#   mise     the tools in the mise tomls the packages linked: mise outdated, then one mise
#            upgrade (a version the toml pins exactly is never outdated, so it stays)
#   hook     a package's own upgrade hook (install.sh: upgrade_<os>, else upgrade), for what
#            only it can bring (a vendor installer). An optional upgrade_check says what it would
#            change, one "<thing> <from> <to>" line each, and changes nothing: ppm runs it for
#            -n, and runs the hook only when it lists something (then again after, to tell)
#   system   with --system only: the distro's packages, the whole host (sudo)
#
# -n asks only what is read-only (brew outdated, mise outdated, upgrade_check) and changes
# nothing: no source pull, no brew update. Output is 06's: a line, one line per thing, a summary,
# next:; brew's, mise's and the hooks' output into the run's log (-v shows it). Exit 1 when
# anything waiting was not upgraded. Each thing upgraded is recorded in the tracker of the
# packages that brought it: upgraded.<kind>.<name>: {version, at}.
#
# Not the bootstrap set: bash 5 (ppm re-execs under it).

# The plan (_upgrade_plan), one row per thing that waits, in the order they are done
PPM_UP_KIND=() PPM_UP_NAME=() PPM_UP_FROM=() PPM_UP_TO=() PPM_UP_PKG=()

cmd_upgrade() {
  local dry=${dry_run:-false} greedy=${CLI_OPT[greedy]:-false} system=${CLI_OPT[system]:-false}
  # what a run refreshes first, as install does (-n: nothing)
  if ! $dry; then
    update_ppm_if_needed
    update_brew_if_needed
  fi
  collect_repos
  _upgrade_layers "$@"
  local n=${#PPM_UP_LAYERS[@]} word=packages
  (( n != 1 )) || word=package
  if (( n == 0 )); then
    anfs_info "Nothing to upgrade: no packages installed"
    return 0
  fi

  _upgrade_plan
  local rows=${#PPM_UP_KIND[@]} i
  anfs_item_width ${PPM_UP_NAME[@]+"${PPM_UP_NAME[@]}"} ${PPM_UP_PINNED_NAMES[@]+"${PPM_UP_PINNED_NAMES[@]}"}
  if (( rows == 0 )); then
    _upgrade_pinned
    anfs_info "Nothing to upgrade: $n $word checked, all current"
    flush_user_messages
    return 0
  fi

  if $dry; then
    anfs_info "$n $word checked: $rows $(_upgrade_word "$rows") waiting (-n: nothing is changed)"
    for i in "${!PPM_UP_KIND[@]}"; do
      if [[ "${PPM_UP_KIND[$i]}" == hook && -z "${PPM_UP_TO[$i]}" ]]; then
        anfs_item "${PPM_UP_NAME[$i]}" hook "${PPM_UP_FROM[$i]}"
      else
        anfs_item "${PPM_UP_NAME[$i]}" outdated "$(_upgrade_fact "$i")"
      fi
    done
    _upgrade_pinned
    flush_user_messages
    anfs_next "ppm upgrade${*:+ $*}"
    return 0
  fi

  anfs_info "$n $word checked: upgrading $rows"
  local ANFS_RUN_DEFER=true
  PPM_UP_STATUS=() PPM_UP_WHY=()
  _upgrade_packages
  _upgrade_brew brew
  _upgrade_brew cask
  _upgrade_mise
  _upgrade_hooks
  _upgrade_system
  _upgrade_pinned

  local done=0 failed=""
  for i in "${!PPM_UP_KIND[@]}"; do
    case "${PPM_UP_STATUS[$i]:-}" in
      failed|skipped) [[ -n "$failed" ]] || failed="${PPM_UP_PKG[$i]:-${PPM_UP_NAME[$i]}}" ;;
      *) done=$((done + 1)) ;;
    esac
  done
  if [[ -n "$failed" ]]; then
    anfs_summary "Upgraded $done of $rows"
  elif (( rows > 1 )); then
    anfs_summary "Upgraded $rows"
  fi
  flush_user_messages
  [[ -z "$failed" ]] || { anfs_next "ppm upgrade -v ${failed##*/}"; return 1; }
}

# "upgrade" or "upgrades"
_upgrade_word() { (( $1 == 1 )) && echo upgrade || echo upgrades; }

# A row's fact: "5.6.1 → 5.7.0 (brew, core/podman)"; a package's is its versions only
_upgrade_fact() {
  local i=$1 fact
  fact="${PPM_UP_FROM[$i]:+${PPM_UP_FROM[$i]} → }${PPM_UP_TO[$i]}"
  case "${PPM_UP_KIND[$i]}" in
    package) printf '%s' "$fact" ;;
    system) printf '%s (%s)' "$fact" "$(_upgrade_system_tool)" ;;
    *) printf '%s (%s, %s)' "$fact" "${PPM_UP_KIND[$i]}" "${PPM_UP_PKG[$i]%% *}" ;;
  esac
}

# Add a row to the plan. Usage: _upgrade_add <kind> <name> <from> <to> <layers>
_upgrade_add() {
  PPM_UP_KIND+=("$1") PPM_UP_NAME+=("$2") PPM_UP_FROM+=("$3") PPM_UP_TO+=("$4") PPM_UP_PKG+=("$5")
}

# The pinned formulas' lines: left as brew's pin says
_upgrade_pinned() {
  local p name from to q
  for p in ${PPM_UP_PINNED[@]+"${PPM_UP_PINNED[@]}"}; do
    IFS=$'\t' read -r name from to q <<< "$p"
    anfs_item "$name" pinned "$from, $to waits (brew pin, ${q%% *})"
  done
}

# --- What to upgrade ------------------------------------------------------------------------------

# The installed layers to upgrade, into PPM_UP_LAYERS and PPM_UP_DIRS: every installed one whose
# source still has it, or those of the names given and their installed dependencies
_upgrade_layers() {
  PPM_UP_LAYERS=() PPM_UP_DIRS=()
  local t q dir spec i
  local -A seen=()
  if (( $# == 0 )); then
    for t in "$PPM_INSTALLED_DIR"/*/*.yml; do
      [[ -f "$t" ]] || continue
      q="${t#"$PPM_INSTALLED_DIR"/}" q="${q%.yml}"
      dir="$ANFS_SOURCES_HOME/${q%%/*}/packages/${q#*/}"
      # gone (no source has it): nothing to upgrade from; ppm remove takes it away
      [[ -f "$dir/package.yml" ]] || continue
      PPM_UP_LAYERS+=("$q") PPM_UP_DIRS+=("$dir")
    done
    return 0
  fi
  for spec in "$@"; do
    [[ "$spec" =~ ^([A-Za-z0-9._-]+/)?[A-Za-z0-9._-]+$ ]] ||
      cli_usage_err "upgrade takes installed packages (pcm, core/pcm), not '$spec'"
    if [[ "$spec" == */* ]]; then t="$PPM_INSTALLED_DIR/$spec.yml"
    else t=$(compgen -G "$PPM_INSTALLED_DIR/*/$spec.yml" | head -n1) || t=""; fi
    [[ -n "$t" && -f "$t" ]] || anfs_die_next "ppm install $spec" "'$spec' is not installed"
  done
  resolve_deps "$@"
  for i in "${!RESOLVE_ORDER[@]}"; do
    q="${RESOLVE_ORDER[$i]}"
    [[ -f "$PPM_INSTALLED_DIR/$q.yml" && -z "${seen[$q]:-}" ]] || continue
    seen[$q]=1
    PPM_UP_LAYERS+=("$q") PPM_UP_DIRS+=("${RESOLVE_DIRS[$i]}")
  done
}

# True when version <want> (the source's) is newer than <have> (the tracker's), as ppm list says
# outdated. Usage: _upgrade_newer <have> <want>
_upgrade_newer() {
  [[ -n "$2" && "$2" != "?" && "$2" != "$1" ]] || return 1
  [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n1)" == "$2" ]]
}

# What waits, read-only: the rows (PPM_UP_*), the pinned formulas (PPM_UP_PINNED)
_upgrade_plan() {
  PPM_UP_KIND=() PPM_UP_NAME=() PPM_UP_FROM=() PPM_UP_TO=() PPM_UP_PKG=()
  PPM_UP_PINNED=() PPM_UP_PINNED_NAMES=()
  local i q have want
  for i in "${!PPM_UP_LAYERS[@]}"; do
    q="${PPM_UP_LAYERS[$i]}"
    have=$(_installed_version "$PPM_INSTALLED_DIR/$q.yml")
    want=$(_installed_version "${PPM_UP_DIRS[$i]}/package.yml")
    ! _upgrade_newer "$have" "$want" || _upgrade_add package "$q" "$have" "$want" "$q"
  done
  _upgrade_plan_brew
  _upgrade_plan_mise
  _upgrade_plan_hooks
  ! ${system:-false} || _upgrade_plan_system
}

# --- brew and casks -------------------------------------------------------------------------------

# brew outdated as rows, "<kind>\t<name>\t<installed>\t<current>\t<pinned>": read-only (no
# auto-update). --greedy: casks that update themselves too. Returns 1 when brew fails.
_upgrade_brew_outdated() {
  local json
  local -a args=(outdated --json=v2)
  ! ${greedy:-false} || args+=(--greedy)
  json=$(HOMEBREW_NO_AUTO_UPDATE=1 brew "${args[@]}" </dev/null 2>/dev/null) || return 1
  yq -p json -oy -r '((.formulae // [])[] | ["brew", .name, (.installed_versions[-1] // ""), .current_version, (.pinned // false)] | @tsv),
    ((.casks // [])[] | ["cask", .name, (.installed_versions[-1] // ""), .current_version, false] | @tsv)' <<< "${json:-{\}}"
}

# The formulas and casks the layers declare, waiting: rows; pinned ones into PPM_UP_PINNED
_upgrade_plan_brew() {
  local i kind name from to pinned rows
  # "<kind>:<name>" (a tap's formula by its own name) -> the layers that declare it
  declare -gA PPM_UP_BREW_BY=()
  for i in "${!PPM_UP_DIRS[@]}"; do
    for kind in brew cask; do
      for name in $(meta_deps "${PPM_UP_DIRS[$i]}" "$kind" 2>/dev/null); do
        PPM_UP_BREW_BY[$kind:${name##*/}]+="${PPM_UP_BREW_BY[$kind:${name##*/}]:+ }${PPM_UP_LAYERS[$i]}"
      done
    done
  done
  (( ${#PPM_UP_BREW_BY[@]} )) || return 0
  if ! command -v brew >/dev/null 2>&1; then
    anfs_warn "Homebrew is not installed: the formulas and casks packages declare were not checked"
    return 0
  fi
  rows=$(_upgrade_brew_outdated) || { anfs_warn "brew outdated failed: formulas and casks were not checked"; return 0; }
  while IFS=$'\t' read -r kind name from to pinned; do
    [[ -n "$name" ]] || continue
    name="${name##*/}"
    [[ -n "${PPM_UP_BREW_BY[$kind:$name]:-}" ]] || continue
    if [[ "$pinned" == true ]]; then
      PPM_UP_PINNED+=("$name"$'\t'"$from"$'\t'"$to"$'\t'"${PPM_UP_BREW_BY[$kind:$name]}")
      PPM_UP_PINNED_NAMES+=("$name")
      continue
    fi
    _upgrade_add "$kind" "$name" "$from" "$to" "${PPM_UP_BREW_BY[$kind:$name]}"
  done <<< "$rows"
}

# Upgrade the <kind> (brew|cask) rows in one batch (Homebrew's owner only), then ask brew again
# which are still outdated
_upgrade_brew() {
  local kind=$1 i rc=0 owner still
  local -a idx=() names=() args=(upgrade --yes)
  for i in "${!PPM_UP_KIND[@]}"; do
    [[ "${PPM_UP_KIND[$i]}" == "$kind" ]] || continue
    idx+=("$i") names+=("${PPM_UP_NAME[$i]}")
  done
  (( ${#idx[@]} )) || return 0
  if ! brew_is_owner; then
    owner=$(brew_owner 2>/dev/null) || owner=nobody
    for i in "${idx[@]}"; do
      PPM_UP_STATUS[$i]=skipped
      anfs_item "${PPM_UP_NAME[$i]}" skipped "$(_upgrade_fact "$i")"
    done
    user_message "Homebrew is owned by $owner; ask them to run: brew upgrade$([[ $kind == cask ]] && echo " --cask") ${names[*]}"
    return 0
  fi
  if [[ "$kind" == cask ]]; then
    args+=(--cask)
    ! ${greedy:-false} || args+=(--greedy)
  else
    args+=(--formula)
  fi
  anfs_run "brew upgrade" -- brew "${args[@]}" "${names[@]}" </dev/null || rc=$?
  # what brew still says is outdated failed; when it cannot say, brew upgrade's exit does
  if still=$(_upgrade_brew_outdated); then
    still=$(awk -F'\t' -v k="$kind" '$1 == k { n = $2; sub(/.*\//, "", n); print n }' <<< "$still")
  elif (( rc != 0 )); then
    still="${names[*]}"
    still="${still// /$'\n'}"
  else
    still=""
  fi
  for i in "${idx[@]}"; do
    if grep -qxF -- "${PPM_UP_NAME[$i]}" <<< "$still"; then
      PPM_UP_STATUS[$i]=failed
      anfs_item "${PPM_UP_NAME[$i]}" failed "$(_upgrade_fact "$i"): brew upgrade exited $rc"
    else
      PPM_UP_STATUS[$i]=upgraded
      anfs_item "${PPM_UP_NAME[$i]}" upgraded "$(_upgrade_fact "$i")"
      _upgrade_record "${PPM_UP_PKG[$i]}" "$kind" "${PPM_UP_NAME[$i]}" "${PPM_UP_TO[$i]}"
    fi
  done
  anfs_run_report
}

# --- mise -----------------------------------------------------------------------------------------

# mise outdated for <tool>..., as rows "<tool>\t<current>\t<latest>", from $HOME (a project's config
# in the current directory does not count). Returns 1 when mise fails.
_upgrade_mise_outdated() {
  local json
  json=$(_ppm_in_home mise outdated --json "$@" </dev/null 2>/dev/null) || return 1
  yq -p json -oy -r 'to_entries[] | [.key, (.value.current // ""), (.value.latest // "")] | @tsv' <<< "${json:-{\}}"
}

# The mise tools in the tomls the layers linked (a toml whose link in $HOME is another's, or that
# another platform's entry left out, is not theirs): rows for those mise says are outdated
_upgrade_plan_mise() {
  local i dir q f rel tool rows from to
  declare -gA PPM_UP_MISE_BY=()
  for i in "${!PPM_UP_DIRS[@]}"; do
    dir="${PPM_UP_DIRS[$i]}" q="${PPM_UP_LAYERS[$i]}"
    [[ -d "$dir/home/.config/mise" ]] || continue
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      rel="${f#"$dir/home/"}"
      [[ -e "$HOME/$rel" && "$(readlink -f "$HOME/$rel" 2>/dev/null)" == "$(readlink -f "$f" 2>/dev/null)" ]] || continue
      for tool in $(yq -p toml -oy -r '.tools // {} | keys | .[]' "$f" 2>/dev/null); do
        PPM_UP_MISE_BY[$tool]+="${PPM_UP_MISE_BY[$tool]:+ }$q"
      done
    done < <(find "$dir/home/.config/mise" -name '*.toml' 2>/dev/null | sort)
  done
  (( ${#PPM_UP_MISE_BY[@]} )) || return 0
  if ! command -v mise >/dev/null 2>&1; then
    anfs_warn "mise is not installed: the tools packages declare were not checked"
    return 0
  fi
  rows=$(_upgrade_mise_outdated "${!PPM_UP_MISE_BY[@]}") || { anfs_warn "mise outdated failed: mise tools were not checked"; return 0; }
  while IFS=$'\t' read -r tool from to; do
    [[ -n "$tool" && -n "${PPM_UP_MISE_BY[$tool]:-}" ]] || continue
    _upgrade_add mise "$tool" "$from" "$to" "${PPM_UP_MISE_BY[$tool]}"
  done <<< "$rows"
}

# Upgrade the mise rows in one call (within what each toml asks: mise upgrade without --bump),
# then ask mise again which are still outdated
_upgrade_mise() {
  local i rc=0 still
  local -a idx=() names=()
  for i in "${!PPM_UP_KIND[@]}"; do
    [[ "${PPM_UP_KIND[$i]}" == mise ]] || continue
    idx+=("$i") names+=("${PPM_UP_NAME[$i]}")
  done
  (( ${#idx[@]} )) || return 0
  anfs_run "mise upgrade" -- _ppm_in_home mise upgrade "${names[@]}" </dev/null || rc=$?
  if still=$(_upgrade_mise_outdated "${names[@]}"); then
    still=$(cut -f1 <<< "$still")
  elif (( rc != 0 )); then
    still=$(printf '%s\n' "${names[@]}")
  else
    still=""
  fi
  for i in "${idx[@]}"; do
    if grep -qxF -- "${PPM_UP_NAME[$i]}" <<< "$still"; then
      PPM_UP_STATUS[$i]=failed
      anfs_item "${PPM_UP_NAME[$i]}" failed "$(_upgrade_fact "$i"): mise upgrade exited $rc"
    else
      PPM_UP_STATUS[$i]=upgraded
      anfs_item "${PPM_UP_NAME[$i]}" upgraded "$(_upgrade_fact "$i")"
      _upgrade_record "${PPM_UP_PKG[$i]}" mise "${PPM_UP_NAME[$i]}" "${PPM_UP_TO[$i]}"
    fi
  done
  anfs_run_report
}

# --- A package's upgrade hook ---------------------------------------------------------------------

# Which of <function>... <install.sh> defines, one per line (sourced in a subshell)
_upgrade_hook_has() {
  local hook="$1"
  shift
  ( source "$hook" >/dev/null 2>&1 || exit 0; for f in "$@"; do declare -F "$f" || true; done ) 2>/dev/null
}

# A layer's upgrade_check: "<thing> <from> <to>" lines on stdout; stderr shown only with -v
# Usage: _upgrade_check <install.sh> <repo/pkg>
_upgrade_check() {
  local err=/dev/null
  ! anfs_verbose || err=/dev/stderr
  ( PPM_CURRENT_PACKAGE="$2"; source "$1"; upgrade_check ) </dev/null 2>"$err"
}

# The layers with an upgrade hook: a row per thing their upgrade_check lists; a layer without one
# (or whose check failed) is one row of kind hook with no <to>: its hook runs
_upgrade_plan_hooks() {
  local i hook q fns out rc thing from to
  for i in "${!PPM_UP_DIRS[@]}"; do
    hook="${PPM_UP_DIRS[$i]}/install.sh" q="${PPM_UP_LAYERS[$i]}"
    [[ -f "$hook" ]] || continue
    fns=$(_upgrade_hook_has "$hook" "upgrade_$(os)" upgrade upgrade_check)
    grep -qx -e "upgrade_$(os)" -e upgrade <<< "$fns" || continue
    if ! grep -qx upgrade_check <<< "$fns"; then
      _upgrade_add hook "$q" "its upgrade hook runs (it has no upgrade_check)" "" "$q"
      continue
    fi
    rc=0
    out=$(_upgrade_check "$hook" "$q") || rc=$?
    if (( rc != 0 )); then
      _upgrade_add hook "$q" "its upgrade hook runs (upgrade_check exited $rc)" "" "$q"
      continue
    fi
    while read -r thing from to; do
      [[ -n "$thing" && -n "$to" ]] || continue
      _upgrade_add hook "$thing" "$from" "$to" "$q"
    done <<< "$out"
  done
}

# Run each layer's upgrade hook once (upgrade_<os>, else upgrade), in its own subshell with its
# install.sh sourced; with an upgrade_check, ask it again: what it still lists failed
_upgrade_hooks() {
  local i j q hook fn rc out
  local -A ran=()
  for i in "${!PPM_UP_KIND[@]}"; do
    [[ "${PPM_UP_KIND[$i]}" == hook ]] || continue
    q="${PPM_UP_PKG[$i]}"
    [[ -z "${ran[$q]:-}" ]] || continue
    ran[$q]=1
    hook="$ANFS_SOURCES_HOME/${q%%/*}/packages/${q#*/}/install.sh"
    fn=upgrade
    _upgrade_hook_has "$hook" "upgrade_$(os)" | grep -q . && fn="upgrade_$(os)"
    rc=0
    PPM_CURRENT_PACKAGE="$q"
    anfs_run "$fn $q" -- _ppm_hooks "$hook" "$fn" </dev/null || rc=$?
    out=""
    if [[ -n "${PPM_UP_TO[$i]}" ]]; then out=$(_upgrade_check "$hook" "$q") || out=$'\x01'; fi
    for j in "${!PPM_UP_KIND[@]}"; do
      [[ "${PPM_UP_KIND[$j]}" == hook && "${PPM_UP_PKG[$j]}" == "$q" ]] || continue
      if [[ -z "${PPM_UP_TO[$j]}" ]]; then
        # no upgrade_check: the hook's exit says
        if (( rc == 0 )); then
          PPM_UP_STATUS[$j]=ran
          anfs_item "${PPM_UP_NAME[$j]}" ran "its upgrade hook"
        else
          PPM_UP_STATUS[$j]=failed
          anfs_item "${PPM_UP_NAME[$j]}" failed "its upgrade hook exited $rc"
        fi
      elif (( rc != 0 )) || [[ "$out" == $'\x01' ]] || awk -v t="${PPM_UP_NAME[$j]}" '$1 == t { f = 1 } END { exit !f }' <<< "$out"; then
        PPM_UP_STATUS[$j]=failed
        anfs_item "${PPM_UP_NAME[$j]}" failed "$(_upgrade_fact "$j"): $fn exited $rc"
      else
        PPM_UP_STATUS[$j]=upgraded
        anfs_item "${PPM_UP_NAME[$j]}" upgraded "$(_upgrade_fact "$j")"
        _upgrade_record "$q" hook "${PPM_UP_NAME[$j]}" "${PPM_UP_TO[$j]}"
      fi
    done
    anfs_run_report
  done
  PPM_CURRENT_PACKAGE=""
}

# --- Packages whose source is newer ---------------------------------------------------------------

# Install the outdated layers again, as ppm install would (its own lines into the run's log; -v
# shows them as install prints them). The run asks for nothing new: no claim is added to them
_upgrade_install() {
  ( PPM_CLAIM="" config=false force=false reinstall=false skip_deps=false dry_run=false if_missing=false
    cmd_install "$@" )
}

_upgrade_packages() {
  local i rc=0 now
  local -a idx=() specs=()
  for i in "${!PPM_UP_KIND[@]}"; do
    [[ "${PPM_UP_KIND[$i]}" == package ]] || continue
    idx+=("$i") specs+=("${PPM_UP_NAME[$i]}")
  done
  (( ${#idx[@]} )) || return 0
  if anfs_verbose; then
    _upgrade_install "${specs[@]}" || rc=$?
  else
    anfs_run "ppm install ${specs[*]}" -- _upgrade_install "${specs[@]}" </dev/null || rc=$?
  fi
  for i in "${idx[@]}"; do
    now=$(_installed_version "$PPM_INSTALLED_DIR/${PPM_UP_NAME[$i]}.yml")
    if [[ "$now" == "${PPM_UP_TO[$i]}" ]]; then
      PPM_UP_STATUS[$i]=updated
      anfs_item "${PPM_UP_NAME[$i]}" updated "$(_upgrade_fact "$i")"
    else
      PPM_UP_STATUS[$i]=failed
      anfs_item "${PPM_UP_NAME[$i]}" failed "$(_upgrade_fact "$i"): ppm install exited $rc"
    fi
  done
  anfs_run_report
}

# --- System packages (--system) -------------------------------------------------------------------

_upgrade_system_tool() {
  case "$(platform)" in
    debian) echo apt ;;
    fedora) echo dnf ;;
    *) echo none ;;
  esac
}

# How many of the host's system packages have a newer version, read-only (apt's index as it is:
# refreshing it needs sudo)
_upgrade_system_count() {
  case "$(platform)" in
    debian) apt list --upgradable 2>/dev/null </dev/null | grep -c '/' || true ;;
    fedora) { dnf -q check-update 2>/dev/null </dev/null || true; } | awk 'NF == 3 && $1 ~ /\./' | wc -l | tr -d ' ' ;;
    *) echo 0 ;;
  esac
}

_upgrade_plan_system() {
  local n
  case "$(platform)" in
    debian|fedora) ;;
    *) anfs_note "--system: $(platform) has no system packages ppm upgrades"; return 0 ;;
  esac
  n=$(_upgrade_system_count)
  (( ${n:-0} > 0 )) || return 0
  _upgrade_add system system "" "$n packages" ""
}

# The whole host's packages: sudo (once), the index refreshed, every package upgraded
_upgrade_system() {
  local i rc=0 left
  for i in "${!PPM_UP_KIND[@]}"; do
    [[ "${PPM_UP_KIND[$i]}" == system ]] || continue
    if ! _system_sudo "the system's packages" "Upgrading system packages needs sudo; ask an admin to upgrade them"; then
      PPM_UP_STATUS[$i]=failed
      anfs_item system failed "$(_upgrade_fact "$i"): no sudo"
      continue
    fi
    case "$(platform)" in
      debian)
        anfs_run "apt-get update" -- sudo -n env DEBIAN_FRONTEND=noninteractive apt-get update -qq </dev/null &&
          anfs_run "apt-get upgrade" -- sudo -n env DEBIAN_FRONTEND=noninteractive apt-get upgrade -y </dev/null || rc=$?
        ;;
      fedora) anfs_run "dnf upgrade" -- sudo -n dnf upgrade -y </dev/null || rc=$? ;;
    esac
    if (( rc != 0 )); then
      PPM_UP_STATUS[$i]=failed
      anfs_item system failed "$(_upgrade_fact "$i"): $(_upgrade_system_tool) exited $rc"
    else
      PPM_UP_STATUS[$i]=upgraded
      left=$(_upgrade_system_count)
      anfs_item system upgraded "$(_upgrade_fact "$i")${left:+$( (( left > 0 )) && echo "; $left held back")}"
    fi
  done
  anfs_run_report
}

# --- The record -----------------------------------------------------------------------------------

# In the tracker of each of <layers>: upgraded.<kind>.<name> = {version, at}
# Usage: _upgrade_record "<repo/pkg>..." <kind> <name> <version>
_upgrade_record() {
  local q t out at
  at=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  for q in $1; do
    t=$(_tracker_path "${q%%/*}" "${q#*/}")
    [[ -f "$t" ]] || continue
    out=$(K="$2" N="$3" V="$4" T="$at" yq '.upgraded[strenv(K)][strenv(N)] = {"version": strenv(V), "at": strenv(T)}' "$t") &&
      _tracker_write "$t" "$out"$'\n' || ppm_fail "could not record the upgrade of $3 in $q's tracker" || true
  done
}
