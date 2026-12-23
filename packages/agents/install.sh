# anfs/agents — the agents door from another one (anfs-k61py; its name, anfs-mku3m)
#
# post_install: the agents layer's setup, as `anfs setup` runs it (lib/anfs/setup.sh,
# _setup_toolkit) for that one layer: its setup file (<anfs's prefix>/share/anfs/setup.d/agents.yml:
# the anfs-agents formula's, which this package's brew: brought, or a checkout's distro/'s) names
# stacks (stm install, in order) and packages (ppm install). One already there (the person's, the
# agents door's) is left alone and not recorded; each this hook installs is recorded in AGENTS_RECORD, and
# pre_remove removes exactly those, last first: never what was there before. A reinstall (ppm
# install -r) and ppm's implode (which removes everything itself) remove nothing here.
# install_check lists the same for `ppm install -n` (the plan's `hook` lines), changing nothing.

AGENTS_RECORD="$ANFS_STATE_HOME/agents"

# The record by its name before anfs-mku3m (anfs/anfs-temp's), once: moved to AGENTS_RECORD
_agents_record_old() {
  local old="$ANFS_STATE_HOME/anfs-temp"
  [[ -f "$old" && ! -e "$AGENTS_RECORD" ]] || return 0
  mv -- "$old" "$AGENTS_RECORD"
}

# The agents layer's setup file, into REPLY: beside the anfs, ppm and stm this ppm runs with
_agents_file() { REPLY="${ANFS_DISTRO_BIN%/bin}/share/anfs/setup.d/agents.yml"; }

# The lines of what <file> names that is not there yet: "<kind> <name>". This package itself (the
# agents door's setup file names it too, anfs-0ha10) is never one: it is being installed
_agents_todo() {
  local kind name
  while read -r kind name; do
    [[ -n "$name" && "$kind $name" != "package anfs/agents" ]] || continue
    _agents_there "$kind" "$name" || printf '%s %s\n' "$kind" "$name"
  done < <(yq -r '((.stacks // [])[] | "stack " + .), ((.packages // [])[] | "package " + .)' "$1")
}

# <kind> <name>: there already (a stack in stm's records, a package in ppm's)
_agents_there() {
  case "$1" in
    stack) [[ -f "$ANFS_STATE_HOME/stacks/$2.yml" ]] ;;
    package) meta_is_installed "${2%%/*}" "${2#*/}" ;;
  esac
}

# <kind> <name>: recorded as this package's, once
_agents_record() {
  mkdir -p "${AGENTS_RECORD%/*}"
  _agents_record_old
  grep -qxF "$1 $2" "$AGENTS_RECORD" 2>/dev/null || printf '%s %s\n' "$1" "$2" >> "$AGENTS_RECORD"
}

# For `ppm install -n` (read-only): each change post_install would make. Before the anfs-agents
# formula is brewed (a Homebrew anfs) its file is not here yet: core's source's, at the same
# release, says
install_check() {
  local f kind name
  _agents_file; f="$REPLY"
  [[ -f "$f" ]] || f="$ANFS_CORE_DIR/distro/share/anfs/setup.d/agents.yml"
  [[ -f "$f" ]] || { echo "the agents layer's setup: what the anfs-agents formula's setup file names"; return 0; }
  while read -r kind name; do
    case "$kind" in
      stack) echo "stm install $name (the agents layer's; ppm remove anfs/agents removes it)" ;;
      package) echo "ppm install $name (the agents layer's; ppm remove anfs/agents removes it)" ;;
    esac
  done < <(_agents_todo "$f")
}

post_install() {
  local f kind name done=""
  _agents_file; f="$REPLY"
  if [[ ! -f "$f" ]]; then
    ppm_fail "anfs/agents: no agents layer's setup file at $(anfs_display "$f") (the anfs-agents formula's: brew install anfs-io/tap/anfs-agents)"
    return 1
  fi
  while read -r kind name; do
    # (asked again: an earlier stack of the file may have brought it)
    _agents_there "$kind" "$name" && continue
    case "$kind" in
      stack)
        "$ANFS_DISTRO_BIN/stm" install "$name" -y </dev/null ||
          { ppm_fail "anfs/agents: stm install $name failed (above)"; return 1; } ;;
      package)
        "$ANFS_DISTRO_BIN/ppm" install -y "$name" </dev/null ||
          { ppm_fail "anfs/agents: ppm install $name failed (above)"; return 1; } ;;
    esac
    _agents_record "$kind" "$name"
    done+="${done:+, }$kind $name"
  done < <(_agents_todo "$f")
  if [[ -n "$done" ]]; then
    user_notice "the agents layer: installed $done (ppm remove anfs/agents removes them)"
  else
    user_message "the agents layer was here already: nothing more installed"
  fi
}

# A reinstall runs the remove hooks to re-link; ppm's implode removes every package and stack
# itself (anfs implode: the stacks first)
_agents_keep() { ${keep_tracker:-false} || ${ignore_by:-false}; }

pre_remove() {
  local kind name rc=0 yes=()
  _agents_record_old
  [[ -f "$AGENTS_RECORD" ]] || return 0
  if _agents_keep; then
    ${keep_tracker:-false} || rm -f "$AGENTS_RECORD"
    return 0
  fi
  ! ${CLI_OPT[yes]:-false} || yes=(-y)
  # last first: the packages after the stacks were installed, so they go first
  while read -r kind name; do
    [[ -n "$name" ]] || continue
    _agents_there "$kind" "$name" || continue
    case "$kind" in
      stack) "$ANFS_DISTRO_BIN/stm" remove "$name" ${yes[@]+"${yes[@]}"} || rc=1 ;;
      package) "$ANFS_DISTRO_BIN/ppm" remove ${yes[@]+"${yes[@]}"} "$name" || rc=1 ;;
    esac
  done < <(awk '{ l[NR] = $0 } END { for (i = NR; i > 0; i--) print l[i] }' "$AGENTS_RECORD")
  if (( rc != 0 )); then
    echo "anfs/agents: what it installed is not all removed (above); $(anfs_display "$AGENTS_RECORD") keeps the list" >&2
    return 1
  fi
  rm -f "$AGENTS_RECORD"
}
