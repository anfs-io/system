#!/usr/bin/env bats
# tsm — offline tests. Nothing here touches a tailnet, a vault or the network:
# `tailscale` and a secrets tool are stubs on PATH, and every run is sandboxed to a temp HOME.
#
#   bats packages/tsm/tests/tsm.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TSM="$PKG/home/.local/bin/tsm"

  export TMP="$BATS_TEST_TMPDIR"
  # anfs's libraries: ANFS_TEST_LIB's, else this checkout's (../../distro/lib/anfs), linked into a temp HOME
  local lib="${ANFS_TEST_LIB:-$PKG/../../distro/lib/anfs}"
  [[ -f "$lib/bash.sh" && -f "$lib/table.sh" ]] || skip "anfs's libraries are not installed at $lib"
  mkdir -p "$TMP/home/.local/lib"
  ln -s "$(cd "$lib" && pwd -P)" "$TMP/home/.anfs-lib"
  export ANFS_LIB="$(cd -P "$TMP/home/.anfs-lib" && pwd)"
  export HOME=$(cd "$TMP/home" && pwd -P)
  export XDG_CONFIG_HOME="$TMP/config"
  export XDG_CACHE_HOME="$TMP/cache"
  export XDG_STATE_HOME="$TMP/state"
  unset ANFS_TSM_CONFIG_HOME ANFS_TSM_DATA_HOME ANFS_TSM_STATE_HOME ANFS_TSM_CACHE_HOME ANFS_TSM_TAILSCALE_DIR _TSM_CONFIG _TSM_CACHE
  unset ANFS_TSM_AUTHKEY_MODE _TSM_IN_SECRETS ANFS_TSM_SECRETS_CMD ANFS_TSM_SECRETS_FILES _TSM_SECRETS_DIR
  export ANFS_TSM_LIB_HOME="$PKG/home/.local/lib/anfs/tools/tsm"
  export ANFS_LOG=off   # no log file from tests (lib/anfs/log.sh)
  mkdir -p "$XDG_CONFIG_HOME/tailscale" "$TMP/bin"

  export PATH="$TMP/bin:$PATH"
  export TAILSCALE_BIN="$TMP/bin/tailscale"
  export TS_AUTHKEY="tskey-client-TESTSECRET"

  stub_tailscale NeedsLogin
  write_config
}

# A stub that records its argv so tests can assert on what tsm actually ran.
stub_tailscale() {
  local state="${1:-NeedsLogin}"
  cat > "$TMP/bin/tailscale" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$TMP/argv.log"
case "\$1 \$2" in "status --json") echo '{"BackendState":"$state"}'; exit 0 ;; esac
case "\$1" in
  version) echo "1.80.0"; exit 0 ;;
  status)  if [ "$state" = NeedsLogin ]; then echo "Logged out."; exit 1; else echo "100.1.2.3 box"; exit 0; fi ;;
  debug)   exit 1 ;;
  up)      [ "\$2" = --help ] && { echo "--auth-key string   value, or file: path"; exit 0; }; exit 0 ;;
  set)     exit 0 ;;
esac
exit 0
EOF
  chmod +x "$TMP/bin/tailscale"
}

write_config() {
  cat > "$XDG_CONFIG_HOME/tailscale/config.yml" <<EOF
hostname: ${1:-testbox}
tags: [${2-tag:server}]
ssh: true
accept_dns: true
accept_routes: ${3:-false}
exit_node: "${4:-}"
EOF
}

# A path as the text shows it: ~ for $HOME (lib/anfs/detail.sh)
disp() { case "$1" in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf '%s' "$1" ;; esac; }

# --- flag translation ------------------------------------------------------

@test "show: Name: first, the commands, the ownership; --json the flags as lists" {
  run "$TSM" render
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: testbox" ]
  [ "${lines[1]}" = "Config: $(disp "$XDG_CONFIG_HOME")/tailscale/config.yml" ]
  [[ "${lines[2]}" == "Join: tailscale up --auth-key=<TS_AUTHKEY> "*"--hostname=testbox"* ]]
  [[ "${lines[3]}" == "Apply: tailscale set "* ]]
  [[ "${lines[4]}" == "Ownership: tagged (tag:server: owned by the tailnet, key expiry disabled)" ]]
  run "$TSM" render --json
  [ "$(yq -p json -r '.hostname' <<< "$output")" = testbox ]
  [ "$(yq -p json -r '.ownership' <<< "$output")" = tagged ]
  [ "$(yq -p json -r '.tags | join(",")' <<< "$output")" = "tag:server" ]
  [ "$(yq -p json -r '.join_flags[] | select(. == "--hostname=testbox")' <<< "$output")" = "--hostname=testbox" ]
  [ "$(yq -p json -r '.apply_flags[] | select(test("advertise-tags"))' <<< "$output")" = "" ]
}


@test "config keys become tailscale flags" {
  run "$TSM" render
  [ "$status" -eq 0 ]
  [[ "$output" == *"--hostname=testbox"* ]]
  [[ "$output" == *"--advertise-tags=tag:server"* ]]
  [[ "$output" == *"--ssh=true"* ]]
}

@test "booleans are passed explicitly, since tailscale up does not persist flags" {
  run "$TSM" render
  [[ "$output" == *"--accept-routes=false"* ]]
}

@test "tags are join-only and never reach tailscale set" {
  run "$TSM" render
  local setline; setline="$(echo "$output" | grep '^Apply:')"
  [[ "$setline" != *"advertise-tags"* ]]
}

@test "an unset key is not passed at all" {
  printf 'hostname: bare\n' > "$XDG_CONFIG_HOME/tailscale/config.yml"
  run "$TSM" render
  [[ "$output" != *"--ssh"* ]]
  [[ "$output" != *"--accept-routes"* ]]
}

@test "a misspelled key is reported rather than silently ignored" {
  printf 'hostname: x\naccept-routes: true\n' > "$XDG_CONFIG_HOME/tailscale/config.yml"
  run "$TSM" render
  [[ "$output" == *"unknown key(s)"* ]]
  [[ "$output" == *"accept-routes"* ]]
}

# --- the credential --------------------------------------------------------

@test "the key never appears in argv when the CLI accepts file:" {
  rm -f "$TMP/argv.log"
  run "$TSM" join --yes
  [ "$status" -eq 0 ]
  run grep -c TESTSECRET "$TMP/argv.log"
  [ "$output" = "0" ]
}

@test "an OAuth secret with no tags is refused, because it can only tag" {
  write_config testbox "" false
  run "$TSM" join --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"only create a tagged node"* ]]
}

@test "a plain auth key warns about the 90-day cap" {
  export TS_AUTHKEY="tskey-auth-SOMETHING"
  run "$TSM" join --yes
  [[ "$output" == *"90 days"* ]]
}

@test "an unrecognised credential is rejected" {
  export TS_AUTHKEY="hunter2"
  run "$TSM" join --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"not a Tailscale key"* ]]
}

# --- the key handoff, access denied and the mask (r-20261219-1) ------------

# A tailscale whose `up` is STUB_UP: ok, denied (tailscaled's checkprefs refusal and its hint,
# which quotes the command line), fail, or echo (prints the key it was given, on stdout and
# stderr); `up --help` names file: unless STUB_HELP=nofile; `debug prefs` has STUB_OPERATOR as
# OperatorUser. sudo is a stub that records and fails: no test reaches a real one.
stub_up() {
  cat > "$TMP/bin/tailscale" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$TMP/argv.log"
case "\$1 \$2" in
  "status --json") echo '{"BackendState":"NeedsLogin"}'; exit 0 ;;
  "debug prefs")   echo "{\"OperatorUser\":\"\${STUB_OPERATOR:-}\"}"; exit 0 ;;
  "up --help")     [ "\${STUB_HELP:-file}" = file ] && echo "--auth-key string   value, or file: path" || echo "--auth-key string"; exit 0 ;;
esac
case "\$1" in
  version) echo "1.80.0"; exit 0 ;;
  status)  echo "Logged out."; exit 1 ;;
  up)
    k="\${2#--auth-key=}"
    [ "\$k" = file:/dev/fd/3 ] && k="\$(cat /dev/fd/3)"
    case "\${STUB_UP:-ok}" in
      denied) echo "Access denied: checkprefs access denied" >&2
              echo "Use 'sudo tailscale \$*'." >&2; exit 1 ;;
      fail)   echo "backend error: invalid key" >&2; exit 1 ;;
      echo)   echo "got \$k"; echo "err \$k" >&2; exit 0 ;;
    esac
    exit 0 ;;
esac
exit 0
EOF
  chmod +x "$TMP/bin/tailscale"
  printf '#!/bin/sh\necho "sudo $*" >> "%s/argv.log"\nexit 1\n' "$TMP" > "$TMP/bin/sudo"
  chmod +x "$TMP/bin/sudo"
}

@test "access denied: stops with the operator fix, never retries with the key in argv" {
  stub_up
  rm -f "$TMP/argv.log"
  STUB_UP=denied run "$TSM" join --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"neither root nor tailscale's operator"* ]]
  [[ "$output" == *"sudo tailscale set --operator=$(id -un)"* ]]
  [[ "$output" != *TESTSECRET* ]]
  [[ "$output" != *"falling back"* ]]
  [ "$(grep -c '^up --auth-key' "$TMP/argv.log")" = 1 ]
  grep -q '^up --auth-key=file:/dev/fd/3' "$TMP/argv.log"
  run grep -c TESTSECRET "$TMP/argv.log"
  [ "$output" = 0 ]
}

@test "access denied with the key in argv: tailscale's hint is relayed with the key masked" {
  stub_up
  STUB_UP=denied STUB_HELP=nofile run "$TSM" join --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"--auth-key=<TS_AUTHKEY>"* ]]
  [[ "$output" != *TESTSECRET* ]]
  [[ "$output" == *"sudo tailscale set --operator="* ]]
}

@test "a CLI without file: gets the key in argv (decided once, from its help)" {
  stub_up
  rm -f "$TMP/argv.log"
  STUB_HELP=nofile run "$TSM" join --yes
  [ "$status" -eq 0 ]
  grep -q '^up --auth-key=tskey-client-TESTSECRET ' "$TMP/argv.log"
  [ "$(grep -c '^up --auth-key' "$TMP/argv.log")" = 1 ]
  [[ "$output" != *TESTSECRET* ]]
}

@test "any other failure of the file: handoff is not retried in argv" {
  stub_up
  rm -f "$TMP/argv.log"
  STUB_UP=fail run "$TSM" join --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not retry"* ]]
  [ "$(grep -c '^up --auth-key' "$TMP/argv.log")" = 1 ]
  run grep -c TESTSECRET "$TMP/argv.log"
  [ "$output" = 0 ]
}

@test "the key is masked in what tailscale prints, stdout and stderr, in both handoffs" {
  stub_up
  STUB_UP=echo run "$TSM" join --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"got <TS_AUTHKEY>"* && "$output" == *"err <TS_AUTHKEY>"* ]]
  [[ "$output" != *TESTSECRET* ]]
  STUB_UP=echo run "$TSM" join --yes 2>/dev/null
  [[ "$output" == *"got <TS_AUTHKEY>"* ]]
  STUB_UP=echo STUB_HELP=nofile run "$TSM" join --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"got <TS_AUTHKEY>"* && "$output" == *"err <TS_AUTHKEY>"* ]]
  [[ "$output" != *TESTSECRET* ]]
}

@test "linux, not root, no operator: join, installation validate and show say so up front" {
  stub_up
  export _TSM_PLATFORM=linux
  rm -f "$TMP/argv.log"
  run "$TSM" join --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"neither root nor tailscale's operator"* ]]
  [[ "$output" == *"sudo tailscale set --operator=$(id -un)"* ]]
  [[ "$output" == *"operator: $(id -un)"* ]]
  [[ "$output" != *TESTSECRET* ]]
  run grep -c -e '^up --auth-key' -e '^sudo' "$TMP/argv.log"
  [ "$output" = 0 ]
  run "$TSM" installation validate
  [[ "$output" == *"tsm join is refused"* ]]
  run "$TSM" show --json
  [ "$(yq -p json -r '.operator' <<< "$output")" = none ]
  run "$TSM" show
  [[ "$output" == *"Operator: none"* ]]
}

@test "linux, the daemon's operator: join goes ahead with no sudo, the key over the fd" {
  stub_up
  export _TSM_PLATFORM=linux STUB_OPERATOR="$(id -un)"
  rm -f "$TMP/argv.log"
  run "$TSM" join --yes
  [ "$status" -eq 0 ]
  grep -q '^up --auth-key=file:/dev/fd/3' "$TMP/argv.log"
  run grep -c '^sudo' "$TMP/argv.log"
  [ "$output" = 0 ]
  run "$TSM" show --json
  [ "$(yq -p json -r '.operator' <<< "$output")" = operator ]
}

# --- no prerequisite gate (anfs-zob9x Q8) -----------------------------------

@test "join asks nothing of the tailnet's setup: no prompt, no acknowledgement kept" {
  run "$TSM" join </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" != *"prerequisites"* ]]
  [ ! -e "$XDG_CACHE_HOME/anfs/tools/tsm/prereqs-ack" ]
  grep -q '^up --auth-key=file:/dev/fd/3' "$TMP/argv.log"
  run "$TSM" show --json
  [ "$(jq 'has("prereq_ack")' <<< "$output")" = false ]
}

# --- not cutting off the branch you are sitting on -------------------------

@test "accept_routes over ssh is refused by default" {
  write_config testbox tag:server true
  SSH_CONNECTION="10.0.0.5 1 172.31.16.26 22" run "$TSM" join --dry-run
  [ "$status" -ne 0 ]
  [[ "$output" == *"refusing"* ]]
}

@test "exit_node over ssh is refused by default" {
  write_config testbox tag:server false "100.9.9.9"
  SSH_CONNECTION="10.0.0.5 1 172.31.16.26 22" run "$TSM" join --dry-run
  [ "$status" -ne 0 ]
  [[ "$output" == *"refusing"* ]]
}

@test "--yes overrides the guard but says so" {
  write_config testbox tag:server true
  SSH_CONNECTION="10.0.0.5 1 172.31.16.26 22" run "$TSM" join --yes --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"console access"* ]]
}

@test "the guard is silent when not connected over ssh" {
  write_config testbox tag:server true
  run env -u SSH_CONNECTION "$TSM" join --dry-run
  [ "$status" -eq 0 ]
}

# --- idempotency -----------------------------------------------------------

@test "an already-joined node reconciles instead of re-authenticating" {
  stub_tailscale Running
  rm -f "$TMP/argv.log"
  run "$TSM" join --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"already joined"* ]]
  run grep -c '^up ' "$TMP/argv.log"
  [ "$output" = "0" ]
  run grep -c '^set ' "$TMP/argv.log"
  [ "$output" != "0" ]
}

@test "a logged-out daemon is treated as reachable, not dead" {
  # `tailscale status` exits non-zero when logged out; under pipefail that once read
  # as a dead daemon, which would block the very first join.
  run "$TSM" show
  [[ "$output" == *"Daemon: responding"* ]]
  run "$TSM" show --json
  [ "$(yq -p json -r '.daemon' <<< "$output")" = responding ]
  [ "$(yq -p json -r '.key_handoff_forced' <<< "$output")" = false ]
  [ "$(yq -p json -r '.config' <<< "$output")" = "$XDG_CONFIG_HOME/tailscale/config.yml" ]
}

# --- misc ------------------------------------------------------------------

@test "a missing config is an error that says how to fix it" {
  rm -f "$XDG_CONFIG_HOME/tailscale/config.yml"
  run "$TSM" render
  [ "$status" -ne 0 ]
  [[ "$output" == *"config.example.yml"* ]]
}

@test "help prereqs runs without a config and without a tailnet; installation validate says the config is missing" {
  rm -f "$XDG_CONFIG_HOME/tailscale/config.yml"
  run "$TSM" help prereqs
  [ "$status" -eq 0 ]
  [[ "$output" == *"OAuth client"* && "$output" == *"tsm installation validate"* ]]
  run "$TSM" installation validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"config"*"fail"*"config.example.yml"* ]] || { echo "$output"; false; }
}

@test "help prereqs: the tailnet's policy file is its deployment's, no tag owners or SSH grant to copy" {
  run "$TSM" help prereqs
  [ "$status" -eq 0 ]
  [[ "$output" == *"policy file is not tsm's"*"anfs/tailnet"* ]] || { echo "$output"; false; }
  [[ "$output" != *"tagOwners"* && "$output" != *"Grant SSH access"* ]]
}

@test "installation validate: the config, the credential, the tags and the operator, as rows" {
  _ANFS_TABLE=tsv run "$TSM" installation validate -a
  [[ "$output" == *"config"$'\t'"ok"* ]] || { echo "$output"; false; }
  [[ "$output" == *"TS_AUTHKEY"$'\t'"credential"* ]]
  [[ "$output" == *"tags"$'\t'"ok"$'\t'"tag:server"* ]]
  [[ "$output" == *"tailscale"$'\t'"operator"* ]]
  [[ "$output" != *TESTSECRET* ]]
  run "$TSM" installation validate --json
  [ "$(jq '[.[] | select(.rule == "tags")] | length' <<< "$output")" -ge 1 ] || { echo "$output"; false; }
}

@test "an unknown command fails rather than doing something surprising" {
  run "$TSM" frobnicate
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown command"* ]]
}

# --- the command line (lib/anfs/cli.sh) ------------------------------------

@test "an option the command does not take is a usage error" {
  run "$TSM" show --dry-run
  [ "$status" -eq 64 ]
  [[ "$output" == *"usage: tsm show"* ]]
  run "$TSM" render --dry-run
  [ "$status" -eq 0 ]
  run "$TSM" frobnicate
  [ "$status" -eq 64 ]
}

@test "-y/--yes is taken after any command (core's cli.sh), render's too" {
  run "$TSM" render --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"--hostname=testbox"* ]]
  run "$TSM" render -y
  [ "$status" -eq 0 ]
}

@test "status hands what follows a -- on to tailscale" {
  stub_tailscale Running
  run "$TSM" status -- --json
  [ "$status" -eq 0 ]
  grep -qx "status --json" "$TMP/argv.log"
}

# --- settings and directories ----------------------------------------------

@test "the tailnet config is under ANFS_TSM_TAILSCALE_DIR; tsm's own cache under ~/.cache/anfs/tools/tsm" {
  run "$TSM" show
  [[ "$output" == *"Config: $(disp "$XDG_CONFIG_HOME")/tailscale/config.yml"* ]]
  [[ "$output" == *"Cache: $(disp "$XDG_CACHE_HOME")/anfs/tools/tsm"* ]]
  mkdir -p "$TMP/elsewhere"
  write_config other
  mv "$XDG_CONFIG_HOME/tailscale/config.yml" "$TMP/elsewhere/config.yml"
  ANFS_TSM_TAILSCALE_DIR="$TMP/elsewhere" run "$TSM" render
  [ "$status" -eq 0 ]
  [[ "$output" == *"other"* ]]
}

@test "ANFS_TSM_CONFIG_HOME is tsm's own: tsm.local.env there sets ANFS_TSM_AUTHKEY_MODE" {
  mkdir -p "$XDG_CONFIG_HOME/anfs/tools/tsm"
  printf 'ANFS_TSM_AUTHKEY_MODE=argv\n' > "$XDG_CONFIG_HOME/anfs/tools/tsm/tsm.local.env"
  run "$TSM" show
  [[ "$output" == *"Key handoff: argv (forced by ANFS_TSM_AUTHKEY_MODE)"* ]]
  rm "$XDG_CONFIG_HOME/anfs/tools/tsm/tsm.local.env"
  run "$TSM" show
  [[ "$output" == *"(probed)"* ]]
}

# The package's post_install, sourced as ppm sources a hook: paths.sh loaded, ppm's two helpers
hook() {
  "$BASH" -c 'set -euo pipefail
    source "$HOME/.anfs-lib/paths.sh"
    user_message() { printf "MSG %b\n" "$*"; }
    ppm_fail() { echo "FAIL $*"; }
    source "$1"
    post_install' _ "$PKG/install.sh"
}

@test "the install hook neither joins nor serves: it says the two commands (anfs-zob9x Q3)" {
  mkdir -p "$HOME/.local/bin" "$XDG_CONFIG_HOME/anfs/tools/tsm"
  printf '#!/bin/sh\necho "tsm $*" >> "%s/tsm.log"\n' "$TMP" > "$HOME/.local/bin/tsm"
  chmod +x "$HOME/.local/bin/tsm"
  # an old machine-local opt-in is no longer read
  printf 'ANFS_TSM_AUTOJOIN=true\n' > "$XDG_CONFIG_HOME/anfs/tools/tsm/tsm.local.env"
  printf '443:\n  /: http://127.0.0.1:9292\n' > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  run hook
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"tsm join"* && "$output" == *"tsm serve apply"* ]]
  [ ! -e "$TMP/tsm.log" ]
  rm "$XDG_CONFIG_HOME/tailscale/config.yml" "$XDG_CONFIG_HOME/tailscale/serve.yml"
  run hook
  [ "$status" -eq 0 ]
  [[ "$output" == *"cp ~/.config/tailscale/config.example.yml"* && "$output" != *"serve apply"* ]]
  [ ! -e "$TMP/tsm.log" ]
}

@test "tsm config: list, set and get on a temp home (core's lib/anfs/config.sh)" {
  [[ -f "$HOME/.anfs-lib/config.sh" ]] || skip "this core's lib/anfs has no config.sh"
  mkdir -p "$XDG_CONFIG_HOME/anfs/tools/tsm"
  cp "$BATS_TEST_DIRNAME/../home/.config/anfs/tools/tsm/tsm.env" "$XDG_CONFIG_HOME/anfs/tools/tsm/"
  run "$TSM" config list
  [ "$status" -eq 0 ]
  [[ "$output" == *"ANFS_TSM_AUTHKEY_MODE"$'\t'"-"$'\t'"default"* ]]
  run "$TSM" config set ANFS_TSM_AUTHKEY_MODE=argv
  [ "$status" -eq 0 ]
  grep -qx "ANFS_TSM_AUTHKEY_MODE=argv" "$XDG_CONFIG_HOME/anfs/tools/tsm/tsm.local.env"
  run "$TSM" config show ANFS_TSM_AUTHKEY_MODE
  [ "$output" = "argv" ]
}

# --- serve list: what this host serves on the tailnet ---------------------

# A tailscale whose `serve status --json` and `status --json` are the named files
stub_serve() {
  cat > "$TMP/bin/tailscale" <<EOF2
#!/usr/bin/env bash
echo "\$*" >> "$TMP/argv.log"
case "\$1 \$2" in
  "serve status") [ -f "$TMP/serve.json" ] || exit 1; cat "$TMP/serve.json" ;;
  "status --json") [ -f "$TMP/status.json" ] || exit 1; cat "$TMP/status.json" ;;
  *) exit 1 ;;
esac
EOF2
  chmod +x "$TMP/bin/tailscale"
  printf '{"BackendState":"Running","Self":{"DNSName":"box.tail.ts.net."}}\n' > "$TMP/status.json"
}

@test "serve list: each served URL, its target and local port; 443 and / as a URL writes them" {
  stub_serve
  cat > "$TMP/serve.json" <<'JSON'
{"TCP":{"443":{"HTTPS":true},"8443":{"HTTPS":true},"80":{"HTTP":true},"5432":{"TCPForward":"127.0.0.1:5432"}},
 "Web":{"box.tail.ts.net:443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:9292"}}},
        "box.tail.ts.net:8443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:19292"}}},
        "box.tail.ts.net:80":{"Handlers":{"/docs":{"Path":"/srv/docs"}}}},
 "AllowFunnel":{"box.tail.ts.net:80":true}}
JSON
  run "$TSM" serve list --json </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r 'length' <<< "$output")" = 4 ]
  [ "$(yq -p json -r '.[] | select(.port == 9292) | .url' <<< "$output")" = "https://box.tail.ts.net/" ]
  [ "$(yq -p json -r '.[] | select(.port == 19292) | .url' <<< "$output")" = "https://box.tail.ts.net:8443/" ]
  [ "$(yq -p json -r '.[] | select(.kind == "path") | .url' <<< "$output")" = "http://box.tail.ts.net/docs" ]
  [ "$(yq -p json -r '.[] | select(.kind == "path") | .funnel' <<< "$output")" = true ]
  [ "$(yq -p json -r '.[] | select(.kind == "tcp") | .url' <<< "$output")" = "tcp://box.tail.ts.net:5432" ]
  [ "$(yq -p json -r '.[0].online' <<< "$output")" = true ]
  run "$TSM" serve ls </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"https://box.tail.ts.net/"*"http://127.0.0.1:9292"* ]]
}

@test "serve list: stopped is online false; nothing served, no daemon or bad JSON is an empty list" {
  stub_serve
  printf '{"BackendState":"Stopped","Self":{"DNSName":"box.tail.ts.net."}}\n' > "$TMP/status.json"
  printf '{"Web":{"box.tail.ts.net:443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:9292"}}}}}\n' > "$TMP/serve.json"
  run "$TSM" serve list --json </dev/null
  [ "$(yq -p json -r '.[0].online' <<< "$output")" = false ]
  printf '{}\n' > "$TMP/serve.json"
  run "$TSM" serve list --json </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "[]" ]
  rm -f "$TMP/serve.json" "$TMP/status.json"
  run "$TSM" serve list --json </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "[]" ]
  printf 'not json\n' > "$TMP/serve.json"
  run "$TSM" serve list --json </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "[]" ]
}

# --- serve apply: what this host declares it serves ------------------------

# A tailscale that answers status, `serve status --json` from serve.json, and records `serve --bg`
# (failing it when STUB_SERVE_FAIL is set)
stub_apply() {
  cat > "$TMP/bin/tailscale" <<EOF2
#!/usr/bin/env bash
echo "\$*" >> "$TMP/argv.log"
case "\$1 \$2" in
  "serve status") cat "$TMP/serve.json" ;;
  "serve --bg") [ -z "\${STUB_SERVE_FAIL:-}" ] || { echo "serve: refused" >&2; exit 1; } ;;
  "serve --https="*) [ -z "\${STUB_SERVE_FAIL:-}" ] || { echo "serve: refused" >&2; exit 1; } ;;
  "status "*|"status") echo "100.1.2.3 box" ;;
  *) exit 1 ;;
esac
EOF2
  chmod +x "$TMP/bin/tailscale"
  cat > "$TMP/serve.json" <<'JSON'
{"Web":{"box.tail.ts.net:443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:9292"}}},
        "box.tail.ts.net:8443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:19292"}}}}}
JSON
  cat > "$XDG_CONFIG_HOME/tailscale/serve.yml" <<'YAML'
443:
  /: http://127.0.0.1:9292
  /grafana: http://127.0.0.1:8080/grafana
YAML
  : > "$TMP/argv.log"
}

@test "serve apply: sets what is declared and not served, leaves what matches and what is not declared" {
  stub_apply
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  [ "$(grep -c '^serve --bg' "$TMP/argv.log")" = 1 ]
  grep -qx 'serve --bg --https=443 --set-path=/grafana http://127.0.0.1:8080/grafana' "$TMP/argv.log"
  [[ "$output" == *":443/ "*"ok"*"http://127.0.0.1:9292"* ]]
  [[ "$output" == *":443/grafana"*"set"*"http://127.0.0.1:8080/grafana"* ]]
  [[ "$output" == *":8443/"*"kept"*"not in"*"left as is"* ]]
}

@test "serve apply: a changed target is set again; -n only says what it would run" {
  stub_apply
  printf '443:\n  /: http://127.0.0.1:9393\n' > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  run "$TSM" serve apply -n </dev/null
  [ "$status" -eq 0 ]
  ! grep -q '^serve --bg' "$TMP/argv.log"
  [[ "$output" == *"would run: tailscale serve --bg --https=443 --set-path=/ http://127.0.0.1:9393"* ]]
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'serve --bg --https=443 --set-path=/ http://127.0.0.1:9393' "$TMP/argv.log"
  [[ "$output" == *"(was http://127.0.0.1:9292)"* ]]
}

@test "serve apply: a target off this host, a bad port or path refuses the whole file" {
  stub_apply
  printf '443:\n  /a: http://10.0.0.5:80\n  b: http://127.0.0.1:1\n  /c: http://127.0.0.1:2\nhttps:\n  /: http://127.0.0.1:3\n' \
    > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  run "$TSM" serve apply </dev/null
  [ "$status" -ne 0 ]
  ! grep -q '^serve --bg' "$TMP/argv.log"
  [[ "$output" == *"10.0.0.5"* && "$output" == *"path b"* && "$output" == *"port https"* ]]
}

@test "serve apply: nothing declared is nothing done; a failed serve fails the run" {
  stub_apply
  rm "$XDG_CONFIG_HOME/tailscale/serve.yml"
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing declared"* ]]
  [ ! -s "$TMP/argv.log" ]
  stub_apply
  STUB_SERVE_FAIL=1 run "$TSM" serve apply </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *":443/grafana"*"failed"* ]]
}

# What serve status says once tsm set /grafana (443's / and 8443's as stub_apply's)
served_grafana() {
  cat > "$TMP/serve.json" <<'JSON'
{"Web":{"box.tail.ts.net:443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:9292"},"/grafana":{"Proxy":"http://127.0.0.1:8080/grafana"}}},
        "box.tail.ts.net:8443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:19292"}}}}}
JSON
}

@test "serve apply: what tsm set and the file drops is removed, -n first; what it never set stays kept (anfs-zob9x Q4 a)" {
  stub_apply
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  # the record holds what it set, and only that
  grep -qx $'443\t/grafana\thttp://127.0.0.1:8080/grafana' "$XDG_STATE_HOME/anfs/tools/tsm/serves.tsv"
  ! grep -q $'^443\t/\t' "$XDG_STATE_HOME/anfs/tools/tsm/serves.tsv"
  served_grafana
  printf '443:\n  /: http://127.0.0.1:9292\n' > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  : > "$TMP/argv.log"
  run "$TSM" serve apply -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *":443/grafana"*"would run: tailscale serve --https=443 --set-path=/grafana off"* ]] || { echo "$output"; false; }
  ! grep -q -- 'off$' "$TMP/argv.log"
  grep -q /grafana "$XDG_STATE_HOME/anfs/tools/tsm/serves.tsv"
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'serve --https=443 --set-path=/grafana off' "$TMP/argv.log"
  [[ "$output" == *":443/grafana"*"removed"*"no longer declares it"* ]]
  [[ "$output" == *":443/ "*"ok"* && "$output" == *":8443/"*"kept"*"not set by tsm"* ]]
  [[ "$output" == *"1 removed"* ]]
  ! grep -q /grafana "$XDG_STATE_HOME/anfs/tools/tsm/serves.tsv"
  [ "$(grep -c 'off$' "$TMP/argv.log")" = 1 ]
  ! grep -q -- '--https=8443' "$TMP/argv.log"
}

@test "serve apply: a serve tsm set and someone changed since is kept; an empty file removes what tsm set; no file changes nothing" {
  stub_apply
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  # changed by hand: not tsm's any more
  sed 's|"/":{"Proxy":"http://127.0.0.1:9292"}|"/":{"Proxy":"http://127.0.0.1:9292"},"/grafana":{"Proxy":"http://127.0.0.1:3000"}|' \
    "$TMP/serve.json" > "$TMP/serve.json.new" && mv "$TMP/serve.json.new" "$TMP/serve.json"
  printf '443:\n  /: http://127.0.0.1:9292\n' > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  : > "$TMP/argv.log"
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *":443/grafana"*"kept"*"not set by tsm"* ]] || { echo "$output"; false; }
  ! grep -q 'off$' "$TMP/argv.log"
  ! grep -q /grafana "$XDG_STATE_HOME/anfs/tools/tsm/serves.tsv"
  # set again by tsm, then an empty file: removed; no file at all: nothing done
  printf '443:\n  /: http://127.0.0.1:9292\n  /grafana: http://127.0.0.1:8080/grafana\n' > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  stub_apply
  run "$TSM" serve apply </dev/null
  served_grafana
  rm "$XDG_CONFIG_HOME/tailscale/serve.yml"
  : > "$TMP/argv.log"
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing declared"* ]]
  [ ! -s "$TMP/argv.log" ]
  : > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -qx 'serve --https=443 --set-path=/grafana off' "$TMP/argv.log"
  [[ "$output" == *":443/ "*"kept"* ]]
}

@test "serve apply: a removal that fails fails the run and stays in the record" {
  stub_apply
  run "$TSM" serve apply </dev/null
  served_grafana
  printf '443:\n  /: http://127.0.0.1:9292\n' > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  STUB_SERVE_FAIL=1 run "$TSM" serve apply </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *":443/grafana"*"failed"*"off"* ]]
  grep -q /grafana "$XDG_STATE_HOME/anfs/tools/tsm/serves.tsv"
}

@test "serve apply: a declared port on funnel is warned about, never turned on" {
  stub_apply
  printf '{"Web":{"box.tail.ts.net:443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:9292"}}}},"AllowFunnel":{"box.tail.ts.net:443":true}}\n' > "$TMP/serve.json"
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *":443 is on funnel"* ]]
  ! grep -q funnel "$TMP/argv.log"
}

# --- serve apply: unix: targets (anfs-1gpkt) ---------------------------------

# stub_apply, plus: `tailscale version` is STUB_VERSION; stat answers `-c %F -- <path>` from
# stat.map (<path><TAB><type>), and only for root when the path is marked root-only (it fails
# for this user, as a 0700 socket dir does); sudo records itself, then runs what follows its --
# as root (SUDO_AS_ROOT=1) unless STUB_SUDO=fail.
stub_unix() {
  stub_apply
  cat > "$TMP/bin/tailscale" <<EOF2
#!/usr/bin/env bash
echo "\$*" >> "$TMP/argv.log"
case "\$1 \$2" in
  "serve status") cat "$TMP/serve.json" ;;
  "serve --bg") [ -z "\${STUB_SERVE_FAIL:-}" ] || { echo "serve: refused" >&2; exit 1; } ;;
  "serve --https="*) [ -z "\${STUB_SERVE_FAIL:-}" ] || { echo "serve: refused" >&2; exit 1; } ;;
  "status "*|"status") echo "100.1.2.3 box" ;;
  "version ") echo "\${STUB_VERSION:-1.106.5}"; echo "  tailscale commit: abc" ;;
  *) exit 1 ;;
esac
EOF2
  cat > "$TMP/bin/stat" <<EOF2
#!/usr/bin/env bash
echo "stat \$*" >> "$TMP/argv.log"
[ "\$1 \$2 \$3" = "-c %F --" ] || exit 2
while IFS=\$'\t' read -r p t who; do
  [ "\$p" = "\$4" ] || continue
  [ "\$who" != root ] || [ -n "\${SUDO_AS_ROOT:-}" ] || { echo "stat: Permission denied" >&2; exit 1; }
  echo "\$t"; exit 0
done < "$TMP/stat.map"
echo "stat: No such file or directory" >&2; exit 1
EOF2
  cat > "$TMP/bin/sudo" <<EOF2
#!/usr/bin/env bash
echo "sudo \$*" >> "$TMP/argv.log"
[ "\${STUB_SUDO:-ok}" = ok ] || exit 1
[ "\$1" = -- ] && shift
SUDO_AS_ROOT=1 exec "\$@"
EOF2
  chmod +x "$TMP/bin/stat" "$TMP/bin/sudo"
  printf '/run/grafana/grafana.sock\tsocket\troot\n/run/open.sock\tsocket\n/run/link.sock\tsymbolic link\n/run/file\tregular file\n' > "$TMP/stat.map"
  printf '443:\n  /: http://127.0.0.1:9292\n  /grafana: unix:/run/grafana/grafana.sock\n' > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  export _TSM_PLATFORM=linux
}

@test "serve apply, linux: a unix: socket is checked as root and served with sudo, named" {
  stub_unix
  run "$TSM" serve apply -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"would run: sudo tailscale serve --bg --https=443 --set-path=/grafana unix:/run/grafana/grafana.sock"* ]]
  ! grep -q '^serve --bg' "$TMP/argv.log"
  # this user could not stat it (a 0700 dir): root did
  grep -qx 'sudo -- stat -c %F -- /run/grafana/grafana.sock' "$TMP/argv.log"
  : > "$TMP/argv.log"
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  grep -qx "sudo -- $TAILSCALE_BIN serve --bg --https=443 --set-path=/grafana unix:/run/grafana/grafana.sock" "$TMP/argv.log"
  [[ "$output" == *":443/grafana"*"set"*"unix:/run/grafana/grafana.sock (with sudo)"* ]]
  [[ "$output" == *":443/ "*"ok"* ]]
}

@test "serve apply, linux: served as the operator too, and every change once a unix: target is live" {
  stub_unix
  export STUB_OPERATOR="$(id -un)"
  printf '443:\n  /: http://127.0.0.1:9393\n' > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  printf '{"Web":{"box.tail.ts.net:443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:9292"},"/grafana":{"Proxy":"unix:/run/grafana/grafana.sock"}}}}}\n' > "$TMP/serve.json"
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  grep -qx "sudo -- $TAILSCALE_BIN serve --bg --https=443 --set-path=/ http://127.0.0.1:9393" "$TMP/argv.log"
  [[ "$output" == *":443/grafana"*"kept"* ]]
}

@test "serve apply, linux: a unix: target that matches is ok, with nothing run" {
  stub_unix
  printf '{"Web":{"box.tail.ts.net:443":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:9292"},"/grafana":{"Proxy":"unix:/run/grafana/grafana.sock"}}}}}\n' > "$TMP/serve.json"
  run "$TSM" serve apply </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *":443/grafana"*"ok"*"unix:/run/grafana/grafana.sock"* ]]
  ! grep -q 'serve --bg' "$TMP/argv.log"
}

@test "serve apply, linux: a relative, missing, symlinked or plain-file unix: path refuses the file" {
  stub_unix
  printf '443:\n  /a: unix:run/x.sock\n  /b: unix:/run/none.sock\n  /c: unix:/run/link.sock\n  /d: unix:/run/file\n  /e: unix:/run/open.sock\n' \
    > "$XDG_CONFIG_HOME/tailscale/serve.yml"
  run "$TSM" serve apply </dev/null
  [ "$status" -ne 0 ]
  ! grep -q 'serve --bg' "$TMP/argv.log"
  [[ "$output" == *"unix:run/x.sock is not unix:/abs/path"* ]]
  [[ "$output" == *"/run/none.sock does not exist"* ]]
  [[ "$output" == *"/run/link.sock is a symlink"* ]]
  [[ "$output" == *"/run/file is a regular file, not a socket"* ]]
  [[ "$output" != *"/e:"* ]]
  [[ "$output" == *"nothing changed"* ]]
  # a socket this user can stat is not asked of root
  ! grep -q 'sudo -- stat -c %F -- /run/open.sock' "$TMP/argv.log"
}

@test "serve apply, linux: tailscale older than 1.104.4 refuses a unix: target, naming the version" {
  stub_unix
  STUB_VERSION=1.104.2 run "$TSM" serve apply </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"needs tailscale >= 1.104.4 (TS-2026-005, TS-2026-016); this host has 1.104.2"* ]]
  ! grep -q 'serve --bg' "$TMP/argv.log"
  STUB_VERSION=1.110.0 run "$TSM" serve apply -n </dev/null
  [ "$status" -eq 0 ]
  STUB_VERSION=garbage run "$TSM" serve apply </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"this host has no version tsm can read"* ]]
}

@test "serve apply, macOS: a unix: target is refused with the reason, nothing run" {
  stub_unix
  export _TSM_PLATFORM=darwin
  run "$TSM" serve apply </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"unix:/run/grafana/grafana.sock: refused on macOS: tailscale serve cannot reach a socket inside the podman machine"* ]]
  ! grep -q -e 'serve --bg' -e '^sudo' -e '^stat' "$TMP/argv.log"
}

@test "serve list: a unix: target is kind unix, with no port" {
  stub_serve
  printf '{"TCP":{"443":{"HTTPS":true}},"Web":{"box.tail.ts.net:443":{"Handlers":{"/grafana":{"Proxy":"unix:/run/grafana/grafana.sock"}}}}}\n' > "$TMP/serve.json"
  run "$TSM" serve list --json </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[0].kind' <<< "$output")" = unix ]
  [ "$(yq -p json -r '.[0].url' <<< "$output")" = "https://box.tail.ts.net/grafana" ]
  [ "$(yq -p json -r '.[0].target' <<< "$output")" = "unix:/run/grafana/grafana.sock" ]
  [ "$(yq -p json -r '.[0].port' <<< "$output")" = null ]
  run "$TSM" serve list </dev/null
  [[ "$output" == *"https://box.tail.ts.net/grafana"*"unix:/run/grafana/grafana.sock"* ]]
}

@test "the toolkit API may run tsm (package.yml meta: {rpc: true}); its reads are serve list, status, show, config list and show, git and validate; render writes; join, apply and serve apply need a terminal" {
  [ "$(yq -r '.meta.rpc' "$PKG/package.yml")" = true ]
  [ "$("$TSM" __grant serve list | tr '\0' '|')" = 'read|serve list|' ]
  [ "$("$TSM" __grant serve apply | tr '\0' '|')" = 'terminal|serve apply|' ]
  [ "$("$TSM" __grant join | tr '\0' '|')" = 'terminal|join|' ]
  [ "$("$TSM" __grant apply | tr '\0' '|')" = 'terminal|apply|' ]
  [ "$("$TSM" __grant render | tr '\0' '|')" = 'write|render|' ]
  [ "$("$TSM" __schema | yq -p json -o json -I0 '[.methods[] | select(.["x-anfs-grant"] == "terminal") | .name]')" = '["tsm.node.join","tsm.node.apply","tsm.serve.apply"]' ]

  [ "$("$TSM" __schema | yq -p json -o json -I0 '[.methods[] | select(.["x-anfs-grant"] == "read") | .name]')" = '["tsm.node.status","tsm.serve.list","tsm.node.show","tsm.config.list","tsm.config.show","tsm.git.history.list","tsm.git.history.show","tsm.git.diff","tsm.git.status","tsm.git.check","tsm.config.validate","tsm.installation.validate"]' ]
}

# The secrets tool (ANFS_TSM_SECRETS_CMD, ANFS_TSM_SECRETS_FILES): tsm names none; a host's settings do
vault_stub() {
  cat > "$TMP/bin/vault" <<STUB
#!/usr/bin/env bash
echo "vault \$*" >> "$TMP/vault.log"
case "\$1" in
  get)  [ "\$2" = TS_AUTHKEY ] && echo tskey-client-FROMVAULT ;;
  exec) shift 2; TS_AUTHKEY=tskey-client-FROMVAULT exec "\$@" ;;
esac
STUB
  chmod +x "$TMP/bin/vault"
}

@test "no secrets tool set: the key is the environment's; show says none is set; installation validate says to export it" {
  unset TS_AUTHKEY
  run "$TSM" show
  [ "$status" -eq 0 ]
  [[ "$output" == *"none set"* ]]
  run "$TSM" installation validate
  [[ "$output" == *"no secrets tool (ANFS_TSM_SECRETS_CMD)"* ]]
}

@test "ANFS_TSM_SECRETS_CMD and a ANFS_TSM_SECRETS_FILES file beside the config: tsm re-execs itself under the tool's exec, once" {
  vault_stub
  unset TS_AUTHKEY
  : > "$XDG_CONFIG_HOME/tailscale/secrets.toml"
  export ANFS_TSM_SECRETS_CMD=vault ANFS_TSM_SECRETS_FILES="x.toml secrets.toml"
  run "$TSM" show
  [ "$status" -eq 0 ]
  grep -q 'vault exec -- .*/tsm show' "$TMP/vault.log" || { cat "$TMP/vault.log"; false; }
  [ "$(grep -c '^vault exec' "$TMP/vault.log")" -eq 1 ]
  [[ "$output" == *"vault"*"config in"* ]]
}

@test "ANFS_TSM_SECRETS_CMD without a file of ANFS_TSM_SECRETS_FILES: no re-exec; the key is asked of the tool's get" {
  vault_stub
  unset TS_AUTHKEY
  export ANFS_TSM_SECRETS_CMD=vault ANFS_TSM_SECRETS_FILES="secrets.toml"
  run "$TSM" installation validate -a
  ! grep -q '^vault exec' "$TMP/vault.log"
  grep -qx 'vault get TS_AUTHKEY' "$TMP/vault.log"
  [[ "$output" == *"TS_AUTHKEY"*"resolves: an OAuth client secret"* ]] || { echo "$output"; false; }
}
