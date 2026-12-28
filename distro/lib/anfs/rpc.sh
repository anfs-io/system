#!/usr/bin/env bash
# anfs library: the toolkit API (anfs rpc) behind a socket, socket-activated. Nothing runs between
# connections; each connection starts one `anfs rpc` with the connection as stdin and stdout.
# Sourced by anfs/core's install.sh (post_install, post_remove) and by `anfs implode`; needs
# paths.sh. Defines functions only.
#
#   macOS  ~/Library/LaunchAgents/io.anfs.rpc.plist: TCP 127.0.0.1:$ANFS_RPC_PORT (47100),
#          launchd's inetd mode (Wait false: one process per connection, the socket on stdin and
#          stdout), running `anfs rpc --token`. Loopback is open to every local process, so the
#          first line must be {"token":"..."}; the token says the grant: token.read or token.write
#          in $ANFS_STATE_HOME/rpc (0600, made once, kept by a reinstall).
#   Linux  ~/.config/systemd/user/anfs-rpc{,-write}.socket (Accept=yes) and their @.service:
#          $XDG_RUNTIME_DIR/anfs/rpc.sock (read) and rpc-write.sock (write), mode 0600; the file
#          permissions are the check.
#
# Resident (anfs-rgori): when anfs/anfsd is installed it writes $ANFS_STATE_HOME/rpc/resident, and
# anfsd serves the API itself, one process for every connection (its internal/rpc): then on macOS
# there is no agent here (io.anfs.rpc unloaded and deleted; the tokens and the port stay, anfsd
# reads them), and on Linux the two sockets are anfsd's (Accept=no, Service=anfsd.service, each
# FileDescriptorName= its grant, no @.service), so they outlive an anfsd restart and a container's
# mount of rpc.sock stays good. anfs/anfsd's remove deletes the marker and installs this again.
#
# The unit files are written, not stowed: they hold absolute paths and the PATH the tools need,
# which launchd cannot expand. $ANFS_STATE_HOME/rpc/port is the port they were written with (pcm
# reads it). launchctl and systemctl are called through _anfs_rpc_launchctl/_systemctl so a test
# stubs them; from a HOME other than the user's own with the system's ones nothing is loaded or
# unloaded (paths.sh's anfs_unit_home_ok: the label is the user's, not a HOME's; an install is
# refused, exit 1, its files written; a remove deletes its files). From a job's sandbox
# (ANFS_AGM_SANDBOX: HOME is the person's, the label and the sockets the host's) nothing is written,
# loaded, unloaded or deleted: 1, paths.sh's anfs_host_ok saying why (anfs-xdfw1).

: "${ANFS_RPC_PORT:=47100}"
_ANFS_RPC_DIR="$ANFS_STATE_HOME/rpc"
ANFS_RPC_LABEL=io.anfs.rpc
ANFS_RPC_PLIST="$HOME/Library/LaunchAgents/$ANFS_RPC_LABEL.plist"
ANFS_RPC_UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
ANFS_RPC_UNITS="anfs-rpc.socket anfs-rpc@.service anfs-rpc-write.socket anfs-rpc-write@.service"

# A method runs in no space (anfs-0zvi6 Q12): `anfs rpc` clears ANFS_SPACE and runs from /, so the
# active space (scope.sh) is none unless the method's params name one (its space param, the
# command's --space); never the directory or the environment anfsd or the socket started in
anfs_rpc_no_space() {
  unset ANFS_SPACE
  builtin cd / 2>/dev/null || true
}

# Whether anfsd serves the API (anfs/anfsd installed: its marker)
anfs_rpc_resident() { [[ -f "$_ANFS_RPC_DIR/resident" ]]; }

# macos or linux; _ANFS_RPC_OS overrides (tests)
_anfs_rpc_os() { case "${_ANFS_RPC_OS:-$OSTYPE}" in darwin*|macos) echo macos ;; *) echo linux ;; esac; }
_anfs_rpc_launchctl() { launchctl "$@"; }
_anfs_rpc_systemctl() { systemctl --user "$@"; }

# Whether this HOME may touch the label or the sockets (anfs_unit_home_ok)
_anfs_rpc_home_ok() {
  if [[ "$(_anfs_rpc_os)" == macos ]]; then anfs_unit_home_ok launchctl "$ANFS_RPC_LABEL"
  else anfs_unit_home_ok systemctl anfs-rpc.socket
  fi
}

# token.read and token.write, 0600, each made once
anfs_rpc_tokens() {
  local g f
  mkdir -p "$_ANFS_RPC_DIR"
  chmod 700 "$_ANFS_RPC_DIR"
  for g in read write; do
    f="$_ANFS_RPC_DIR/token.$g"
    [[ -s "$f" ]] || ( umask 077; od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > "$f" )
    chmod 600 "$f"
  done
}

# The grant token $1 opens (read or write), or fails
anfs_rpc_token_grant() {
  local g f
  [[ -n "$1" ]] || return 1
  for g in read write; do
    f="$_ANFS_RPC_DIR/token.$g"
    [[ -s "$f" && "$(cat "$f")" == "$1" ]] && { echo "$g"; return 0; }
  done
  return 1
}

_anfs_rpc_xml() { local s="${1//&/&amp;}"; s="${s//</&lt;}"; printf '%s' "${s//>/&gt;}"; }

_anfs_rpc_plist() {
  cat <<XML
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Written by anfs/core (lib/anfs/rpc.sh); removed by ppm remove anfs/core and anfs implode -->
<plist version="1.0">
<dict>
  <key>Label</key><string>$ANFS_RPC_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$(_anfs_rpc_xml "${_ANFS_LIB_INSTALLED%/lib/anfs}/bin/anfs")</string>
    <string>rpc</string>
    <string>--token</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>$(anfs_service_path; _anfs_rpc_xml "$REPLY")</string>$(_anfs_rpc_lib plist)
  </dict>
  <key>Sockets</key>
  <dict>
    <key>Listener</key>
    <dict>
      <key>SockNodeName</key><string>127.0.0.1</string>
      <key>SockServiceName</key><string>$ANFS_RPC_PORT</string>
      <key>SockType</key><string>stream</string>
      <key>SockFamily</key><string>IPv4</string>
    </dict>
  </dict>
  <key>inetdCompatibility</key>
  <dict>
    <key>Wait</key><false/>
  </dict>
  <key>StandardErrorPath</key><string>$(_anfs_rpc_xml "$_ANFS_RPC_DIR/rpc.err")</string>
</dict>
</plist>
XML
}

# ANFS_LIB, when the environment or anfs's settings name one (paths.sh), as the unit's environment
# (a newline first, so nothing is written without one): the socket's anfs uses the shell's library
# Usage: _anfs_rpc_lib <plist|unit>
_anfs_rpc_lib() {
  anfs_conf_value anfs ANFS_LIB && [[ -n "$REPLY" ]] || return 0
  if [[ "$1" == plist ]]; then printf '\n    <key>ANFS_LIB</key><string>%s</string>' "$(_anfs_rpc_xml "$REPLY")"
  else printf '\nEnvironment="ANFS_LIB=%s"' "$REPLY"
  fi
}

# Usage: _anfs_rpc_socket_unit <unit name> <socket file> <grant>
_anfs_rpc_socket_unit() {
  local accept=Accept=yes
  anfs_rpc_resident && accept="Accept=no
Service=anfsd.service
FileDescriptorName=rpc-$3"
  cat <<UNIT
# Written by anfs/core (lib/anfs/rpc.sh); removed by ppm remove anfs/core and anfs implode
[Unit]
Description=anfs toolkit API ($3)

[Socket]
ListenStream=%t/anfs/$2
SocketMode=0600
DirectoryMode=0700
$accept

[Install]
WantedBy=sockets.target
UNIT
}

_anfs_rpc_service() {
  cat <<UNIT
# Written by anfs/core (lib/anfs/rpc.sh); removed by ppm remove anfs/core and anfs implode
[Unit]
Description=anfs toolkit API connection ($1)
CollectMode=inactive-or-failed

[Service]
ExecStart=${_ANFS_LIB_INSTALLED%/lib/anfs}/bin/anfs rpc --grant $1
Environment="PATH=$(anfs_service_path; printf %s "$REPLY")"$(_anfs_rpc_lib unit)
StandardInput=socket
StandardOutput=socket
StandardError=journal
UNIT
}

# Not from a job's sandbox (anfs_host_ok)
_anfs_rpc_host_ok() {
  [[ -n "${ANFS_AGM_SANDBOX:-}" ]] || return 0
  if [[ "$(_anfs_rpc_os)" == macos ]]; then anfs_host_ok "$ANFS_RPC_LABEL"; else anfs_host_ok anfs-rpc.socket; fi
}

# Write this platform's unit files (and the tokens, the port); replaces what is there
anfs_rpc_units_write() {
  _anfs_rpc_host_ok || return 1
  anfs_rpc_tokens
  printf '%s\n' "$ANFS_RPC_PORT" > "$_ANFS_RPC_DIR/port"
  if [[ "$(_anfs_rpc_os)" == macos ]]; then
    if anfs_rpc_resident; then rm -f "$ANFS_RPC_PLIST"; return 0; fi
    mkdir -p "$(dirname "$ANFS_RPC_PLIST")"
    _anfs_rpc_plist > "$ANFS_RPC_PLIST"
  else
    mkdir -p "$ANFS_RPC_UNIT_DIR"
    _anfs_rpc_socket_unit anfs-rpc rpc.sock read > "$ANFS_RPC_UNIT_DIR/anfs-rpc.socket"
    _anfs_rpc_socket_unit anfs-rpc-write rpc-write.sock write > "$ANFS_RPC_UNIT_DIR/anfs-rpc-write.socket"
    if anfs_rpc_resident; then
      rm -f "$ANFS_RPC_UNIT_DIR/anfs-rpc@.service" "$ANFS_RPC_UNIT_DIR/anfs-rpc-write@.service"
    else
      _anfs_rpc_service read > "$ANFS_RPC_UNIT_DIR/anfs-rpc@.service"
      _anfs_rpc_service write > "$ANFS_RPC_UNIT_DIR/anfs-rpc-write@.service"
    fi
  fi
}

# The per-connection instances anfs rpc's own socket started on macOS that still run (a client's
# kept connection: the ui's through gvproxy): `<this install's anfs> rpc --token` (only launchd's
# agent runs --token; anfsd's fallback is --grant), with every process under them; this install's
# only, and only when this HOME's agent was there (the caller checks). _ANFS_RPC_PS lists the
# processes (pid, ppid, command; tests: a stub, so a test never reaches a real one). The pids in
# REPLY_PIDS.
_anfs_rpc_instances() {
  REPLY_PIDS=()
  local bin="${_ANFS_LIB_INSTALLED%/lib/anfs}/bin/anfs" pid ppid cmd p more=true
  local -A mine=()
  local -a table=()
  mapfile -t table < <(${_ANFS_RPC_PS:-ps -axo pid=,ppid=,command=} 2>/dev/null)
  for p in "${table[@]}"; do
    read -r pid ppid cmd <<<"$p"
    [[ "$cmd" == "$bin rpc --token" || "$cmd" == *" $bin rpc --token" ]] && mine[$pid]=1
  done
  ((${#mine[@]})) || return 0
  while $more; do
    more=false
    for p in "${table[@]}"; do
      read -r pid ppid cmd <<<"$p"
      [[ -n "${mine[$ppid]:-}" && -z "${mine[$pid]:-}" ]] && { mine[$pid]=1; more=true; }
    done
  done
  REPLY_PIDS=("${!mine[@]}")
}

# End them, the cutover to a resident server: the old service's listener keeps its port (macOS)
# while its instances run. macOS: TERM, then KILL what is left after _ANFS_RPC_END_WAIT seconds
# (5); Linux: the instance units stopped (anfs-rpc@*, anfs-rpc-write@*: their whole cgroups).
# Their clients see the connection close and connect again, to anfsd.
anfs_rpc_instances_end() {
  _anfs_rpc_host_ok || return 1
  if [[ "$(_anfs_rpc_os)" != macos ]]; then
    command -v systemctl >/dev/null 2>&1 || return 0
    _anfs_rpc_systemctl stop 'anfs-rpc@*.service' 'anfs-rpc-write@*.service' >/dev/null 2>&1 || true
    return 0
  fi
  _anfs_rpc_instances
  ((${#REPLY_PIDS[@]})) || return 0
  local pids=("${REPLY_PIDS[@]}") n=0 p left=()
  echo "anfs: ending ${#pids[@]} process(es) of anfs rpc's own socket (their clients connect again, to anfsd)" >&2
  kill -TERM "${pids[@]}" 2>/dev/null || true
  while ((n < ${_ANFS_RPC_END_WAIT:-5} * 10)); do
    left=()
    for p in "${pids[@]}"; do kill -0 "$p" 2>/dev/null && left+=("$p"); done
    ((${#left[@]})) || return 0
    sleep 0.1
    n=$((n + 1))
  done
  kill -KILL "${left[@]}" 2>/dev/null || true
}

# Unload what is loaded (a missing job is fine), write the units, load them. Never fails: a
# machine without a launchd GUI session or a systemd user manager (ssh only, a container) gets a
# warning and the files (launchd loads the agent at the next login; on Linux, enable them by hand).
anfs_rpc_socket_install() {
  local had=false
  _anfs_rpc_host_ok || return 1
  [[ -f "$ANFS_RPC_PLIST" || -f "$ANFS_RPC_UNIT_DIR/anfs-rpc.socket" ]] && had=true
  _anfs_rpc_home_ok || { anfs_rpc_units_write; return 1; }
  anfs_rpc_socket_unload
  # resident: this HOME's old service's instances go too, so the port is anfsd's (macOS) and
  # every client is served by anfsd
  ! anfs_rpc_resident || ! $had || anfs_rpc_instances_end
  anfs_rpc_units_write
  if [[ "$(_anfs_rpc_os)" == macos ]]; then
    # resident: anfsd listens (it takes the port once this agent is out)
    ! anfs_rpc_resident || return 0
    # the old agent's bootout returns before launchd is done with it, and bootstrap is refused
    # until it is: tried again while it is still there, for _ANFS_SVC_UNLOAD_WAIT seconds (30;
    # anfs-68da4, lib/anfs/service.sh's _anfs_svc_reload)
    local err="" deadline=$((SECONDS + ${_ANFS_SVC_UNLOAD_WAIT:-30}))
    until err=$(_anfs_rpc_launchctl bootstrap "gui/$(id -u)" "$ANFS_RPC_PLIST" 2>&1 >/dev/null); do
      if $had && (( SECONDS < deadline )) &&
         _anfs_rpc_launchctl print "gui/$(id -u)/$ANFS_RPC_LABEL" >/dev/null 2>&1; then sleep 0.5; continue; fi
      echo "anfs: could not load $ANFS_RPC_LABEL (no GUI session?); it loads at the next login${err:+ (launchctl: ${err%%$'\n'*})}" >&2
      return 0
    done
  else
    command -v systemctl >/dev/null 2>&1 &&
      _anfs_rpc_systemctl daemon-reload 2>/dev/null &&
      _anfs_rpc_systemctl enable --now anfs-rpc.socket anfs-rpc-write.socket 2>/dev/null ||
      { echo "anfs: could not enable anfs-rpc.socket (no systemd user manager?); later: systemctl --user enable --now anfs-rpc.socket anfs-rpc-write.socket" >&2; return 0; }
  fi
}

# Stop listening; the files stay. Only what this HOME's unit files say is loaded is unloaded
# (the launchd label is per user, not per HOME: a test's HOME must not unload the real one).
anfs_rpc_socket_unload() {
  _anfs_rpc_host_ok || return 1
  if [[ "$(_anfs_rpc_os)" == macos ]]; then
    [[ -f "$ANFS_RPC_PLIST" ]] || return 0
    _anfs_rpc_home_ok || return 0
    _anfs_rpc_launchctl bootout "gui/$(id -u)/$ANFS_RPC_LABEL" >/dev/null 2>&1 || true
  elif [[ -f "$ANFS_RPC_UNIT_DIR/anfs-rpc.socket" ]]; then
    _anfs_rpc_home_ok || return 0
    _anfs_rpc_systemctl disable --now anfs-rpc.socket anfs-rpc-write.socket >/dev/null 2>&1 || true
  fi
}

# Unload and delete the unit files (the tokens stay: a reinstall keeps them; implode deletes
# $_ANFS_RPC_DIR with the rest of anfs's state)
anfs_rpc_socket_remove() {
  _anfs_rpc_host_ok || return 1
  anfs_rpc_socket_unload
  local u had=false
  rm -f "$ANFS_RPC_PLIST"
  for u in $ANFS_RPC_UNITS; do
    [[ -f "$ANFS_RPC_UNIT_DIR/$u" ]] && had=true
    rm -f "$ANFS_RPC_UNIT_DIR/$u"
  done
  if $had; then
    ! _anfs_rpc_home_ok 2>/dev/null || _anfs_rpc_systemctl daemon-reload >/dev/null 2>&1 || true
    anfs_unit_dir_prune "$ANFS_RPC_UNIT_DIR"
  fi
  return 0
}
