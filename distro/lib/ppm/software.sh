#!/usr/bin/env bash
# ppm software list: the software the installed packages bring in, one row each (units/ppm/02-software).
# The one place that says what is installed and what waits: `ppm software list` prints these rows,
# and `ppm upgrade` builds its plan from them (lib/ppm/upgrade.sh), so a list and an upgrade never
# disagree.
#
#   kind    what                                         installed, and what waits
#   brew    the formulas a layer declares (brew:)        brew list --versions; brew outdated
#   cask    the casks a layer declares (cask:)           brew list --versions --cask; brew outdated
#   mise    the tools in the mise tomls a layer linked   mise ls --json; mise outdated --json
#   hook    what a layer's upgrade hook brings           upgrade_check ("<thing> <from> <to>")
#   system  the distro packages a layer declares         dpkg-query / rpm; apt list --upgradable
#
# Every question is read-only and asked once per run: no brew update (HOMEBREW_NO_AUTO_UPDATE=1),
# no source pull, no sudo. upgrade_check may read the network (a GET of a latest release's file); the
# rest reads what is on the machine. While completion runs the list (anfs_list_completing) only
# what is installed is asked: what is installed is `unknown`.
#
# Statuses: current; outdated (a newer version waits, ppm upgrade brings it); missing (declared,
# not installed: ppm install's, not upgrade's); pinned (a newer formula waits and brew pin holds
# it); unknown (its manager could not be asked, a hook without upgrade_check, or one whose check
# failed: ppm upgrade runs that hook every time).

# The rows, one per thing, in the order printed: brew, cask, mise, hook, system, each by name.
# PPM_SW_ALIAS: a formula's or cask's name in brew's answers -> the name a package declared it by
PPM_SW_NAME=() PPM_SW_STATUS=() PPM_SW_KIND=() PPM_SW_VERSION=() PPM_SW_LATEST=()
PPM_SW_PKGS=() PPM_SW_BYPPM=() PPM_SW_WHY=()

cmd_software_list() {
  local greedy=${CLI_OPT[greedy]:-false}
  collect_repos
  _software_installed_layers
  _software_collect
  _software_rows | anfs_table
}

# Every installed layer whose source still has it (a gone one has no package.yml to read), into
# PPM_SW_LAYERS and PPM_SW_DIRS
_software_installed_layers() {
  PPM_SW_LAYERS=() PPM_SW_DIRS=()
  local t q dir
  for t in "$PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$t" ]] || continue
    q="${t#"$PPM_INSTALLED_DIR"/}" q="${q%.yml}"
    ppm_pkg_dir_reply "$q" 2>/dev/null || continue
    dir="$REPLY"
    [[ -f "$dir/package.yml" ]] || continue
    PPM_SW_LAYERS+=("$q") PPM_SW_DIRS+=("$dir")
  done
}

# The rows, for anfs_table: software status kind version latest packages[] by_ppm
_software_rows() {
  local i
  for i in "${!PPM_SW_NAME[@]}"; do
    anfs_row "${PPM_SW_NAME[$i]}" "${PPM_SW_STATUS[$i]}" "${PPM_SW_KIND[$i]}" "${PPM_SW_VERSION[$i]}" \
      "${PPM_SW_LATEST[$i]}" "${PPM_SW_PKGS[$i]}" "${PPM_SW_BYPPM[$i]}"
  done
}

# Add a row. Usage: _software_add <name> <status> <kind> <version> <latest> <layers> <by_ppm> [why]
_software_add() {
  PPM_SW_NAME+=("$1") PPM_SW_STATUS+=("$2") PPM_SW_KIND+=("$3") PPM_SW_VERSION+=("$4")
  PPM_SW_LATEST+=("$5") PPM_SW_PKGS+=("$6") PPM_SW_BYPPM+=("$7") PPM_SW_WHY+=("${8:-}")
}

# The rows of what PPM_SW_LAYERS (with PPM_SW_DIRS) bring in. Reads `greedy` (brew's --greedy)
_software_collect() {
  PPM_SW_NAME=() PPM_SW_STATUS=() PPM_SW_KIND=() PPM_SW_VERSION=() PPM_SW_LATEST=()
  PPM_SW_PKGS=() PPM_SW_BYPPM=() PPM_SW_WHY=()
  declare -gA PPM_SW_ALIAS=()
  (( ${#PPM_SW_LAYERS[@]} )) || return 0
  # "<kind>:<name>" -> the layers that declare it, space-separated, in layer order
  local -A by=() byppm=()
  local i meta kind name f
  local -a metas=() trackers=()
  local -A layer_of=()
  for i in "${!PPM_SW_LAYERS[@]}"; do
    meta="${PPM_SW_DIRS[$i]}/package.yml"
    metas+=("$meta") layer_of[$meta]="${PPM_SW_LAYERS[$i]}"
    f="$PPM_INSTALLED_DIR/${PPM_SW_LAYERS[$i]}.yml"
    [[ ! -f "$f" ]] || { trackers+=("$f"); layer_of[$f]="${PPM_SW_LAYERS[$i]}"; }
  done
  # brew:, cask:, system: by platform, as meta_deps reads them, in one yq call (a tap's formula
  # by its own name)
  while IFS=$'\t' read -r meta kind name; do
    [[ -n "$name" && -n "${layer_of[$meta]:-}" ]] || continue
    # anfs's own formulas, where install leaves them out (a checkout's anfs: lib/ppm/anfs.sh)
    if [[ "$kind" == brew && "$name" == */*/* ]] && declare -F ppm_anfs_brew_own >/dev/null; then
      ppm_anfs_brew_own "$name"
      [[ -n "$REPLY" ]] || continue
    fi
    name="${name##*/}"
    [[ " ${by[$kind:$name]:-} " == *" ${layer_of[$meta]} "* ]] ||
      by[$kind:$name]+="${by[$kind:$name]:+ }${layer_of[$meta]}"
  done < <(P="$(platform)" _yq_metas '("brew","cask","system") as $k | select(.[$k] != null) | .[$k] as $v |
      (($v | select(tag == "!!seq") | .[]),
       ($v | select(tag == "!!map") | select(has(strenv(P))) | .[strenv(P)][]?),
       ($v | select(tag == "!!map") | select(has(strenv(P)) | not) | select(strenv(P) != "macos" and has("linux")) | .linux[]?))
      | filename + "\t" + $k + "\t" + (. | tostring)' "${metas[@]}")
  # what ppm installed (the trackers' installed_deps: what ppm remove uninstalls)
  while IFS=$'\t' read -r f kind name; do
    [[ -n "$name" ]] && byppm[$kind:${name##*/}]=true
  done < <(_yq_metas '.installed_deps // {} | to_entries | .[] | .key as $k | .value[]? | filename + "\t" + $k + "\t" + (. | tostring)' \
    ${trackers[@]+"${trackers[@]}"})

  # brew outdated, once for formulas and casks
  local brew_out="" brew_ok=false
  if [[ -n "$(_software_names brew; _software_names cask)" ]] && command -v brew >/dev/null 2>&1 &&
    ! anfs_list_completing; then
    if brew_out=$(_software_brew_outdated); then brew_ok=true
    else anfs_warn "brew outdated failed: whether formulas and casks are current is unknown"
    fi
  fi
  _software_brew brew
  _software_brew cask
  _software_mise
  _software_hooks
  _software_system
}

# The names of <kind> in by (the caller's), sorted
_software_names() {
  local k
  for k in "${!by[@]}"; do [[ "$k" != "$1:"* ]] || printf '%s\n' "${k#*:}"; done | LC_ALL=C sort
}

# --- brew and casks -------------------------------------------------------------------------------

# brew outdated as rows, "<kind>\t<name>\t<installed>\t<current>\t<pinned>": read-only (no
# auto-update). --greedy (greedy=true): casks that update themselves too. Returns 1 when brew fails.
_software_brew_outdated() {
  local json
  local -a args=(outdated --json=v2)
  ! ${greedy:-false} || args+=(--greedy)
  json=$(HOMEBREW_NO_AUTO_UPDATE=1 brew "${args[@]}" </dev/null 2>/dev/null) || return 1
  yq -p json -oy -r '((.formulae // [])[] | ["brew", .name, (.installed_versions[-1] // ""), .current_version, (.pinned // false)] | @tsv),
    ((.casks // [])[] | ["cask", .name, (.installed_versions[-1] // ""), .current_version, false] | @tsv)' <<< "${json:-{\}}"
}

# The rows of kind <brew|cask>, from what brew has (brew list --versions, no network) and the
# caller's brew_out (brew outdated, asked once for both kinds) when brew_ok
_software_brew() {
  local kind=$1 name have n k from to pinned flag=--formula
  local -a names=()
  local -A ver=() up=() pin=()
  mapfile -t names < <(_software_names "$kind")
  (( ${#names[@]} )) || return 0
  [[ "$kind" == brew ]] || flag=--cask
  if command -v brew >/dev/null 2>&1; then
    while read -r n have; do
      [[ -n "$n" ]] && ver[${n##*/}]="${have##* }"
    done < <(HOMEBREW_NO_AUTO_UPDATE=1 brew list --versions "$flag" </dev/null 2>/dev/null)
    # a name brew knows by another (an alias: openssl is openssl@3): asked by that name, and
    # brew outdated's answer for the formula it names is this name's
    for name in "${names[@]}"; do
      [[ -z "${ver[$name]:-}" ]] || continue
      read -r n have < <(HOMEBREW_NO_AUTO_UPDATE=1 brew list --versions "$flag" "$name" </dev/null 2>/dev/null) || continue
      [[ -n "$n" ]] || continue
      ver[$name]="${have##* }" PPM_SW_ALIAS[${n##*/}]="$name"
    done
  fi
  while IFS=$'\t' read -r k n from to pinned; do
    [[ "$k" == "$kind" && -n "$n" ]] || continue
    n="${n##*/}" n="${PPM_SW_ALIAS[$n]:-$n}"
    up[$n]="$to" pin[$n]="$pinned"
    [[ -n "${ver[$n]:-}" ]] || ver[$n]="$from"
  done <<< "$brew_out"
  for name in "${names[@]}"; do
    have="${ver[$name]:-}"
    if [[ -z "$have" ]]; then
      _software_add "$name" missing "$kind" "" "" "${by[$kind:$name]}" ""
    elif ! $brew_ok; then
      _software_add "$name" unknown "$kind" "$have" "" "${by[$kind:$name]}" "${byppm[$kind:$name]:-}"
    elif [[ -n "${up[$name]:-}" ]]; then
      [[ "${pin[$name]}" == true ]] && k=pinned || k=outdated
      _software_add "$name" "$k" "$kind" "$have" "${up[$name]}" "${by[$kind:$name]}" "${byppm[$kind:$name]:-}"
    else
      _software_add "$name" current "$kind" "$have" "$have" "${by[$kind:$name]}" "${byppm[$kind:$name]:-}"
    fi
  done
}

# --- mise -----------------------------------------------------------------------------------------

# mise outdated for <tool>..., as rows "<tool>\t<current>\t<latest>", from $HOME (a project's config
# in the current directory does not count). Returns 1 when mise fails.
_software_mise_outdated() {
  local json
  json=$(_ppm_in_home mise outdated --json "$@" </dev/null 2>/dev/null) || return 1
  yq -p json -oy -r 'to_entries[] | [.key, (.value.current // ""), (.value.latest // "")] | @tsv' <<< "${json:-{\}}"
}

# The mise tools in the tomls the layers linked (a toml whose link in $HOME is another's, or that
# another platform's entry left out, is not theirs), into by[mise:<tool>]; then their rows
_software_mise() {
  local i dir q f rel tool have from to json rows out=0
  local -a tools=()
  local -A ver=() up=()
  for i in "${!PPM_SW_DIRS[@]}"; do
    dir="${PPM_SW_DIRS[$i]}" q="${PPM_SW_LAYERS[$i]}"
    [[ -d "$dir/home/.config/mise" ]] || continue
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      rel="${f#"$dir/home/"}"
      [[ -e "$PPM_ROOT/$rel" && "$(readlink -f "$PPM_ROOT/$rel" 2>/dev/null)" == "$(readlink -f "$f" 2>/dev/null)" ]] || continue
      for tool in $(yq -p toml -oy -r '.tools // {} | keys | .[]' "$f" 2>/dev/null); do
        [[ " ${by[mise:$tool]:-} " == *" $q "* ]] || by[mise:$tool]+="${by[mise:$tool]:+ }$q"
      done
    done < <(find "$dir/home/.config/mise" -name '*.toml' 2>/dev/null | sort)
  done
  mapfile -t tools < <(_software_names mise)
  (( ${#tools[@]} )) || return 0
  if ! command -v mise >/dev/null 2>&1; then
    for tool in "${tools[@]}"; do _software_add "$tool" missing mise "" "" "${by[mise:$tool]}" ""; done
    return 0
  fi
  # what is installed: the active version of each, as mise resolves it from $HOME
  json=$(_ppm_in_home mise ls --json </dev/null 2>/dev/null) || json=""
  while IFS=$'\t' read -r tool have; do
    [[ -n "$tool" ]] && ver[$tool]="$have"
  done < <(yq -p json -oy -r 'to_entries[] | .key as $t | .value[]? | select(.active == true and .installed == true) | [$t, .version] | @tsv' <<< "${json:-{\}}" 2>/dev/null)
  out=1
  if ! anfs_list_completing; then
    if rows=$(_software_mise_outdated "${tools[@]}"); then
      out=0
      while IFS=$'\t' read -r tool from to; do
        [[ -n "$tool" ]] || continue
        up[$tool]="$to"
        [[ -n "${ver[$tool]:-}" || -z "$from" ]] || ver[$tool]="$from"
      done <<< "$rows"
    else
      anfs_warn "mise outdated failed: whether mise tools are current is unknown"
    fi
  fi
  for tool in "${tools[@]}"; do
    have="${ver[$tool]:-}"
    # a mise tool is installed by ppm's mise install, from the toml ppm linked
    if [[ -z "$have" ]]; then _software_add "$tool" missing mise "" "" "${by[mise:$tool]}" ""
    elif (( out != 0 )); then _software_add "$tool" unknown mise "$have" "" "${by[mise:$tool]}" true
    elif [[ -n "${up[$tool]:-}" ]]; then _software_add "$tool" outdated mise "$have" "${up[$tool]}" "${by[mise:$tool]}" true
    else _software_add "$tool" current mise "$have" "$have" "${by[mise:$tool]}" true
    fi
  done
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

# The layers with an upgrade hook: a row per thing their upgrade_check lists (outdated; current
# when it lists a thing at the version it has); a layer whose check lists nothing is one current
# row named for the layer; one without upgrade_check, or whose check failed, one unknown row
# (its hook runs on every ppm upgrade; PPM_SW_WHY says why)
_software_hooks() {
  local i hook q fns out rc thing from to n
  for i in "${!PPM_SW_DIRS[@]}"; do
    hook="${PPM_SW_DIRS[$i]}/install.sh" q="${PPM_SW_LAYERS[$i]}"
    [[ -f "$hook" ]] || continue
    fns=$(_upgrade_hook_has "$hook" "upgrade_$(os)" upgrade upgrade_check)
    grep -qx -e "upgrade_$(os)" -e upgrade <<< "$fns" || continue
    if ! grep -qx upgrade_check <<< "$fns"; then
      _software_add "$q" unknown hook "" "" "$q" true "it has no upgrade_check"
      continue
    fi
    if anfs_list_completing; then
      _software_add "$q" unknown hook "" "" "$q" true "not asked"
      continue
    fi
    rc=0
    out=$(_upgrade_check "$hook" "$q") || rc=$?
    if (( rc != 0 )); then
      _software_add "$q" unknown hook "" "" "$q" true "upgrade_check exited $rc"
      continue
    fi
    n=0
    while read -r thing from to; do
      [[ -n "$thing" && -n "$to" ]] || continue
      n=$((n + 1))
      if [[ "$from" == "$to" ]]; then _software_add "$thing" current hook "$from" "$to" "$q" true
      else _software_add "$thing" outdated hook "$from" "$to" "$q" true
      fi
    done <<< "$out"
    (( n )) || _software_add "$q" current hook "" "" "$q" true
  done
}

# --- System packages ------------------------------------------------------------------------------

# The system packages the layers declare, for display: what is installed (dpkg-query, rpm) and
# what the distro's index says waits (apt list --upgradable; dnf from its cache). ppm installs them
# and never removes them (no by_ppm); ppm upgrade --system upgrades the whole host
_software_system() {
  local name have n v rest
  local -a names=()
  local -A ver=() up=()
  mapfile -t names < <(_software_names system)
  (( ${#names[@]} )) || return 0
  case "$(platform)" in
    debian)
      while IFS=$'\t' read -r n v rest; do
        [[ "$rest" == ii* ]] && ver[$n]="$v"
      done < <(dpkg-query -W -f='${Package}\t${Version}\t${db:Status-Abbrev}\n' "${names[@]}" 2>/dev/null </dev/null)
      if ! anfs_list_completing; then
        while read -r n v rest; do
          [[ "$n" == */* ]] && up[${n%%/*}]="$v"
        done < <(apt list --upgradable 2>/dev/null </dev/null)
      fi
      ;;
    fedora)
      while IFS=$'\t' read -r n v; do
        [[ -n "$v" ]] && ver[$n]="$v"
      done < <(rpm -q --qf '%{NAME}\t%{VERSION}-%{RELEASE}\n' "${names[@]}" 2>/dev/null </dev/null | grep -v ' ')
      if ! anfs_list_completing; then
        while read -r n v rest; do
          [[ "$n" == *.* && -n "$rest" ]] && up[${n%.*}]="$v"
        done < <({ dnf -q -C check-update 2>/dev/null </dev/null || true; })
      fi
      ;;
  esac
  for name in "${names[@]}"; do
    have="${ver[$name]:-}"
    if [[ -z "$have" ]]; then _software_add "$name" missing system "" "" "${by[system:$name]}" ""
    elif anfs_list_completing; then _software_add "$name" unknown system "$have" "" "${by[system:$name]}" ""
    elif [[ -n "${up[$name]:-}" ]]; then _software_add "$name" outdated system "$have" "${up[$name]}" "${by[system:$name]}" ""
    else _software_add "$name" current system "$have" "$have" "${by[system:$name]}" ""
    fi
  done
}
