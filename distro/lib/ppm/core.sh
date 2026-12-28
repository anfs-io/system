#!/usr/bin/env bash
# Core utility functions for ppm
#
# BOOTSTRAP SET: install.sh sources this under whatever bash started it, which on a vanilla Mac is
# 3.2. Keep it parseable and runnable there: no bash 4+ syntax (see lib/anfs/bash.sh)

# The root packages are placed under (bin/ppm sets it: ANFS_PACKAGE_ROOT), $HOME when none is
# given, and how a message shows it (installer.sh has the rest)
: "${_PPM_ROOT:=$HOME}"
_PPM_ROOT_DISP="${_PPM_ROOT_DISP:-"~"}"

# Your customization repo: started by `anfs setup` or registered by `anfs setup --repo <url>`,
# under its name (lib/anfs/sources.sh, gitsrc_add_own; there is no `user` organisation: anfs-xyil).
# Highest priority, and the default repo for `ppm file claim`. Which source it is: ppm_user_repo
# (the machine's highest-priority source a bare name reaches: gitsrc_own_repo).

# The id of your customization repo (gitsrc_own_repo); nothing, and false, when there is none
ppm_user_repo() {
  if declare -F gitsrc_own_repo >/dev/null 2>&1; then
    ! declare -F _ppm_gitsrc_env >/dev/null 2>&1 || _ppm_gitsrc_env
    gitsrc_collect
    if gitsrc_own_repo; then echo "$REPLY"; return 0; fi
  fi
  return 1
}

# Detect the CPU architecture
arch() {
  local arch=$(uname -m)

  if [[ "$arch" == "aarch64" || "$arch" == "arm64" ]]; then
    echo "arm64"
  else
    echo "amd64"
  fi
}

# os() is anfs's (lib/anfs/platform.sh), sourced before this file

# search in file and add/remove as requested
add_to_file() {
  local file="$1" dir="$(dirname "$1")"
  shift

  [[ -d "$dir" ]] || mkdir -p $dir
  [[ -f "$file" ]] || touch "$file"

  for string in "$@"; do
    _string_in_file "$string" "$file" || echo "$string" >> "$file"
  done
}

remove_from_file() {
  local file="$1"
  shift
  [[ -f "$file" ]] || return 0

  # No sed: the line is a fixed string, whatever it holds (a / ended GNU sed's address, anfs-2tjw).
  # Written back into the same file (cat >), so a link stays a link and the mode is kept.
  local tmp
  for string in "$@"; do
    _string_in_file "$string" "$file" || continue
    tmp=$(mktemp "${TMPDIR:-/tmp}/ppm-lines.XXXXXX")
    grep -vxF -- "$string" "$file" > "$tmp" || true
    cat "$tmp" > "$file"
    rm -f "$tmp"
  done
}

# --- The directories ppm made (anfs-ii85) ---
#
# $ANFS_PPM_STATE_HOME/dirs lists them, relative to $HOME, one per line: what linking a package had to
# make (stow_package), and what a hook made and said so (ppm_dirs_made). A remove takes away those
# that are empty then (ppm_prune_dirs): never one that was there before, one that holds anything,
# or an XDG base directory. Hooks may call all three (anfs/podman's systemd wants directory).

PPM_BASE_DIRS=" .config .cache .local .local/bin .local/lib .local/share .local/state "

# The directories among <rel>... and their parents that are not there yet, one per line, deepest
# first. Usage: made=$(ppm_dirs_missing <rel dir>...)   (before making them)
ppm_dirs_missing() {
  local d
  for d in "$@"; do
    while [[ -n "$d" && "$d" != . && ! -d "$HOME/$d" ]]; do
      printf '%s\n' "$d"
      if [[ "$d" == */* ]]; then d="${d%/*}"; else d=""; fi
    done
  done
}

# Record <rel dir>... as ppm's, each one that is a directory now (not a link). Usage: ppm_dirs_made $made
ppm_dirs_made() {
  [[ -n "${ANFS_PPM_STATE_HOME:-}" ]] || return 0
  local d f="$ANFS_PPM_STATE_HOME/dirs"
  for d in "$@"; do
    [[ -n "$d" && -d "$HOME/$d" && ! -L "$HOME/$d" ]] || continue
    [[ "$PPM_BASE_DIRS" != *" $d "* ]] || continue
    if [[ -f "$f" ]] && grep -qxF -- "$d" "$f"; then continue; fi
    mkdir -p "$ANFS_PPM_STATE_HOME"
    printf '%s\n' "$d" >> "$f"
  done
}

# Remove each of <rel dir>... and then its parents, while each is ppm's (recorded), empty and no
# base directory; the removed ones leave the record. Usage: ppm_prune_dirs <rel dir>...
ppm_prune_dirs() {
  local f="${ANFS_PPM_STATE_HOME:-}/dirs" d gone="" tmp
  [[ -n "${ANFS_PPM_STATE_HOME:-}" && -f "$f" ]] || return 0
  for d in "$@"; do
    while [[ -n "$d" && "$d" != . && "$PPM_BASE_DIRS" != *" $d "* ]]; do
      grep -qxF -- "$d" "$f" || break
      rmdir "$HOME/$d" 2>/dev/null || break
      gone="$gone$d"$'\n'
      if [[ "$d" == */* ]]; then d="${d%/*}"; else d=""; fi
    done
  done
  [[ -n "$gone" ]] || return 0
  tmp=$(mktemp "${TMPDIR:-/tmp}/ppm-dirs.XXXXXX")
  printf '%s' "$gone" > "$tmp"
  grep -vxF -f "$tmp" "$f" > "$f.new" || true
  mv -f "$f.new" "$f"
  rm -f "$tmp"
}

_string_in_file() {
  local string="$1" file="$2"
  grep -qxF "$string" "$file" 2>/dev/null
}

_sed_inplace() {
  local pattern="$1" file="$2"

  # Resolve symlink to actual file
  if [[ -L "$file" ]]; then
    local link_target=$(readlink "$file")
    if [[ "$link_target" == /* ]]; then
      file="$link_target"
    else
      file="$(dirname "$file")/$link_target"
    fi
  fi

  if [[ "$(os)" == "macos" ]]; then
    sed -i '' "$pattern" "$file"
  else
    sed -i "$pattern" "$file"
  fi
}

# Install dependencies using the OS specific package manager (apt or homebrew)
# Debug output: on with -d/--debug (or ANFS_DEBUG, _PPM_DEBUG). It is anfs's (lib/anfs/log.sh), which
# also writes it to the log; the fallback is for install.sh, which sources this file without it
_PPM_DEBUG=${_PPM_DEBUG:-false}

debug() {
  if declare -F anfs_debug >/dev/null; then anfs_debug "$@"; return 0; fi
  $_PPM_DEBUG && echo -e "[DEBUG] $*" >&2 || true
}

# User message aggregation — packages call user_message() during install. In $TMPDIR (a job's own
# under agm job run), /tmp when it is unset
_PPM_MSG_FILE=$(mktemp "${TMPDIR:-/tmp}/ppm-messages.XXXXXX")
# (and the installer's skip list, installer.sh, and the run lock bin/ppm takes: lib/anfs/record.sh).
# Chained with the EXIT trap already set (bats's, when a suite sources this file: replacing it
# loses the suite's failures), which runs after, with the exit status kept. Sourced twice, it
# does not chain itself.
_ppm_on_exit() {
  local rc=$?
  rm -f "$_PPM_MSG_FILE" ${_PPM_SKIP_FILE:+"$_PPM_SKIP_FILE"} ${_PPM_SKIP_BY:+"$_PPM_SKIP_BY"}
  [ -z "${_PPM_RUN_LOCK:-}" ] || anfs_record_unlock "$_PPM_RUN_LOCK"
  # the chained trap sees the status in $? (bats reads it); a bare `(exit 1)` would end the
  # shell here under set -e
  if [ -n "${_PPM_EXIT_PREV:-}" ]; then
    if [ "$rc" -eq 0 ]; then eval "$_PPM_EXIT_PREV"; else _ppm_rc "$rc" || eval "$_PPM_EXIT_PREV"; fi
  fi
  return "$rc"
}
_ppm_rc() { return "$1"; }
_ppm_trap_grab() { _PPM_EXIT_PREV="${2:-}"; }
_ppm_prev_trap=$(trap -p EXIT)
case "$_ppm_prev_trap" in
  ""|*_ppm_on_exit*) ;;
  *) eval "_ppm_trap_grab ${_ppm_prev_trap#trap }" ;;
esac
unset _ppm_prev_trap
trap '_ppm_on_exit' EXIT

# Set by installer() before sourcing each package's install.sh
_PPM_CURRENT_PACKAGE=""

user_message() {
  local prefix=""
  [[ -n "$_PPM_CURRENT_PACKAGE" ]] && prefix="[$_PPM_CURRENT_PACKAGE] "
  # Join args, stripping leading whitespace from each so backslash continuations work
  local msg=""
  for arg in "$@"; do
    msg="${msg}${arg#"${arg%%[![:space:]]*}"}"
  done
  echo "${prefix}${msg}" >> "$_PPM_MSG_FILE"
}

# user_message for what changed on this machine outside the package (a system setting: systemd's
# linger): queued the same way, and said under -q too, where notes are not (stm install runs ppm
# with -q: bp1 never saw that linger was turned on, anfs-bfq9). The line starts with a marker that
# flush_user_messages strips.
PPM_NOTICE_MARK=$'\x01'
user_notice() { user_message "$PPM_NOTICE_MARK$*"; }

# A line of an action's own output: anfs_info's (-q leaves it out; --json makes it {"info":...})
# when lib/anfs/log.sh is loaded, else echo (install.sh's bootstrap, bash 3.2, has no log.sh)
ppm_say() {
  if declare -F anfs_info >/dev/null; then anfs_info "$*"; else echo "$*"; fi
}

flush_user_messages() {
  # 06's A8: one `note <package>: ...` line each, after the summary; no banner. A message's
  # further lines are indented under its first
  # -q: no notes (lib/anfs/log.sh's anfs_quiet) but user_notice's. --json: a {"note":"<package>:
  # ..."} each (units/cli/09)
  local quiet=false
  ! { declare -F anfs_quiet >/dev/null && anfs_quiet; } || quiet=true
  if [[ -s "$_PPM_MSG_FILE" ]] && declare -F anfs_json_lines >/dev/null && anfs_json_lines; then
    while IFS= read -r line; do
      line="${line/$PPM_NOTICE_MARK/}"
      [[ ! "$line" =~ ^\[([^]]*)\]\ (.*)$ ]] || line="${BASH_REMATCH[1]}: ${BASH_REMATCH[2]}"
      anfs_note "$(printf '%b' "$line")"
    done < "$_PPM_MSG_FILE"
  elif [[ -s "$_PPM_MSG_FILE" ]]; then
    while IFS= read -r line; do
      if [[ "$line" == *"$PPM_NOTICE_MARK"* ]]; then line="${line/$PPM_NOTICE_MARK/}"
      elif $quiet; then continue; fi
      local head="note:" padding="      "
      if [[ "$line" =~ ^\[([^]]*)\]\ (.*)$ ]]; then
        head="note ${BASH_REMATCH[1]}:" line="${BASH_REMATCH[2]}"
        padding="  "
      fi
      local expanded first=true
      expanded=$(printf '%b' "$line")
      while IFS= read -r subline; do
        if $first; then
          echo "$head $subline"
          first=false
        else
          echo "${padding}${subline}"
        fi
      done <<< "$expanded"
    done < "$_PPM_MSG_FILE"
  fi
  rm -f "$_PPM_MSG_FILE"
}

# Called by packages to signal a non-fatal install failure.
# Logs the error immediately to stderr and queues it for end-of-run display.
# Usage (in a package install.sh):
#   ppm_fail "No pre-built binaries for arm64 Linux"
#   return
ppm_fail() {
  local prefix=""
  [[ -n "$_PPM_CURRENT_PACKAGE" ]] && prefix="[$_PPM_CURRENT_PACKAGE] "
  echo -e "${prefix}ERROR: $*" >&2
  user_message "ERROR: $*"
  return 1
}

# --- Post-run callbacks ---
#
# A package hears about every later `ppm install` and `ppm remove` by registering a function of
# its install.sh with ppm, from post_install:
#
#   post_install() { anfs_callback_register ppm "$_PPM_CURRENT_PACKAGE" my_pkg_changed; }
#   my_pkg_changed() { local event="$1"; shift; ... "$@" are repo/pkg names ...; }
#
# Once the whole run is done, ppm invokes the package.installed or package.removed callbacks with every package
# that run installed (dependencies included) or removed (--on narrows a registration to one).
# anfs/psm and anfs/wsm use it to sync skills when an agent package comes or goes.
#
# The mechanism is anfs's (lib/anfs/callbacks.sh), shared with every tool that invokes callbacks: it
# owns the registrations ($ANFS_STATE_HOME/callbacks/ppm.yml, keyed by repo/pkg), the run loop and
# failure isolation. What is ppm's is in installer.sh: invoking (_ppm_callback_invoke), dropping a
# removed package's registration, and how a handler is run (ppm_callback_run: a function of
# the registering package's install.sh).
