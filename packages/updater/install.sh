# anfs/updater: the updater of anfs's upgrades (anfs-zv09d; lib/anfs/upgrade.sh, ./anfs-updater)
#
# post_install copies this package's anfs-updater to ANFS_UPDATER_BIN (~/anfs-updater; a copy, never a
# link: no move or merge of a source changes it while it runs an upgrade; written beside it and
# renamed over it, so a run going on keeps the file it started with), then runs its `service
# install`. A different file there is kept aside first (the tool's state, kept/anfs-updater) and
# put back by post_remove; post_remove runs `service remove` and deletes the copy, unless it was
# changed since (kept, said). install_check says, for ppm install -n, what post_install would do.
# A reinstall (ppm upgrade) only copies it again: its service is reloaded when no run is going on.

_updater_pkg() {
  local f
  for f in paths service upgrade; do
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/$f.sh"
  done
  UPDATER_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/anfs-updater"
  anfs_path_reply tool state tool=updater || REPLY="$ANFS_STATE_HOME/tools/updater"
  UPDATER_STATE="$REPLY"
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

install_check() {
  _updater_pkg
  local how="a launchd agent (io.anfs-updater)"
  [[ "$ANFS_UPDATER_OS" == macos ]] || how="systemd user units (anfs-updater.service and .path)"
  local was=""
  [[ ! -f "$ANFS_UPDATER_BIN" ]] || cmp -s "$UPDATER_SRC" "$ANFS_UPDATER_BIN" || was="; the $(anfs_display "$ANFS_UPDATER_BIN") there now kept aside, put back by its remove"
  echo "$(anfs_display "$ANFS_UPDATER_BIN") (a copy), and $how that runs it at login and when anfs upgrade hands it a plan$was (ppm remove anfs/updater takes it away)"
}

post_install() {
  _updater_pkg
  local dest="$ANFS_UPDATER_BIN" dir
  dir=$(dirname "$dest")
  mkdir -p -- "$UPDATER_STATE" "$dir" || { ppm_fail "anfs/updater: $(anfs_display "$UPDATER_STATE") could not be made"; return; }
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
  local out
  if ! out=$("$dest" service install </dev/null 2>&1); then
    ppm_fail "anfs/updater: its service could not be put on: ${out##*$'\n'}"
    return
  fi
  user_notice "the updater is on ($(anfs_display "$dest")): anfs upgrade --now and --tonight hand it their steps; ${out##*: }"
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
    user_notice "the updater is off ($(anfs_display "$dest") removed; its logs stay in ~/.local/state/anfs-updater)"
  fi
  rm -f -- "$UPDATER_STATE/installed"
}
