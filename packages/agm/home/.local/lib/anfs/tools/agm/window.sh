# agm: a terminal window on this desktop for a person who has none open (rugby, anfs-0pksx): agm
# session open (a session joined: agm session attach) and agm harness login (a harness's sign-in),
# which the ui's Open in Terminal and Sign in run through the toolkit API. Sourced by agm.
#
# macOS: a script in agm's state (windows/<name>.command, the person's alone: 0700), opened with
# Terminal (open -a Terminal): no Apple Events, so no automation prompt for the service that runs
# it. Linux: the desktop's terminal (x-terminal-emulator, else gnome-terminal, konsole, xterm) when
# there is a desktop (DISPLAY or WAYLAND_DISPLAY); none is 69, with the command to run instead.
# The script runs the command, then says it is done: the window stays for the person to read.

# The command line of argv words, quoted for bash, into REPLY
_agm_window_line() {
  local w q
  REPLY=""
  for w in "$@"; do printf -v q '%q' "$w"; REPLY+="${REPLY:+ }$q"; done
}

# The desktop's terminal on Linux, into REPLY; 1 when there is none
_agm_window_terminal() {
  local t
  [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] || return 1
  for t in x-terminal-emulator gnome-terminal konsole xterm; do
    command -v "$t" >/dev/null 2>&1 && { REPLY="$t"; return 0; }
  done
  return 1
}

# A window running argv, its script named <name> (a-z 0-9 - _); 69 when this desktop has none
_agm_window() {
  local name="$1" line f t
  shift
  [[ "$name" =~ ^[a-z0-9][a-z0-9_-]{0,63}$ ]] || anfs_fail 64 "no window can be named $name"
  _agm_window_line "$@"; line="$REPLY"
  case "$(uname -s)" in
    Darwin)
      f="$ANFS_AGM_STATE_HOME/windows/$name.command"
      mkdir -p -- "${f%/*}" && chmod 700 "${f%/*}"
      printf '#!/usr/bin/env bash\n# agm: %s (agm session open, agm harness login)\nclear\n%s\nprintf "\\nDone: you can close this window.\\n"\n' \
        "$name" "$line" > "$f.tmp" && chmod 700 "$f.tmp" && mv -f -- "$f.tmp" "$f"
      open -a Terminal "$f" </dev/null >/dev/null 2>&1 || anfs_fail 1 "Terminal could not open $(anfs_display "$f")"
      ;;
    *)
      _agm_window_terminal || anfs_fail 69 "no desktop terminal here: run it in a terminal: $line"
      t="$REPLY"
      case "$t" in
        gnome-terminal) setsid "$t" -- bash -c "$line; printf '\\nDone: you can close this window.\\n'; read -r" </dev/null >/dev/null 2>&1 & ;;
        *) setsid "$t" -e bash -c "$line; printf '\\nDone: you can close this window.\\n'; read -r" </dev/null >/dev/null 2>&1 & ;;
      esac
      ;;
  esac
}

# The plan and the run: a row, <thing> run, the window's command line in its detail; -n stops at
# the plan (a command declared --changes), else the window opens, named <name>. No question: a
# window is no change to undo. Usage: _agm_window_plan <thing> <name> <argv...>
_agm_window_plan() {
  local thing="$1" name="$2"
  shift 2
  _agm_window_line "$@"
  anfs_change "$thing" run plan "a terminal window running $REPLY"
  anfs_changes_plan "Would open a terminal window for $thing"
  _agm_window "$name" "$@"
  anfs_change "$thing" run done "a terminal window: $REPLY"
  anfs_changes_end "Opened a terminal window for $thing"
}
