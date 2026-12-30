#!/usr/bin/env bats
# lib/anfs/github-app.sh and lib/anfs/git-credential.sh (mesa, anfs-zud2s): git over https as an
# organisation's GitHub App. The JWT (RS256, its signature checked with the public half), the
# installation and its token from a fake GitHub API (fixtures/github-api.py on the loopback: it
# checks each JWT as GitHub does), the cache, git's get, store and erase, the owner's helper in a
# git config (set, its state, unset; the system's helper reset for that owner alone), and the
# errors that name what is missing without a value. The key is a throwaway made here; the
# secrets manager is a fake reading files; nothing reaches GitHub, a real secrets manager, the
# person's git config or the network beyond 127.0.0.1.
# Run: bats packages/core/tests/git-credential.bats

load not

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_SECRETS_CMD AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup_file() {
  local k="$BATS_FILE_TMPDIR/keys"
  mkdir -p "$k"
  openssl genrsa -out "$k/app.pem" 2048 2>/dev/null
  openssl rsa -in "$k/app.pem" -pubout -out "$k/app.pub" 2>/dev/null
  openssl genrsa -out "$k/other.pem" 2048 2>/dev/null
  # the python itself, found while HOME is still the runner's (a version manager's shim reads
  # its config from HOME)
  PY=""
  ! command -v python3 >/dev/null 2>&1 || PY=$(python3 -c 'import sys; print(sys.executable)' 2>/dev/null) || PY=""
  export PY
}

setup() {
  [ -n "${PY:-}" ] || skip "no python3: the fake GitHub API"
  LIB="$(cd -P "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd -P)"
  FIX="$BATS_TEST_DIRNAME/fixtures"
  T="$BATS_TEST_TMPDIR"
  KEYS="$BATS_FILE_TMPDIR/keys"
  mkdir -p "$T/home" "$T/bin" "$T/sys" "$T/api" "$T/run" "$T/secrets/rws"
  chmod 700 "$T/run"
  export HOME=$(cd -P "$T/home" && pwd -P)
  [ "$HOME" != /Users/robertroach ] || return 1
  # the tools the library and git run: these alone, curl a wrapper that logs its argv
  local c p
  for c in bash env sh cat date mkdir mktemp dirname basename readlink awk sed grep tr head tail wc sort cut uname jq yq ln rm mv chmod openssl git; do
    p=$(command -v "$c" 2>/dev/null) && ln -sf "$p" "$T/sys/$c"
  done
  REAL_CURL=$(command -v curl)
  cat > "$T/bin/curl" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$T/curl-argv"
exec "$REAL_CURL" "\$@"
EOF
  # the secrets manager: \`secrets get <org>/<name>\` prints $T/secrets/<org>/<name>; each call logged
  cat > "$T/bin/secrets" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$T/secrets-calls"
[ "\$1" = get ] || exit 2
[ -f "$T/secrets/\$2" ] || { echo "no such secret \$2" >&2; exit 3; }
cat "$T/secrets/\$2"
EOF
  # the helper as a command would run it (mesa Q1 names the command): git appends the action
  cat > "$T/bin/helper" <<EOF
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/paths.sh"
source "$LIB/git-credential.sh"
GC_OWNER="\$1" GC_ORG="\$2"
GC_SECRETS="secrets get" GC_API="\${TEST_API:-}" GC_PERMISSIONS="\${TEST_PERMS:-}"
rc=0
anfs_gitcred "\$3" || rc=\$?
(( rc == 0 )) || printf 'helper: %s\n' "\$GC_WHY" >&2
exit \$rc
EOF
  # the system's own helper (as Homebrew's osxkeychain): it answers anyone, and says it did
  cat > "$T/bin/git-credential-system" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$1" >> "$T/system-calls"
[ "\$1" = get ] && printf 'username=person\npassword=persons-own\n'
exit 0
EOF
  chmod +x "$T/bin/curl" "$T/bin/secrets" "$T/bin/helper" "$T/bin/git-credential-system"
  printf 'Iv1.testclient\n' > "$T/secrets/rws/github-app-client-id"
  cp "$KEYS/app.pem" "$T/secrets/rws/github-app-private-key"
  printf '[credential]\n\thelper = system\n' > "$T/system.gitconfig"
  : > "$T/home/.gitconfig"
  # the fake GitHub API, for rws-io, with this key's public half and this client id
  "$PY" -u "$FIX/github-api.py" "$T/api" "$KEYS/app.pub" Iv1.testclient rws-io > "$T/api.out" 2>&1 </dev/null 3>&- &
  API_PID=$!
  local i port=""
  for i in $(seq 1 50); do
    port=$(sed -n 's/^port \([0-9]*\)$/\1/p' "$T/api.out")
    [ -z "$port" ] || break
    sleep 0.1
  done
  [ -n "$port" ] || { cat "$T/api.out" >&2; return 1; }
  API="http://127.0.0.1:$port"
}

teardown() { [ -z "${API_PID:-}" ] || kill "$API_PID" 2>/dev/null || true; }

# A command in a clean environment: this test's tools, HOME, XDG and git config only
e() {
  env -i HOME="$HOME" PATH="$T/bin:$T/sys" TMPDIR="$T" LANG="${LANG:-C}" \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" \
    XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" _ANFS_MACHINE_DEFAULT= ANFS_LIB="$LIB" \
    GIT_CONFIG_SYSTEM="$T/system.gitconfig" GIT_CONFIG_GLOBAL="$HOME/.gitconfig" GIT_TERMINAL_PROMPT=0 \
    TEST_API="$API" "$@"
}

# git's request for <owner>/<repo> on <host> (github.com) to the helper, its action <action>
ask() {
  local action="$1" owner="${2:-rws-io}" host="${3:-github.com}" more="${4:-}"
  run --separate-stderr e bash -c 'printf "protocol=https\nhost=%s\npath=%s/anfs.git\n%s\n" "$2" "$3" "$4" | helper rws-io rws "$1"' _ "$action" "$host" "$owner" "$more"
}

# In a bash that sourced the libraries (this test's environment)
lib() { run --separate-stderr e bash -c 'set -euo pipefail; source "$1/paths.sh"; source "$1/git-credential.sh"; eval "$2"' _ "$LIB" "$1"; }

# Nothing secret in what the helper printed on stderr, curl's argv or the secrets' argv
no_secret_leaked() {
  local key_line
  key_line=$(sed -n 2p "$KEYS/app.pem")
  not grep -qF -- "$key_line" <<< "$stderr"
  not grep -q 'BEGIN' <<< "$stderr"
  not grep -q 'ghs_' <<< "$stderr"
  not grep -q 'eyJ' <<< "$stderr"
  if [ -f "$T/curl-argv" ]; then
    not grep -q 'ghs_\|eyJ\|BEGIN' "$T/curl-argv"
    not grep -qF -- "$key_line" "$T/curl-argv"
  fi
  if [ -f "$T/secrets-calls" ]; then not grep -qv '^get rws/github-app-' "$T/secrets-calls"; fi
}

@test "the JWT: RS256, iss the client id, iat 60 s back, exp 9 minutes on, signed with the app's key" {
  lib 'anfs_github_app_jwt Iv1.testclient "'"$KEYS"'/app.pem"; printf "%s\n" "$REPLY"'
  [ "$status" -eq 0 ]
  local jwt="$output" h c s now
  IFS=. read -r h c s <<< "$jwt"
  b64d() { local x="${1//-/+}"; x="${x//_//}"; while (( ${#x} % 4 )); do x+="="; done; printf '%s' "$x" | openssl base64 -d -A; }
  [ "$(b64d "$h")" = '{"alg":"RS256","typ":"JWT"}' ]
  run jq -r '"\(.iss) \(.exp - .iat)"' <<< "$(b64d "$c")"
  [ "$output" = "Iv1.testclient 600" ]
  now=$(date +%s)
  local iat; iat=$(b64d "$c" | jq .iat)
  (( iat <= now - 59 && iat >= now - 62 ))
  printf '%s' "$h.$c" > "$T/in"
  b64d "$s" > "$T/sig"
  openssl dgst -sha256 -verify "$KEYS/app.pub" -signature "$T/sig" "$T/in"
  # another key's signature does not verify
  lib 'anfs_github_app_jwt Iv1.testclient "'"$KEYS"'/other.pem"; printf "%s\n" "$REPLY"'
  IFS=. read -r h c s <<< "$output"
  printf '%s' "$h.$c" > "$T/in"; b64d "$s" > "$T/sig"
  not openssl dgst -sha256 -verify "$KEYS/app.pub" -signature "$T/sig" "$T/in"
}

@test "get: the installation's token for the owner, contents read, as x-access-token with its expiry" {
  ask get
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "username=x-access-token" ]
  [ "${lines[1]}" = "password=ghs_fake1" ]
  [[ "${lines[2]}" =~ ^password_expiry_utc=[0-9]+$ ]]
  local exp="${lines[2]#*=}" now; now=$(date +%s)
  (( exp > now + 3500 && exp <= now + 3600 ))
  run cat "$T/api/requests.log"
  [ "${lines[0]}" = "GET /orgs/rws-io/installation ok" ]
  [ "${lines[1]}" = 'POST /app/installations/4242/access_tokens minted {"contents": "read"}' ]
  no_secret_leaked
}

@test "the cache: the token is reused, one file 0600 in a 0700 directory of the runtime base" {
  ask get
  [ "$status" -eq 0 ]
  ask get
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "password=ghs_fake1" ]
  [ "$(grep -c minted "$T/api/requests.log")" -eq 1 ]
  local d="$T/run/anfs/credentials/rws"
  [ -f "$d/contents-read.token" ]
  run ls -ld "$d"; [[ "$output" == drwx------* ]]
  run ls -l "$d/contents-read.token"; [[ "$output" == -rw-------* ]]
  # the key is not kept: nothing else in the directory, no temporary directory left
  run ls -A "$d"; [ "$output" = contents-read.token ]
  run ls -d "$T"/anfs-github-app.*; [ "$status" -ne 0 ]
  # the secrets manager was asked once (the one mint)
  [ "$(grep -c github-app-private-key "$T/secrets-calls")" -eq 1 ]
}

@test "the cache: a token within 10 minutes of its expiry is minted again, the old file replaced" {
  printf '500\n' > "$T/api/ttl"
  ask get
  [ "${lines[1]}" = "password=ghs_fake1" ]
  rm "$T/api/ttl"
  ask get
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "password=ghs_fake2" ]
  [ "$(grep -c minted "$T/api/requests.log")" -eq 2 ]
  ask get
  [ "${lines[1]}" = "password=ghs_fake2" ]
}

@test "another permission set is its own token: contents write asked for, cached apart" {
  run --separate-stderr e env TEST_PERMS='{"contents":"write"}' bash -c 'printf "protocol=https\nhost=github.com\n\n" | helper rws-io rws get'
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "password=ghs_fake1" ]
  grep -q 'minted {"contents": "write"}' "$T/api/requests.log"
  [ -f "$T/run/anfs/credentials/rws/contents-write.token" ]
}

@test "erase drops the cached token git names; another password leaves it; store does nothing" {
  ask get
  ask store "" "" "password=ghs_fake1"
  [ "$status" -eq 0 ]; [ -z "$output" ]
  ask erase "" "" "password=ghs_other"
  [ "$status" -eq 0 ]
  [ -f "$T/run/anfs/credentials/rws/contents-read.token" ]
  ask erase "" "" "username=x-access-token
password=ghs_fake1"
  [ "$status" -eq 0 ]
  [ ! -f "$T/run/anfs/credentials/rws/contents-read.token" ]
  ask get
  [ "${lines[1]}" = "password=ghs_fake2" ]
}

@test "a request for another host or protocol gets no answer and mints nothing" {
  ask get rws-io gitlab.com
  [ "$status" -eq 0 ]; [ -z "$output" ]
  run --separate-stderr e bash -c 'printf "protocol=http\nhost=github.com\n\n" | helper rws-io rws get'
  [ "$status" -eq 0 ]; [ -z "$output" ]
  [ ! -f "$T/api/requests.log" ]
  [ ! -f "$T/secrets-calls" ]
}

@test "no app configured: the client id unresolved is named, no value, nothing sent" {
  rm "$T/secrets/rws/github-app-client-id"
  ask get
  [ "$status" -eq 1 ]; [ -z "$output" ]
  [ "$stderr" = "helper: no GitHub App for rws-io: the secrets manager did not resolve rws/github-app-client-id (secrets: exit 3)" ]
  [ ! -f "$T/api/requests.log" ]
  no_secret_leaked
}

@test "the key unresolved, or not a key: said without a value; no secrets command: said" {
  rm "$T/secrets/rws/github-app-private-key"
  ask get
  [ "$status" -eq 1 ]
  [ "$stderr" = "helper: the app's private key is unresolved: the secrets manager did not resolve rws/github-app-private-key (secrets: exit 3)" ]
  printf 'not a key at all\n' > "$T/secrets/rws/github-app-private-key"
  ask get
  [ "$status" -eq 1 ]
  [ "$stderr" = "helper: the private key could not sign (not an RSA private key in PEM?)" ]
  [ ! -f "$T/api/requests.log" ]
  run ls -d "$T"/anfs-github-app.*; [ "$status" -ne 0 ]
  lib 'GC_OWNER=rws-io GC_ORG=rws; anfs_gitcred get < <(printf "protocol=https\nhost=github.com\n\n") || { echo "$GC_WHY"; exit 1; }'
  [ "$status" -eq 1 ]
  [ "$output" = 'no secrets command to resolve rws/github-app-client-id (the secrets manager'"'"'s, as `<cmd> get`)' ]
  no_secret_leaked
}

@test "GitHub refuses: the call and its status said, nothing cached; a wrong key is refused at the JWT" {
  printf '401\n' > "$T/api/refuse"
  ask get
  [ "$status" -eq 1 ]
  [ "$stderr" = "helper: GitHub refused a token for rws-io's installation 4242 (HTTP 401: Bad credentials)" ]
  [ ! -f "$T/run/anfs/credentials/rws/contents-read.token" ]
  rm "$T/api/refuse"
  cp "$KEYS/other.pem" "$T/secrets/rws/github-app-private-key"
  ask get
  [ "$status" -eq 1 ]
  [ "$stderr" = "helper: GitHub refused the app's installation on rws-io (HTTP 401: A JSON web token could not be decoded)" ]
  grep -q 'refused bad signature' "$T/api/requests.log"
  no_secret_leaked
}

@test "an owner the app is not installed on: GitHub's 404 said; no API answering: said" {
  run --separate-stderr e bash -c 'printf "protocol=https\nhost=github.com\n\n" | helper lgat-io rws get'
  [ "$status" -eq 1 ]
  [ "$stderr" = "helper: GitHub refused the app's installation on lgat-io (HTTP 404: Not Found)" ]
  kill "$API_PID"; wait "$API_PID" 2>/dev/null || true; API_PID=""
  ask get
  [ "$status" -eq 1 ]
  [[ "$stderr" == "helper: GitHub refused the app's installation on rws-io (no answer"* ]]
  no_secret_leaked
}

@test "the API must be https: a JWT never goes in the clear but to the loopback" {
  lib 'GC_OWNER=rws-io GC_ORG=rws GC_SECRETS="secrets get" GC_API=http://api.example.test; anfs_gitcred get < <(printf "protocol=https\nhost=github.com\n\n") || { echo "$GC_WHY"; exit 1; }'
  [ "$status" -eq 1 ]
  [ "$output" = "the GitHub API must be https (not http://api.example.test)" ]
  [ ! -f "$T/curl-argv" ]
}

@test "the config: set puts a reset then the helper under the owner's URL; git uses it for that owner alone" {
  local helper="!$T/bin/helper rws-io rws"
  lib 'anfs_gitcred_config_set rws-io "'"$helper"'"; echo "$GC_CHANGED"'
  [ "$status" -eq 0 ]; [ "$output" = true ]
  run e git config --global --get-all credential.https://github.com/rws-io.helper
  [ "$output" = $'\n'"$helper" ]
  # git fill for rws-io: the app's token; the system's helper never asked or told
  run e bash -c 'printf "protocol=https\nhost=github.com\npath=rws-io/anfs.git\n\n" | git credential fill'
  [ "$status" -eq 0 ]
  [[ "$output" == *"password=ghs_fake1"* ]]
  run e bash -c 'printf "protocol=https\nhost=github.com\npath=rws-io/anfs.git\nusername=x-access-token\npassword=ghs_fake1\n\n" | git credential approve'
  [ ! -f "$T/system-calls" ]
  # rws-iox and another owner: not ours (git matches the URL by path segment), the system's
  run e bash -c 'printf "protocol=https\nhost=github.com\npath=rws-iox/anfs.git\n\n" | git credential fill'
  [[ "$output" == *"password=persons-own"* ]]
  [ "$(grep -c minted "$T/api/requests.log")" -eq 1 ]
  # again: nothing changes
  lib 'anfs_gitcred_config_set rws-io "'"$helper"'"; echo "$GC_CHANGED"'
  [ "$output" = false ]
  run e git config --global --get-all credential.https://github.com/rws-io.helper
  [ "$output" = $'\n'"$helper" ]
}

@test "the config: a helper of the person's for that owner is left as it is; unset takes ours alone" {
  local helper="!$T/bin/helper rws-io rws"
  e git config --global credential.https://github.com/rws-io.helper persons-own
  lib 'anfs_gitcred_config_set rws-io "'"$helper"'" || { echo "$GC_WHY"; exit 1; }'
  [ "$status" -eq 1 ]
  [ "$output" = "credential.https://github.com/rws-io.helper already has a helper of its own (left as it is)" ]
  run e git config --global --get-all credential.https://github.com/rws-io.helper
  [ "$output" = persons-own ]
  lib 'anfs_gitcred_config_unset rws-io "'"$helper"'" || { echo "$GC_WHY"; exit 1; }'
  [ "$status" -eq 1 ]
  run e git config --global --get-all credential.https://github.com/rws-io.helper
  [ "$output" = persons-own ]
}

@test "the config: unset restores the file; a key of the person's in the section stays; --file scope" {
  local helper="!$T/bin/helper rws-io rws"
  cp "$HOME/.gitconfig" "$T/before"
  lib 'anfs_gitcred_config_set rws-io "'"$helper"'"; anfs_gitcred_config_state rws-io "'"$helper"'"; echo "$REPLY"'
  [ "$output" = ours ]
  lib 'anfs_gitcred_config_unset rws-io "'"$helper"'"; echo "$GC_CHANGED"; anfs_gitcred_config_state rws-io "'"$helper"'"; echo "$REPLY"'
  [ "${lines[0]}" = true ]; [ "${lines[1]}" = none ]
  cmp "$T/before" "$HOME/.gitconfig"
  # a key of the person's in the same section is kept, the section with it
  lib 'anfs_gitcred_config_set rws-io "'"$helper"'"'
  e git config --global credential.https://github.com/rws-io.useHttpPath true
  lib 'anfs_gitcred_config_unset rws-io "'"$helper"'"'
  [ "$(e git config --global credential.https://github.com/rws-io.useHttpPath)" = true ]
  # --file: that file alone
  lib 'anfs_gitcred_config_set rws-io "'"$helper"'" --file "'"$T"'/node.gitconfig"'
  [ "$status" -eq 0 ]
  [ "$(e git config --file "$T/node.gitconfig" --get-all credential.https://github.com/rws-io.helper | tail -1)" = "$helper" ]
  not e git config --global --get-all credential.https://github.com/rws-io.helper
}
