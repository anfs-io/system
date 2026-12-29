#!/usr/bin/env bash
# anfs: long-running services of the user's: a launchd agent (macOS, gui/<uid>) or a systemd user
# unit (Linux), written (absolute paths and the install's PATH, which launchd cannot expand), not
# stowed: the pattern of the toolkit API's socket (rpc.sh, which is socket-activated and
# stays as it is). anfs/nats and anfs/anfsd's hooks write, load and remove theirs through it, and
# `anfs bus` starts, stops and asks them.
#
# A service is an associative array the caller fills, and passes by name:
#   [label]     launchd label: io.anfs.nats (~/Library/LaunchAgents/<label>.plist)
#   [unit]      systemd user unit: anfs-nats.service (~/.config/systemd/user/<unit>)
#   [desc]      what it is
#   [by]        who writes it (anfs/nats), for the header comment
#   [log]       macOS: the file stdout and stderr go to (Linux: the journal)
#   [after]     Linux: a unit it needs, Requires= and After= (anfsd: anfs-nats.service)
#   [killmode]  Linux: KillMode= (anfsd: process, so a stop leaves its runs alone)
#   [sockets]   Linux: socket units whose listening sockets it is given, Sockets= (anfsd's resident
#               toolkit API: anfs-rpc.socket anfs-rpc-write.socket, lib/anfs/rpc.sh)
# and the program's argv after it. Restart: launchd KeepAlive and ThrottleInterval 10; systemd
# Restart=on-failure, RestartSec=5. Normal priority on both: no ProcessType, Nice= or IO class,
# since anfsd's runs (an agent, its verify: and tests) inherit what the service gets.
#
# On macOS no GUI session is a warning and success (launchd loads the agent at the next login); an
# agent that was loaded and could not be loaded again after its unload is a failure (anfs-68da4). On
# Linux a unit that could not be enabled and started is a failure (exit 1, the reason on stderr):
# with no systemd user manager nothing would ever start it, and an install that said installed
# would be skipped by the next one (anfs-2y2l). Unloading is done only when this HOME's unit file exists
# (the launchd label is per user, not per HOME: a test's HOME must not unload the real one), and
# nothing is loaded, unloaded or signalled from a HOME other than the user's own with the system's
# launchctl or systemctl (paths.sh's anfs_unit_home_ok: a load refused is a failure, an unload a
# warning; the unit file is still written or deleted).
# launchctl and systemctl are called through _anfs_svc_launchctl/_systemctl, and the platform is
# _ANFS_SERVICE_OS (macos, linux) when set, so tests stub them.
#
# In a job's sandbox (ANFS_AGM_SANDBOX, agm's dowel: its own XDG homes, HOME the person's) nothing is
# written, loaded, stopped, removed, restarted or signalled (paths.sh's anfs_host_ok, anfs-xdfw1):
# the label and the unit are the host's, so it would be the live service, given the sandbox's
# environment and the job's code. Refused: its message, and 1 (anfs_service_restart: 2). The state
# (anfs_service_state, anfs_timer_state, anfs_service_units) is read as ever.
#
# Linger (Linux, anfs-bfq9): a user unit runs without a login only while systemd lingers for the
# user. Loading a unit turns it on when it is off (anfs_service_linger): loginctl (polkit's
# set-self-linger, allowed to an active session's user without a password), then sudo -n, else the
# one-line command for the person; never a prompt, never a failure. ANFS_LINGER=false (anfs.env)
# leaves it alone. What was tried is ~/.local/state/anfs/linger (anfs bus status says it). The
# package anfs/linger (anfs-fdl9a) is what turns it on, so the plan and ppm list show it (nats,
# anfsd and a session host depend on it): its install calls anfs_service_linger, its remove (and anfs
# implode) anfs_service_linger_off. Loading a unit still calls it, a no-op once linger is on.
#
# Functions only, the bash floor. Needs paths.sh.

# macos or linux
anfs_service_os() { case "${_ANFS_SERVICE_OS:-$OSTYPE}" in darwin*|macos) echo macos ;; *) echo linux ;; esac; }
_anfs_svc_launchctl() { launchctl "$@"; }
_anfs_svc_systemctl() { systemctl --user "$@"; }
ANFS_SVC_UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
ANFS_SVC_AGENT_DIR="$HOME/Library/LaunchAgents"

_anfs_svc_xml() { local s="${1//&/&amp;}"; s="${s//</&lt;}"; printf '%s' "${s//>/&gt;}"; }

# Whether this process may change <spec>: not from a job's sandbox (anfs_host_ok), its label or
# unit named. REPLY is left as it was (the callers' unit file)
_anfs_svc_host_ok() {
  [[ -n "${ANFS_AGM_SANDBOX:-}" ]] || return 0
  local -n _sn="$1"
  if [[ "$(anfs_service_os)" == macos ]]; then anfs_host_ok "${_sn[label]}"; else anfs_host_ok "${_sn[unit]}"; fi
}

# launchctl or systemctl, <spec>'s label or unit: whether this HOME may touch it (anfs_unit_home_ok)
_anfs_svc_home_ok() {
  local -n _sh="$1"
  if [[ "$(anfs_service_os)" == macos ]]; then anfs_unit_home_ok launchctl "${_sh[label]}"
  else anfs_unit_home_ok systemctl "${_sh[unit]}"
  fi
}

# The unit file of <spec> on this platform, into REPLY
anfs_service_file() {
  local -n _sf="$1"
  if [[ "$(anfs_service_os)" == macos ]]; then REPLY="$ANFS_SVC_AGENT_DIR/${_sf[label]}.plist"
  else REPLY="$ANFS_SVC_UNIT_DIR/${_sf[unit]}"
  fi
}

# The locale a service starts with, into REPLY: the host's (LANG), else the UTF-8 one each OS has:
# en_US.UTF-8 on macOS (it has no C.UTF-8 for every program), C.UTF-8 on Linux. A unit's
# environment is otherwise empty of one, and Homebrew's bash 5.3 on macOS segfaults now and then
# unwinding a `local LC_ALL=C` with no locale set (anfs-8ypbp)
anfs_service_lang() {
  REPLY="${LANG:-}"
  [[ -z "$REPLY" ]] || return 0
  if [[ "$(anfs_service_os)" == macos ]]; then REPLY=en_US.UTF-8; else REPLY=C.UTF-8; fi
}

# The environment a service starts with: PATH as installed, HOME, LANG (anfs_service_lang), the
# XDG homes that are set, and ANFS_LIB when the environment or anfs's settings name one (paths.sh:
# the library every tool finds, so a daemon and the shell use the same one; written into the unit,
# launchd reads no settings file)
_anfs_svc_env() {
  local v
  anfs_service_path
  printf '%s\t%s\n' PATH "$REPLY" HOME "$HOME"
  anfs_service_lang
  printf '%s\t%s\n' LANG "$REPLY"
  for v in XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME; do
    [[ -z "${!v:-}" ]] || printf '%s\t%s\n' "$v" "${!v}"
  done
  if anfs_conf_value anfs ANFS_LIB && [[ -n "$REPLY" ]]; then printf '%s\t%s\n' ANFS_LIB "$REPLY"; fi
}

_anfs_svc_plist() {
  local -n _sp="$1"
  shift
  local a k v
  cat <<XML
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Written by ${_sp[by]} (lib/anfs/service.sh): ${_sp[desc]}. Removed by ppm remove ${_sp[by]}; never edit -->
<plist version="1.0">
<dict>
  <key>Label</key><string>${_sp[label]}</string>
  <key>ProgramArguments</key>
  <array>
XML
  for a in "$@"; do printf '    <string>%s</string>\n' "$(_anfs_svc_xml "$a")"; done
  printf '  </array>\n  <key>EnvironmentVariables</key>\n  <dict>\n'
  while IFS=$'\t' read -r k v; do
    printf '    <key>%s</key><string>%s</string>\n' "$k" "$(_anfs_svc_xml "$v")"
  done < <(_anfs_svc_env)
  cat <<XML
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>10</integer>
  <key>StandardOutPath</key><string>$(_anfs_svc_xml "${_sp[log]}")</string>
  <key>StandardErrorPath</key><string>$(_anfs_svc_xml "${_sp[log]}")</string>
</dict>
</plist>
XML
}

# A word for ExecStart=: quoted when it has a space or a quote
_anfs_svc_word() {
  if [[ "$1" =~ ^[A-Za-z0-9_@%+=:,./-]+$ ]]; then printf '%s' "$1"
  else local s="${1//\\/\\\\}"; s="${s//\"/\\\"}"; printf '"%s"' "$s"
  fi
}

_anfs_svc_unit() {
  local -n _su="$1"
  shift
  local a k v exec=""
  for a in "$@"; do exec+="${exec:+ }$(_anfs_svc_word "$a")"; done
  printf '# Written by %s (lib/anfs/service.sh). Removed by ppm remove %s; never edit\n[Unit]\nDescription=%s\n' \
    "${_su[by]}" "${_su[by]}" "${_su[desc]}"
  if [[ -n "${_su[after]:-}" ]]; then printf 'Requires=%s\nAfter=%s\n' "${_su[after]}" "${_su[after]}"; fi
  printf '\n[Service]\nExecStart=%s\n' "$exec"
  while IFS=$'\t' read -r k v; do printf 'Environment="%s=%s"\n' "$k" "$v"; done < <(_anfs_svc_env)
  printf 'Restart=on-failure\nRestartSec=5\n'
  [[ -z "${_su[killmode]:-}" ]] || printf 'KillMode=%s\n' "${_su[killmode]}"
  [[ -z "${_su[sockets]:-}" ]] || printf 'Sockets=%s\n' "${_su[sockets]}"
  printf '\n[Install]\nWantedBy=default.target\n'
}

# Write <spec>'s unit file for <argv...> (replacing what is there)
anfs_service_write() {
  local spec="$1"
  shift
  _anfs_svc_host_ok "$spec" || return 1
  anfs_service_file "$spec"
  mkdir -p -- "${REPLY%/*}"
  if [[ "$(anfs_service_os)" == macos ]]; then _anfs_svc_plist "$spec" "$@" > "$REPLY"
  else _anfs_svc_unit "$spec" "$@" > "$REPLY"
  fi
}

# Turn systemd's linger on for this user when it is off (Linux; nothing on macOS or without
# loginctl). Never fails, never prompts. REPLY: on (it was), enabled (now), refused, optout.
# Records in $ANFS_STATE_HOME/linger one line: <result> TAB <epoch> TAB <how, or what refused>; a
# refusal recorded in the last minute is not tried again (the next hook of the same install).
# What happened is said through ppm's user_notice when a hook runs it (a note even under -q, which
# stm install runs ppm with: a changed host setting is never silent), user_message with an older
# ppm, else on stderr.
_anfs_svc_say() {
  if declare -F user_notice >/dev/null; then user_notice "$1"
  elif declare -F user_message >/dev/null; then user_message "$1"
  else echo "anfs: $1" >&2; fi
}
anfs_service_linger() {
  local user v f="$ANFS_STATE_HOME/linger" err1 err2 how="" res when now
  REPLY=on
  [[ "$(anfs_service_os)" == linux ]] && command -v loginctl >/dev/null 2>&1 || return 0
  user=$(id -un)
  v=$(loginctl show-user "$user" -p Linger --value 2>/dev/null </dev/null) || v=""
  [[ "$v" != yes ]] || return 0
  mkdir -p -- "$ANFS_STATE_HOME" 2>/dev/null || true
  printf -v now '%(%s)T' -1
  if [[ "${ANFS_LINGER:-true}" == false ]]; then
    REPLY=optout
    printf 'optout\t%s\tANFS_LINGER=false\n' "$now" > "$f" 2>/dev/null || true
    return 0
  fi
  if [[ -f "$f" ]] && IFS=$'\t' read -r res when _ < "$f" && [[ "$res" == refused && "$when" =~ ^[0-9]+$ ]] &&
     (( now - when < 60 )); then
    REPLY=refused
    return 0
  fi
  if err1=$(loginctl --no-ask-password enable-linger "$user" 2>&1 </dev/null); then how=loginctl
  elif command -v sudo >/dev/null 2>&1 && err2=$(sudo -n loginctl --no-ask-password enable-linger "$user" 2>&1 </dev/null); then how="sudo -n"
  fi
  if [[ -n "$how" ]]; then
    REPLY=enabled
    printf 'enabled\t%s\t%s\n' "$now" "$how" > "$f" 2>/dev/null || true
    _anfs_svc_say "linger enabled: the bus runs without a login ($user, $how)"
    return 0
  fi
  REPLY=refused
  err1="${err1%%$'\n'*}" err2="${err2:-no sudo}"; err2="${err2%%$'\n'*}"
  printf 'refused\t%s\tloginctl: %s; sudo -n: %s\n' "$now" "${err1:-refused}" "${err2:-refused}" > "$f" 2>/dev/null || true
  _anfs_svc_say "linger is off, so the bus stops when you log out: sudo loginctl enable-linger $user (tried: loginctl: ${err1:-refused}; sudo -n: ${err2:-refused})"
  return 0
}

# The reverse (anfs-fdl9a, anfs/linger's remove hook and anfs implode): turn linger off only when
# $ANFS_STATE_HOME/linger says anfs turned it on (enabled); on before anfs (no record, or another
# result) is left on, and ANFS_LINGER=false leaves it alone. The same tries (loginctl, sudo -n),
# else the one line for the person; never a prompt, never a failure. REPLY: kept (not anfs's to
# undo), optout, off (it is off already), disabled (now), refused. The record goes once linger is
# off; a refusal keeps it, so the next remove or implode tries again.
anfs_service_linger_off() {
  local user v f="$ANFS_STATE_HOME/linger" res="" err1 err2 how=""
  REPLY=kept
  [[ "$(anfs_service_os)" == linux ]] && command -v loginctl >/dev/null 2>&1 || return 0
  [[ -f "$f" ]] && IFS=$'\t' read -r res _ < "$f" || true
  [[ "$res" == enabled ]] || return 0
  if [[ "${ANFS_LINGER:-true}" == false ]]; then REPLY=optout; return 0; fi
  user=$(id -un)
  v=$(loginctl show-user "$user" -p Linger --value 2>/dev/null </dev/null) || v=""
  if [[ "$v" != yes ]]; then
    REPLY=off
    rm -f -- "$f"
    return 0
  fi
  if err1=$(loginctl --no-ask-password disable-linger "$user" 2>&1 </dev/null); then how=loginctl
  elif command -v sudo >/dev/null 2>&1 && err2=$(sudo -n loginctl --no-ask-password disable-linger "$user" 2>&1 </dev/null); then how="sudo -n"
  fi
  if [[ -n "$how" ]]; then
    REPLY=disabled
    rm -f -- "$f"
    _anfs_svc_say "linger disabled: anfs had turned it on ($user, $how)"
    return 0
  fi
  REPLY=refused
  err1="${err1%%$'\n'*}" err2="${err2:-no sudo}"; err2="${err2%%$'\n'*}"
  _anfs_svc_say "linger is still on (anfs turned it on): sudo loginctl disable-linger $user (tried: loginctl: ${err1:-refused}; sudo -n: ${err2:-refused})"
  return 0
}

# Whether launchd has <spec> loaded
_anfs_svc_loaded() {
  local -n _sl="$1"
  _anfs_svc_launchctl print "gui/$(id -u)/${_sl[label]}" >/dev/null 2>&1
}

# launchd: <spec>'s agent in from <plist>, out first when it is loaded (a loaded agent keeps the
# plist it was loaded with). bootout returns before the job has exited (the ui finishing its
# requests: up to launchd's ExitTimeOut, then KILL), and bootstrap is refused until it has, so a
# refused bootstrap is tried again while the old job is still there (print answers), for
# _ANFS_SVC_UNLOAD_WAIT seconds (30); then 3 tries, a second apart (anfs-68da4: `anfs ui restart`
# gave up after 2s and left the ui unloaded, saying "no GUI session?"). Not loaded before and
# refused: a warning and 0 (no GUI session: launchd loads it at the next login). Loaded before
# and refused: 1, launchctl's reason and the command that loads it, since this unloaded a running
# agent. Nothing is unloaded without the gui domain: print of the label fails there first.
_anfs_svc_reload() {
  local -n _sr2="$1"
  local f="$2" dom="gui/$(id -u)" had=false err="" tries=0 deadline
  if _anfs_svc_loaded "$1"; then
    had=true
    _anfs_svc_launchctl bootout "$dom/${_sr2[label]}" >/dev/null 2>&1 || true
  fi
  deadline=$((SECONDS + ${_ANFS_SVC_UNLOAD_WAIT:-30}))
  while :; do
    err=$(_anfs_svc_launchctl bootstrap "$dom" "$f" 2>&1 >/dev/null) && return 0
    if $had && (( SECONDS < deadline )) && _anfs_svc_loaded "$1"; then sleep 0.5; continue; fi
    (( ++tries < 3 )) || break
    sleep 1
  done
  err="${err%%$'\n'*}"
  if $had; then
    echo "anfs: could not load ${_sr2[label]} again after unloading it (launchctl: ${err:-bootstrap refused}); launchctl bootstrap $dom $(anfs_display "$f") loads it" >&2
    return 1
  fi
  echo "anfs: could not load ${_sr2[label]} (no GUI session?); it loads at the next login${err:+ (launchctl: $err)}" >&2
  return 0
}

# Load (and so start) <spec>; one already running is restarted (a new binary or config). macOS: a
# warning when it was not loaded and cannot be (no GUI session), 1 when it was loaded and could not
# be loaded again (_anfs_svc_reload). Linux: 1 when it could not be enabled or started, saying why.
anfs_service_load() {
  local -n _sv="$1"
  anfs_service_file "$1"
  [[ -f "$REPLY" ]] || { echo "anfs: no unit file for ${_sv[desc]} ($(anfs_display "$REPLY"))" >&2; return 0; }
  _anfs_svc_host_ok "$1" || return 1
  _anfs_svc_home_ok "$1" || return 1
  if [[ "$(anfs_service_os)" == macos ]]; then
    _anfs_svc_reload "$1" "$REPLY"
  else
    command -v systemctl >/dev/null 2>&1 || { echo "anfs: could not enable ${_sv[unit]}: no systemd user manager (no systemctl)" >&2; return 1; }
    if ! _anfs_svc_systemctl daemon-reload 2>/dev/null; then
      # no user manager (su -l, a provision step: anfs-2y2l): linger starts one; wait for it
      anfs_service_linger
      local try ok=""
      # enabled now, or on already (anfs/linger's install, just before: the manager may still be
      # starting, and su -l sets no XDG_RUNTIME_DIR)
      if [[ "$REPLY" == enabled ]] || { [[ "$REPLY" == on ]] && command -v loginctl >/dev/null 2>&1; }; then
        [[ -n "${XDG_RUNTIME_DIR:-}" ]] || export XDG_RUNTIME_DIR="${_ANFS_RUNTIME_PARENT:-/run/user}/$UID"
        for try in 1 2 3 4 5 6 7 8 9 10; do
          _anfs_svc_systemctl daemon-reload 2>/dev/null && { ok=1; break; }
          sleep 1
        done
      fi
      if [[ -z "$ok" ]]; then
        echo "anfs: could not enable ${_sv[unit]}: no systemd user manager (log in as the user, or sudo loginctl enable-linger $(id -un), then install again)" >&2
        return 1
      fi
    fi
    if ! _anfs_svc_systemctl enable "${_sv[unit]}" 2>/dev/null || ! _anfs_svc_systemctl restart "${_sv[unit]}" 2>/dev/null; then
      echo "anfs: could not start ${_sv[unit]} (systemctl --user status ${_sv[unit]}; journalctl --user -u ${_sv[unit]})" >&2
      return 1
    fi
    anfs_service_linger
    return 0
  fi
}

# Stop <spec> (it starts again at the next login or boot): launchd bootout, systemd stop. Only
# when this HOME's unit file exists; 1 from a job's sandbox.
anfs_service_stop() {
  local -n _st="$1"
  anfs_service_file "$1"
  [[ -f "$REPLY" ]] || return 0
  _anfs_svc_host_ok "$1" || return 1
  _anfs_svc_home_ok "$1" || return 0
  if [[ "$(anfs_service_os)" == macos ]]; then
    _anfs_svc_launchctl bootout "gui/$(id -u)/${_st[label]}" >/dev/null 2>&1 || true
  else
    _anfs_svc_systemctl stop "${_st[unit]}" >/dev/null 2>&1 || true
  fi
}

# Unload and delete <spec>'s unit file; from a job's sandbox 1, and both left as they are
anfs_service_remove() {
  local -n _sr="$1"
  anfs_service_file "$1"
  local f="$REPLY"
  [[ -f "$f" ]] || return 0
  _anfs_svc_host_ok "$1" || return 1
  _anfs_svc_home_ok "$1" || { rm -f -- "$f"; return 0; }
  if [[ "$(anfs_service_os)" == macos ]]; then
    _anfs_svc_launchctl bootout "gui/$(id -u)/${_sr[label]}" >/dev/null 2>&1 || true
    rm -f -- "$f"
  else
    _anfs_svc_systemctl disable --now "${_sr[unit]}" >/dev/null 2>&1 || true
    rm -f -- "$f"
    _anfs_svc_systemctl daemon-reload >/dev/null 2>&1 || true
    anfs_unit_dir_prune "$ANFS_SVC_UNIT_DIR"
  fi
  return 0
}

# Send a POSIX signal to <spec>'s process: anfs_service_kill <spec> HUP
anfs_service_kill() {
  local -n _sg="$1"
  _anfs_svc_host_ok "$1" || return 1
  _anfs_svc_home_ok "$1" || return 1
  if [[ "$(anfs_service_os)" == macos ]]; then
    _anfs_svc_launchctl kill "$2" "gui/$(id -u)/${_sg[label]}" >/dev/null 2>&1
  else
    _anfs_svc_systemctl kill -s "$2" "${_sg[unit]}" >/dev/null 2>&1
  fi
}

# <spec>'s state into REPLY: "running <pid>", "loaded" (not running), "not loaded", or
# "not installed" (no unit file in this HOME)
anfs_service_state() {
  local -n _ss="$1"
  local out pid="" state=""
  anfs_service_file "$1"
  [[ -f "$REPLY" ]] || { REPLY="not installed"; return 0; }
  if [[ "$(anfs_service_os)" == macos ]]; then
    out=$(_anfs_svc_launchctl print "gui/$(id -u)/${_ss[label]}" 2>/dev/null) || { REPLY="not loaded"; return 0; }
    [[ "$out" =~ [[:space:]]pid\ =\ ([0-9]+) ]] && pid="${BASH_REMATCH[1]}"
  else
    out=$(_anfs_svc_systemctl show -p ActiveState -p MainPID "${_ss[unit]}" 2>/dev/null) || { REPLY="not loaded"; return 0; }
    [[ "$out" =~ ActiveState=([a-z-]+) ]] && state="${BASH_REMATCH[1]}"
    [[ "$out" =~ MainPID=([0-9]+) ]] && pid="${BASH_REMATCH[1]}"
    [[ "$pid" != 0 ]] || pid=""
    [[ "$state" == active || "$state" == activating || "$state" == reloading ]] || pid=""
    [[ -n "$state" && "$state" != inactive || -n "$pid" ]] || { REPLY="not loaded"; return 0; }
  fi
  if [[ -n "$pid" ]]; then REPLY="running $pid"; else REPLY="loaded"; fi
}

# --- Timers (anfs-c1d9b) -------------------------------------------------------------------------
# A timer runs its program every [every] seconds, each run to its end (never kept alive): a launchd
# agent with StartInterval (macOS: a run missed while asleep runs at the wake), a oneshot systemd
# user service and its timer (Linux: the [unit]'s name with .timer, OnBootSec and
# OnUnitActiveSec). The same spec as a service's ([label], [unit], [desc], [by], [log]) plus
# [every]; anfs/updates's is the first (its install writes and loads it, its remove takes it away).
# On Linux it runs without a login only while linger is on (anfs/linger, which the bus brings).

# The file that says a timer is installed, into REPLY: the plist, or the .timer unit
anfs_timer_file() {
  local -n _tf="$1"
  if [[ "$(anfs_service_os)" == macos ]]; then REPLY="$ANFS_SVC_AGENT_DIR/${_tf[label]}.plist"
  else REPLY="$ANFS_SVC_UNIT_DIR/${_tf[unit]%.service}.timer"
  fi
}

# Write <spec>'s timer for <argv...> (replacing what is there)
anfs_timer_write() {
  local spec="$1" a k v exec=""
  local -n _tw="$1"
  shift
  [[ "${_tw[every]:-}" =~ ^[1-9][0-9]*$ ]] || { echo "anfs: ${_tw[desc]}: a timer needs [every] (seconds)" >&2; return 1; }
  _anfs_svc_host_ok "$spec" || return 1
  anfs_timer_file "$spec"
  mkdir -p -- "${REPLY%/*}"
  if [[ "$(anfs_service_os)" == macos ]]; then
    {
      cat <<XML
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Written by ${_tw[by]} (lib/anfs/service.sh): ${_tw[desc]}. Removed by ppm remove ${_tw[by]}; never edit -->
<plist version="1.0">
<dict>
  <key>Label</key><string>${_tw[label]}</string>
  <key>ProgramArguments</key>
  <array>
XML
      for a in "$@"; do printf '    <string>%s</string>\n' "$(_anfs_svc_xml "$a")"; done
      printf '  </array>\n  <key>EnvironmentVariables</key>\n  <dict>\n'
      while IFS=$'\t' read -r k v; do
        printf '    <key>%s</key><string>%s</string>\n' "$k" "$(_anfs_svc_xml "$v")"
      done < <(_anfs_svc_env)
      cat <<XML
  </dict>
  <key>StartInterval</key><integer>${_tw[every]}</integer>
  <key>RunAtLoad</key><false/>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$(_anfs_svc_xml "${_tw[log]}")</string>
  <key>StandardErrorPath</key><string>$(_anfs_svc_xml "${_tw[log]}")</string>
</dict>
</plist>
XML
    } > "$REPLY"
  else
    for a in "$@"; do exec+="${exec:+ }$(_anfs_svc_word "$a")"; done
    {
      printf '# Written by %s (lib/anfs/service.sh). Removed by ppm remove %s; never edit\n[Unit]\nDescription=%s\n' \
        "${_tw[by]}" "${_tw[by]}" "${_tw[desc]}"
      printf '\n[Service]\nType=oneshot\nExecStart=%s\n' "$exec"
      while IFS=$'\t' read -r k v; do printf 'Environment="%s=%s"\n' "$k" "$v"; done < <(_anfs_svc_env)
    } > "$ANFS_SVC_UNIT_DIR/${_tw[unit]}"
    printf '# Written by %s (lib/anfs/service.sh). Removed by ppm remove %s; never edit\n[Unit]\nDescription=%s (its timer)\n\n[Timer]\nOnBootSec=%ss\nOnUnitActiveSec=%ss\nAccuracySec=1min\n\n[Install]\nWantedBy=timers.target\n' \
      "${_tw[by]}" "${_tw[by]}" "${_tw[desc]}" "${_tw[every]}" "${_tw[every]}" > "$REPLY"
  fi
}

# Load <spec>'s timer (one loaded is loaded again: a new plist). macOS: as anfs_service_load
# (_anfs_svc_reload). Linux: 1 when it could not be enabled, saying why
anfs_timer_load() {
  local -n _tl="$1"
  anfs_timer_file "$1"
  local f="$REPLY" timer="${_tl[unit]%.service}.timer"
  [[ -f "$f" ]] || { echo "anfs: no timer for ${_tl[desc]} ($(anfs_display "$f"))" >&2; return 0; }
  _anfs_svc_host_ok "$1" || return 1
  _anfs_svc_home_ok "$1" || return 1
  if [[ "$(anfs_service_os)" == macos ]]; then
    _anfs_svc_reload "$1" "$f"
    return
  fi
  command -v systemctl >/dev/null 2>&1 || { echo "anfs: could not enable $timer: no systemd user manager (no systemctl)" >&2; return 1; }
  if ! _anfs_svc_systemctl daemon-reload 2>/dev/null || ! _anfs_svc_systemctl enable --now "$timer" 2>/dev/null; then
    echo "anfs: could not enable $timer (systemctl --user status $timer)" >&2
    return 1
  fi
}

# Unload <spec>'s timer and delete its files (Linux: the timer and its service)
anfs_timer_remove() {
  local -n _tr="$1"
  anfs_timer_file "$1"
  local f="$REPLY" timer="${_tr[unit]%.service}.timer"
  [[ -f "$f" || -f "$ANFS_SVC_UNIT_DIR/${_tr[unit]}" ]] || return 0
  _anfs_svc_host_ok "$1" || return 1
  if ! _anfs_svc_home_ok "$1"; then
    rm -f -- "$f"
    [[ "$(anfs_service_os)" == macos ]] || rm -f -- "$ANFS_SVC_UNIT_DIR/${_tr[unit]}"
    return 0
  fi
  if [[ "$(anfs_service_os)" == macos ]]; then
    _anfs_svc_launchctl bootout "gui/$(id -u)/${_tr[label]}" >/dev/null 2>&1 || true
    rm -f -- "$f"
  else
    _anfs_svc_systemctl disable --now "$timer" >/dev/null 2>&1 || true
    rm -f -- "$f" "$ANFS_SVC_UNIT_DIR/${_tr[unit]}"
    _anfs_svc_systemctl daemon-reload >/dev/null 2>&1 || true
    anfs_unit_dir_prune "$ANFS_SVC_UNIT_DIR"
  fi
  return 0
}

# <spec>'s timer state into REPLY: "loaded", "not loaded", or "not installed" (no file in this HOME)
anfs_timer_state() {
  local -n _ts="$1"
  local out
  anfs_timer_file "$1"
  [[ -f "$REPLY" ]] || { REPLY="not installed"; return 0; }
  if [[ "$(anfs_service_os)" == macos ]]; then
    _anfs_svc_launchctl print "gui/$(id -u)/${_ts[label]}" >/dev/null 2>&1 && REPLY=loaded || REPLY="not loaded"
  else
    out=$(_anfs_svc_systemctl is-active "${_ts[unit]%.service}.timer" 2>/dev/null) || out=""
    [[ "$out" == active ]] && REPLY=loaded || REPLY="not loaded"
  fi
}

# --- The services this HOME has (anfs service list|show|restart, anfs-gptfs C) -------------------
# Every unit file service.sh wrote here, whichever package wrote it (its header names it): a
# service or a timer, by its name (io.anfs.<name> on macOS; anfs-<name>.service, or
# <name>.service, on Linux). Nothing but the unit files is read: no package is asked.
#
#   anfs_service_units          ANFS_SVCS: the names, sorted; ANFS_SVC_OF[<name>]: <id> TAB <file>
#                               TAB <by> TAB <desc> TAB <service|timer> (id: the label or unit)
#   anfs_service_spec <name> <var>
#                               a spec for <name> (the arrays above), in the associative array
#                               <var>: [label] [unit] [by] [desc]; 1 when there is no such service
#   anfs_service_restart <var>  restart it: launchd kickstart -k (bootstrapped first when not
#                               loaded), systemd restart (a timer: its .timer); 1 when it could not,
#                               the reason on stderr; refused (2) from a HOME not the user's own,
#                               and from a job's sandbox (its message on stderr)
#   anfs_service_up <var>       bring it up: launchd bootstrap when not loaded, kickstart when
#                               loaded and not running (a timer: loaded is up), systemd start (a
#                               timer: its .timer); one running is left as it is; 1 and 2 as
#                               restart's (anfs service up, anfs-r161v)
#   anfs_service_down <var>     bring it down: launchd bootout, systemd stop (a timer: its
#                               .timer); its unit file stays, so up (or the next login) brings it
#                               back; 1 and 2 as restart's (anfs service down, anfs-r161v)
#   anfs_service_now <var>      its state as anfs service list says it, into REPLY (running,
#                               waiting, stopped, not loaded, not installed), its pid into
#                               _ANFS_SVC_PID

ANFS_SVCS=() _ANFS_SVC_PID=""
declare -gA ANFS_SVC_OF=()

anfs_service_units() {
  local f line id name by desc kind n=0
  ANFS_SVCS=() ANFS_SVC_OF=()
  if [[ "$(anfs_service_os)" == macos ]]; then
    for f in "$ANFS_SVC_AGENT_DIR"/io.anfs.*.plist; do
      [[ -f "$f" ]] || continue
      by="" desc="" kind=service n=0
      while IFS= read -r line && (( n++ < 4 )); do
        [[ "$line" == *"Written by "*" (lib/anfs/service.sh)"* ]] || continue
        by="${line#*Written by }" by="${by%% (lib/anfs/service.sh)*}"
        desc="${line#*(lib/anfs/service.sh): }" desc="${desc%%. Removed by*}"
      done < "$f"
      [[ -n "$by" ]] || continue
      ! grep -q '<key>StartInterval</key>' "$f" 2>/dev/null || kind=timer
      id="${f##*/}" id="${id%.plist}" name="${id#io.anfs.}"
      ANFS_SVCS+=("$name")
      ANFS_SVC_OF[$name]="$id"$'\t'"$f"$'\t'"$by"$'\t'"$desc"$'\t'"$kind"
    done
  else
    for f in "$ANFS_SVC_UNIT_DIR"/*.service; do
      [[ -f "$f" ]] || continue
      IFS= read -r line < "$f" || continue
      [[ "$line" == "# Written by "*" (lib/anfs/service.sh)"* ]] || continue
      by="${line#\# Written by }" by="${by%% (lib/anfs/service.sh)*}"
      desc=$(sed -n 's/^Description=//p' "$f" | head -n 1)
      kind=service
      [[ ! -f "${f%.service}.timer" ]] || kind=timer
      id="${f##*/}" name="${id%.service}" name="${name#anfs-}"
      ANFS_SVCS+=("$name")
      ANFS_SVC_OF[$name]="$id"$'\t'"$f"$'\t'"$by"$'\t'"$desc"$'\t'"$kind"
    done
  fi
  if (( ${#ANFS_SVCS[@]} > 1 )); then mapfile -t ANFS_SVCS < <(printf '%s\n' "${ANFS_SVCS[@]}" | sort); fi
  return 0
}

anfs_service_spec() {
  local name="$1" id file by desc kind
  local -n _sx="$2"
  [[ -n "${ANFS_SVC_OF[$name]:-}" ]] || return 1
  IFS=$'\t' read -r id file by desc kind <<< "${ANFS_SVC_OF[$name]}"
  _sx=([by]="$by" [desc]="$desc" [kind]="$kind")
  if [[ "$(anfs_service_os)" == macos ]]; then _sx[label]="$id" _sx[unit]="anfs-$name.service"
  else _sx[unit]="$id" _sx[label]="io.anfs.$name"
  fi
}

anfs_service_restart() {
  local -n _sr2="$1"
  local out
  _anfs_svc_host_ok "$1" || return 2
  _anfs_svc_home_ok "$1" 2>/dev/null || return 2
  if [[ "$(anfs_service_os)" == macos ]]; then
    if ! _anfs_svc_launchctl print "gui/$(id -u)/${_sr2[label]}" >/dev/null 2>&1; then
      anfs_service_file "$1"
      out=$(_anfs_svc_launchctl bootstrap "gui/$(id -u)" "$REPLY" 2>&1) || { echo "${out:-launchctl bootstrap failed}" >&2; return 1; }
      return 0
    fi
    out=$(_anfs_svc_launchctl kickstart -k "gui/$(id -u)/${_sr2[label]}" 2>&1) || { echo "${out:-launchctl kickstart failed}" >&2; return 1; }
  else
    local u="${_sr2[unit]}"
    [[ "${_sr2[kind]:-}" != timer ]] || u="${u%.service}.timer"
    out=$(_anfs_svc_systemctl restart "$u" 2>&1) || { echo "${out:-systemctl restart $u failed}" >&2; return 1; }
  fi
}

anfs_service_now() {
  local -n _sw="$1"
  _ANFS_SVC_PID=""
  if [[ "${_sw[kind]:-}" == timer && "$(anfs_service_os)" == linux ]]; then
    anfs_timer_state "$1"
    [[ "$REPLY" != loaded ]] || REPLY=waiting
    return 0
  fi
  anfs_service_state "$1"
  case "$REPLY" in
    running\ *) _ANFS_SVC_PID="${REPLY#running }" REPLY=running ;;
    loaded) if [[ "${_sw[kind]:-}" == timer ]]; then REPLY=waiting; else REPLY=stopped; fi ;;
    "not loaded") ;;
    *) REPLY="not installed" ;;
  esac
}

anfs_service_up() {
  local -n _su="$1"
  local out
  _anfs_svc_host_ok "$1" || return 2
  _anfs_svc_home_ok "$1" 2>/dev/null || return 2
  anfs_service_now "$1"
  case "$REPLY" in
    running|waiting) return 0 ;;
    "not installed") echo "no unit file here" >&2; return 1 ;;
  esac
  if [[ "$(anfs_service_os)" == macos ]]; then
    if [[ "$REPLY" == "not loaded" ]]; then
      anfs_service_file "$1"
      out=$(_anfs_svc_launchctl bootstrap "gui/$(id -u)" "$REPLY" 2>&1) || { echo "${out:-launchctl bootstrap failed}" >&2; return 1; }
      return 0
    fi
    out=$(_anfs_svc_launchctl kickstart "gui/$(id -u)/${_su[label]}" 2>&1) || { echo "${out:-launchctl kickstart failed}" >&2; return 1; }
  else
    local u="${_su[unit]}"
    [[ "${_su[kind]:-}" != timer ]] || u="${u%.service}.timer"
    out=$(_anfs_svc_systemctl start "$u" 2>&1) || { echo "${out:-systemctl start $u failed}" >&2; return 1; }
  fi
}

anfs_service_down() {
  local -n _sd="$1"
  local out
  _anfs_svc_host_ok "$1" || return 2
  _anfs_svc_home_ok "$1" 2>/dev/null || return 2
  if [[ "$(anfs_service_os)" == macos ]]; then
    _anfs_svc_launchctl print "gui/$(id -u)/${_sd[label]}" >/dev/null 2>&1 || return 0
    out=$(_anfs_svc_launchctl bootout "gui/$(id -u)/${_sd[label]}" 2>&1) || { echo "${out:-launchctl bootout failed}" >&2; return 1; }
  else
    local u="${_sd[unit]}"
    [[ "${_sd[kind]:-}" != timer ]] || u="${u%.service}.timer"
    out=$(_anfs_svc_systemctl stop "$u" 2>&1) || { echo "${out:-systemctl stop $u failed}" >&2; return 1; }
  fi
}
