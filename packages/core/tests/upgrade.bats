#!/usr/bin/env bats
# lib/anfs/upgrade.sh: anfs upgrade, keeping a host up to date (anfs-c1d9b, anfs-x3638). The
# settings (anfs updates show and set: machine.yml's updates:, its defaults, a value not valid); the
# check (anfs from a checkout: its upstream's release.yml and notes; a source behind; ppm's plan)
# and from Homebrew (brew update, the tap's formula); -n and its rows; --tonight and --cancel (the
# timer needed); the upgrade (anfs upgrade -y): the steps in order, the
# events, the callbacks (a before hook that fails stops it), a failure's way back (the source back
# at its commit, the packages installed again, Homebrew's formulas kept); the steps handed to the
# updater (anfs/updater: refused without it, one run at a time); the timer's tick (the window, a
# window missed, the updater gone, a check due and the person told once).
#
# A temp HOME with its XDG homes inside. The core source is a clone of a local upstream whose
# distro/ links this checkout's bin/anfs and lib/, so anfs runs "from a checkout" of it; ppm and
# stm in it, brew, launchctl and the notifier are stubs; the updater is a stub whose submit runs the
# plan at once with this checkout's runner (packages/updater/anfs-updater; no services here, so its
# down and up have nothing to do). Never the real machine.
#   bats packages/core/tests/upgrade.bats </dev/null

load not

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR "${!ANFS_NOTIFY@}" "${!ANFS_UPGRADE@}" AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  KERNEL="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)"
  export HOME="$T/home"
  CFG="$HOME/.config" STATE="$HOME/.local/state" STUB="$T/stub"
  SRC="$HOME/.local/share/anfs/sources/acme/anfs"
  mkdir -p "$CFG/anfs" "$HOME/.local/bin" "$STUB" "$T/bin" "$T/sys" "$T/run"
  ln -s "$KERNEL/packages/core/home/.config/anfs/anfs.env" "$CFG/anfs/anfs.env"
  for c in bash env sh cat date mkdir dirname basename readlink awk sed grep tr head tail wc sort cut uname yq jq ln rm mv cp chmod mktemp git stat id touch paste perl comm sleep printf; do
    p=$(command -v "$c" 2>/dev/null) && ln -sf "$p" "$T/sys/$c"
  done
  # the upstream of the core source: distro/ links this checkout's anfs and library, ppm and stm
  # are stubs (their answers in $STUB)
  UP="$T/up"
  mkdir -p "$UP/distro/bin" "$UP/distro/lib" "$UP/releases/anfs" "$UP/docs/releases"
  ln -s "$KERNEL/distro/bin/anfs" "$UP/distro/bin/anfs"
  # its library: this checkout's, less its VERSION (anfs's version: the upstream's own, 0.51.0)
  mkdir -p "$UP/distro/lib/anfs"
  for f in "$KERNEL/distro/lib/anfs/"*; do [[ "${f##*/}" == VERSION ]] || ln -s "$f" "$UP/distro/lib/anfs/"; done
  echo 0.51.0 > "$UP/distro/lib/anfs/VERSION"
  ln -s "$KERNEL/distro/lib/ppm" "$UP/distro/lib/ppm"
  stub_ppm "$UP/distro/bin/ppm"
  printf '#!/bin/sh\necho "stm $*" >> "$STUB/calls"\n[ "$1" != --version ] || echo "stm 0"\n' > "$UP/distro/bin/stm"
  chmod +x "$UP/distro/bin/stm"
  echo 'version: 0.51.0' > "$UP/releases/anfs/release.yml"
  git -C "$UP" init -q -b main
  git -C "$UP" add -A
  git -C "$UP" -c user.name=t -c user.email=t@t commit -qm "anfs 0.51.0"
  git clone -q "file://$UP" "$SRC"
  printf 'organizations:\n  acme:\n    sources:\n      anfs: {origin: "file://%s"}\n' "$UP" > "$CFG/anfs/machine.yml"
  echo '[{"package":"acme/foo","version":"1.0"}]' > "$STUB/list.json"
  echo '{"packages":[],"software":[]}' > "$STUB/plan.json"
  # launchctl: says what it was asked (the timer's unit file is what the test writes)
  printf '#!/bin/sh\necho "launchctl $*" >> "$STUB/calls"\n' > "$T/bin/launchctl"
  # a callback handler: its arguments into calls, exit $STUB/hook-rc
  printf '#!/bin/sh\necho "hook $*" >> "$STUB/calls"\nexit "$(cat "$STUB/hook-rc" 2>/dev/null || echo 0)"\n' > "$T/bin/uphook"
  # the updater (anfs/updater): its service on while $STUB/updater-on is there; submit runs the
  # plan at once with this checkout's runner, follow is the runner's (the newest run's log, its exit)
  cat > "$T/bin/anfs-updater" <<S
#!/usr/bin/env bash
echo "updater \$*" >> "\$STUB/calls"
case "\$1" in
  service) [ "\$2" = status ] && [ -f "\$STUB/updater-on" ] ;;
  submit) cp "\$2" "\$STUB/plan"; bash "$KERNEL/packages/updater/anfs-updater" run "\$2" > "\$STUB/updater.out" 2>&1; echo \$? > "\$STUB/updater.rc"; echo r1 ;;
  follow) bash "$KERNEL/packages/updater/anfs-updater" follow ;;
esac
S
  touch "$STUB/updater-on"
  chmod +x "$T/bin/"*
  EVENTS="$STATE/anfs/events/machine"
  UPS="$STATE/anfs/upgrade"
}

# The stub ppm at <path>: upgrade -n --json says $STUB/plan.json; upgrade exits $STUB/upgrade-rc,
# the package's version raised first; list --json says $STUB/list.json; the rest is logged
stub_ppm() {
  cat > "$1" <<'STUB'
#!/bin/sh
echo "ppm $*" >> "$STUB/calls"
case "$*" in
  "--version") echo "ppm 0" ;;
  "upgrade -n --json") cat "$STUB/plan.json" ;;
  "upgrade")
    echo '[{"package":"acme/foo","version":"1.1"}]' > "$STUB/list.json"
    [ ! -f "$STUB/dirty" ] || echo changed >> "$(cat "$STUB/dirty")"
    exit "$(cat "$STUB/upgrade-rc" 2>/dev/null || echo 0)" ;;
  "list --json") cat "$STUB/list.json" ;;
esac
STUB
  chmod +x "$1"
}

# A new release upstream: release.yml and its VERSION 0.52.0, and its notes
release() {
  printf -- '# anfs 0.52.0\n\n## Done\n\n- One thing (anfs-aaaaa)\n- Another (anfs-bbbbb)\n' > "$UP/docs/releases/0-52.md"
  echo 'version: 0.52.0' > "$UP/releases/anfs/release.yml"
  echo 0.52.0 > "$UP/distro/lib/anfs/VERSION"
  git -C "$UP" add -A
  git -C "$UP" -c user.name=t -c user.email=t@t commit -qm "anfs 0.52.0"
}

# anfs from the core source's checkout, in the temp HOME; VAR=value words first
t() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  cd "$HOME"
  run --separate-stderr env -i LANG="$LANG" _ANFS_MACHINE_DEFAULT= ANFS_LIB="${LIBDIR:-$SRC/distro/lib/anfs}" HOME="$HOME" \
    PATH="$T/bin:$T/sys" TMPDIR="$T" ANFS_GITHUB="file://$T/none" \
    XDG_CONFIG_HOME="$CFG" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$STATE" \
    XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" ANFS_EVENT_LOG=off USER=tester STUB="$STUB" \
    _ANFS_SERVICE_OS=macos ANFS_UPDATER_BIN="$T/bin/anfs-updater" ANFS_UPDATER_ANFS="${BIN:-$SRC/distro/bin}/anfs" ANFS_NOTIFY_CMD='printf "%s|%s\n" "$ANFS_NOTIFY_TITLE" "$ANFS_NOTIFY_MESSAGE" >> "$STUB/notified"' \
    "${vars[@]}" "${BIN:-$SRC/distro/bin}/anfs" "$@"
}

# The timer installed: its unit file where anfs/updates writes it (macOS)
timer_on() {
  mkdir -p "$HOME/Library/LaunchAgents"
  echo '<plist/>' > "$HOME/Library/LaunchAgents/io.anfs.updates.plist"
}

# A handler of anfs's callbacks (the layers' hooks) registered for <callback...> (none: every one)
hook_on() {
  mkdir -p "$STATE/anfs/callbacks"
  if [[ $# -eq 0 ]]; then echo 'test/hook: uphook' > "$STATE/anfs/callbacks/anfs.yml"
  else printf 'test/hook: {handler: uphook, on: [%s]}\n' "$(IFS=,; echo "$*")" > "$STATE/anfs/callbacks/anfs.yml"
  fi
}

# The upgrade's events, in order (source.pulled, the source pull's, left out)
events() { cat "$EVENTS"/*.jsonl 2>/dev/null | jq -r '.type | sub("^io.anfs."; "") | select(startswith("upgrade."))' | paste -sd ' ' -; }

@test "updates show: core's defaults, each value's layer; machine.yml's over them" {
  t updates show
  [ "$status" -eq 0 ]
  [[ "$output" == *"Check: daily (core's default)"* ]] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"Download: false (core's default)"* ]]
  [[ "$output" == *"Install: ask (core's default)"* ]]
  [[ "$output" == *"Notify: false (core's default)"* ]]
  yq -i '.updates = {"check": "weekly", "window": "02:30-04:00"}' "$CFG/anfs/machine.yml"
  t updates show --json
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.check, .download, .install, .window, .notify]' <<< "$output")" = '["weekly",false,"ask","02:30-04:00",false]' ] || { echo "$output"; false; }
  [ "$(jq -r '.layers.check' <<< "$output")" = machine ]
  [ "$(jq -r '.layers.download' <<< "$output")" = default ]
  [ "$(jq -r '.put_off' <<< "$output")" = 0 ]
  # no check yet: the anfs running, nothing available
  [ "$(jq -r '"\(.version)|\(.available)"' <<< "$output")" = "0.51.0|null" ] || { echo "$output"; false; }
}

@test "a value not valid, an unknown key: warned, the default used (the safe one)" {
  yq -i '.updates = {"check": "monthly", "download": "yes", "frob": 1}' "$CFG/anfs/machine.yml"
  t updates show
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"updates: has no frob (its keys: check, download, install, window, notify and development)"* ]] || { echo "$stderr"; false; }
  [[ "$stderr" == *"updates.check: monthly is not never, hourly, daily, weekly or a schedule"*"the default (daily) is used"* ]]
  [[ "$stderr" == *"updates.download: yes is not true or false; the default (false) is used"* ]]
  t updates show --json
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.check, .download, .install, .window, .notify]' <<< "$output")" = '["daily",false,"ask","03:00",false]' ] || { echo "$output"; echo "$stderr"; false; }
}

@test "updates set writes machine.yml's updates: (checked first; KEY= the default again); -n changes nothing" {
  t updates set -n download=true window=01:00
  [ "$status" -eq 0 ]
  [[ "$output" == *"download"*"update"*"plan"*"false → true"* ]] || { echo "$output"; false; }
  [ "$(yq '.updates' "$CFG/anfs/machine.yml")" = null ]
  t updates set download=true window=01:00
  [ "$status" -eq 0 ]
  [[ "$output" == *"window"*"update"*"done"*"03:00 → 01:00"* ]] || { echo "$output"; false; }
  [[ "$output" == *"next: anfs updates set download= window="* ]]
  [ "$(yq -o json -I0 '.updates' "$CFG/anfs/machine.yml")" = '{"download":true,"window":"01:00"}' ]
  [ "$(yq -r '.organizations.acme.sources.anfs.origin' "$CFG/anfs/machine.yml")" = "file://$UP" ]
  t updates set check=fortnightly
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"check: fortnightly is not never, hourly, daily, weekly or a schedule"* ]]
  t updates set colour=blue
  [ "$status" -eq 64 ]
  t updates set install=now
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"install: now is not ask or tonight"* ]]
  t updates set download= window=
  [ "$status" -eq 0 ]
  [ "$(yq '.updates' "$CFG/anfs/machine.yml")" = null ]
  # --policy and --set are gone (no aliases)
  t upgrade --policy
  [ "$status" -eq 64 ]
  t upgrade --set download=true
  [ "$status" -eq 64 ]
  t upgrade --now
  [ "$status" -eq 64 ]
}

@test "the check from a checkout: anfs's upstream release and its notes, the source behind, ppm's plan" {
  release
  echo '{"packages":[{"package":"acme/foo","status":"outdated","version":"1.0","latest":"1.1"}],"software":[{"software":"podman","status":"outdated","kind":"brew","version":"5.6","latest":"5.7","packages":["acme/podman"]}]}' > "$STUB/plan.json"
  t upgrade -n --fetch
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs"*"update"*"plan"*"0.51.0 → 0.52.0 (acme/anfs: 2 changes (docs/releases/0-52.md))"* ]] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"  - One thing (anfs-aaaaa)"* ]]
  [[ "$output" == *"acme/anfs"*"update"*"plan"*"1 commit"* ]]
  [[ "$output" == *"  - anfs 0.52.0"* ]]
  [[ "$output" == *"acme/foo"*"update"*"plan"*"1.0 → 1.1 (package)"* ]]
  [[ "$output" == *"podman"*"update"*"plan"*"5.6 → 5.7 (brew, acme/podman)"* ]]
  [[ "$output" == *"Would upgrade: anfs 0.52.0, 1 source, 1 package, 1 software; nothing is changed (-n)"* ]]
  [[ "$output" == *"next: anfs upgrade   # or anfs upgrade --tonight"* ]]
  # nothing installed: the checkout where it was
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.51.0" ]
  [ "$(cut -f1,2 "$UPS/ready.tsv" | tr '\t' : | paste -sd ' ' -)" = "anfs:anfs brew:podman package:acme/foo source:acme/anfs" ]
  # the ui's read: the rows, then the result (anfs's notes in it)
  t upgrade -n --json
  [ "$status" -eq 0 ]
  [ "$(jq -r 'select(.item == "anfs") | "\(.change) \(.status) \(.kind)"' <<< "$output")" = "update plan anfs" ] || { echo "$output"; echo "$stderr"; false; }
  [ "$(jq -r 'select(.result) | .result.notes | join("; ")' <<< "$output")" = "One thing (anfs-aaaaa); Another (anfs-bbbbb)" ]
  [ "$(jq -r 'select(.result) | "\(.result.version) \(.result.available) \(.result.ready)"' <<< "$output")" = "0.51.0 0.52.0 4" ]
  [ "$(jq -r 'select(.summary) | .exit' <<< "$output")" = 0 ]
  # and the settings' read says it too (the ui's banner): the anfs running, the release found
  t updates show --json
  [ "$(jq -r '"\(.version) \(.available) \(.ready)"' <<< "$output")" = "0.51.0 0.52.0 4" ] || { echo "$output"; false; }
}

@test "upgrade.available once per new set; -n fetches nothing" {
  t ANFS_EVENT_LOG=on upgrade -n --fetch
  [ "$(events)" = "" ]
  release
  t upgrade -n
  [ "$status" -eq 0 ]
  [[ "$output" == "Nothing to upgrade: this host is up to date (checked "*"; nothing is changed (-n)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"next: anfs upgrade -n --fetch"* ]]
  t ANFS_EVENT_LOG=on upgrade -n --fetch
  [ "$(events)" = "upgrade.available" ]
  t ANFS_EVENT_LOG=on upgrade -n --fetch
  [ "$(events)" = "upgrade.available" ]
  [ "$(jq -r '.data | "\(.ready) \(.anfs) \(.to)"' "$EVENTS"/*.jsonl)" = "2 0.51.0 0.52.0" ]
}

@test "-n: the steps an upgrade runs, the hooks named, nothing changed" {
  release
  t upgrade -n --fetch
  hook_on upgrade.started upgrade.completed
  t upgrade -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"THING"*"CHANGE"*"STATUS"*"DETAIL"* ]] || { echo "$output"; false; }
  [[ "$output" == *"before"*"run"*"plan"*"upgrade.started: test/hook: uphook"* ]] || { echo "$output"; false; }
  [[ "$output" == *"brew"*"skip"*"plan"*"anfs runs from acme/anfs's checkout, not Homebrew's"* ]]
  [[ "$output" == *"updater"*"run"*"plan"*"every service down meanwhile"* ]]
  [[ "$output" == *"sources"*"run"*"plan"*"anfs source pull"* ]]
  [[ "$output" == *"packages"*"run"*"plan"*"ppm upgrade"* ]]
  [[ "$output" == *"after"*"run"*"plan"*"test/hook: uphook"* ]]
  not grep -q '^hook\|^ppm upgrade$' "$STUB/calls"
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.51.0" ]
}

@test "--tonight: refused without the timer; once in the window; --cancel drops it" {
  t upgrade --tonight
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"nothing would run it: the timer (anfs/updates) is not installed"* ]]
  [[ "$stderr" == *"next: ppm install anfs/updates"* ]]
  timer_on
  # 2026-12-23 10:00 local: the window is 03:00 tomorrow
  now=$(date -j -f '%Y-%m-%d %H:%M:%S' '2026-12-23 10:00:00' +%s 2>/dev/null || date -d '2026-12-23 10:00:00' +%s)
  at=$(date -j -f '%Y-%m-%d %H:%M:%S' '2026-12-24 03:00:00' +%s 2>/dev/null || date -d '2026-12-24 03:00:00' +%s)
  t _ANFS_UPGRADE_NOW="$now" upgrade --tonight
  [ "$status" -eq 0 ]
  [[ "$output" == *"upgrade"*"create"*"done"*"scheduled: Thu 03:00, once (the window 03:00)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"next: anfs upgrade --cancel"* ]]
  [ "$(cut -f1,2 "$UPS/scheduled")" = "$at	$((at + 7200))" ]
  t upgrade --json -n
  [ "$(jq -r 'select(.result) | .result.scheduled' <<< "$output")" != null ] || { echo "$output"; false; }
  t updates show
  [[ "$output" == *"Scheduled: Thu 03:00 (by shell:tester)"* ]] || { echo "$output"; false; }
  t upgrade --cancel
  [ "$status" -eq 0 ]
  [[ "$output" == *"upgrade"*"remove"*"done"*"the one scheduled for the window, Thu 03:00"* ]] || { echo "$output"; false; }
  [ ! -e "$UPS/scheduled" ]
}

@test "anfs upgrade -y: before hooks, sources, packages, health, after hooks; the events in order" {
  release
  hook_on
  t ANFS_EVENT_LOG=on upgrade -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"before"*"run"*"done"*"upgrade.started"* ]] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"brew"*"skipped"* ]]
  [[ "$output" == *"acme/anfs"*"updated"*"(1 commits)"* ]]
  [[ "$output" == *"packages"*"upgraded"* ]]
  [[ "$output" == *"health"*"ok"*"anfs 0.52.0, ppm and stm run"* ]]
  [[ "$output" == *"Upgraded: anfs 0.52.0"* ]]
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.52.0" ]
  [ "$(grep -E '^(hook|ppm upgrade$)' "$STUB/calls" | sed 's/ u-[0-9T]*$/ RUN/' | paste -sd ',' -)" = "hook upgrade.started RUN,ppm upgrade,hook upgrade.completed RUN" ]
  [ "$(events)" = "upgrade.available upgrade.started upgrade.completed" ] || { events; false; }
  [ "$(jq -r 'select(.type == "io.anfs.upgrade.completed") | .data | "\(.from) \(.to)"' "$EVENTS"/*.jsonl)" = "0.51.0 0.52.0" ]
  [ "$(jq -r .status "$UPS/last.json")" = completed ]
  [ ! -s "$UPS/ready.tsv" ]
  t upgrade -y
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; ls "$UPS"; false; }
  [[ "$output" == "Nothing to upgrade: this host is up to date (checked "* ]] || { echo "$output"; false; }
}

@test "a before hook that fails: nothing changed, the after hooks told, upgrade.failed" {
  release
  hook_on
  echo 3 > "$STUB/hook-rc"
  t ANFS_EVENT_LOG=on upgrade -y
  [ "$status" -eq 1 ]
  [[ "$output" == *"before"*"run"*"failed"*"the host is busy: test/hook did not let it go on (said above; anfs logs anfs): nothing was changed"* ]] || { echo "$output"; false; }
  # a failure tells the person, notify off too; no "anyway"
  [[ "$(cat "$STUB/notified")" == "Upgrade failed|at before: the host is busy: test/hook did not let it go on"*"(its log: ~/.local/state/anfs/anfs.log)" ]] || { cat "$STUB/notified"; false; }
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.51.0" ]
  not grep -qx 'ppm upgrade' "$STUB/calls"
  grep -q '^hook upgrade.failed u-' "$STUB/calls"
  [ "$(events)" = "upgrade.available upgrade.started upgrade.failed" ]
  [ "$(jq -r '"\(.status) \(.step)"' "$UPS/last.json")" = "failed before" ]
}

@test "a step that fails: the way back (the source at its commit, the package again), said and recorded" {
  release
  hook_on
  old=$(git -C "$SRC" rev-parse HEAD)
  echo 1 > "$STUB/upgrade-rc"
  t ANFS_EVENT_LOG=on upgrade -y
  [ "$status" -eq 1 ]
  [[ "$output" == *"packages"*"failed"*"ppm upgrade failed"* ]] || { echo "$output"; false; }
  [[ "$output" == *"acme/anfs"*"rolled back"* ]]
  [[ "$output" == *"acme/foo"*"rolled back"*"1.0"* ]]
  [[ "$output" == *"The upgrade failed at packages: ppm upgrade failed"* ]]
  [ "$(git -C "$SRC" rev-parse HEAD)" = "$old" ]
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.51.0" ]
  grep -qx 'ppm install -r acme/foo' "$STUB/calls"
  grep -q '^hook upgrade.rolled-back u-' "$STUB/calls"
  [ "$(events)" = "upgrade.available upgrade.started upgrade.failed upgrade.rolled-back" ]
  [ "$(jq -r 'select(.type == "io.anfs.upgrade.rolled-back") | .data.rolled' "$EVENTS"/*.jsonl)" = "acme/anfs,acme/foo" ]
  [ "$(jq -c '[.status, .step, .rolled]' "$UPS/last.json")" = '["rolled-back","packages",["acme/anfs","acme/foo"]]' ]
  [[ "$(cat "$STUB/notified")" == "Upgrade rolled back|at packages: ppm upgrade failed; put back: acme/anfs,acme/foo (its log: ~/.local/state/anfs-updater/runs/"*".log)" ]] || { cat "$STUB/notified"; false; }
}

@test "a source with changes of its own is kept, its way back said" {
  release
  old=$(git -C "$SRC" rev-parse HEAD)
  echo "$SRC/releases/anfs/release.yml" > "$STUB/dirty"
  echo 1 > "$STUB/upgrade-rc"
  t upgrade -y
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/anfs"*"kept"*"it has changes of its own: back by hand"* ]] || { echo "$output"; false; }
  [[ "$output" == *"next: git -C ~/.local/share/anfs/sources/acme/anfs reset --keep ${old:0:12}"* ]]
  [ "$(jq -r '.way_back[0]' "$UPS/last.json")" = "git -C ~/.local/share/anfs/sources/acme/anfs reset --keep ${old:0:12}" ]
  [ "$(jq -r '.kept | join(",")' "$UPS/last.json")" = "acme/anfs" ]
}

@test "the updater runs the steps: every service down round them, each a step of the plan; its state gone after" {
  release
  t upgrade -y
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"updater"*"run"*"done"*"handed: run r1"* ]] || { echo "$output"; false; }
  [ "$(grep -c '__upgrade_step' "$STUB/plan")" = 6 ]
  [ "$(sed -n '/^\[apply\]/,/^$/p' "$STUB/plan" | grep -o '__upgrade_step [a-z]*' | paste -sd ' ' -)" = "__upgrade_step brew __upgrade_step sources __upgrade_step packages __upgrade_step health" ]
  grep -q '^\[rollback\]' "$STUB/plan" && grep -q '^\[after\]' "$STUB/plan"
  # the log the runner kept, followed to its end: services down first, up after
  [[ "$output" == *"anfs service down --all --save -y"*"__upgrade_step brew"*"__upgrade_step health"*"anfs service up --saved -y"*"__upgrade_step after"* ]] || { echo "$output"; false; }
  [ ! -e "$UPS/run.env" ] && [ ! -e "$UPS/plan" ]
}

@test "the upgrade and --tonight are refused without the updater; one run with it at a time" {
  release
  rm "$STUB/updater-on"
  t upgrade -y
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"nothing would run it: the updater (anfs/updater) is not installed"* ]] || { echo "$stderr"; false; }
  [[ "$stderr" == *"next: ppm install anfs/updater"* ]]
  not grep -qx 'ppm upgrade' "$STUB/calls"
  timer_on
  t upgrade --tonight
  [ "$status" -eq 69 ]
  [ ! -e "$UPS/scheduled" ]
  t upgrade -n --fetch
  [ "$status" -eq 1 ]
  [[ "$output" == *"updater"*"run"*"refused"*"nothing would run the steps: ppm install anfs/updater"* ]] || { echo "$output"; false; }
  # a run with the updater: a second refused, the tick does nothing meanwhile
  touch "$STUB/updater-on"
  printf 'declare -g UP_RUN="u-1"\n' > "$UPS/run.env"
  t upgrade -y
  [ "$status" -eq 75 ]
  [[ "$stderr" == *"an upgrade is with the updater (run u-1): it ends first"* ]] || { echo "$stderr"; false; }
  : > "$STUB/calls"
  t __upgrade_tick
  [ "$status" -eq 0 ]
  not grep -q 'ppm upgrade -n' "$STUB/calls"
}

@test "the tick: the window come with the updater gone: dropped, the person told" {
  release
  yq -i '.updates.notify = true' "$CFG/anfs/machine.yml"
  timer_on
  rm "$STUB/updater-on"
  now=$(date +%s)
  mkdir -p "$UPS"
  printf '%s\t%s\tshell:t\n' "$((now - 60))" "$((now + 3600))" > "$UPS/scheduled"
  t __upgrade_tick
  [ "$status" -eq 0 ]
  [ ! -e "$UPS/scheduled" ]
  not grep -qx 'ppm upgrade' "$STUB/calls"
  [ "$(tail -n 1 "$STUB/notified")" = "Upgrade not run|nothing ran it: ppm install anfs/updater, then anfs upgrade --tonight" ]
}

# Homebrew's anfs: a keg of this checkout's library (VERSION 0.51.0) at <brew>/Cellar/anfs-core;
# brew upgrade makes 0.52.0's and moves opt/
cellar() {
  B="$T/brew"
  local k="$B/Cellar/anfs-core/$1"
  mkdir -p "$k/bin" "$k/lib/anfs"
  ln -s "$KERNEL/distro/bin/anfs" "$k/bin/anfs"
  for f in "$KERNEL/distro/lib/anfs/"*; do [[ "${f##*/}" == VERSION ]] || ln -s "$f" "$k/lib/anfs/"; done
  ln -s "$KERNEL/distro/lib/ppm" "$k/lib/ppm"
  echo "$1" > "$k/lib/anfs/VERSION"
  stub_ppm "$k/bin/ppm"
  cp "$UP/distro/bin/stm" "$k/bin/stm"
  mkdir -p "$B/opt"
  ln -sfn "$k" "$B/opt/anfs-core"
}

brew_stub() {
  cat > "$T/bin/brew" <<STUB
#!/usr/bin/env bash
echo "brew \$* \${HOMEBREW_NO_INSTALL_CLEANUP:+(no cleanup)}" >> "\$STUB/calls"
case "\$1" in
  --prefix) echo "$T/brew" ;;
  info) echo '{"formulae":[{"versions":{"stable":"0.52.0"}}]}' ;;
  upgrade) [ -z "\$(cat "\$STUB/brew-rc" 2>/dev/null)" ] || exit "\$(cat "\$STUB/brew-rc")"; source "$T/cellar.sh" 0.52.0 ;;
esac
STUB
  chmod +x "$T/bin/brew"
  # what brew upgrade runs: the new keg (cellar(), as a script)
  { declare -f stub_ppm cellar; echo "KERNEL='$KERNEL' T='$T' UP='$UP'; cellar \"\$1\""; } > "$T/cellar.sh"
}

@test "from Homebrew: brew update in the check, brew upgrade of the formula (old kegs kept), a later failure keeps it" {
  cellar 0.51.0
  brew_stub
  rm -rf "$SRC"
  printf 'organizations: {}\n' > "$CFG/anfs/machine.yml"
  LIBDIR="$B/Cellar/anfs-core/0.51.0/lib/anfs" BIN="$B/Cellar/anfs-core/0.51.0/bin"
  t upgrade -n --fetch
  [ "$status" -eq 0 ]
  grep -qx 'brew update ' "$STUB/calls"
  [[ "$output" == *"anfs"*"update"*"plan"*"0.51.0 → 0.52.0 (brew anfs-io/tap/anfs-core: its notes: docs/releases/0-52.md)"* ]] || { echo "$output"; echo "$stderr"; false; }
  t upgrade -y
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; cat "$STUB/calls"; false; }
  grep -qx 'brew upgrade anfs-io/tap/anfs-core (no cleanup)' "$STUB/calls"
  [[ "$output" == *"brew"*"upgraded"*"anfs-io/tap/anfs-core: 0.51.0 → 0.52.0"* ]] || { echo "$output"; false; }
  [[ "$output" == *"health"*"ok"*"anfs 0.52.0"* ]]
  [ -x "$B/Cellar/anfs-core/0.52.0/bin/ppm" ]
  grep -q "^ppm upgrade$" "$STUB/calls"
}

@test "from Homebrew: a failure after the brew step keeps the formula, said as the way back" {
  cellar 0.51.0
  brew_stub
  rm -rf "$SRC"
  printf 'organizations: {}\n' > "$CFG/anfs/machine.yml"
  echo 1 > "$STUB/upgrade-rc"
  LIBDIR="$B/Cellar/anfs-core/0.51.0/lib/anfs" BIN="$B/Cellar/anfs-core/0.51.0/bin"
  t upgrade -y
  [ "$status" -eq 1 ]
  [[ "$output" == *"brew"*"kept"*"Homebrew has no way back: anfs-io/tap/anfs-core stay"* ]] || { echo "$output"; false; }
  [ "$(jq -r '.kept | join(",")' "$UPS/last.json")" = "anfs-io/tap/anfs-core" ]
}

@test "the tick: a check when due, the person told once (notify: true); not again until it is due" {
  release
  yq -i '.updates.notify = true' "$CFG/anfs/machine.yml"
  t __upgrade_tick
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/notified")" = "Updates ready|anfs 0.52.0, 1 source: anfs upgrade, or anfs upgrade --tonight" ] || { echo "$output"; echo "$stderr"; cat "$STUB/notified"; cat "$STUB/calls"; false; }
  : > "$STUB/calls"
  t __upgrade_tick
  [ "$status" -eq 0 ]
  not grep -q 'ppm upgrade -n' "$STUB/calls"
  [ "$(grep -c '' "$STUB/notified")" = 1 ]
  # due again (a day on): checked, the same set is not told again
  t _ANFS_UPGRADE_NOW=$(( $(date +%s) + 90000 )) __upgrade_tick
  grep -q 'ppm upgrade -n' "$STUB/calls"
  [ "$(grep -c '' "$STUB/notified")" = 1 ]
  # notify: false tells nothing
  yq -i '.updates.notify = false' "$CFG/anfs/machine.yml"
  rm "$UPS/available"
  t _ANFS_UPGRADE_NOW=$(( $(date +%s) + 200000 )) __upgrade_tick
  [ "$(grep -c '' "$STUB/notified")" = 1 ]
}

@test "the tick: the window come runs the upgrade (told how it ended); one missed moves a night on" {
  release
  yq -i '.updates.notify = true' "$CFG/anfs/machine.yml"
  timer_on
  now=$(date +%s)
  mkdir -p "$UPS"
  printf '%s\t%s\tshell:t\n' "$((now - 60))" "$((now + 3600))" > "$UPS/scheduled"
  t ANFS_EVENT_LOG=on __upgrade_tick
  [ "$status" -eq 0 ]
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.52.0" ]
  [ ! -e "$UPS/scheduled" ]
  [ "$(jq -r 'select(.type == "io.anfs.upgrade.started") | .data.by' "$EVENTS"/*.jsonl)" = window ]
  [[ "$(tail -n 1 "$STUB/notified")" == "Updates installed|anfs 0.52.0: the upgrade is done (its log: ~/.local/state/anfs-updater/runs/"*".log)" ]] || { cat "$STUB/notified"; false; }
  # missed: its end passed; moved to the next window, nothing run
  printf '%s\t%s\tshell:t\n' "$((now - 9000))" "$((now - 1800))" > "$UPS/scheduled"
  : > "$STUB/calls"
  t __upgrade_tick
  [ "$status" -eq 0 ]
  not grep -qx 'ppm upgrade' "$STUB/calls"
  at=$(cut -f1 "$UPS/scheduled")
  (( at > now ))
}

@test "install: tonight: the tick schedules a new set for the window (never at once), once per set" {
  release
  timer_on
  yq -i '.updates = {"install": "tonight", "notify": true}' "$CFG/anfs/machine.yml"
  t __upgrade_tick
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [ "$(cut -f3 "$UPS/scheduled")" = updates.install ]
  not grep -qx 'ppm upgrade' "$STUB/calls"
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.51.0" ]
  [[ "$(cat "$STUB/notified")" == "Updates ready|anfs 0.52.0, 1 source: installs in the window, "*" (anfs upgrade --cancel)" ]] || { cat "$STUB/notified"; false; }
  # dropped by the person: the same set is not scheduled again
  t upgrade --cancel
  t _ANFS_UPGRADE_NOW=$(( $(date +%s) + 90000 )) __upgrade_tick
  [ ! -e "$UPS/scheduled" ]
  # ask (the default): nothing scheduled
  yq -i '.updates = {}' "$CFG/anfs/machine.yml"
  rm -f "$UPS/installs" "$UPS/available"
  t _ANFS_UPGRADE_NOW=$(( $(date +%s) + 200000 )) __upgrade_tick
  [ ! -e "$UPS/scheduled" ]
}

@test "a busy host at the window: nothing changed, put off to the next night and counted; the person's own stops" {
  release
  timer_on
  hook_on
  echo 1 > "$STUB/hook-rc"
  yq -i '.updates.notify = true' "$CFG/anfs/machine.yml"
  now=$(date +%s)
  mkdir -p "$UPS"
  printf '%s\t%s\tshell:t\n' "$((now - 60))" "$((now + 3600))" > "$UPS/scheduled"
  t __upgrade_tick
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.51.0" ]
  not grep -qx 'ppm upgrade' "$STUB/calls"
  # the after hooks told (what the before hook paused goes on)
  grep -q '^hook upgrade.failed u-' "$STUB/calls"
  [ "$(cut -f3,4 "$UPS/scheduled")" = "shell:t	1" ]
  (( $(cut -f1 "$UPS/scheduled") > now ))
  [ "$(jq -r '"\(.status) \(.step)"' "$UPS/last.json")" = "put-off before" ]
  [[ "$(tail -n 1 "$STUB/notified")" == "Upgrade put off|the host is busy: test/hook did not let it go on"*"put off 1 time)" ]] || { cat "$STUB/notified"; false; }
  # the next night, busy again: 2; readable in updates show and upgrade -n --json
  printf '%s\t%s\tshell:t\t1\n' "$((now - 60))" "$((now + 3600))" > "$UPS/scheduled"
  t __upgrade_tick
  [ "$(cut -f4 "$UPS/scheduled")" = 2 ]
  t updates show --json
  [ "$(jq -r '"\(.put_off) \(.last)"' <<< "$output")" = "2 put-off" ] || { echo "$output"; false; }
  t upgrade -n --json
  [ "$(jq -r 'select(.result) | "\(.result.put_off) \(.result.last)"' <<< "$output")" = "2 put-off" ] || { echo "$output"; false; }
}

@test "the drain fails (the services do not come down): nothing changed, said; at the window put off" {
  release
  timer_on
  # the anfs the updater runs: its service down fails (a save hook refused), the rest as it is
  printf '#!/usr/bin/env bash\n[ "$1 $2" != "service down" ] || { echo "a save was refused" >&2; exit 1; }\nexec "%s" "$@"\n' "$SRC/distro/bin/anfs" > "$T/bin/anfs-busy"
  chmod +x "$T/bin/anfs-busy"
  t ANFS_UPDATER_ANFS="$T/bin/anfs-busy" upgrade -y
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.51.0" ]
  not grep -qx 'ppm upgrade' "$STUB/calls"
  [ "$(jq -r '"\(.status) \(.step)"' "$UPS/last.json")" = "failed down" ] || { cat "$UPS/last.json"; echo "$output"; false; }
  [[ "$(jq -r .error "$UPS/last.json")" == "the host is busy: the services did not come down"* ]]
  [[ "$(cat "$STUB/notified")" == "Upgrade failed|at down: the host is busy"* ]] || { cat "$STUB/notified"; false; }
  # at the window: put off, counted
  now=$(date +%s)
  printf '%s\t%s\tshell:t\n' "$((now - 60))" "$((now + 3600))" > "$UPS/scheduled"
  t ANFS_UPDATER_ANFS="$T/bin/anfs-busy" __upgrade_tick
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [ "$(cut -f3,4 "$UPS/scheduled")" = "shell:t	1" ] || { cat "$UPS/scheduled"; cat "$UPS/last.json"; false; }
  [ "$(jq -r '"\(.status) \(.step)"' "$UPS/last.json")" = "put-off down" ]
}

# The release's tag upstream (vrm's: main carries the release's version, then the tag)
tag() { git -C "$UP" tag "v$1"; }
ref_of() { yq -r '.organizations.acme.sources.anfs.ref // ""' "$CFG/anfs/machine.yml"; }

@test "development: unset, what the core source follows; true sets its ref to the default branch" {
  t updates show
  [[ "$output" == *"Development: true (acme/anfs follows its default branch)"* ]] || { echo "$output"; echo "$stderr"; false; }
  t updates show --json
  [ "$(jq -c '[.development, .ref, .leaves_main, .layers.development]' <<< "$output")" = '[true,null,false,"ref"]' ] || { echo "$output"; false; }
  # a host at a tag: off
  yq -i '.organizations.acme.sources.anfs.ref = "v0.51.0"' "$CFG/anfs/machine.yml"
  t updates show --json
  [ "$(jq -c '[.development, .ref]' <<< "$output")" = '[false,"v0.51.0"]' ]
  t updates set -n development=true
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/anfs"*"update"*"plan"*"ref v0.51.0 → its default branch"* ]] || { echo "$output"; false; }
  [ "$(ref_of)" = v0.51.0 ]
  t updates set development=true
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"acme/anfs"*"update"*"done"*"ref v0.51.0 → its default branch"* ]] || { echo "$output"; false; }
  [ "$(ref_of)" = "" ]
  [ "$(yq -r '.updates.development' "$CFG/anfs/machine.yml")" = true ]
}

@test "development off: main stays until a release's tag is newer; then the tick sets the ref, the upgrade checks it out" {
  t updates set development=false
  [ "$status" -eq 0 ]
  t updates show
  [[ "$output" == *"Development: false (machine.yml; leaves main at the next release)"* ]] || { echo "$output"; false; }
  t updates show --json
  [ "$(jq -r .leaves_main <<< "$output")" = true ]
  # main moves on (its version the release's), no tag yet: nothing, the core source held
  release
  t upgrade -n --fetch
  [ "$status" -eq 0 ]
  [[ "$output" == "Nothing to upgrade: this host is up to date"* ]] || { echo "$output"; echo "$stderr"; false; }
  # the release's tag: anfs to it, leaving main
  tag 0.52.0
  t upgrade -n --fetch
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs"*"update"*"plan"*"0.51.0 → 0.52.0 (acme/anfs at v0.52.0: 2 changes (docs/releases/0-52.md), leaves main)"* ]] || { echo "$output"; echo "$stderr"; false; }
  not grep -q '^acme/anfs ' <<< "$output"
  # the tick sets the ref (nothing checked out), the upgrade checks the tag out
  rm -f "$UPS/checked"
  t __upgrade_tick
  [ "$(ref_of)" = v0.52.0 ]
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.51.0" ]
  t updates show --json
  [ "$(jq -c '[.development, .ref, .leaves_main]' <<< "$output")" = '[false,"v0.52.0",false]' ]
  t upgrade -y
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [ "$(git -C "$SRC" rev-parse HEAD)" = "$(git -C "$UP" rev-parse v0.52.0)" ]
  [ "$(cat "$SRC/releases/anfs/release.yml")" = "version: 0.52.0" ]
}

@test "development off, a failure: the core source back on main at its commit, its ref off again" {
  yq -i '.updates.development = false' "$CFG/anfs/machine.yml"
  old=$(git -C "$SRC" rev-parse HEAD)
  release
  tag 0.52.0
  echo 1 > "$STUB/upgrade-rc"
  t upgrade -y
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/anfs"*"moved"*"main → v0.52.0 (the release)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"acme/anfs"*"rolled back"*"follows main again"* ]] || { echo "$output"; false; }
  [ "$(git -C "$SRC" rev-parse HEAD)" = "$old" ]
  [ "$(git -C "$SRC" symbolic-ref --short HEAD)" = main ]
  [ "$(ref_of)" = "" ]
}

@test "development on Homebrew's anfs: its formula follows releases; nothing changed" {
  cellar 0.51.0
  brew_stub
  rm -rf "$SRC"
  printf 'organizations: {}\n' > "$CFG/anfs/machine.yml"
  LIBDIR="$B/Cellar/anfs-core/0.51.0/lib/anfs" BIN="$B/Cellar/anfs-core/0.51.0/bin"
  t updates set development=true
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"development"*"skip"*"done"*"anfs is Homebrew's: its formula follows releases; nothing changed"* ]] || { echo "$output"; false; }
  [ "$(yq '.updates' "$CFG/anfs/machine.yml")" = null ]
  t updates show
  [[ "$output" == *"Development: false (anfs is Homebrew's: its formula follows releases)"* ]] || { echo "$output"; false; }
}

# A source <org>/<label> cloned from a local upstream $T/src-<org>-<label> (a first commit), in
# machine.yml; <ref> (optional) its ref, checked out
src_on() {
  local org="$1" label="$2" ref="${3:-}" up="$T/src-$1-$2"
  git init -q -b main "$up"
  echo one > "$up/f"
  git -C "$up" add -A && git -C "$up" -c user.name=t -c user.email=t@t commit -qm "$label: one"
  [[ -z "$ref" ]] || git -C "$up" tag "$ref"
  git clone -q "file://$up" "$HOME/.local/share/anfs/sources/$org/$label"
  [[ -z "$ref" ]] || git -C "$HOME/.local/share/anfs/sources/$org/$label" checkout -q "$ref"
  O="$org" L="$label" U="file://$up" R="$ref" yq -i '.organizations[strenv(O)].sources[strenv(L)] = {"origin": strenv(U)} | (select(strenv(R) != "") | .organizations[strenv(O)].sources[strenv(L)].ref = strenv(R)) // .' "$CFG/anfs/machine.yml"
}
# A commit upstream of source <org>/<label>, tagged <tag> when given
src_commit() {
  local up="$T/src-$1-$2"
  echo "$3" >> "$up/f"
  git -C "$up" add -A && git -C "$up" -c user.name=t -c user.email=t@t commit -qm "$2: $3"
  [[ -z "${4:-}" ]] || git -C "$up" tag "$4"
}
src_head() { git -C "$HOME/.local/share/anfs/sources/$1/$2" rev-parse HEAD; }

@test "development off: the core organisation's other sources at their newest release tag, never main; another organisation's pull their main (anfs-lje1i)" {
  yq -i '.updates.development = false' "$CFG/anfs/machine.yml"
  src_on acme ext v0.51.0
  src_on acme notags
  src_on other thing
  src_commit acme ext two v0.52.0
  src_commit acme ext three
  src_commit acme notags two
  src_commit other thing two
  t upgrade -n --fetch
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"acme/ext"*"update"*"plan"*"v0.51.0 → v0.52.0 (the release: development is false)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"other/thing"*"update"*"plan"*"1 commit"* ]]
  not grep -q 'acme/notags' <<< "$output"
  t upgrade -y
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"acme/ext"*"moved"*"v0.51.0 → v0.52.0 (the release)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"acme/notags"*"held"* ]]
  [ "$(src_head acme ext)" = "$(git -C "$T/src-acme-ext" rev-parse v0.52.0)" ]
  [ "$(src_head acme ext)" != "$(git -C "$T/src-acme-ext" rev-parse main)" ]
  [ "$(yq -r '.organizations.acme.sources.ext.ref' "$CFG/anfs/machine.yml")" = v0.52.0 ]
  [ "$(src_head acme notags)" != "$(git -C "$T/src-acme-notags" rev-parse main)" ]
  [ "$(src_head other thing)" = "$(git -C "$T/src-other-thing" rev-parse main)" ]
  # at its release: held, main's newer commits never pulled
  src_commit acme ext four
  t upgrade -n --fetch
  not grep -q 'acme/ext' <<< "$output"
}

@test "development off: a source of the core organisation on its main leaves it for the newest release tag; development on pulls main (anfs-lje1i)" {
  src_on acme ext
  src_commit acme ext two v0.52.0
  src_commit acme ext three
  t upgrade -y
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [ "$(src_head acme ext)" = "$(git -C "$T/src-acme-ext" rev-parse main)" ]
  # off: back to the release's tag, leaving main
  git -C "$HOME/.local/share/anfs/sources/acme/ext" reset -q --hard HEAD~2
  yq -i '.updates.development = false' "$CFG/anfs/machine.yml"
  t upgrade -y
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"acme/ext"*"moved"*"main → v0.52.0 (the release)"* ]] || { echo "$output"; false; }
  [ "$(src_head acme ext)" = "$(git -C "$T/src-acme-ext" rev-parse v0.52.0)" ]
}
