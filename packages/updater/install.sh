# anfs/updater: the updater of anfs's upgrades (anfs-zv09d, anfs-3zpg1; lib/anfs/upgrade.sh, ./anfs-updater)
#
# post_install copies this package's anfs-updater to ANFS_UPDATER_BIN, the paths register's
# lib.updater (~/.local/lib/anfs/updater/anfs-updater), a place anfs migrate never moves and no
# source holds: a copy, never a link, so no move or merge of a source changes it while it runs an
# upgrade; written beside it and renamed over it, so a run going on keeps the file it started with.
# ~/.local/bin/anfs-updater is a link to that copy. Then the copy's `service install`, its units'
# PATH the services' (anfs_service_path), never the installing shell's. A different file at the
# copy's place is kept aside first (the tool's state, kept/anfs-updater) and put back by
# post_remove. The first spike's ~/anfs-updater, when it is an anfs-updater and no run of it is
# going on, is removed (nothing is in production: no shim). post_remove runs `service remove`,
# takes the link and deletes the copy, unless it was changed since (kept, said). install_check
# says, for ppm install -n, what post_install would do. A reinstall (ppm upgrade) only copies it
# again: its service is reloaded when no run is going on.

_updater_pkg() {
  local f
  for f in paths service upgrade; do
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/$f.sh"
  done
  UPDATER_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/anfs-updater"
  anfs_path_reply tool state tool=updater || REPLY="$ANFS_STATE_HOME/tools/updater"
  UPDATER_STATE="$REPLY"
  UPDATER_LINK="$_ANFS_BIN_DIR/anfs-updater"
  # the first spike's place (anfs-r161v), before the register had one
  UPDATER_OLD="$HOME/anfs-updater"
  # the runner's own word for the OS (anfs-updater: ANFS_UPDATER_OS), service.sh's
  export ANFS_UPDATER_OS
  ANFS_UPDATER_OS=$(anfs_service_os)
}

# The checksum of <file>, into REPLY (empty when it is not there)
_updater_sum() {
  REPLY=""
  [[ -f "$1" ]] || return 0
  REPLY=$(shasum -a 256 "$1" 2>/dev/null || sha256sum "$1" 2>/dev/null) || REPLY=""
  REPLY="${REPLY%% *}"
}

# 0 when <file> is an anfs-updater (its second line, the runner's own header)
_updater_is_one() {
  [[ -f "$1" && ! -L "$1" ]] && sed -n 2p "$1" 2>/dev/null | grep -q '^# anfs-updater: runs an anfs upgrade'
}

# 0 when the copy's place is inside a source's checkout (the sources' directory, or a link into it)
_updater_in_source() {
  local dir src
  dir=$(dirname "$ANFS_UPDATER_BIN")
  while [[ ! -d "$dir" && "$dir" == /* && "$dir" != / ]]; do dir=$(dirname "$dir"); done
  dir=$(anfs_canon "$dir") || return 1
  src=$(anfs_canon "$_ANFS_SOURCES_DIR") || return 1
  [[ "$dir" == "$src" || "$dir" == "$src"/* ]]
}

# What is at ~/.local/bin/anfs-updater, into REPLY: none, ours (a link, or an anfs-updater), or other
_updater_link_state() {
  REPLY=none
  [[ -e "$UPDATER_LINK" || -L "$UPDATER_LINK" ]] || return 0
  REPLY=other
  if [[ -L "$UPDATER_LINK" ]] || _updater_is_one "$UPDATER_LINK"; then REPLY=ours; fi
}

# 0 when a run of the old ~/anfs-updater is going on (its lock's holder alive)
_updater_old_running() {
  local pid
  pid=$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/anfs-updater/lock/pid" 2>/dev/null) || return 1
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}

install_check() {
  _updater_pkg
  local how="a launchd agent (io.anfs-updater)" was="" old=""
  [[ "$ANFS_UPDATER_OS" == macos ]] || how="systemd user units (anfs-updater.service and .path)"
  [[ ! -f "$ANFS_UPDATER_BIN" ]] || cmp -s "$UPDATER_SRC" "$ANFS_UPDATER_BIN" || was="; the $(anfs_display "$ANFS_UPDATER_BIN") there now kept aside, put back by its remove"
  if _updater_is_one "$UPDATER_OLD"; then
    if _updater_old_running; then old="; $(anfs_display "$UPDATER_OLD") kept while its run goes on"
    else old="; the old $(anfs_display "$UPDATER_OLD") removed"
    fi
  fi
  echo "$(anfs_display "$ANFS_UPDATER_BIN") (a copy; $(anfs_display "$UPDATER_LINK") links to it), and $how that runs it at login and when anfs upgrade hands it a plan$was$old (ppm remove anfs/updater takes it away)"
}

post_install() {
  _updater_pkg
  local dest="$ANFS_UPDATER_BIN" dir
  dir=$(dirname "$dest")
  if _updater_in_source; then
    ppm_fail "anfs/updater: $(anfs_display "$dest") is inside a source's checkout: its copy is never there (anfs path show updater)"
    return
  fi
  _updater_link_state
  if [[ "$REPLY" == other ]]; then
    ppm_fail "anfs/updater: $(anfs_display "$UPDATER_LINK") is there and is no anfs-updater: move it away, then install again"
    return
  fi
  mkdir -p -- "$UPDATER_STATE" "$dir" "${UPDATER_LINK%/*}" || { ppm_fail "anfs/updater: $(anfs_display "$dir") could not be made"; return; }
  if [[ -f "$dest" && ! -f "$UPDATER_STATE/installed" ]] && ! cmp -s "$UPDATER_SRC" "$dest"; then
    mkdir -p -- "$UPDATER_STATE/kept"
    cp -p -- "$dest" "$UPDATER_STATE/kept/anfs-updater" || { ppm_fail "anfs/updater: $(anfs_display "$dest") could not be kept aside"; return; }
  fi
  if ! { cp -- "$UPDATER_SRC" "$dest.new.$$" && chmod 755 "$dest.new.$$" && mv -f -- "$dest.new.$$" "$dest"; }; then
    rm -f -- "$dest.new.$$"
    ppm_fail "anfs/updater: $(anfs_display "$dest") could not be written"
    return
  fi
  _updater_sum "$dest"; printf '%s\n' "$REPLY" > "$UPDATER_STATE/installed"
  ln -sfn -- "$dest" "$UPDATER_LINK" || { ppm_fail "anfs/updater: $(anfs_display "$UPDATER_LINK") could not be made"; return; }
  # its units' PATH: the services' (core's units' too), never this shell's
  local out upath
  anfs_service_path; upath="$REPLY"
  if ! out=$(ANFS_UPDATER_PATH="$upath" "$dest" service install </dev/null 2>&1); then
    ppm_fail "anfs/updater: its service could not be put on: ${out##*$'\n'}"
    return
  fi
  # the first spike's ~/anfs-updater: gone, once the service names the copy (a run of it going on
  # keeps it, said)
  local old=""
  if _updater_is_one "$UPDATER_OLD"; then
    if _updater_old_running; then old="; $(anfs_display "$UPDATER_OLD") kept while its run goes on: remove it after"
    elif rm -f -- "$UPDATER_OLD"; then old="; the old $(anfs_display "$UPDATER_OLD") removed"
    fi
  fi
  user_notice "the updater is on ($(anfs_display "$dest"), $(anfs_display "$UPDATER_LINK")): anfs upgrade and anfs upgrade --tonight hand it their steps; ${out##*: }$old"
}

post_remove() {
  # a reinstall: post_install copies it again
  ! ${keep_tracker:-false} || return 0
  _updater_pkg
  local dest="$ANFS_UPDATER_BIN" out was
  [[ -f "$UPDATER_STATE/installed" ]] || return 0
  if [[ -x "$dest" ]] && ! out=$("$dest" service remove </dev/null 2>&1); then
    ppm_fail "anfs/updater: its service stays: ${out##*$'\n'}"
    return
  fi
  [[ ! -L "$UPDATER_LINK" || "$(readlink -- "$UPDATER_LINK")" != "$dest" ]] || rm -f -- "$UPDATER_LINK"
  was=$(cat "$UPDATER_STATE/installed" 2>/dev/null)
  _updater_sum "$dest"
  if [[ -f "$UPDATER_STATE/kept/anfs-updater" ]]; then
    mv -f -- "$UPDATER_STATE/kept/anfs-updater" "$dest"
    rmdir -- "$UPDATER_STATE/kept" 2>/dev/null || true
    user_notice "the updater is off: $(anfs_display "$dest") is the one that was there before again"
  elif [[ -n "$REPLY" && "$REPLY" != "$was" ]]; then
    user_notice "the updater is off; $(anfs_display "$dest") was changed since its install: kept"
  else
    rm -f -- "$dest"
    rmdir -- "$(dirname "$dest")" 2>/dev/null || true
    user_notice "the updater is off ($(anfs_display "$dest") removed; its logs stay in ~/.local/state/anfs-updater)"
  fi
  rm -f -- "$UPDATER_STATE/installed"
}
