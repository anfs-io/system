#!/usr/bin/env bash
# anfs: the kinds register (anfs-x11ls), read. Sourced by paths.sh, and by resolve.sh and
# sources.sh when a caller sourced them without it; nothing but functions and variables. Needs
# nothing else: ANFS_STATE_HOME, PPM_STATE_HOME and ANFS_DISTRO_BIN when paths.sh set them, else
# XDG's defaults (and no package's declarations without ppm).
[[ -z "${_ANFS_KINDS_SH:-}" ]] || return 0
_ANFS_KINDS_SH=1

# The kinds register (anfs-x11ls): the data file kinds beside this library (core's kinds, its
# format and fields), then the kinds ppm's installed packages declare (package.yml meta: kinds),
# cached in $ANFS_STATE_HOME/kinds/declared and read again when ppm's tracker, or an installed
# package's package.yml (a pull), has changed since.
# Every list of kinds reads it, never a list of its own. Loaded once a process, on first use:
#   ANFS_KINDS                      every kind's name, core's first, in the register's order
#   ANFS_KIND_CLASS[<name>]         resource or record
#   ANFS_KIND_NOUN, _TOOL, _MANIFEST, _FLAGS (space-separated), _PACKAGE (core for core's),
#   _SUMMARY (the text after --; empty: none)
#   anfs_kind_tools                 the tools that own a resource kind, one a line in the
#                                   register's order: <noun> TAB <tool> TAB <summary> (anfs -h's Tools)
#   anfs_kinds [resource|record]    the names, one a line (of one class)
#   anfs_kind_has <name> <flag>     whether the kind has a flag (installed, nested, entries)
ANFS_KINDS_FILE="${ANFS_KINDS_FILE:-${BASH_SOURCE[0]%/*}/kinds}"
ANFS_KINDS=()
declare -gA ANFS_KIND_CLASS=() ANFS_KIND_NOUN=() ANFS_KIND_TOOL=() ANFS_KIND_MANIFEST=() ANFS_KIND_FLAGS=() ANFS_KIND_PACKAGE=()
declare -gA ANFS_KIND_SUMMARY=()
_ANFS_KINDS_LOADED=""

anfs_kinds_load() {
  [[ -z "$_ANFS_KINDS_LOADED" ]] || return 0
  _ANFS_KINDS_LOADED=1
  local cache="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/kinds/declared"
  [[ ! -f "$ANFS_KINDS_FILE" ]] || _anfs_kinds_read core < "$ANFS_KINDS_FILE"
  # ppm, asked for the declarations, loads the register too: it reads the cache as it is
  [[ -n "${_ANFS_KINDS_BUILDING:-}" ]] || _anfs_kinds_fresh "$cache" || _anfs_kinds_build "$cache" || true
  [[ ! -f "$cache" ]] || _anfs_kinds_read "" < "$cache"
}

# Lines of the register's format into the arrays; a name already known is kept as it was (core's
# win, then the first package's). <package>: core, or empty (a cache line's package= flag)
_anfs_kinds_read() {
  local pkg="$1" name class noun tool manifest flags f p x sum
  while read -r name class noun tool manifest flags; do
    [[ -n "$name" && "$name" != \#* ]] || continue
    [[ "$name" =~ ^[a-z][a-z0-9-]*$ && ( "$class" == resource || "$class" == record ) ]] || continue
    [[ -z "${ANFS_KIND_CLASS[$name]:-}" ]] || continue
    p="$pkg" f="" sum=""
    # the summary: what follows -- (the manifest's place when a kind has no flags either)
    if [[ "$manifest" == -- ]]; then sum="$flags" manifest="" flags=""
    elif [[ "$flags" == "-- "* || "$flags" == -- ]]; then sum="${flags#--}" flags=""
    elif [[ "$flags" == *" -- "* ]]; then sum="${flags#* -- }" flags="${flags%% -- *}"
    fi
    sum="${sum# }"
    for x in $flags; do
      case "$x" in package=*) p="${x#package=}" ;; *) f+="${f:+ }$x" ;; esac
    done
    ANFS_KINDS+=("$name")
    ANFS_KIND_CLASS[$name]="$class" ANFS_KIND_NOUN[$name]="${noun:-${name%s}}" ANFS_KIND_TOOL[$name]="${tool:--}"
    ANFS_KIND_MANIFEST[$name]="${manifest:--}" ANFS_KIND_FLAGS[$name]="$f" ANFS_KIND_PACKAGE[$name]="${p:-core}"
    ANFS_KIND_SUMMARY[$name]="$sum"
  done
}

# Whether the cache is there and newer than ppm's tracker (a package installed or removed since
# changes its folder's time) and than each installed package's package.yml (its `# watch` lines: a
# pull that changes a declaration): no process, as every tool's start may ask. No tracker:
# nothing to read again (none installed; a test's own cache)
_anfs_kinds_fresh() {
  local tracker="${PPM_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/ppm}/installed" d w f
  [[ -d "$tracker" ]] || return 0
  [[ -f "$1" ]] || return 1
  for d in "$tracker" "$tracker"/*/; do
    [[ ! "${d%/}" -nt "$1" ]] || return 1
  done
  while read -r w f; do
    [[ "$w" == "#watch" ]] || break
    [[ ! "$f" -nt "$1" ]] || return 1
  done < "$1"
}

# Write the cache from `ppm list --meta kinds`: first a `#watch <file>` line for each installed
# package's package.yml (found through the first link its tracker records), then its
# declarations, one line each in the register's format with package=<org>/<name>
_anfs_kinds_build() {
  local cache="$1" json tracker="${PPM_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/ppm}/installed" f p
  local -a trackers=()
  mkdir -p "${cache%/*}" 2>/dev/null || return 1
  [[ -x "${ANFS_DISTRO_BIN:-}/ppm" ]] || return 1
  json=$(_ANFS_KINDS_BUILDING=1 ANFS_LOG=off ANFS_JSON= "$ANFS_DISTRO_BIN/ppm" list --meta kinds --json </dev/null 2>/dev/null) ||
    return 1
  (
    shopt -s nullglob
    trackers=("$tracker"/*/*.yml)
    shopt -u nullglob
    (( ${#trackers[@]} == 0 )) || while IFS= read -r f; do
      [[ -n "$f" && -L "$HOME/$f" ]] || continue
      p=$(readlink -f "$HOME/$f" 2>/dev/null) || continue
      p="${p%/home/*}"
      [[ ! -f "$p/package.yml" ]] || printf '#watch %s\n' "$p/package.yml"
    done < <(yq -r '[.files[] | select(test("^\\.(local|config)/"))][0] // ""' "${trackers[@]}" 2>/dev/null)
    [[ "$json" == *[![:space:]]* && "$json" != "[]" ]] || exit 0
    printf '%s' "$json" | yq -p json -r '.[] | select(.status == "installed" or .status == "outdated")
    | .package as $p | (.value | from_json) as $v | ([$v] | flatten | .[]) | select(tag == "!!map")
    | (.class // "resource") as $c | (.noun // (.name | sub("s$"; ""))) as $n
    | (if $c == "resource" then $n + ".yml" else "-" end) as $m
    | [.name, $c, $n, (.tool // ($p | sub("^.*/"; ""))), (.manifest // $m), "package=" + $p,
       (if .installed == true then "installed" else "" end), (if .nested == true then "nested" else "" end),
       (if .entries == true then "entries" else "" end),
       (if (.summary // "") != "" then "-- " + .summary else "" end)] | map(select(. != "")) | join(" ")'
  ) > "$cache.$$" 2>/dev/null || {
    # declarations that do not read are none until a package.yml or the tracker changes: kept
    # watched, never read again on every start
    grep '^#watch ' "$cache.$$" > "$cache.$$.w" 2>/dev/null; mv -f "$cache.$$.w" "$cache"
    rm -f "$cache.$$"; return 1
  }
  mv "$cache.$$" "$cache"
}

anfs_kinds() {
  local n
  anfs_kinds_load
  for n in "${ANFS_KINDS[@]}"; do
    [[ -z "${1:-}" || "${ANFS_KIND_CLASS[$n]}" == "$1" ]] && printf '%s\n' "$n"
  done
  return 0
}

anfs_kind_tools() {
  local n t seen=" " s
  anfs_kinds_load
  for n in "${ANFS_KINDS[@]}"; do
    t="${ANFS_KIND_TOOL[$n]}"
    [[ "${ANFS_KIND_CLASS[$n]}" == resource && "$t" =~ ^[a-z][a-z0-9-]*$ && "$seen" != *" $t "* ]] || continue
    seen+="$t "
    s="${ANFS_KIND_SUMMARY[$n]:-}"
    [[ -n "$s" ]] || s="${n^}"
    printf '%s\t%s\t%s\n' "${ANFS_KIND_NOUN[$n]}" "$t" "$s"
  done
}

anfs_kind_has() {
  anfs_kinds_load
  [[ " ${ANFS_KIND_FLAGS[$1]:-} " == *" $2 "* ]]
}

# The resource kinds (top-level directories) of a source a tool reads, space-separated, in the
# register's order: one each, but pmm's two, machines/ and images/. 1 for a tool that owns none
anfs_tool_dir() {
  local n out=""
  anfs_kinds_load
  for n in "${ANFS_KINDS[@]}"; do
    [[ "${ANFS_KIND_CLASS[$n]}" == resource && "${ANFS_KIND_TOOL[$n]}" == "$1" ]] && out+=" $n"
  done
  [[ -n "$out" ]] || return 1
  echo "${out# }"
}
