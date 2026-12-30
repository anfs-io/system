#!/usr/bin/env bash
# ppm: what is installed, for code that asks in its own process. ppm's records (its trackers,
# $ANFS_PPM_STATE_HOME/installed/<org>/<pkg>.yml, and its run lock) are ppm's: every other tool reads
# them through `ppm list --json` (and --meta), or, where a process is too dear (core's libraries:
# the kinds register's, the sections' and the rpc declarations' caches, which every tool's start
# may ask after; anfs onboard, the skills' folders), through these functions, never as
# files (core AGENTS.md, "One tool keeps each kind"; anfs-y7xwg). Functions only, the bash floor
# (lib/anfs/bash.sh), grep and yq; sourced by bin/ppm and by core's libraries
# (`declare -F ppm_installed >/dev/null || source <lib>/ppm/installed.sh`, lib/ppm beside lib/anfs).
#
#   ppm_homes                  set ANFS_PPM_STATE_HOME and ANFS_PPM_CACHE_HOME under the package root
#                              (ANFS_PACKAGE_ROOT, lib/anfs/paths.sh) when it is not the home and
#                              they are not set: the root's packages, the root's records (bin/ppm,
#                              before anfs_tool_paths)
#   ppm_installed <org>/<pkg>  true when the package is installed
#   ppm_installed_list [<pkg>] <org>/<pkg> of each installed package, one a line, by organisation
#                              then name; a bare <pkg>: only that name's (every organisation's)
#   ppm_installed_names        the same, space-separated, into REPLY: no fork (a cache's key)
#   ppm_installed_version <org>/<pkg>
#                              its installed version into REPLY (? when the record has none);
#                              false, REPLY empty, when it is not installed
#   ppm_installed_newer <file> true when a package was installed, upgraded or removed since <file>
#                              was written, or <file> is missing; false when nothing is installed
#                              (nothing to read again). No process, the folders' times only:
#                              ppm writes a record by replacing it (anfs_record_write), so a new,
#                              changed or removed record changes its folder's time
#   ppm_installed_watch        into REPLY: the path whose time changes with what is installed (a
#                              watcher's, rpc.discover's x-anfs-watch: compare times, never read it)
#   ppm_installed_bins         <exe> TAB <org>/<pkg>: each command an installed package linked into
#                              .local/bin (only one package can own that link), one grep
#   ppm_installed_manifests    the package.yml of each installed package, through the first link
#                              its record has (what is linked, whichever source): to compare times
#                              (a cache made again when a declaration changes), read through `ppm
#                              list --meta`
#   ppm_installed_meta <key>   <org>/<pkg> TAB <value> for each installed package declaring
#                              meta.<key> (dotted), the value as JSON on one line, in the records'
#                              order; the package is its organisation's highest-priority source's
#                              (lib/anfs/resolve.sh, loaded by the caller). `ppm list --meta <key>
#                              --json`'s value, in-process; one whose package.yml does not read
#                              is said on stderr and skipped
#   ppm_installed_meta_files   the package.yml ppm_installed_meta reads of each installed package,
#                              in the records' order, into PPM_META_FILES (and each one's
#                              <org>/<pkg> in PPM_META_PKG, by file): looked up once per process for
#                              each set of installed packages, so a caller that forks after it (a
#                              read of several keys side by side) looks them up once; yq on them
#                              is the caller's
#   ppm_claims_rename <old> <new>
#                              every record's claim <old> (a by: label: stack:anfs/agents) becomes
#                              <new>; the number of records changed into REPLY. Under ppm's lock
#   ppm_depends <package dir>  what a package depends on (its package.yml's depends:), one name a
#                              line: a resolver's deps function run in-process (anfs onboard's,
#                              ordering as ppm orders an install)
#   ppm_lock / ppm_unlock      ppm's run lock (lib/anfs/record.sh's anfs_record_lock: 75 when it is
#                              held), for a tool that changes what ppm's records name (stm's
#                              renamed stacks, a source's relocation: lib/anfs/rename.sh)
[[ -z "${_PPM_INSTALLED_SH:-}" ]] || return 0
_PPM_INSTALLED_SH=1

ppm_homes() {
  local root="${ANFS_PACKAGE_ROOT:-$HOME}"
  [[ "$root" != "$HOME" ]] || return 0
  : "${ANFS_PPM_STATE_HOME:=$root/.local/state/anfs/tools/ppm}"
  : "${ANFS_PPM_CACHE_HOME:=$root/.cache/anfs/tools/ppm}"
}

# ppm's state directory into REPLY: ANFS_PPM_STATE_HOME, else the package root's (ppm_homes), else XDG's
_ppm_state_reply() {
  local root="${ANFS_PACKAGE_ROOT:-$HOME}"
  if [[ -n "${ANFS_PPM_STATE_HOME:-}" ]]; then REPLY="$ANFS_PPM_STATE_HOME"
  elif [[ "$root" != "$HOME" ]]; then REPLY="$root/.local/state/anfs/tools/ppm"
  else REPLY="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/tools/ppm"
  fi
}

ppm_installed() {
  [[ "$1" == */* && "$1" != */*/* && "$1" != *..* ]] || return 1
  _ppm_state_reply
  [[ -f "$REPLY/installed/$1.yml" ]]
}

ppm_installed_names() {
  local dir t names="" pat="${1:-*}"
  REPLY=""
  [[ -z "${1:-}" || "$1" =~ ^[A-Za-z0-9._-]+$ ]] || return 0
  _ppm_state_reply; dir="$REPLY/installed"
  for t in "$dir"/*/$pat.yml; do
    [[ -f "$t" ]] || continue
    t="${t%.yml}"
    names+="${names:+ }${t#"$dir"/}"
  done
  REPLY="$names"
}

ppm_installed_list() {
  local q
  ppm_installed_names "${1:-}"
  for q in $REPLY; do printf '%s\n' "$q"; done
  return 0
}

ppm_installed_version() {
  local line f
  ppm_installed "$1" || { REPLY=""; return 1; }
  f="$REPLY/installed/$1.yml" REPLY="?"
  while IFS= read -r line; do
    [[ "$line" == version:* ]] || continue
    line="${line#version:}" line="${line//[ \"\']/}"
    REPLY="${line:-?}"
    break
  done < "$f"
  return 0
}

ppm_installed_newer() {
  local dir d
  _ppm_state_reply; dir="$REPLY/installed"
  [[ -d "$dir" ]] || return 1
  [[ -f "$1" ]] || return 0
  for d in "$dir" "$dir"/*/; do
    [[ ! "${d%/}" -nt "$1" ]] || return 0
  done
  return 1
}

ppm_installed_watch() {
  _ppm_state_reply; REPLY="$REPLY/installed"
}

ppm_installed_bins() {
  local dir line f pkg exe
  _ppm_state_reply; dir="$REPLY/installed"
  [[ -d "$dir" ]] || return 0
  while IFS= read -r line; do
    f=${line%%:*} line=${line#*:}
    pkg=${f#"$dir"/} pkg=${pkg%.yml}
    [[ "$pkg" == */* && "$pkg" != */*/* ]] || continue
    exe=${line#*.local/bin/} exe=${exe%%[\"\' ]*}
    [[ "$exe" =~ ^[a-z][a-z0-9-]*$ ]] || continue
    printf '%s\t%s\n' "$exe" "$pkg"
  done < <(grep -rHE '^[[:space:]]*-[[:space:]]*["'"'"']?\.local/bin/[a-z][a-z0-9-]*["'"'"']?[[:space:]]*$' "$dir" 2>/dev/null)
  return 0
}

ppm_installed_manifests() {
  local dir f p root="${ANFS_PACKAGE_ROOT:-$HOME}"
  local -a trackers=()
  _ppm_state_reply; dir="$REPLY/installed"
  shopt -s nullglob
  trackers=("$dir"/*/*.yml)
  shopt -u nullglob
  (( ${#trackers[@]} )) || return 0
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    if [[ -L "$root/$f" ]]; then p="$root/$f"
    elif [[ -L "$HOME/$f" ]]; then p="$HOME/$f"
    else continue
    fi
    p=$(readlink -f "$p" 2>/dev/null) || continue
    p="${p%/home/*}"
    [[ ! -f "$p/package.yml" ]] || printf '%s\n' "$p/package.yml"
  done < <(yq -r '[.files[] | select(test("^\\.(local|config)/"))][0] // ""' "${trackers[@]}" 2>/dev/null)
  return 0
}

ppm_installed_meta() {
  local key="$1" path="" part out f
  [[ "$key" =~ ^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*$ ]] || return 64
  for part in ${key//./ }; do path+="[\"$part\"]"; done
  ppm_installed_meta_files
  (( ${#PPM_META_FILES[@]} )) || return 0
  local expr="select(.meta$path != null) | filename + \"\\t\" + (.meta$path | @json | sub(\"\\n\"; \" \"))"
  if out=$(yq -r -o yaml "$expr" "${PPM_META_FILES[@]}" 2>/dev/null); then :; else
    # one that does not parse fails the run: each on its own, so the rest still count
    out=""
    for f in "${PPM_META_FILES[@]}"; do
      if part=$(yq -r -o yaml "$expr" "$f" 2>/dev/null); then out+="$part"$'\n'
      else printf 'ppm: %s: its package.yml does not read (yq): skipped\n' "${PPM_META_PKG[$f]}" >&2
      fi
    done
  fi
  while IFS=$'\t' read -r f part; do
    [[ -n "$f" && -n "${PPM_META_PKG[$f]:-}" ]] || continue
    printf '%s\t%s\n' "${PPM_META_PKG[$f]}" "$part"
  done <<< "$out"
  return 0
}

declare -ga PPM_META_FILES=()
declare -gA PPM_META_PKG=()
_PPM_META_KEY="-"
ppm_installed_meta_files() {
  local dir q f key
  local -a qs=()
  _ppm_state_reply; dir="$REPLY/installed"
  ppm_installed_names
  key="$dir|${_ANFS_SOURCES_DIR:-}|$REPLY"
  [[ "$key" != "$_PPM_META_KEY" ]] || return 0
  PPM_META_FILES=() PPM_META_PKG=() _PPM_META_KEY="$key"
  read -r -a qs <<< "$REPLY"
  (( ${#qs[@]} )) || return 0
  # each one's directory: anfs_find's lines then a blank one per package, its first line (the
  # highest-priority source that has it) the one taken; the caller's sources kept (a subshell)
  while IFS=$'\t' read -r q f; do
    [[ ! -f "$f" ]] || { PPM_META_FILES+=("$f"); PPM_META_PKG["$f"]="$q"; }
  done < <(
    _ANFS_RESOLVE_MARKER=package.yml _ANFS_NAME_NEST=false
    declare -F anfs_sources >/dev/null && anfs_sources packages 2>/dev/null || exit 0
    for q in "${qs[@]}"; do
      printf '#%s\n' "$q"
      anfs_find "$_ANFS_SRC_KIND" "$q" 0 -2 2>/dev/null
      echo
    done | awk -F '\t' '/^#/ { q = substr($0, 2); first = 1; next } !NF { first = 1; next }
      first == 0 { next } { first = 0; if ($3 != "") print q "\t" $3 "/package.yml" }'
  )
  return 0
}

ppm_claims_rename() {
  local dir t out n=0
  _ppm_state_reply; dir="$REPLY/installed"
  REPLY=0
  for t in "$dir"/*/*.yml; do
    [[ -f "$t" ]] && grep -qF -- "$1" "$t" || continue
    out=$(PPM_CL_OLD="$1" PPM_CL_NEW="$2" yq '.by |= (map(select(. == strenv(PPM_CL_OLD)) = strenv(PPM_CL_NEW)) | unique)' "$t") &&
      anfs_record_write "$t" "$out" && n=$((n + 1))
  done
  REPLY=$n
}

ppm_depends() {
  [[ -f "$1/package.yml" ]] || return 0
  yq -r '.depends[]? // ""' "$1/package.yml" 2>/dev/null
}

ppm_lock() {
  _ppm_state_reply
  anfs_record_lock "$REPLY/run.lock" "$@"
}

ppm_unlock() {
  _ppm_state_reply
  anfs_record_unlock "$REPLY/run.lock"
}
