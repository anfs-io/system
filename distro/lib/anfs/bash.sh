#!/usr/bin/env bash
# anfs: the bash floor
#
# BOOTSTRAP SET: this file must parse and run under bash 3.2, the version macOS ships. It is what
# gets every tool off that bash, so it is the one file in lib/anfs that cannot assume the floor.
#
# Every anfs entry point sources this first, at top level and before anything written for bash 5:
#
#   source "$_anfs_lib/bash.sh"   ($_anfs_lib: the preamble's lookup, core AGENTS.md "Where the library is")
#
# Under bash $ANFS_BASH_MIN or newer it runs the script where it started. Under an older bash it
# re-execs the script with a newer one, or exits 69 (EX_UNAVAILABLE) saying how to get one. The
# floor is there on a Mac (install.sh brews bash before any tool runs); what goes wrong is PATH:
# launchd's default (a GUI app's, a harness's desktop app's, git's from an editor), sshd's, `env -i` and
# macOS's path_helper put /bin before /opt/homebrew/bin, so `env bash` finds Apple's 3.2 again.
# That is why the search is by path, never `command -v bash`.
#
# Children inherit the floor (anfs-s6ld2): when PATH's first bash is macOS's /bin/bash, the
# directory of Homebrew's bash formula (<prefix>/opt/bash/bin, which holds bash and bashbug only,
# so nothing else on PATH is shadowed) goes first on PATH, after a re-exec and on a macOS run that
# started on a newer bash by its path. So a hook a tool runs (`#!/usr/bin/env bash`), `bash x` and
# `bash -c` meet the floor too, and are written for it. Linux's /bin/bash meets the floor: there
# PATH is never changed.
#
# Bash parses a script command by command, so everything after the `source` line may use bash 5
# syntax, as may every file sourced later.
#
#   _ANFS_BASH_CANDIDATES   colon-separated bash paths to try instead of the built-in list (tests)

ANFS_BASH_MIN=5.2

# True when the running bash meets the floor
anfs_bash_ok() {
  [ "${BASH_VERSINFO[0]}" -gt 5 ] || { [ "${BASH_VERSINFO[0]}" -eq 5 ] && [ "${BASH_VERSINFO[1]}" -ge 2 ]; }
}

# The first bash that meets the floor, by path. Prints it; returns 1 when there is none.
anfs_bash_find() {
  local list candidate
  list="${_ANFS_BASH_CANDIDATES-${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/opt/bash/bin/bash:$HOMEBREW_PREFIX/bin/bash:}/opt/homebrew/opt/bash/bin/bash:/opt/homebrew/bin/bash:/usr/local/opt/bash/bin/bash:/usr/local/bin/bash:/home/linuxbrew/.linuxbrew/opt/bash/bin/bash:/home/linuxbrew/.linuxbrew/bin/bash}"
  local IFS=:
  for candidate in $list; do
    [ -n "$candidate" ] && [ -x "$candidate" ] || continue
    # shellcheck disable=SC2016
    "$candidate" -c '[ "${BASH_VERSINFO[0]}" -gt 5 ] || { [ "${BASH_VERSINFO[0]}" -eq 5 ] && [ "${BASH_VERSINFO[1]}" -ge 2 ]; }' 2>/dev/null || continue
    printf '%s\n' "$candidate"
    return 0
  done
  return 1
}

# The directory to put first on PATH for <bash> (a floor bash's path): Homebrew's formula
# directory, <prefix>/opt/bash/bin, which holds bash alone. Prints it; returns 1 when <bash> is no
# Homebrew bash (a directory such as <prefix>/bin holds every formula's tools: putting it first
# would shadow what PATH chose, a test's fakes too).
anfs_bash_dir() {
  case "$1" in
    */opt/bash/bin/bash) printf '%s\n' "${1%/*}" ;;
    */bin/bash) [ -x "${1%/bin/bash}/opt/bash/bin/bash" ] || return 1; printf '%s\n' "${1%/bin/bash}/opt/bash/bin" ;;
    *) return 1 ;;
  esac
}

# True when the first bash on PATH is macOS's /bin/bash (below the floor). No fork: PATH is read
# here, as execvp would.
anfs_bash_path_old() {
  local d
  local -a dirs
  IFS=: read -r -a dirs <<< "$PATH"
  for d in ${dirs[@]+"${dirs[@]}"}; do
    [ -n "$d" ] || d=.
    if [ -f "$d/bash" ] && [ -x "$d/bash" ]; then
      [ "$d/bash" = /bin/bash ]
      return
    fi
  done
  return 1
}

# Usage: anfs_bash_require <script> [args...]   (sourcing this file calls it with "$0" "$@")
anfs_bash_require() {
  local script="$1" newer dir
  shift
  if anfs_bash_ok; then
    # Children start clean: the marker is about this process only
    unset _ANFS_BASH_REEXEC
    # A newer bash started by its path on a PATH whose bash is macOS's: its children too
    case "${OSTYPE:-}" in
      darwin*) if anfs_bash_path_old && newer=$(anfs_bash_dir "$BASH"); then PATH="$newer:$PATH"; export PATH; fi ;;
    esac
    return 0
  fi
  # A candidate is only exec'd after its version is checked, so landing here again means the
  # check and the exec disagree. Stop rather than loop.
  if [ -n "${_ANFS_BASH_REEXEC:-}" ]; then
    echo "${script##*/}: re-exec under $_ANFS_BASH_REEXEC still runs bash $BASH_VERSION (need $ANFS_BASH_MIN+)" >&2
    exit 69
  fi
  if newer=$(anfs_bash_find); then
    # PATH too, so what the script starts finds the floor's bash, not this one
    if dir=$(anfs_bash_dir "$newer"); then PATH="$dir:$PATH"; export PATH; fi
    _ANFS_BASH_REEXEC="$newer" exec "$newer" "$script" "$@"
  fi
  echo "${script##*/}: needs bash $ANFS_BASH_MIN or newer, and this is $BASH_VERSION" >&2
  case "$(uname -s)" in
    Darwin) echo "${script##*/}: install one with: brew install bash" >&2 ;;
    *)      echo "${script##*/}: install one with your package manager, or: brew install bash" >&2 ;;
  esac
  exit 69
}

anfs_bash_require "$0" "$@"
