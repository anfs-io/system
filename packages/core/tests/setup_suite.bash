# The guard every suite runs under (anfs-ycgo). bats loads setup_suite.bash from the directory of
# the first file it is given; each packages/<tool>/tests/setup_suite.bash is a link to this file
# (isolation.bats checks). A test moves HOME and the XDG dirs into its temp dir, but what this machine's
# shell exported still names the real home: BIN_DIR (the zsh and bash packages' rc), ANFS_PSM_CONFIG_HOME,
# _PPM_FPATH... A library a test sources reads them as its own, and dirs.bats's
# implode removed the real ~/.local/bin/ppm through BIN_DIR, twice, while agents ran it.
#
# setup_suite, before any test:
#   - every exported variable naming a path under the real home (its value, or a part of a
#     :-list) is unset, but for HOME, PATH, PWD, OLDPWD, SHELL, TMPDIR, bats's own (BATS_*) and the
#     toolchains' (CARGO_HOME, RUSTUP_HOME, MISE_*, __MISE_*), which run the tools, not anfs's
#   - the real ~/.local/bin leaves PATH: a test runs this checkout's tools, never the installed
#     ones (an installed ppm in a temp HOME is the live source's code, not this checkout's)
#   - one it cannot unset (readonly) refuses the run, naming it
#   - _ANFS_MACHINE_DEFAULT is exported empty: no test reads the tool's own list of organisations
#     (anfs-io's kernel and extensions, from GitHub: a source pull would clone them), unless it
#     names one itself
#   - LANG is the host's, else the UTF-8 one each OS has (en_US.UTF-8 on macOS, C.UTF-8 on
#     Linux), as every unit's (service.sh's anfs_service_lang, anfs-8ypbp): a helper that runs
#     env -i passes it on (LANG="$LANG")
# teardown_suite, after the last test: an entry of the real ~/.local/bin gone or changed since
# setup_suite fails the run, naming it (a test escaped its temp HOME, or something else on this machine
# changed it meanwhile: either way, look).

_anfs_suite_under() {
  case "$1" in "$2" | "$2"/*) return 0 ;; esac
  return 1
}

# 0 when <value>, or a part of it as a :-list, is the real home or under it
_anfs_suite_names_home() {
  local IFS=: part
  for part in $1; do
    [ -n "$part" ] || continue
    if _anfs_suite_under "$part" "$_ANFS_SUITE_HOME" || _anfs_suite_under "$part" "$_ANFS_SUITE_HOME_P"; then
      return 0
    fi
  done
  return 1
}

# The real ~/.local/bin, one line per entry: its name and what it links to (or "-")
_anfs_suite_bin() {
  local f
  for f in "$_ANFS_SUITE_HOME/.local/bin"/* "$_ANFS_SUITE_HOME/.local/bin"/.[!.]*; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    printf '%s %s\n' "${f##*/}" "$(readlink "$f" 2>/dev/null || echo -)"
  done
}

setup_suite() {
  local name refused="" part path=""
  _ANFS_SUITE_HOME="${HOME%/}"
  _ANFS_SUITE_HOME_P=$(cd -P "$HOME" 2>/dev/null && pwd -P) || _ANFS_SUITE_HOME_P="$_ANFS_SUITE_HOME"
  for name in $(compgen -e); do
    case "$name" in
      HOME | PATH | PWD | OLDPWD | SHELL | TMPDIR | _ | BATS_* | CARGO_HOME | RUSTUP_HOME | MISE_* | __MISE_*) continue ;;
    esac
    _anfs_suite_names_home "${!name}" || continue
    unset "$name" 2>/dev/null || true
    if [ -n "${!name+x}" ]; then refused="$refused $name"; fi
  done
  if [ -n "$refused" ]; then
    echo "setup_suite: these name a path under the real home ($HOME) and cannot be unset:$refused" >&2
    return 1
  fi
  local IFS=:
  for part in $PATH; do
    case "$part" in "$_ANFS_SUITE_HOME/.local/bin" | "$_ANFS_SUITE_HOME_P/.local/bin") continue ;; esac
    path="${path:+$path:}$part"
  done
  unset IFS
  export PATH="$path"
  export _ANFS_MACHINE_DEFAULT=
  if [ -z "${LANG:-}" ]; then
    case "$OSTYPE" in darwin*) export LANG=en_US.UTF-8 ;; *) export LANG=C.UTF-8 ;; esac
  fi
  _ANFS_SUITE_BIN_BEFORE=$(_anfs_suite_bin)
}

teardown_suite() {
  local gone
  [ -n "${_ANFS_SUITE_HOME:-}" ] || return 0
  gone=$(comm -23 <(printf '%s\n' "$_ANFS_SUITE_BIN_BEFORE" | LC_ALL=C sort) <(_anfs_suite_bin | LC_ALL=C sort) | sed '/^$/d')
  [ -z "$gone" ] && return 0
  {
    echo "teardown_suite: the real $_ANFS_SUITE_HOME/.local/bin lost or changed during this run (a test escaped its temp HOME?):"
    printf '%s\n' "$gone" | sed 's/^/  /'
  } >&2
  return 1
}
