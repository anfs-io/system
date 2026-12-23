# anfs/anfs-temp — the anfs door from the fleet one (anfs-k61py)
#
# post_install: the anfs layer's setup, as `anfs setup` runs it (lib/anfs/setup.sh, _setup_toolkit)
# for that one layer: its setup file (<anfs's prefix>/share/anfs/setup.d/anfs.yml: the anfs
# formula's, which this package's brew: brought, or a checkout's distro/'s) names stacks (stm
# install, in order) and packages (ppm install). One already there (the person's, the anfs door's)
# is left alone and not recorded; each this hook installs is recorded in ANFS_TEMP_RECORD, and
# pre_remove removes exactly those, last first: never what was there before. A reinstall (ppm
# install -r) and ppm's implode (which removes everything itself) remove nothing here.
# install_check lists the same for `ppm install -n` (the plan's `hook` lines), changing nothing.

ANFS_TEMP_RECORD="$ANFS_STATE_HOME/anfs-temp"

# The anfs layer's setup file, into REPLY: beside the anfs, ppm and stm this ppm runs with
_anfs_temp_file() { REPLY="${ANFS_DISTRO_BIN%/bin}/share/anfs/setup.d/anfs.yml"; }

# The lines of what <file> names that is not there yet: "<kind> <name>"
_anfs_temp_todo() {
  local kind name
  while read -r kind name; do
    [[ -n "$name" ]] || continue
    _anfs_temp_there "$kind" "$name" || printf '%s %s\n' "$kind" "$name"
  done < <(yq -r '((.stacks // [])[] | "stack " + .), ((.packages // [])[] | "package " + .)' "$1")
}

# <kind> <name>: there already (a stack in stm's records, a package in ppm's)
_anfs_temp_there() {
  case "$1" in
    stack) [[ -f "$ANFS_STATE_HOME/stacks/$2.yml" ]] ;;
    package) meta_is_installed "${2%%/*}" "${2#*/}" ;;
  esac
}

# <kind> <name>: recorded as this package's, once
_anfs_temp_record() {
  mkdir -p "${ANFS_TEMP_RECORD%/*}"
  grep -qxF "$1 $2" "$ANFS_TEMP_RECORD" 2>/dev/null || printf '%s %s\n' "$1" "$2" >> "$ANFS_TEMP_RECORD"
}

# For `ppm install -n` (read-only): each change post_install would make. Before the anfs formula
# is brewed (a Homebrew anfs) its file is not here yet: core's source's, at the same release, says
install_check() {
  local f kind name
  _anfs_temp_file; f="$REPLY"
  [[ -f "$f" ]] || f="$ANFS_CORE_DIR/distro/share/anfs/setup.d/anfs.yml"
  [[ -f "$f" ]] || { echo "the anfs layer's setup: what the anfs formula's setup file names"; return 0; }
  while read -r kind name; do
    case "$kind" in
      stack) echo "stm install $name (the anfs layer's; ppm remove anfs/anfs-temp removes it)" ;;
      package) echo "ppm install $name (the anfs layer's; ppm remove anfs/anfs-temp removes it)" ;;
    esac
  done < <(_anfs_temp_todo "$f")
}

post_install() {
  local f kind name done=""
  _anfs_temp_file; f="$REPLY"
  if [[ ! -f "$f" ]]; then
    ppm_fail "anfs/anfs-temp: no anfs layer's setup file at $(anfs_display "$f") (the anfs formula's: brew install anfs-io/tap/anfs)"
    return 1
  fi
  while read -r kind name; do
    # (asked again: an earlier stack of the file may have brought it)
    _anfs_temp_there "$kind" "$name" && continue
    case "$kind" in
      stack)
        "$ANFS_DISTRO_BIN/stm" install "$name" -y </dev/null ||
          { ppm_fail "anfs/anfs-temp: stm install $name failed (above)"; return 1; } ;;
      package)
        "$ANFS_DISTRO_BIN/ppm" install -y "$name" </dev/null ||
          { ppm_fail "anfs/anfs-temp: ppm install $name failed (above)"; return 1; } ;;
    esac
    _anfs_temp_record "$kind" "$name"
    done+="${done:+, }$kind $name"
  done < <(_anfs_temp_todo "$f")
  if [[ -n "$done" ]]; then
    user_notice "the anfs layer: installed $done (ppm remove anfs/anfs-temp removes them)"
  else
    user_message "the anfs layer was here already: nothing more installed"
  fi
}

# A reinstall runs the remove hooks to re-link; ppm's implode removes every package and stack
# itself (anfs implode: the stacks first)
_anfs_temp_keep() { ${keep_tracker:-false} || ${ignore_by:-false}; }

pre_remove() {
  local kind name rc=0 yes=()
  [[ -f "$ANFS_TEMP_RECORD" ]] || return 0
  if _anfs_temp_keep; then
    ${keep_tracker:-false} || rm -f "$ANFS_TEMP_RECORD"
    return 0
  fi
  ! ${CLI_OPT[yes]:-false} || yes=(-y)
  # last first: the packages after the stacks were installed, so they go first
  while read -r kind name; do
    [[ -n "$name" ]] || continue
    _anfs_temp_there "$kind" "$name" || continue
    case "$kind" in
      stack) "$ANFS_DISTRO_BIN/stm" remove "$name" ${yes[@]+"${yes[@]}"} || rc=1 ;;
      package) "$ANFS_DISTRO_BIN/ppm" remove ${yes[@]+"${yes[@]}"} "$name" || rc=1 ;;
    esac
  done < <(awk '{ l[NR] = $0 } END { for (i = NR; i > 0; i--) print l[i] }' "$ANFS_TEMP_RECORD")
  if (( rc != 0 )); then
    echo "anfs/anfs-temp: what it installed is not all removed (above); $(anfs_display "$ANFS_TEMP_RECORD") keeps the list" >&2
    return 1
  fi
  rm -f "$ANFS_TEMP_RECORD"
}
