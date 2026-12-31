#!/usr/bin/env bats
# anfs/ui (anfs-0ha10): its hooks (install.sh: the bundle, the unit written and loaded; the remove
# takes them away; -n says it) and `anfs ui` (anfs-ui: status, plugins, collections, __serve). A
# temp HOME with its XDG homes inside; launchctl and systemctl are stubs (never this machine's
# launchd or user manager), and so are ppm (its --json), the Ruby and its bundle.
#   bats packages/ui/tests/ui.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

load ../../core/tests/not

bats_require_minimum_version 1.5.0

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  KERNEL="$(cd "$PKG/../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  unset ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_UI_CONFIG_HOME ANFS_UI_DATA_HOME ANFS_UI_STATE_HOME \
    ANFS_UI_BIND ANFS_UI_PORT _ANFS_UI_PLUGINS ANFS_UI_WRITERS ANFS_UI_RUBY _ANFS_UI_APP
  export ANFS_LOG=off ANFS_EVENT_LOG=off STUB="$T/stub" ANFS_LIB="$KERNEL/distro/lib/anfs"
  export _ANFS_LIB_DIR="$ANFS_LIB" _ANFS_UI_UP_TIMEOUT=1 ANFS_UI_PORT=1
  mkdir -p "$HOME/.config/anfs" "$STUB" "$T/bin" "$T/run" "$T/ruby/bin"
  printf '#!/bin/sh\necho "launchctl $*" >> "$STUB/svc.log"\n' > "$T/bin/launchctl"
  printf '#!/bin/sh\necho "systemctl $*" >> "$STUB/svc.log"\n' > "$T/bin/systemctl"
  # Homebrew's Ruby, a stub: ruby runs bin/tailwind (nothing), bundle says what it was asked and
  # the environment the app gets
  printf '#!/bin/sh\necho "ruby $*" >> "$STUB/ruby.log"\n' > "$T/ruby/bin/ruby"
  cat > "$T/ruby/bin/bundle" <<'SH'
#!/bin/sh
echo "bundle $* BUNDLE_PATH=$BUNDLE_PATH BUNDLE_FROZEN=$BUNDLE_FROZEN" >> "$STUB/bundle.log"
case "$1" in
  check) [ -f "$STUB/bundled" ] ;;
  install) mkdir -p "$BUNDLE_PATH" && touch "$STUB/bundled" ;;
  exec) env | grep -E '^(_?ANFS_UI_|RACK_ENV|HOST|PORT)' | sort > "$STUB/serve.env" ;;
esac
SH
  # ppm list --meta <key> --json, from the fixtures (none: [])
  cat > "$T/bin/ppm" <<'SH'
#!/bin/sh
f="$STUB/ppm-$3.json"
[ -f "$f" ] && cat "$f" || echo '[]'
SH
  chmod +x "$T/bin/"* "$T/ruby/bin/"*
  export _ANFS_UI_BREW_PREFIXES="$T/brew"
  mkdir -p "$T/brew/opt"
  ln -s "$T/ruby" "$T/brew/opt/ruby"
  export PATH="$T/bin:$PKG/home/.local/bin:$PATH"
  PLIST="$HOME/Library/LaunchAgents/io.anfs.ui.plist"
  UNITS="$HOME/.config/systemd/user"
}

# A hook of install.sh as ppm runs it: a subshell with it sourced, ppm's user_notice and ppm_fail
# given; VAR=value words set first (keep_tracker=true: a reinstall)
hook() {
  local h="$1"; shift
  bash -c 'for v in "${@:3}"; do declare "$v"; done
           user_notice() { printf "notice: %s\n" "$*"; }
           ppm_fail() { printf "failed: %s\n" "$*"; }
           source "$1/install.sh"; "$2"' _ "$PKG" "$h" "$@"
}

# Two sources' packages: plugins (anfs/dsm's, anfs/pcm's, anfs/fleet's), their layers, and the
# three doors' collections (fleet's door not installed unless $1 is fleet)
fixtures() {
  local src="$T/src/packages" fleet_status=null
  [ -z "${1:-}" ] || fleet_status="\"$1\""
  mkdir -p "$src/dsm/ui" "$src/pcm/ui" "$src/fleet/ui" "$src/odd"
  cat > "$STUB/ppm-ui.plugin.json" <<JSON
[{"package":"anfs/dsm","status":"installed","value":"ui","dir":"$src/dsm"},
 {"package":"anfs/pcm","status":"outdated","value":"ui","dir":"$src/pcm"},
 {"package":"anfs/fleet","status":$fleet_status,"value":"ui","dir":"$src/fleet"},
 {"package":"anfs/odd","status":"installed","value":"../dsm/ui","dir":"$src/odd"}]
JSON
  cat > "$STUB/ppm-layer.json" <<JSON
[{"package":"anfs/dsm","status":"installed","value":"agents"},
 {"package":"anfs/pcm","status":"installed","value":"common"},
 {"package":"anfs/fleet","status":"installed","value":"fleet"},
 {"package":"anfs/odd","status":"installed","value":"person"}]
JSON
  cat > "$STUB/ppm-ui.collection.json" <<JSON
[{"package":"anfs/core","status":"installed","value":"{\"key\":\"core\",\"label\":\"Core\",\"icon\":\"system\",\"order\":90,\"layers\":[\"core\",\"common\"],\"dashboard\":[{\"label\":\"Packages\",\"read\":\"ppm.list\"}]}"},
 {"package":"anfs/agents","status":"installed","value":"{\"key\":\"agents\",\"label\":\"Agents\",\"order\":10,\"layers\":[\"agents\",\"agents-extensions\"]}"},
 {"package":"anfs/fleet","status":$fleet_status,"value":"{\"key\":\"fleet\",\"label\":\"Fleet\",\"order\":20,\"layers\":[\"fleet\",\"fleet-extensions\"]}"}]
JSON
}

@test "macOS: -n says it; install bundles on Homebrew's Ruby, writes the agent (anfs-ui __serve) and loads it; remove takes it all away" {
  export _ANFS_SERVICE_OS=macos
  run hook install_check </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "a launchd agent (~/Library/LaunchAgents/io.anfs.ui.plist) running the dashboard on $T/brew/opt/ruby/bin/ruby at http://127.0.0.1:1, its gems in ~/.local/share/anfs/tools/anfs-ui/bundle (ppm remove anfs/ui takes both away)" ] || { echo "$output"; false; }
  [ ! -e "$PLIST" ]
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"notice: the dashboard is on: http://127.0.0.1:"* ]] || { echo "$output"; false; }
  # the bundle: checked, then installed, into the package's own path, frozen
  grep -q "^bundle check BUNDLE_PATH=$HOME/.local/share/anfs/tools/anfs-ui/bundle BUNDLE_FROZEN=true" "$STUB/bundle.log"
  grep -q "^bundle install --quiet" "$STUB/bundle.log"
  grep -q "<string>$PKG/home/.local/bin/anfs-ui</string>" "$PLIST"
  grep -q '<string>__serve</string>' "$PLIST"
  grep -q '<key>KeepAlive</key><true/>' "$PLIST"
  grep -q "<string>$HOME/.local/state/anfs/tools/anfs-ui/ui.log</string>" "$PLIST"
  grep -q "launchctl bootstrap gui/$(id -u) $PLIST" "$STUB/svc.log"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$PLIST" ]
  [ ! -e "$HOME/.local/share/anfs/tools/anfs-ui/bundle" ]
  [ ! -e "$HOME/.local/state/anfs/tools/anfs-ui" ]
  grep -q "launchctl bootout gui/$(id -u)/io.anfs.ui" "$STUB/svc.log"
}

@test "Linux: the user service runs anfs-ui __serve, enabled and started; a reinstall's remove leaves it" {
  export _ANFS_SERVICE_OS=linux
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  grep -q "^ExecStart=$PKG/home/.local/bin/anfs-ui __serve$" "$UNITS/anfs-ui.service"
  grep -q '^Restart=on-failure$' "$UNITS/anfs-ui.service"
  grep -q "systemctl --user enable anfs-ui.service\|systemctl enable anfs-ui.service" "$STUB/svc.log"
  run hook post_remove keep_tracker=true </dev/null
  [ -f "$UNITS/anfs-ui.service" ]
  run hook post_remove </dev/null
  [ ! -e "$UNITS/anfs-ui.service" ]
}

@test "install without Homebrew's Ruby fails, saying so; nothing is written" {
  export _ANFS_SERVICE_OS=macos _ANFS_UI_BREW_PREFIXES="$T/none"
  run hook post_install </dev/null
  [[ "$output" == *"failed: anfs/ui: the dashboard could not be installed"* ]] || { echo "$output"; false; }
  [ ! -e "$PLIST" ]
}

@test "plugin list: the installed packages' ui plugins, each one's directory inside it, its layer and collection" {
  fixtures
  mkdir -p "$HOME/.config/anfs/tools/anfs-ui"
  _ANFS_TABLE=json run anfs-ui plugin list </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | [.package, .collection, .layer] | join(" ")' <<< "$output" | paste -sd, -)" = "anfs/dsm agents agents,anfs/pcm core common,anfs/odd core person" ] || { echo "$output"; false; }
  [ "$(yq -p json -r '.[0].dir' <<< "$output")" = "$(cd -P "$T/src/packages/dsm/ui" && pwd)" ]
  # a value that leaves its package is no directory
  [ "$(yq -p json -r '.[2].dir' <<< "$output")" = null ]
}

@test "plugin list: a plugin whose collection's door is installed is in it; collection list lists them by order" {
  fixtures installed
  _ANFS_TABLE=json run anfs-ui plugin list </dev/null
  [ "$(yq -p json -r '.[] | select(.package == "anfs/fleet") | .collection' <<< "$output")" = fleet ]
  _ANFS_TABLE=tsv run anfs-ui collection list </dev/null
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | paste -sd, -)" = "agents,fleet,core" ] || { echo "$output"; false; }
  _ANFS_TABLE=json run anfs-ui collection list </dev/null
  [ "$(yq -p json -r '.[] | select(.collection == "core") | .dashboard' <<< "$output")" = '[{"label":"Packages","read":"ppm.list"}]' ] || { echo "$output"; false; }
  [ "$(yq -p json -r '.[] | select(.collection == "core") | .layers | join(" ")' <<< "$output")" = "core common" ]
}

@test "collection list: a door not installed has no collection" {
  fixtures
  _ANFS_TABLE=tsv run anfs-ui collection list </dev/null
  [ "$(cut -f1 <<< "$output" | paste -sd, -)" = "agents,core" ] || { echo "$output"; false; }
}

@test "plugin show, collection show: one of each list's rows; one not installed is 69" {
  fixtures installed
  run anfs-ui plugin show anfs/dsm --json </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.package, .layer, .collection] | join(" ")' <<< "$output")" = "anfs/dsm agents agents" ] || { echo "$output"; false; }
  run anfs-ui collection show core --json </dev/null
  [ "$(yq -p json -r '.layers | join(" ")' <<< "$output")" = "core common" ] || { echo "$output"; false; }
  run anfs-ui plugin show anfs/none </dev/null
  [ "$status" -eq 69 ]
  run anfs-ui collection show none </dev/null
  [ "$status" -eq 69 ]
}

@test "status: not installed, not answering: says so, exit 1" {
  export _ANFS_SERVICE_OS=macos
  run anfs-ui status </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"Status: not installed"* ]] || { echo "$output"; false; }
  [[ "$output" == *"Answering: false"* ]] || { echo "$output"; false; }
  run anfs-ui restart </dev/null
  [ "$status" -eq 69 ]
  [[ "$output" == *"ppm install anfs/ui"* ]]
}

@test "__serve: the bundle checked, the app run on loopback in production, its plugins from ppm" {
  fixtures
  touch "$STUB/bundled"
  run anfs-ui __serve </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q "^bundle check" "$STUB/bundle.log"
  not grep -q "^bundle install" "$STUB/bundle.log"
  grep -q "^bundle exec puma --pidfile $HOME/.local/state/anfs/tools/anfs-ui/puma.pid" "$STUB/bundle.log"
  grep -q "^ruby bin/tailwind" "$STUB/ruby.log"
  grep -qx "HOST=127.0.0.1" "$STUB/serve.env"
  grep -qx "RACK_ENV=production" "$STUB/serve.env"
  grep -qx "_ANFS_UI_NATIVE=1" "$STUB/serve.env"
  # the sessions' secret in its state, kept across restarts (anfs-iwhln)
  grep -qx "_ANFS_UI_SESSION_SECRET_FILE=$HOME/.local/state/anfs/tools/anfs-ui/session.secret" "$STUB/serve.env"
  grep -qx "_ANFS_UI_PLUGINS=$(cd -P "$T/src/packages/dsm/ui" && pwd):$(cd -P "$T/src/packages/pcm/ui" && pwd)" "$STUB/serve.env"
  # the collections, the plugins' rows and the packages' collections, as JSON (Anfs::Collections)
  cols=$(sed -n 's/^_ANFS_UI_COLLECTIONS=//p' "$STUB/serve.env")
  [ "$(yq -p json -r '[.[].collection] | join(" ")' <<< "$cols")" = "agents core" ] || { echo "$cols"; false; }
  [ "$(yq -p json -r '.[1].dashboard[0].read' <<< "$cols")" = "ppm.list" ]
  [ "$(yq -p json -r '.[0].layers | join(" ")' <<< "$cols")" = "agents agents-extensions" ]
  rows=$(sed -n 's/^_ANFS_UI_PLUGIN_ROWS=//p' "$STUB/serve.env")
  [ "$(yq -p json -r '.[] | select(.package == "anfs/dsm") | .collection' <<< "$rows")" = "agents" ] || { echo "$rows"; false; }
  members=$(sed -n 's/^_ANFS_UI_MEMBERS=//p' "$STUB/serve.env")
  [ "$(yq -p json -r '."anfs/pcm"' <<< "$members")" = "core" ] || { echo "$members"; false; }
}

@test "__serve in a job's sandbox: the job's app on its own port, its bundle, pidfile and styles in the sandbox, launchd never asked (anfs-xdfw1)" {
  local sb="$T/jobs/demo/scratch/sandbox"
  mkdir -p "$T/job-app" "$sb"/{config,data,state,cache}
  touch "$T/job-app/config.ru"
  # what agm's sandbox sets (agm sandbox __env): its homes; HOME stays, the user's own
  export XDG_CONFIG_HOME="$sb/config" XDG_DATA_HOME="$sb/data" XDG_STATE_HOME="$sb/state" XDG_CACHE_HOME="$sb/cache"
  export ANFS_AGM_SANDBOX=demo _ANFS_UNIT_USER_HOME="$HOME"
  _ANFS_UI_APP="$T/job-app" ANFS_UI_PORT=9311 run anfs-ui __serve </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q "^bundle install --quiet BUNDLE_PATH=$sb/data/anfs/tools/anfs-ui/bundle " "$STUB/bundle.log"
  grep -q "^bundle exec puma --pidfile $sb/state/anfs/tools/anfs-ui/puma.pid" "$STUB/bundle.log"
  grep -qx "PORT=9311" "$STUB/serve.env"
  grep -qx "ANFS_UI_TAILWIND_CSS=$sb/state/anfs/tools/anfs-ui/tailwind.css" "$STUB/serve.env"
  [ ! -e "$STUB/svc.log" ] && [ ! -e "$PLIST" ]
  # and the service's own commands are refused there (lib/anfs/paths.sh's anfs_host_ok)
  run anfs-ui restart </dev/null
  [ "$status" -eq 1 ] && [[ "$output" == *"anfs ui restart left alone"*"job demo's sandbox"* ]]
  [ ! -e "$STUB/svc.log" ]
}

@test "the settings: anfs-ui config lists the shipped file's" {
  mkdir -p "$HOME/.config/anfs/tools/anfs-ui"
  ln -s "$PKG/home/.config/anfs/tools/anfs-ui/anfs-ui.env" "$HOME/.config/anfs/tools/anfs-ui/anfs-ui.env"
  _ANFS_TABLE=tsv run anfs-ui config list </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"ANFS_UI_BIND"$'\t'"127.0.0.1"$'\t'"default"* ]] || { echo "$output"; false; }
  [[ "$output" == *"ANFS_UI_WRITERS"* ]]
}

@test "up, down and restart -n: say what they would do; no launchctl or systemctl, the unit unchanged (anfs-d955c)" {
  mkdir -p "${PLIST%/*}" "$UNITS"
  echo plist > "$PLIST"
  echo unit > "$UNITS/anfs-ui.service"
  local c
  for c in up down restart; do
    run anfs-ui "$c" -n
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"would "* ]]
  done
  [ ! -e "$STUB/svc.log" ]
  [ "$(cat "$PLIST")" = plist ] && [ "$(cat "$UNITS/anfs-ui.service")" = unit ]
}
