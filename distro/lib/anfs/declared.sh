#!/usr/bin/env bash
# anfs: what the installed packages declare under one meta key, for a reader in its own process
# (anfs-klmu0): `ppm list --meta <key> --json`'s installed rows, cached, as the kinds register's
# cache is (lib/anfs/kinds.sh). Two readers today: anfs's method table (meta.served_by, the methods a
# resident server keeps: anfs __rpctable's servers) and dsm's views (meta.dsm.view: dsm record list
# --view). Core names neither the packages nor what they declare: the key is the caller's.
#
#   anfs_declared <key>   each installed package declaring meta.<key> (dotted), one line each:
#                         <org>/<name> TAB <its directory> TAB <the value as JSON, one line>, in ppm's
#                         order. 1 when ppm could not be asked and there is no cache to read
#
# The cache is $ANFS_STATE_HOME/declared/<key>: first a `#watch <file>` line for each installed
# package's package.yml (ppm_installed_manifests), then the rows. It is built again when something
# was installed, upgraded or removed since (ppm_installed_newer), when a watched package.yml (a
# pull that changes a declaration) or this library is newer, or when it is missing. No ppm tracker
# to read (a test's home, a package root with none): the cache is read as it is, never built from
# nothing. A build that fails leaves the old cache.
#
# Functions only, the bash floor. Needs paths.sh (ANFS_STATE_HOME, _ANFS_DISTRO_BIN) and ppm's
# library beside it (lib/ppm/installed.sh).

_anfs_declared_ppm() {
  declare -F ppm_installed >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh" 2>/dev/null
}

# Whether the cache <file> needs no build (see the top)
_anfs_declared_fresh() {
  local w f
  _anfs_declared_ppm || return 0
  ppm_installed_watch
  [[ -d "$REPLY" && -r "$REPLY" && -x "$REPLY" ]] || return 0
  [[ -f "$1" ]] || return 1
  if ppm_installed_newer "$1"; then return 1; fi
  [[ ! "${BASH_SOURCE[0]}" -nt "$1" ]] || return 1
  while read -r w f; do
    [[ "$w" == "#watch" ]] || break
    [[ ! "$f" -nt "$1" ]] || return 1
  done < "$1"
}

# Write the cache <file> of <key> from ppm (see the top); 1 when a step fails
_anfs_declared_build() {
  local key="$1" cache="$2" json manifests tmp f
  _anfs_declared_ppm || return 1
  [[ -x "${_ANFS_DISTRO_BIN:-}/ppm" ]] || return 1
  json=$(ANFS_LOG=off ANFS_JSON= "$_ANFS_DISTRO_BIN/ppm" list --meta "$key" --json </dev/null 2>/dev/null) || return 1
  manifests=$(ppm_installed_manifests) || return 1
  mkdir -p -- "${cache%/*}" 2>/dev/null || return 1
  tmp="$cache.$$"
  {
    while IFS= read -r f; do
      [[ -z "$f" ]] || printf '#watch %s\n' "$f"
    done <<< "$manifests"
    [[ "$json" != *[![:space:]]* ]] || printf '%s' "$json" | yq -p json -r '.[]
      | select(.status == "installed" or .status == "outdated")
      | select(.value != null and .value != "" and .value != "null")
      | [.package, (.dir // ""), (.value | sub("\n"; " "))] | join("\t")' 2>/dev/null
  } > "$tmp" || { rm -f -- "$tmp"; return 1; }
  mv -f -- "$tmp" "$cache" 2>/dev/null || { rm -f -- "$tmp"; return 1; }
}

anfs_declared() {
  local key="$1" cache line
  [[ "$key" =~ ^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*$ ]] || return 64
  cache="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/declared/$key"
  _anfs_declared_fresh "$cache" || _anfs_declared_build "$key" "$cache" || [[ -f "$cache" ]] || return 1
  [[ -f "$cache" ]] || return 0
  while IFS= read -r line; do
    [[ -n "$line" && "$line" != "#watch "* ]] || continue
    printf '%s\n' "$line"
  done < "$cache"
}
