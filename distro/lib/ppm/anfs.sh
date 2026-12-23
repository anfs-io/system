#!/usr/bin/env bash
# The anfs ppm is part of: how it is installed, and its upgrade when a package needs a newer one
# (meta.anfs.min, installer.sh's _install_check_anfs_min; anfs-flywa).
#
# ppm install refuses a package whose min is above this anfs. When the version wanted is
# available from where this anfs came from, it offers the upgrade (-y: no question; no terminal:
# 77 with the question), does it, and runs the new ppm with the same arguments, once:
#   brew      the anfs on PATH is a Homebrew keg (<brew --prefix>/Cellar/...): anfs-core's, the
#             formula of the libraries, ppm and stm (anfs-k61py). Its version in the tap (brew info;
#             too old: brew update, asked, then again), then `brew upgrade anfs-io/tap/anfs-core`
#             with the formulas above it that are installed (anfs-io/tap/anfs-agents,
#             anfs-io/tap/anfs-fleet: the doors; by their names before anfs-mku3m too, which
#             brew update migrates), and the source core is moved to the new tag when it follows one (`anfs
#             source set <source> ref v<new>`, `anfs source update`); the new ppm is <brew
#             --prefix>/opt/anfs-core/bin/ppm
#   checkout  the anfs is a source's checkout (core's distro/ in a clone anfs lists, as
#             anfs/kernel): its upstream's releases/anfs/release.yml after a fetch, then
#             `anfs source update <source>` and `ppm install anfs/core` (only it: next: ppm
#             upgrade); the new ppm is the same path
# Anything else (a job's worktree, a tree run in place) is refused as before, saying why.

# The formula this ppm is (its version is the anfs version), and the ones above it, which one
# release cuts at the same version (core's releases/anfs/release.yml, formula:): upgraded with it
# when installed (<brew --prefix>/opt/<name>)
PPM_ANFS_FORMULA=anfs-io/tap/anfs-core
PPM_ANFS_KEG=anfs-core
PPM_ANFS_ABOVE=(anfs-io/tap/anfs-agents anfs-io/tap/anfs-fleet)
# Their names before anfs-mku3m (the tap's formula_renames.json), in PPM_ANFS_ABOVE's order: a keg
# brew has not migrated yet is still at <prefix>/opt/<old name>
PPM_ANFS_ABOVE_OLD=(anfs fleet)

# The brew: names of <formula...> to install here, one per line into REPLY; PPM_ANFS_LEFT the ones
# left out. anfs's own formulas (anfs-core and the doors on it: PPM_ANFS_FORMULA, PPM_ANFS_ABOVE),
# which a package names to bring a door (anfs/fleet the anfs-fleet formula, anfs/agents the
# anfs-agents one), are Homebrew's to install only where this anfs is Homebrew's: a machine that runs anfs from
# a checkout (a developer's, `anfs setup --dev`) has every layer's setup file in it already, the
# formula would put a second anfs on PATH beside it, and its tap is not tapped there (anfs-k61py,
# the fleet door). Every other name is kept.
ppm_anfs_brew_own() {
  local name keep="" left="" how=""
  for name in "$@"; do
    case " $PPM_ANFS_FORMULA ${PPM_ANFS_ABOVE[*]} ${PPM_ANFS_ABOVE_OLD[*]/#/anfs-io/tap/} " in
      *" $name "*)
        if [[ -z "$how" ]]; then ppm_anfs_how; how="${PPM_ANFS_HOW:-unknown}"; fi
        if [[ "$how" != brew ]]; then left+="${left:+ }$name"; continue; fi ;;
    esac
    keep+="${keep:+$'\n'}$name"
  done
  REPLY="$keep" PPM_ANFS_LEFT="$left"
}

# How this anfs is installed, into PPM_ANFS_HOW (brew, checkout, or empty: not known), with
# PPM_ANFS_BREW (brew's prefix) or PPM_ANFS_ROOT and PPM_ANFS_SOURCE (the checkout and its source id)
ppm_anfs_how() {
  local prefix="${ANFS_DISTRO_BIN%/bin}" real bp i dir
  PPM_ANFS_HOW="" PPM_ANFS_BREW="" PPM_ANFS_ROOT="" PPM_ANFS_SOURCE=""
  real=$(cd -P "$prefix" 2>/dev/null && pwd -P) || return 0
  if [[ -f "$prefix/lib/anfs/VERSION" ]] && command -v brew >/dev/null 2>&1; then
    bp=$(brew --prefix 2>/dev/null) || bp=""
    if [[ -n "$bp" ]] && bp=$(cd -P "$bp" 2>/dev/null && pwd -P) && [[ "$real" == "$bp"/Cellar/* ]]; then
      PPM_ANFS_HOW=brew PPM_ANFS_BREW="$bp"
      return 0
    fi
  fi
  [[ -f "$prefix/../releases/anfs/release.yml" ]] || return 0
  real="${real%/*}"
  git -C "$real" rev-parse --git-dir >/dev/null 2>&1 || return 0
  # the source whose clone this is (a link to it counts: `anfs setup --sources`)
  declare -F gitsrc_collect >/dev/null || return 0
  gitsrc_collect >/dev/null 2>&1 || return 0
  for i in "${!GITSRC_NAMES[@]}"; do
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    dir=$(cd -P "$REPLY" 2>/dev/null && pwd -P) || continue
    [[ "$dir" == "$real" ]] || continue
    PPM_ANFS_HOW=checkout PPM_ANFS_ROOT="$real" PPM_ANFS_SOURCE="${GITSRC_NAMES[$i]}"
    return 0
  done
}

# The formulas brew upgrades, space-separated, into REPLY: anfs-core's, then each one above it
# that is installed (its opt/ link in PPM_ANFS_BREW, by its name or the one before: brew upgrade
# takes the new name and migrates the keg)
_ppm_anfs_formulas() {
  local i f out="$PPM_ANFS_FORMULA"
  for i in "${!PPM_ANFS_ABOVE[@]}"; do
    f="${PPM_ANFS_ABOVE[$i]}"
    [[ -e "$PPM_ANFS_BREW/opt/${f##*/}" || -e "$PPM_ANFS_BREW/opt/${PPM_ANFS_ABOVE_OLD[$i]:-/}" ]] || continue
    out+=" $f"
  done
  REPLY="$out"
}

# The upgrade's command line for the person, into REPLY (empty: none known). Call ppm_anfs_how first
ppm_anfs_upgrade_cmd() {
  case "$PPM_ANFS_HOW" in
    brew) _ppm_anfs_formulas; REPLY="brew upgrade $REPLY" ;;
    checkout) REPLY="anfs source update $PPM_ANFS_SOURCE && ppm install anfs/core" ;;
    *) REPLY="" ;;
  esac
}

# The anfs version the upgrade would bring, into REPLY; 1 when it cannot say, why in PPM_ANFS_WHY.
# brew: the tap's formula as brew knows it now; checkout: the upstream's release.yml after a fetch
# (none when the source follows a ref: `anfs source update` brings it to that, not the branch)
ppm_anfs_available() {
  local out up line
  REPLY="" PPM_ANFS_WHY=""
  case "$PPM_ANFS_HOW" in
    brew)
      out=$(brew info --json=v2 "$PPM_ANFS_FORMULA" 2>/dev/null) &&
        REPLY=$(jq -r '.formulae[0].versions.stable // empty' <<< "$out" 2>/dev/null) || REPLY=""
      [[ -n "$REPLY" ]] || { PPM_ANFS_WHY="brew info $PPM_ANFS_FORMULA gave no version"; return 1; }
      ;;
    checkout)
      gitsrc_ref "$PPM_ANFS_SOURCE"
      [[ -z "$REPLY" ]] || {
        PPM_ANFS_WHY="$PPM_ANFS_SOURCE follows ref $REPLY (anfs source set $PPM_ANFS_SOURCE ref to move it)"
        REPLY=""
        return 1
      }
      anfs_repo_fetch "$PPM_ANFS_ROOT" || { PPM_ANFS_WHY="$PPM_ANFS_SOURCE: $REPLY"; REPLY=""; return 1; }
      up=$(git -C "$PPM_ANFS_ROOT" rev-parse -q --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null) || up=""
      [[ -n "$up" ]] || up=origin/main
      out=$(git -C "$PPM_ANFS_ROOT" show "$up:releases/anfs/release.yml" 2>/dev/null) ||
        { PPM_ANFS_WHY="$PPM_ANFS_SOURCE has no $up"; return 1; }
      while IFS= read -r line; do
        case "$line" in version:*) line="${line#version:}"; REPLY="${line//[ \"\']/}"; break ;; esac
      done <<< "$out"
      [[ -n "$REPLY" ]] || { PPM_ANFS_WHY="$PPM_ANFS_SOURCE's $up names no anfs version"; return 1; }
      ;;
    *) PPM_ANFS_WHY="how this anfs is installed is not known (${ANFS_DISTRO_BIN%/bin})"; return 1 ;;
  esac
}

# Whether an anfs upgrade may go ahead now. The seam for policy (anfs-m1y4f, not built): the
# kernel's, machine's, organisation's or space's policy may hold it for the person (an agent's
# run, a pinned machine), saying why in PPM_ANFS_WHY and returning 1. Today every upgrade is allowed.
# Usage: ppm_anfs_upgrade_allowed <how> <have> <want>
ppm_anfs_upgrade_allowed() {
  PPM_ANFS_WHY=""
  # anfs-m1y4f: policy plugs in here
  return 0
}

# A package needs a newer anfs than this one: offer the upgrade, do it, and run the new ppm with
# the same arguments (PPM_ARGV, bin/ppm's); else stop, as before, saying why and what to run.
# PPM_ANFS_UPGRADED (bin/ppm reads it into _PPM_ANFS_UPGRADED) marks the run an upgrade made:
# it never upgrades again.
# Usage: ppm_anfs_min_unmet <have> <min> <the lines naming each package>
ppm_anfs_min_unmet() {
  local have="$1" min="$2" lines="$3" cmd avail what
  ppm_anfs_how
  ppm_anfs_upgrade_cmd; cmd="$REPLY"
  what="this anfs is $have:$lines"
  [[ -z "${_PPM_ANFS_UPGRADED:-}" ]] || _ppm_anfs_stop "an upgrade to $_PPM_ANFS_UPGRADED ran, and this is still $have"
  ${dry_run:-false} && _ppm_anfs_stop
  ppm_anfs_available || _ppm_anfs_stop "no upgrade: $PPM_ANFS_WHY"
  avail="$REPLY"
  _ppm_version_cmp "$avail" "$min"
  # the tap's formula as brew last saw it: a brew update may bring a newer one (asked; -y runs it)
  if [[ "$REPLY" == -1 && "$PPM_ANFS_HOW" == brew ]]; then
    _ppm_anfs_brew_owner || _ppm_anfs_stop "no upgrade: the tap's formula is $avail, and Homebrew is $PPM_ANFS_WHY"
    anfs_confirm "$what"$'\n'"  the tap's formula is $avail; a brew update may bring a newer one" "Run brew update and look again?"
    anfs_run "brew update" -- brew update </dev/null || _ppm_anfs_stop "no upgrade: brew update failed (anfs log has its output)"
    ppm_anfs_available || _ppm_anfs_stop "no upgrade: $PPM_ANFS_WHY"
    avail="$REPLY"
    _ppm_version_cmp "$avail" "$min"
    [[ "$REPLY" != -1 ]] || _ppm_anfs_stop "no upgrade: the newest anfs there is $avail (the tap's formula, after brew update)"
  fi
  [[ "$REPLY" != -1 ]] || _ppm_anfs_stop "no upgrade: the newest anfs there is $avail ($PPM_ANFS_SOURCE's upstream)"
  ppm_anfs_upgrade_allowed "$PPM_ANFS_HOW" "$have" "$avail" || _ppm_anfs_stop "the upgrade is held: $PPM_ANFS_WHY"
  anfs_confirm "$what"$'\n'"  the upgrade to anfs $avail is: $cmd" "Upgrade anfs to $avail, then go on?"
  anfs_info "Upgrading anfs $have → $avail ($cmd)"
  case "$PPM_ANFS_HOW" in
    brew) _ppm_anfs_upgrade_brew "$min" ;;
    checkout) _ppm_anfs_upgrade_checkout "$min" ;;
  esac
  _ppm_anfs_reexec "$avail"
}

# Stop as before: <what> (ppm_anfs_min_unmet's), and why there is no upgrade, with <cmd> as next:
# when there is one. Usage: _ppm_anfs_stop [why]   (reads what and cmd, ppm_anfs_min_unmet's)
_ppm_anfs_stop() {
  local msg="$what${1:+$'\n'"  $1"}"
  [[ -z "$cmd" ]] || anfs_die_next "$cmd" "$msg"
  anfs_die "$msg"
}

# True when this user owns the Homebrew at PPM_ANFS_BREW (or its owner is not known); else 1,
# "owned by <owner>" in PPM_ANFS_WHY
_ppm_anfs_brew_owner() {
  local owner
  owner=$(brew_owner "$PPM_ANFS_BREW" 2>/dev/null) || owner=""
  PPM_ANFS_WHY="owned by $owner"
  [[ -z "$owner" || "$owner" == "$(id -un)" ]]
}

# brew upgrade the formula (its owner only), then the source core is (ANFS_CORE_DIR, anfs/kernel)
# moved to the new release's tag when it follows one (anfs setup's ref: v<version>), so the
# packages are the installed anfs's; REPLY the new ppm
_ppm_anfs_upgrade_brew() {
  local v src fs keg="$PPM_ANFS_BREW/opt/$PPM_ANFS_KEG"
  local -a formulas
  _ppm_anfs_formulas; fs="$REPLY"
  read -r -a formulas <<< "$fs"
  _ppm_anfs_brew_owner || anfs_die "Homebrew is $PPM_ANFS_WHY; ask them to run: brew upgrade $fs"
  # the tap trusted (platform.sh): a formula installed by name is trusted alone, and Homebrew
  # refuses a dependency new to this upgrade from the same tap until the tap is (anfs-k61py)
  brew_trust_taps "${formulas[@]}"
  anfs_run "brew upgrade" -- brew upgrade "${formulas[@]}" </dev/null ||
    anfs_die "brew upgrade $fs failed (anfs log has its output)"
  anfs_installed_version "$keg"; v="$REPLY"
  [[ -n "$v" ]] || anfs_die "brew upgrade $PPM_ANFS_FORMULA left anfs at an unknown version; $1 is needed"
  _ppm_version_cmp "$v" "$1"
  [[ "$REPLY" != -1 ]] || anfs_die "brew upgrade $PPM_ANFS_FORMULA left anfs at $v; $1 is needed"
  _ppm_anfs_core_ref "$v" "$keg/bin/anfs" any
  REPLY="$keg/bin/ppm"
}

# The source core is (_ppm_anfs_core_source) moved to the tag v<version> when it follows another
# ref (any) or an older release's tag (older), so the packages are the installed anfs's. Said
# with anfs_info; a failure warns with the commands. Usage: _ppm_anfs_core_ref <version> <anfs> any|older
_ppm_anfs_core_ref() {
  local v="$1" anfs="$2" src ref
  _ppm_anfs_core_source; src="$REPLY"
  [[ -n "$src" ]] || return 0
  gitsrc_ref "$src"; ref="$REPLY"
  [[ -n "$ref" && "$ref" != "v$v" ]] || return 0
  if [[ "$3" == older ]]; then
    [[ "$ref" == v[0-9]* ]] || return 0
    _ppm_version_cmp "${ref#v}" "$v"
    [[ "$REPLY" == -1 ]] || return 0
  fi
  if anfs_run "anfs source set" -- "$anfs" source set "$src" ref "v$v" </dev/null &&
     anfs_run "anfs source update" -- "$anfs" source update "$src" </dev/null; then
    anfs_info "$src follows v$v now (it followed $ref)"
  else
    anfs_warn "$src still follows $ref: anfs source set $src ref v$v, then anfs source update $src"
  fi
}

# ppm upgrade, first: after a brew upgrade by hand (the tap's README says how; anfs-mku3m), the
# source core still follows the older release's tag, so its packages are not the installed anfs's.
# Where anfs is Homebrew's at a release (no pre-release), core following an older v<x> moves to
# the installed one's tag, as ppm's own brew upgrade moves it. A ref the person set to anything
# else (a branch, a newer tag) is theirs, left alone.
ppm_anfs_core_follow() {
  local v
  ppm_anfs_how
  [[ "$PPM_ANFS_HOW" == brew ]] || return 0
  anfs_installed_version; v="$REPLY"
  [[ -n "$v" && "$v" != *-* ]] || return 0
  _ppm_anfs_core_ref "$v" "$ANFS_DISTRO_BIN/anfs" older
}

# The id of the source core is (ANFS_CORE_DIR's clone), into REPLY; empty when none is listed
_ppm_anfs_core_source() {
  local i dir core
  REPLY=""
  core=$(cd -P "${ANFS_CORE_DIR:-/nonexistent}" 2>/dev/null && pwd -P) || return 0
  declare -F gitsrc_collect >/dev/null || return 0
  gitsrc_collect >/dev/null 2>&1 || return 0
  for i in "${!GITSRC_NAMES[@]}"; do
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    dir=$(cd -P "$REPLY" 2>/dev/null && pwd -P) || continue
    [[ "$dir" != "$core" ]] || { REPLY="${GITSRC_NAMES[$i]}"; return 0; }
  done
  REPLY=""
}

# anfs source update the checkout's source, then the new ppm installs anfs/core; REPLY the new ppm
_ppm_anfs_upgrade_checkout() {
  local v prefix="${ANFS_DISTRO_BIN%/bin}"
  anfs_run "anfs source update" -- "$ANFS_DISTRO_BIN/anfs" source update "$PPM_ANFS_SOURCE" </dev/null ||
    anfs_die "anfs source update $PPM_ANFS_SOURCE failed (anfs log has its output)"
  anfs_installed_version "$prefix"; v="$REPLY"
  local why="(its own commits or changes? anfs source show $PPM_ANFS_SOURCE)"
  [[ -n "$v" ]] || anfs_die "anfs source update left $PPM_ANFS_SOURCE at an unknown anfs version; $1 is needed $why"
  _ppm_version_cmp "$v" "$1"
  [[ "$REPLY" != -1 ]] || anfs_die "anfs source update left $PPM_ANFS_SOURCE at anfs $v; $1 is needed $why"
  # anfs/core only: the source's other installed packages are ppm upgrade's
  anfs_run "ppm install anfs/core" -- env PPM_ANFS_UPGRADED="$v" "$ANFS_DISTRO_BIN/ppm" install anfs/core </dev/null ||
    anfs_die "ppm install anfs/core failed after the source update (anfs log has its output)"
  anfs_info "anfs/core installed again; the other packages of $PPM_ANFS_SOURCE that moved wait for ppm upgrade"
  anfs_next "ppm upgrade"
  REPLY="$ANFS_DISTRO_BIN/ppm"
}

# Run the new ppm (REPLY) with this run's arguments, in this process: what this run made first
# (its temp files, its run lock) goes, as at its exit
_ppm_anfs_reexec() {
  local ppm="$REPLY"
  [[ -x "$ppm" ]] || anfs_die "the upgraded anfs has no ppm at $ppm"
  flush_user_messages 2>/dev/null || true
  rm -f "${PPM_MSG_FILE:-}" ${PPM_SKIP_FILE:+"$PPM_SKIP_FILE"} ${PPM_SKIP_BY:+"$PPM_SKIP_BY"}
  [[ -z "${PPM_RUN_LOCK:-}" ]] || anfs_record_unlock "$PPM_RUN_LOCK"
  PPM_ANFS_UPGRADED="$1" exec "$ppm" ${PPM_ARGV[@]+"${PPM_ARGV[@]}"}
}
