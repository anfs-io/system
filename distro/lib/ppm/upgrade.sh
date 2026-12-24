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
# What waits is what the lists say (units/ppm/02-software): the packages are ppm list's
# (_list_status: outdated), the software is ppm software list's (lib/ppm/software.sh:
# _software_collect, outdated; pinned formulas said, not upgraded; a hook without upgrade_check
# runs every time). -n prints those two lists, as the lists print them (--json: one object,
# {"packages": [...], "software": [...]}), and changes nothing: no source pull, no brew update.
# A run is 06's A: a line, one line per thing, a summary, next:; brew's, mise's and the hooks'
# output into the run's log (-v shows it). Exit 1 when anything waiting was not upgraded. Each
# thing upgraded is recorded in the tracker of the packages that brought it:
# upgraded.<kind>.<name>: {version, at}.
#
# First (not -n), what an old host left (ppm_tidy): each installed package no source has any more
# is cleared, and each skill directory from before psm is linked or named. install.sh's rerun does
# the same (`ppm __tidy`).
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
    # after a brew upgrade by hand: core's source to the installed anfs's release tag (lib/ppm/anfs.sh)
    ! declare -F ppm_anfs_core_follow >/dev/null || ppm_anfs_core_follow
  fi
  collect_repos
  # what an old host left (gone packages, pre-psm skill dirs) first, as the sources now say
  $dry || ppm_tidy
  _upgrade_layers "$@"
  local n=${#PPM_UP_LAYERS[@]} word=packages
  (( n != 1 )) || word=package
  if (( n == 0 )); then
    if $dry && { anfs_json_on || [[ "${ANFS_TABLE:-}" == json ]]; }; then
      printf '{"packages":[],"software":[]}\n'
      return 0
    fi
    anfs_info "Nothing to upgrade: no packages installed"
    return 0
  fi

  _upgrade_plan
  local rows=${#PPM_UP_KIND[@]} i
  anfs_item_width ${PPM_UP_NAME[@]+"${PPM_UP_NAME[@]}"} ${PPM_UP_PINNED_NAMES[@]+"${PPM_UP_PINNED_NAMES[@]}"}
  if $dry && { (( rows + ${#PPM_UP_PINNED[@]} > 0 )) || anfs_json_on || [[ "${ANFS_TABLE:-}" == json ]]; }; then
    _upgrade_dry "$n" "$word" "$rows" "$@"
    return 0
  fi
  if (( rows == 0 )); then
    _upgrade_pinned
    anfs_info "Nothing to upgrade: $n $word checked, all current"
    flush_user_messages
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

# A row's fact: "5.6.1 → 5.7.0 (brew, anfs/podman)"; a package's is its versions only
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
      ppm_pkg_dir_reply "$q" 2>/dev/null || continue
      dir="$REPLY"
      # gone (no source has it): nothing to upgrade from; ppm remove takes it away
      [[ -f "$dir/package.yml" ]] || continue
      PPM_UP_LAYERS+=("$q") PPM_UP_DIRS+=("$dir")
    done
    return 0
  fi
  for spec in "$@"; do
    [[ "$spec" =~ ^([A-Za-z0-9._-]+/)?[A-Za-z0-9._-]+$ ]] ||
      cli_usage_err "upgrade takes installed packages (pcm, anfs/pcm), not '$spec'"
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

# What waits, read-only: the rows (PPM_UP_*), the pinned formulas (PPM_UP_PINNED). From the lists'
# own answers: a package ppm list says is outdated, software ppm software list says is outdated
# (or pinned), and a hook whose state is unknown (it runs every time). PPM_SW_* stay, for -n
_upgrade_plan() {
  PPM_UP_KIND=() PPM_UP_NAME=() PPM_UP_FROM=() PPM_UP_TO=() PPM_UP_PKG=()
  PPM_UP_PINNED=() PPM_UP_PINNED_NAMES=()
  local i
  for i in "${!PPM_UP_LAYERS[@]}"; do
    _list_status "${PPM_UP_LAYERS[$i]}"
    [[ "$PPM_LS_STATUS" != outdated ]] ||
      _upgrade_add package "${PPM_UP_LAYERS[$i]}" "$PPM_LS_HAVE" "$PPM_LS_SRC" "${PPM_UP_LAYERS[$i]}"
  done
  PPM_SW_LAYERS=("${PPM_UP_LAYERS[@]}") PPM_SW_DIRS=("${PPM_UP_DIRS[@]}")
  _software_collect
  for i in "${!PPM_SW_NAME[@]}"; do
    case "${PPM_SW_KIND[$i]}:${PPM_SW_STATUS[$i]}" in
      brew:outdated|cask:outdated|mise:outdated|hook:outdated)
        _upgrade_add "${PPM_SW_KIND[$i]}" "${PPM_SW_NAME[$i]}" "${PPM_SW_VERSION[$i]}" "${PPM_SW_LATEST[$i]}" "${PPM_SW_PKGS[$i]}" ;;
      brew:pinned)
        PPM_UP_PINNED+=("${PPM_SW_NAME[$i]}"$'\t'"${PPM_SW_VERSION[$i]}"$'\t'"${PPM_SW_LATEST[$i]}"$'\t'"${PPM_SW_PKGS[$i]}")
        PPM_UP_PINNED_NAMES+=("${PPM_SW_NAME[$i]}") ;;
      hook:unknown)
        _upgrade_add hook "${PPM_SW_NAME[$i]}" "its upgrade hook runs (${PPM_SW_WHY[$i]})" "" "${PPM_SW_PKGS[$i]}" ;;
    esac
  done
  ! ${system:-false} || _upgrade_plan_system
}

# -n: the plan as the two lists print it, ppm list's rows for the packages and ppm software list's
# for the software (their declarations: cli_cmd --table), only what waits; --json one object.
# A hook that runs every time and --system's whole host are notes (they are not a list's rows).
# Usage: _upgrade_dry <layers checked> <word> <waiting> [names...]
_upgrade_dry() {
  local n=$1 word=$2 rows=$3 i pk="" sw="" form="${ANFS_TABLE:-}"
  shift 3
  local -A PPM_LIST_ABOUT=() PPM_LIST_BY=() PPM_LIST_META=() PPM_LIST_TITLE=()
  for i in "${!PPM_UP_KIND[@]}"; do
    [[ "${PPM_UP_KIND[$i]}" == package ]] || continue
    [[ -n "$pk" ]] || { _list_about; _list_by; }
    pk+=$(_list_row "${PPM_UP_NAME[$i]}")$'\n'
  done
  for i in "${!PPM_SW_NAME[@]}"; do
    case "${PPM_SW_STATUS[$i]}" in outdated|pinned) ;; *) continue ;; esac
    [[ "${PPM_SW_KIND[$i]}" != system ]] || continue
    sw+=$(anfs_row "${PPM_SW_NAME[$i]}" "${PPM_SW_STATUS[$i]}" "${PPM_SW_KIND[$i]}" "${PPM_SW_VERSION[$i]}" \
      "${PPM_SW_LATEST[$i]}" "${PPM_SW_PKGS[$i]}" "${PPM_SW_BYPPM[$i]}")$'\n'
  done
  [[ -n "$form" ]] || { anfs_json_on && form=json; } || { [[ -t 1 ]] && form=aligned; } || form=tsv
  if [[ "$form" == json ]]; then
    printf '{"packages":%s,"software":%s}\n' \
      "$(printf '%s' "$pk" | ANFS_TABLE=json _upgrade_table list)" \
      "$(printf '%s' "$sw" | ANFS_TABLE=json _upgrade_table "software list")"
    return 0
  fi
  if (( rows == 0 )); then anfs_info "Nothing to upgrade: $n $word checked"
  else anfs_info "$n $word checked: $rows $(_upgrade_word "$rows") waiting (-n: nothing is changed)"
  fi
  if [[ -n "$pk" ]]; then
    [[ "$form" != aligned ]] || anfs_info ""
    printf '%s' "$pk" | ANFS_TABLE=$form _upgrade_table list
  fi
  if [[ -n "$sw" ]]; then
    [[ "$form" != aligned && -z "$pk" ]] || anfs_info ""
    printf '%s' "$sw" | ANFS_TABLE=$form _upgrade_table "software list"
  fi
  for i in "${!PPM_UP_KIND[@]}"; do
    [[ "${PPM_UP_KIND[$i]}" == hook && -z "${PPM_UP_TO[$i]}" ]] || continue
    anfs_note "${PPM_UP_NAME[$i]}: ${PPM_UP_FROM[$i]}"
  done
  for i in "${!PPM_UP_KIND[@]}"; do
    [[ "${PPM_UP_KIND[$i]}" == system ]] || continue
    anfs_note "--system: ${PPM_UP_TO[$i]} of the whole host wait ($(_upgrade_system_tool))"
  done
  flush_user_messages
  (( rows )) || return 0
  [[ "$form" != aligned ]] || anfs_info ""
  anfs_next "ppm upgrade${*:+ $*}"
}

# The rows on stdin as the list <command> declares them (cli_cmd --table)
_upgrade_table() {
  anfs_table "${CLI_TABLE_HEADS[$1]}" "${CLI_TABLE_KEYS[$1]}"
}

# Upgrade the <kind> (brew|cask) rows in one batch (Homebrew's owner only), then ask brew again
# which are still outdated: those failed, but a cask brew upgraded with exit 0 (an app that updates
# itself, or a version brew writes another way, stays listed): upgraded, brew's version said
_upgrade_brew() {
  local kind=$1 i rc=0 owner still n have
  local -A was=()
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
  if still=$(_software_brew_outdated); then
    still=$(awk -F'\t' -v k="$kind" '$1 == k { n = $2; sub(/.*\//, "", n); print n "\t" $3 }' <<< "$still" |
      while IFS=$'\t' read -r n have; do printf '%s\t%s\n' "${PPM_SW_ALIAS[$n]:-$n}" "$have"; done)
    while IFS=$'\t' read -r n have; do [[ -z "$n" ]] || was[$n]=$have; done <<< "$still"
    still=$(cut -f1 <<< "$still")
  elif (( rc != 0 )); then
    still="${names[*]}"
    still="${still// /$'\n'}"
  else
    still=""
  fi
  for i in "${idx[@]}"; do
    if grep -qxF -- "${PPM_UP_NAME[$i]}" <<< "$still" && ! [[ "$kind" == cask && $rc == 0 ]]; then
      PPM_UP_STATUS[$i]=failed
      anfs_item "${PPM_UP_NAME[$i]}" failed "$(_upgrade_fact "$i"): brew upgrade exited $rc"
    else
      PPM_UP_STATUS[$i]=upgraded
      if grep -qxF -- "${PPM_UP_NAME[$i]}" <<< "$still"; then
        anfs_item "${PPM_UP_NAME[$i]}" upgraded "$(_upgrade_fact "$i"): brew upgrade exited 0; brew still says ${was[${PPM_UP_NAME[$i]}]:-another version} is installed"
      else
        anfs_item "${PPM_UP_NAME[$i]}" upgraded "$(_upgrade_fact "$i")"
      fi
      _upgrade_record "${PPM_UP_PKG[$i]}" "$kind" "${PPM_UP_NAME[$i]}" "${PPM_UP_TO[$i]}"
    fi
  done
  anfs_run_report
}

# --- mise -----------------------------------------------------------------------------------------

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
  if still=$(_software_mise_outdated "${names[@]}"); then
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
    ppm_pkg_dir_reply "$q" 2>/dev/null || continue
    hook="$REPLY/install.sh"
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
# shows them as install prints them). The run asks for nothing new: no claim is added to them.
# Its hooks' notes stay queued for the upgrade's own flush, after its summary: flushed inside,
# they went into the run's log with the rest (bp1: linger turned on, nothing said, anfs-bfq9)
_upgrade_install() {
  ( PPM_CLAIM="" config=false force=false reinstall=false skip_deps=false dry_run=false if_missing=false
    flush_user_messages() { :; }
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

# How many of this machine's system packages have a newer version, read-only (apt's index as it is:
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
        anfs_run "apt-get update" -- sudo -n env DEBIAN_FRONTEND=noninteractive apt-get "${PPM_APT_OPTS[@]}" update -qq </dev/null &&
          anfs_run "apt-get upgrade" -- sudo -n env DEBIAN_FRONTEND=noninteractive apt-get "${PPM_APT_OPTS[@]}" upgrade -y </dev/null || rc=$?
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

# --- What an old host left (anfs-k1hm) ------------------------------------------------------------
#
# An upgrade clears it by itself, asking nothing, a line each:
#   renamed an installed package its source renamed (a stub's meta.renamed: anfs/anfs is
#           anfs/core): folded into the new name, its record and links (lib/ppm/rename.sh),
#           before gone looks; a formula a tap renamed (its formula_renames.json), in what the
#           trackers say ppm installed
#   gone    an installed package no source has any more (a package renamed): its
#           links that still point into where it was and its tracker go (_remove_gone_links, as
#           ppm remove does it); no hook runs, its software and backups stay, a path another
#           package claims stays, anything else at one of its paths is left and named
#   skills  a plain directory from before psm in a skills folder, named as a source's skill (psm
#           __adopt): a copy of the skill (as its source has or had it), moved into psm's backup
#           and linked (psm install); else left and named, every run, until the person moves it
# Only a package whose source is here: a source not cloned or not listed is not its package gone.

ppm_tidy() {
  ! declare -F ppm_tidy_renamed >/dev/null || ppm_tidy_renamed
  _tidy_stacks
  _tidy_formulas
  _tidy_gone
  _tidy_skills
}

# A stack core renamed, installed by its old name (anfs-mku3m: anfs/agents is anfs/bus): stm's
# tidy (lib/anfs/stacks.sh, stack_tidy_renamed) moves its record and the claims on what it
# installed, these trackers' among them, under this run's lock. The stm beside this ppm
ppm_tidy_stacks_bin() { REPLY="$ANFS_DISTRO_BIN/stm"; }
_tidy_stacks() {
  [[ -d "${ANFS_STATE_HOME:-}/stacks" ]] || return 0
  ppm_tidy_stacks_bin
  [[ -x "$REPLY" ]] || return 0
  "$REPLY" __tidy </dev/null || true
}

# install.sh's rerun (plumbing: not in the help)
cmd___tidy() {
  collect_repos
  ppm_tidy
  flush_user_messages
}

# The formulas the trackers say ppm installed (installed_deps.brew) that their tap renamed since
# (the tap's formula_renames.json: anfs-io/tap's anfs is anfs-agents, anfs-mku3m), named as the
# tap names them now, so a remove uninstalls the keg by its name. Homebrew moves the keg itself
# (brew update, brew upgrade: its migrator). Only a tap-qualified name (<user>/<tap>/<name>) of a
# tap tapped here; a rename's rename is followed.
_tidy_formulas() {
  command -v brew >/dev/null 2>&1 || return 0
  local -a trackers=()
  local t names name tap root f old new i n
  local -A map=()
  for t in "$PPM_INSTALLED_DIR"/*/*.yml; do [[ -f "$t" ]] && trackers+=("$t"); done
  (( ${#trackers[@]} )) || return 0
  names=$(yq -N -r '.installed_deps.brew[]? // ""' "${trackers[@]}" 2>/dev/null | grep -E '^[^/ ]+/[^/ ]+/[^/ ]+$' | sort -u) || names=""
  [[ -n "$names" ]] || return 0
  root=$(brew --repository 2>/dev/null) || root=""
  [[ -n "$root" ]] || return 0
  while IFS= read -r name; do
    tap="${name%/*}"
    f="$root/Library/Taps/${tap%%/*}/homebrew-${tap#*/}/formula_renames.json"
    [[ -f "$f" ]] || continue
    old="${name##*/}" new="$old"
    for (( i = 0; i < 5; i++ )); do
      n=$(K="$new" yq -p json -r '.[strenv(K)] // ""' "$f" 2>/dev/null) || n=""
      [[ -n "$n" && "$n" != "$new" ]] || break
      new="$n"
    done
    [[ "$new" == "$old" ]] || map[$name]="$tap/$new"
  done <<< "$names"
  (( ${#map[@]} )) || return 0
  for name in "${!map[@]}"; do
    n=0
    for t in "${trackers[@]}"; do
      O="$name" yq -e '.installed_deps.brew[]? | select(. == strenv(O))' "$t" >/dev/null 2>&1 || continue
      f=$(O="$name" N="${map[$name]}" yq '.installed_deps.brew |= (map(select(. == strenv(O)) = strenv(N)) | unique)' "$t") &&
        _tracker_write "$t" "$f"$'\n' && n=$((n + 1)) || ppm_fail "could not rename $name in $t" || true
    done
    (( n == 0 )) || anfs_item "$name" renamed "-> ${map[$name]} (its tap renamed it), in $n $( ((n == 1)) && echo tracker || echo trackers)"
  done
}

_tidy_gone() {
  local t q repo pkg fact rel
  for t in "$PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$t" ]] || continue
    q="${t#"$PPM_INSTALLED_DIR"/}" q="${q%.yml}" repo="${q%%/*}" pkg="${q#*/}"
    ppm_pkg_gone "$q" || continue
    PPM_CURRENT_PACKAGE="$q"
    _remove_gone_links "$repo" "$pkg"
    _ppm_prune_layer_dirs "$repo" "$pkg"
    _ppm_event_log_removed "$repo" "$pkg" meta_mark_removed "$repo" "$pkg"
    ! declare -F anfs_callback_unregister >/dev/null || anfs_callback_unregister ppm "$q"
    ! declare -F _ppm_by_drop_dep >/dev/null || _ppm_by_drop_dep "$q"
    fact="no source has it: $PPM_GONE_REMOVED $( (( PPM_GONE_REMOVED == 1 )) && echo link || echo links) and its tracker removed"
    if (( ${#PPM_GONE_LEFT[@]} )); then
      fact+="; left (not its links):"
      for rel in "${PPM_GONE_LEFT[@]}"; do fact+=" ~/$rel"; done
    fi
    anfs_item "$q" cleared "$fact"
  done
  PPM_CURRENT_PACKAGE=""
}

# psm's lines (psm __adopt: "<thing>\t<verb>\t<fact>"), when psm is installed here (its link in
# ~/.local/bin or the package root's bin: never another psm on PATH)
_tidy_skills() {
  local out thing verb fact psm="$HOME/.local/bin/psm"
  # (the package root's, when psm is installed there: paths.sh's anfs_tool_bin)
  if declare -F anfs_tool_bin >/dev/null; then anfs_tool_bin psm; psm="$REPLY"; fi
  [[ -x "$psm" ]] || return 0
  out=$("$psm" __adopt </dev/null) || ppm_fail "psm __adopt failed: run psm apply" || true
  while IFS=$'\t' read -r thing verb fact; do
    [[ -z "$thing" ]] || anfs_item "$thing" "$verb" "$fact"
  done <<< "$out"
}
