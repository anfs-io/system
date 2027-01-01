#!/usr/bin/env bats
# anfs service down [--all] [--save] and anfs service up [--saved] (anfs-r161v; lib/anfs/
# service-save.sh): the order (the packages' dependencies and meta.service.after), the packages'
# hooks (meta.save) around it, the saved file, the plan under -n. A temp HOME with its XDG homes
# inside; launchctl and systemctl are fakes on PATH (a service's state is a file under $STUB), the
# packages' declarations stand-ins (_ANFS_SERVICE_HOOKS, _AFTER, _DEPS), the hook a fake: never a
# real service, ppm or agm.
# Run: bats packages/core/tests/service-save.bats </dev/null

load not

unset ANFS_JOB _ANFS_JOB_SAID ANFS_AGM_SANDBOX
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  unset ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_SERVICE_OS=macos ANFS_SERVICE_UP_WAIT=2 STUB="$T/stub" NO_COLOR=1
  export _ANFS_TABLE_WIDTH=200 COLUMNS=200
  mkdir -p "$HOME/.config/anfs" "$HOME/Library/LaunchAgents" "$HOME/.config/systemd/user" "$STUB/up" "$T/bin" "$T/run"
  # launchctl: a label is loaded while $STUB/up/<label> is there, running with the pid in it
  cat > "$T/bin/launchctl" <<'FAKE'
#!/bin/sh
echo "launchctl $*" >> "$STUB/calls"
case "$1" in
  print) l="${2##*/}"; [ -f "$STUB/up/$l" ] || exit 113
         p=$(cat "$STUB/up/$l"); [ -z "$p" ] || echo "	pid = $p"; exit 0 ;;
  bootout) l="${2##*/}"; [ -f "$STUB/fail-down-$l" ] && { echo "Boot-out failed: 5: Input/output error" >&2; exit 5; }
           rm -f "$STUB/up/$l"; exit 0 ;;
  bootstrap) l="${3##*/}"; l="${l%.plist}"; [ -f "$STUB/fail-up-$l" ] && { echo "Bootstrap failed: 5" >&2; exit 5; }
             [ -f "$STUB/dead-$l" ] && { : > "$STUB/up/$l"; exit 0; }
             echo 4242 > "$STUB/up/$l"; exit 0 ;;
  kickstart) l="${2##*/}"; echo 4243 > "$STUB/up/$l"; exit 0 ;;
esac
exit 0
FAKE
  # systemctl --user: a unit is active while $STUB/up/<unit> is there
  cat > "$T/bin/systemctl" <<'FAKE'
#!/bin/sh
echo "systemctl $*" >> "$STUB/calls"
[ "$1" = --user ] && shift
case "$1" in
  show) for u; do :; done; if [ -f "$STUB/up/$u" ]; then echo "ActiveState=active"; echo "MainPID=$(cat "$STUB/up/$u")"; else echo "ActiveState=inactive"; echo "MainPID=0"; fi ;;
  is-active) [ -f "$STUB/up/$2" ] && echo active || { echo inactive; exit 3; } ;;
  stop) rm -f "$STUB/up/$2" ;;
  start) echo 5151 > "$STUB/up/$2" ;;
esac
exit 0
FAKE
  # a package's hook: says what it was asked, writes its state on save, reads it on restore;
  # $STUB/hook-<pkg>-<phase> holds an exit code to answer with
  cat > "$T/bin/fakehook" <<'FAKE'
#!/bin/sh
pkg="$1" phase="$2"; shift 2
echo "hook $pkg $phase $*" >> "$STUB/calls"
rc=$(cat "$STUB/hook-$pkg-$phase" 2>/dev/null || echo 0)
case "$phase" in
  save)    printf '{"pkg":"%s","sessions":["s1"]}\n' "$pkg" > "$_ANFS_SERVICE_STATE" ;;
  restore) echo "state $pkg $(cat "$_ANFS_SERVICE_STATE")" >> "$STUB/calls" ;;
esac
if [ "$rc" = 0 ]; then st=done; else st=refused; fi
case " $* " in *" -n "*) [ "$rc" = 0 ] && st=plan ;; esac
printf '{"item":"%s-thing","change":"run","status":"%s","detail":"%s of %s"}\n' "$pkg" "$st" "$phase" "$pkg"
exit "$rc"
FAKE
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$PATH"
  [ "$(command -v launchctl)" = "$T/bin/launchctl" ]
  # the services: ui (anfs/ui), anfsd (anfs/anfsd), nats (anfs/nats), agm-watch (anfs/agm), each running
  for s in ui:anfs/ui anfsd:anfs/anfsd nats:anfs/nats agm-watch:anfs/agm; do
    plist "${s%%:*}" "${s#*:}"
    echo 100 > "$STUB/up/io.anfs.${s%%:*}"
  done
  # anfsd depends on nats and agm; the ui on core only, but runs after anfsd
  export _ANFS_SERVICE_DEPS='[{"package":"anfs/anfsd","dependencies":["nats","agm","linger"]},{"package":"anfs/ui","dependencies":["core"]},{"package":"anfs/nats","dependencies":["linger"]},{"package":"anfs/agm","dependencies":["anfs/core"]}]'
  export _ANFS_SERVICE_AFTER='[{"package":"anfs/ui","status":"installed","value":"{\"after\":[\"anfsd\"]}"}]'
  export _ANFS_SERVICE_HOOKS='[{"package":"anfs/agm","status":"installed","value":"{\"order\":20,\"run\":[\"fakehook\",\"agm\"]}"},{"package":"t/other","status":"installed","value":{"order":10,"run":["fakehook","other"]}}]'
  SAVED="$HOME/.local/state/anfs/tools/anfs/services/saved.json"
}

plist() {
  printf '<?xml version="1.0"?>\n<!-- Written by %s (lib/anfs/service.sh): %s. Removed by ppm remove %s; never edit -->\n<plist/>\n' \
    "$2" "the $1 service" "$2" > "$HOME/Library/LaunchAgents/io.anfs.$1.plist"
}

anfs() { "$REPO/distro/bin/anfs" "$@"; }

# the order the services went down in, from the fake's calls
downs() { sed -n 's|^launchctl bootout gui/[0-9]*/io\.anfs\.||p' "$STUB/calls" | tr '\n' ' '; }
ups() { sed -n 's|^launchctl bootstrap gui/[0-9]* .*/io\.anfs\.\(.*\)\.plist$|\1|p' "$STUB/calls" | tr '\n' ' '; }

@test "down --all: the packages' order, the ui before anfsd before nats, without a hook" {
  run anfs service down --all </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(downs)" = "ui anfsd agm-watch nats " ] || { downs; false; }
  not grep -q '^hook' "$STUB/calls"
  [ ! -e "$SAVED" ]
  [ -z "$(ls "$STUB/up")" ]
}

@test "down -n: the plan's rows, in order, and nothing changed" {
  run anfs service down --all --save -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"THING"*"CHANGE"*"STATUS"*"DETAIL"* ]]
  [[ "$output" == *"ui "*"run "*"plan "*"down (now: running, pid 100)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"saved "*"create"*"plan"* ]]
  [[ "$output" == *"other-thing"* && "$output" == *"agm-thing"* ]] || { echo "$output"; false; }
  [[ "$output" == *"nothing is changed (-n)"* ]]
  # the rows in order: ui, anfsd, agm-watch, nats
  order=$(printf '%s\n' "$output" | awk '$2 == "run" && $3 == "plan" && /down \(now/ { printf "%s ", $1 }')
  [ "$order" = "ui anfsd agm-watch nats " ] || { echo "$order"; false; }
  # the hooks asked with -n, nothing brought down, no file
  grep -q '^hook other save --json -n' "$STUB/calls"
  not grep -q 'bootout' "$STUB/calls"
  [ ! -e "$SAVED" ]
}

@test "down --save: hooks in order before any service, then the file, then the services" {
  run anfs service down --all --save </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  # hooks first (order 10, then 20), then the services
  first=$(grep -n '' "$STUB/calls" | grep -E 'hook|bootout' | head -n 3 | cut -d: -f2- | cut -c1-26)
  [[ "$first" == "hook other save --json -y"*$'\n'"hook agm save --json -y"*$'\n'"launchctl bootout"* ]] || { echo "$first"; false; }
  [ -f "$SAVED" ]
  [ "$(jq -r '[.services[].service] | join(" ")' "$SAVED")" = "ui anfsd agm-watch nats" ]
  [ "$(jq -r '[.packages[].package] | join(" ")' "$SAVED")" = "t/other anfs/agm" ]
  [ "$(jq -r '.packages[1].state.pkg' "$SAVED")" = agm ]
  [ "$(jq -r '.services[0].package' "$SAVED")" = anfs/ui ]
  [[ "$output" == *"anfs service up --saved"* ]]
}

@test "down --save: a hook's ~/ path is the home's, else the package root's (anfs-walj8)" {
  local root="$HOME/.local/share/anfs/extensions"
  mkdir -p "$root/.local/lib/x.d/p"
  ln -s "$T/bin/fakehook" "$root/.local/lib/x.d/p/save"
  export _ANFS_SERVICE_HOOKS='[{"package":"t/p","status":"installed","value":{"order":10,"run":["~/.local/lib/x.d/p/save","p"]}}]'
  # this checkout's library, not the one ANFS_LIB may name (the fix is in it)
  export ANFS_LIB="$REPO/distro/lib/anfs"
  run env ANFS_PACKAGE_ROOT="$root" "$REPO/distro/bin/anfs" service down --all --save </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q '^hook p save --json -y' "$STUB/calls"
  [ "$(jq -r '[.packages[].package] | join(" ")' "$SAVED")" = "t/p" ]
  # without the root it is not here: nothing brought down
  rm -f "$SAVED" "$STUB/calls"
  for s in ui anfsd nats agm-watch; do echo 100 > "$STUB/up/io.anfs.$s"; done
  run anfs service down --all --save </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"its save hook is not here"* ]] || { echo "$output"; false; }
  not grep -q '^hook' "$STUB/calls"
}

@test "down --save: a second one is refused while the first is not brought back" {
  run anfs service down --all --save </dev/null
  [ "$status" -eq 0 ]
  run anfs service down --all --save </dev/null
  [ "$status" -eq 73 ] || { echo "$output"; false; }
  [[ "$output" == *"is not brought back yet"* ]]
}

@test "down --save: a hook refuses: nothing brought down, the hooks saved before it restored, no file" {
  echo 75 > "$STUB/hook-agm-save"
  run anfs service down --all --save </dev/null
  [ "$status" -eq 1 ] || { echo "$output"; false; }
  [[ "$output" == *"Brought nothing down: anfs/agm's save was refused"* ]] || { echo "$output"; false; }
  grep -q '^hook other restore' "$STUB/calls"
  not grep -q 'bootout' "$STUB/calls"
  [ ! -e "$SAVED" ]
  [ -n "$(ls "$STUB/up")" ]
}

@test "down: a service that will not go down is a failed row, the others go on" {
  touch "$STUB/fail-down-io.anfs.anfsd"
  run anfs service down --all </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfsd"*"failed"*"Boot-out failed"* ]] || { echo "$output"; false; }
  [ "$(downs)" = "ui anfsd agm-watch nats " ]
}

@test "down: only what runs; one named that is down already says so" {
  rm "$STUB/up/io.anfs.nats"
  run anfs service down --all --save </dev/null
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.services[].service] | join(" ")' "$SAVED")" = "ui anfsd agm-watch" ]
  run anfs service down nope </dev/null
  [ "$status" -eq 69 ]
}

@test "up --saved: what was saved, reversed, checked, then the hooks in reverse; the file goes" {
  run anfs service down --all --save </dev/null
  [ "$status" -eq 0 ]
  : > "$STUB/calls"
  run anfs service up --saved </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(ups)" = "nats agm-watch anfsd ui " ] || { ups; false; }
  [[ "$output" == *"nats "*"run "*"done "*"up (running, pid 4242)"* ]] || { echo "$output"; false; }
  # restores after every service, agm's before other's (the reverse of save), each its own state
  h=$(grep '^hook' "$STUB/calls" | cut -d' ' -f2,3 | tr '\n' ' ')
  [ "$h" = "agm restore other restore " ] || { echo "$h"; false; }
  grep -q '^state agm {"pkg":"agm","sessions":\["s1"\]}' "$STUB/calls"
  [ "$(grep -n 'hook agm restore' "$STUB/calls" | cut -d: -f1)" -gt "$(grep -n 'bootstrap.*io.anfs.ui' "$STUB/calls" | cut -d: -f1)" ]
  [ ! -e "$SAVED" ]
}

@test "up --saved -n: the plan, the hooks' with it, and nothing changed" {
  run anfs service down --all --save </dev/null
  : > "$STUB/calls"
  run anfs service up --saved -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"nats "*"run "*"plan "*"up (now: not loaded), then checked"* ]] || { echo "$output"; false; }
  grep -q '^hook agm restore --json -n' "$STUB/calls"
  not grep -q bootstrap "$STUB/calls"
  [ -f "$SAVED" ]
}

@test "up --saved: a service not up in time fails, the file stays without the packages restored" {
  run anfs service down --all --save </dev/null
  touch "$STUB/dead-io.anfs.anfsd"
  run anfs service up --saved </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfsd"*"failed"*"not up after 2s"* ]] || { echo "$output"; false; }
  [ -f "$SAVED" ]
  # the packages' state is back (each taken out of the file), the services stay for the next up
  [ "$(jq '.packages | length' "$SAVED")" -eq 0 ]
  rm "$STUB/dead-io.anfs.anfsd"
  : > "$STUB/calls"
  run anfs service up --saved </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  not grep -q '^hook' "$STUB/calls"
  [ ! -e "$SAVED" ]
}

@test "up --saved: a hook that fails keeps its state in the file for another up --saved" {
  run anfs service down --all --save </dev/null
  echo 1 > "$STUB/hook-agm-restore"
  run anfs service up --saved </dev/null
  [ "$status" -eq 1 ]
  [ "$(jq -r '[.packages[].package] | join(" ")' "$SAVED")" = "anfs/agm" ]
  rm "$STUB/hook-agm-restore"
  run anfs service up --saved </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ ! -e "$SAVED" ]
}

@test "up --saved with nothing saved: nothing to do, 0" {
  run anfs service up --saved </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing is saved"* ]]
}

@test "names or --all, names or --saved: not both, not neither" {
  run anfs service down ui --all </dev/null
  [ "$status" -eq 64 ]
  run anfs service down </dev/null
  [ "$status" -eq 64 ]
  run anfs service up ui --saved </dev/null
  [ "$status" -eq 64 ]
}

@test "Linux: systemctl stop and start, a timer's .timer" {
  export _ANFS_SERVICE_OS=linux
  rm -f "$HOME/Library/LaunchAgents/"*
  rm -f "$STUB/up/"*
  for s in ui:anfs/ui nats:anfs/nats; do
    printf '# Written by %s (lib/anfs/service.sh). Removed by ppm remove %s; never edit\n[Unit]\nDescription=the %s\n' "${s#*:}" "${s#*:}" "${s%%:*}" > "$HOME/.config/systemd/user/anfs-${s%%:*}.service"
    echo 300 > "$STUB/up/anfs-${s%%:*}.service"
  done
  printf '# Written by anfs/updates (lib/anfs/service.sh). Removed by ppm remove anfs/updates; never edit\n[Unit]\nDescription=the updates\n' > "$HOME/.config/systemd/user/anfs-updates.service"
  printf '[Timer]\n' > "$HOME/.config/systemd/user/anfs-updates.timer"
  echo 1 > "$STUB/up/anfs-updates.timer"
  run anfs service down --all --save </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q 'systemctl --user stop anfs-updates.timer' "$STUB/calls"
  grep -q 'systemctl --user stop anfs-ui.service' "$STUB/calls"
  run anfs service up --saved </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q 'systemctl --user start anfs-updates.timer' "$STUB/calls"
  grep -q 'systemctl --user start anfs-nats.service' "$STUB/calls"
}
