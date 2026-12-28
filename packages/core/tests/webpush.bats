#!/usr/bin/env bats
# lib/anfs/webpush.sh and anfs notification send's web-push channel (anfs-k8nhl): the body against RFC 8291's
# worked example (with every openssl here: LibreSSL's too), the VAPID token's signature, and
# anfs subscription list|create|remove and send against a fake curl and a fake secrets
# command. No real push service, secrets manager or key: the keys are made here, per test.
# Run: bats packages/core/tests/webpush.bats

load not  # not <command>: core/tests/not.bash

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR "${!ANFS_NOTIFY@}" ANFS_SECRETS_CMD AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # every run is env -i besides

# RFC 8291 section 5 and appendix A
RFC_UA_PUBLIC=BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4
RFC_UA_PRIVATE=q1dXpw3UpT5VOmu_cf_v6ih07Aems3njxI-JWgLcM94
RFC_AUTH=BTBZMqHH6r4Tts7J_aSIgg
RFC_AS_PRIVATE=yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw
RFC_SALT=DGv6ra1nlYgDCS1FRnbzlw
RFC_BODY=DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A_yl95bQpu6cVPTpK4Mqgkf1CXztLVBSt2Ks3oZwbuwXPXLWyouBWLVWGNWQexSgSxsj_Qulcy4a-fN

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  LIB="$PKGS/../distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  CFG="$HOME/.config"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.local/share/anfs/sources" "$CFG/anfs" "$T/bin" "$T/run" "$T/push"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  ln -s "$PKGS/../distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$PKGS/core/home/.config/anfs/anfs.env" "$CFG/anfs/anfs.env"
  printf 'organizations: {}\n' > "$CFG/anfs/machine.yml"
  # the tools anfs needs, openssl and od for the push; curl only as the fake below
  SYS="$T/sys"
  mkdir -p "$SYS"
  for c in bash env sh cat date mkdir mktemp dirname basename readlink awk sed grep tr head tail wc sort cut uname yq jq ln rm mv od openssl; do
    p=$(command -v "$c" 2>/dev/null) && ln -sf "$p" "$SYS/$c"
  done
  STATE="$HOME/.local/state"
  LOG="$STATE/anfs/anfs.log"
  SUBS="$STATE/anfs/notify/subscriptions"
  ENDPOINT="https://push.example.test/sub/one"
  HOSTS="push.example.test"
  # shellcheck source=/dev/null
  source "$LIB/webpush.sh"
  _ANFS_WEBPUSH_OPENSSL=$(command -v openssl)
  _wp_begin
}

teardown() { _wp_done; }

t() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  cd "$HOME"
  run --separate-stderr env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:$HOME/.local/bin:$SYS" TMPDIR="$T" \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$STATE" \
    XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" ANFS_EVENT_LOG=off USER=tester \
    _ANFS_NOTIFY_OS=none ANFS_NOTIFY_PUSH_HOSTS="$HOSTS" \
    "${vars[@]}" anfs "$@"
}

# A P-256 key pair made here: its scalar and point as base64url, into KEY_PRIV and KEY_PUB
keypair() {
  "$WP_OPENSSL" ecparam -name prime256v1 -genkey -noout -out "$T/k.pem"
  "$WP_OPENSSL" ec -in "$T/k.pem" -outform DER -out "$T/k.der" 2>/dev/null
  _wp_binhex "$T/k.der"; _wp_hex_b64u "${REPLY:14:64}"; KEY_PRIV="$REPLY"
  "$WP_OPENSSL" ec -in "$T/k.pem" -pubout -outform DER -out "$T/k.pub" 2>/dev/null
  _wp_binhex "$T/k.pub"; _wp_hex_b64u "${REPLY: -130}"; KEY_PUB="$REPLY"
}

# The VAPID pair in a fake secrets command ($T/bin/secrets get NAME), each call logged
vapid() {
  keypair
  VAPID_PRIV="$KEY_PRIV" VAPID_PUB="$KEY_PUB"
  cat > "$T/bin/secrets" <<EOF
#!/bin/sh
echo "\$*" >> "$T/secrets-calls"
[ "\$1" = get ] || exit 2
case "\$2" in
  ANFS_NOTIFY_VAPID_PUBLIC_KEY) echo "$VAPID_PUB" ;;
  ANFS_NOTIFY_VAPID_PRIVATE_KEY) echo "$VAPID_PRIV" ;;
  *) exit 1 ;;
esac
EOF
  chmod +x "$T/bin/secrets"
}

# A browser's subscription keys, its private key kept to decrypt with: UA_PRIV UA_PUB UA_AUTH
browser() {
  keypair
  UA_PRIV="$KEY_PRIV" UA_PUB="$KEY_PUB"
  "$WP_OPENSSL" rand 16 > "$T/auth"; _wp_binhex "$T/auth"; _wp_hex_b64u "$REPLY"; UA_AUTH="$REPLY"
}

# A fake curl (only the test's PATH: cat, no cp or ls): each push's argv, headers (an @file's lines too) and body into $T/push/<n>.*; it
# answers $T/curl-status's code (201)
fakecurl() {
  cat > "$T/bin/curl" <<EOF
#!/usr/bin/env bash
n=\$(( \$(cat "$T/push/count" 2>/dev/null || echo 0) + 1 )); echo "\$n" > "$T/push/count"
out="" prev=""
for a in "\$@"; do
  printf '[%s]' "\$a" >> "$T/push/\$n.args"
  case "\$prev" in
    -H) if [[ "\$a" == @* ]]; then cat "\${a#@}" >> "$T/push/\$n.headers"; else printf '%s\n' "\$a" >> "$T/push/\$n.headers"; fi ;;
    --data-binary) cat "\${a#@}" > "$T/push/\$n.body" ;;
    -o) out="\$a" ;;
  esac
  prev="\$a"
done
echo >> "$T/push/\$n.args"
printf '%s\n' "\${@: -1}" > "$T/push/\$n.url"
code=\$(cat "$T/curl-status" 2>/dev/null || echo 201)
[ -z "\$out" ] || printf 'from the fake' > "\$out"
printf '%s' "\$code"
EOF
  chmod +x "$T/bin/curl"
}

# The body decrypted with the browser's private key (RFC 8291's receiver), into REPLY: the
# plaintext; 1 when the tag does not match
decrypt() {
  local body ua salt asp ct ecdh prk ikm prk2 cek nonce pt
  _wp_binhex "$1"; body="$REPLY"
  salt="${body:0:32}"; [ "${body:32:10}" = 0000100041 ] || return 1
  asp="${body:42:130}"; ct="${body:172}"
  _wp_b64u_hex "$UA_PUB"; ua="$REPLY"
  _wp_b64u_hex "$UA_PRIV"; _wp_key_pem "$REPLY" "$ua" "$T/ua.pem"
  _wp_hexbin "$_WP_SPKI$asp" "$T/as.der"
  { echo "-----BEGIN PUBLIC KEY-----"; "$WP_OPENSSL" base64 < "$T/as.der"; echo "-----END PUBLIC KEY-----"; } > "$T/as.pem"
  "$WP_OPENSSL" pkeyutl -derive -inkey "$T/ua.pem" -peerkey "$T/as.pem" -out "$T/ecdh"
  _wp_binhex "$T/ecdh"; ecdh="$REPLY"
  _wp_b64u_hex "$UA_AUTH"
  _wp_hmac "$REPLY" "$ecdh"; prk="$REPLY"
  _wp_hmac "$prk" "576562507573683a20696e666f00$ua${asp}01"; ikm="$REPLY"
  _wp_hmac "$salt" "$ikm"; prk2="$REPLY"
  _wp_hmac "$prk2" "436f6e74656e742d456e636f64696e673a2061657331323867636d0001"; cek="${REPLY:0:32}"
  _wp_hmac "$prk2" "436f6e74656e742d456e636f64696e673a206e6f6e63650001"; nonce="${REPLY:0:24}"
  # CTR is its own inverse: the plaintext, then GCM again over it must give the same tag
  _wp_hexbin "${ct:0:${#ct}-32}" "$T/ct"
  "$WP_OPENSSL" enc -aes-128-ctr -K "$cek" -iv "${nonce}00000002" -in "$T/ct" -out "$T/pt"
  _wp_binhex "$T/pt"; pt="$REPLY"
  _wp_gcm "$cek" "$nonce" "$pt"
  [ "$REPLY" = "$ct" ] || return 1
  [ "${pt: -2}" = 02 ] || return 1
  _wp_hexbin "${pt:0:${#pt}-2}" "$T/plain"
  REPLY=$(cat "$T/plain")
}

# A JWT's ES256 signature checked with the public key (base64url point)
verify_jwt() {
  local jwt="$1" pub="$2" h c s rs r q der
  IFS=. read -r h c s <<< "$jwt"
  _wp_b64u_hex "$s"; rs="$REPLY"; r="${rs:0:64}" q="${rs:64}"
  (( 16#${r:0:2} < 128 )) || r="00$r"
  (( 16#${q:0:2} < 128 )) || q="00$q"
  der=$(printf '02%02x%s02%02x%s' $(( ${#r} / 2 )) "$r" $(( ${#q} / 2 )) "$q")
  der=$(printf '30%02x%s' $(( ${#der} / 2 )) "$der")
  _wp_hexbin "$der" "$T/sig.der"
  printf '%s' "$h.$c" > "$T/signed"
  _wp_b64u_hex "$pub"; _wp_hexbin "$_WP_SPKI$REPLY" "$T/vp.der"
  { echo "-----BEGIN PUBLIC KEY-----"; "$WP_OPENSSL" base64 < "$T/vp.der"; echo "-----END PUBLIC KEY-----"; } > "$T/vp.pem"
  "$WP_OPENSSL" dgst -sha256 -verify "$T/vp.pem" -signature "$T/sig.der" "$T/signed" >/dev/null
  _wp_b64u_hex "$c"; _wp_hexbin "$REPLY" "$T/claims"
  CLAIMS=$(cat "$T/claims")
}

@test "the body is RFC 8291's worked example, with every openssl on this machine (LibreSSL's too)" {
  printf 'When I grow up, I want to be a watermelon' > "$T/pt"
  local o n=0 asd salt
  for o in $(type -ap openssl | awk '!seen[$0]++') /usr/bin/openssl; do
    [ -x "$o" ] || continue
    WP_OPENSSL="$o"
    _wp_b64u_hex "$RFC_AS_PRIVATE"; asd="$REPLY"
    _wp_b64u_hex "$RFC_SALT"; salt="$REPLY"
    rm -f "$T/body"
    anfs_webpush_encrypt "$RFC_UA_PUBLIC" "$RFC_AUTH" "$T/pt" "$T/body" "$asd" "$salt"
    _wp_binhex "$T/body"; _wp_hex_b64u "$REPLY"
    [ "$REPLY" = "$RFC_BODY" ] || { echo "$o: $REPLY"; false; }
    n=$(( n + 1 ))
  done
  (( n > 0 ))
  # and the receiver's side gets the plaintext back
  UA_PUB="$RFC_UA_PUBLIC" UA_PRIV="$RFC_UA_PRIVATE" UA_AUTH="$RFC_AUTH"
  decrypt "$T/body"
  [ "$REPLY" = "When I grow up, I want to be a watermelon" ]
}

@test "a fresh body each time (its own key and salt); a bad key is refused" {
  browser
  printf '{"title":"T","link":"/"}' > "$T/pt"
  anfs_webpush_encrypt "$UA_PUB" "$UA_AUTH" "$T/pt" "$T/b1"
  anfs_webpush_encrypt "$UA_PUB" "$UA_AUTH" "$T/pt" "$T/b2"
  not cmp -s "$T/b1" "$T/b2"
  decrypt "$T/b1"; [ "$REPLY" = '{"title":"T","link":"/"}' ]
  decrypt "$T/b2"; [ "$REPLY" = '{"title":"T","link":"/"}' ]
  run anfs_webpush_encrypt "${UA_PUB:0:40}" "$UA_AUTH" "$T/pt" "$T/b3"
  [ "$status" -eq 1 ]
  run anfs_webpush_encrypt "$UA_PUB" AAAA "$T/pt" "$T/b3"
  [ "$status" -eq 1 ]
}

@test "the VAPID token: ES256, its signature verifies with the public key; aud, exp, sub" {
  local o jwt
  for o in $(type -ap openssl | awk '!seen[$0]++') /usr/bin/openssl; do
    [ -x "$o" ] || continue
    WP_OPENSSL="$o"
    keypair
    anfs_webpush_jwt https://push.example.test https://anfs.io 1900000000 "$KEY_PRIV" "$KEY_PUB"
    jwt="$REPLY"
    verify_jwt "$jwt" "$KEY_PUB"
    [ "$CLAIMS" = '{"aud":"https://push.example.test","exp":1900000000,"sub":"https://anfs.io"}' ]
    [ "${jwt%%.*}" = eyJ0eXAiOiJKV1QiLCJhbGciOiJFUzI1NiJ9 ]
  done
  run anfs_webpush_jwt https://x.test 'nobody' 1 "$KEY_PRIV" "$KEY_PUB"
  [ "$status" -eq 1 ]
}

@test "subscription create, list, remove: https at a push service, the id the endpoint's SHA-256; -n changes nothing" {
  browser
  local id
  id=$(printf '%s' "$ENDPOINT" | openssl dgst -sha256 | sed 's/.*= *//' | cut -c1-12)
  t subscription create -n --endpoint "$ENDPOINT" --p256dh "$UA_PUB" --auth "$UA_AUTH" --label 'Safari on the iPhone'
  [ "$status" -eq 0 ]
  [[ "$output" == *"$id"*"would be created"*"push.example.test"* ]]
  [ ! -e "$SUBS" ]
  t subscription create --json --endpoint "$ENDPOINT" --p256dh "$UA_PUB" --auth "$UA_AUTH" --label $'Safari "on"\tthe iPhone'
  [ "$status" -eq 0 ]
  [[ "$output" == *"{\"item\":\"$id\",\"status\":\"created\""* ]]
  [[ "$output" == *"{\"result\":{\"id\":\"$id\"}}"* ]]
  [ -f "$SUBS/$id.json" ]
  [ "$(ls -l "$SUBS/$id.json" | cut -c1-10)" = -rw------- ]
  grep -q "\"endpoint\":\"$ENDPOINT\"" "$SUBS/$id.json"
  # the list: the push service's host, never the endpoint's path or the keys
  t subscription ls --json
  [ "$status" -eq 0 ]
  [ "$(jq -c . <<< "$output")" = "[{\"id\":\"$id\",\"service\":\"push.example.test\",\"label\":\"Safari on the iPhone\",\"created\":$(jq '.[0].created' <<< "$output")}]" ]
  not grep -q "sub/one\|$UA_AUTH" <<< "$output"
  # the same endpoint again: replaced, one subscription
  t subscription create --endpoint "$ENDPOINT" --p256dh "$UA_PUB" --auth "$UA_AUTH"
  [[ "$output" == *"$id"*"replaced"* ]]
  [ "$(ls "$SUBS" | wc -l | tr -d ' ')" = 1 ]
  # refused: http, another host (the default hosts are the real push services), bad keys
  t subscription create --endpoint http://push.example.test/x --p256dh "$UA_PUB" --auth "$UA_AUTH"
  [ "$status" -eq 64 ]
  t ANFS_NOTIFY_PUSH_HOSTS= subscription create --endpoint https://evil.example.test/x --p256dh "$UA_PUB" --auth "$UA_AUTH"
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"evil.example.test is no push service"*"web.push.apple.com"* || "$stderr" == *"evil.example.test is no push service"*"push.apple.com"* ]]
  t subscription create --endpoint "$ENDPOINT/2" --p256dh "AAAA" --auth "$UA_AUTH"
  [ "$status" -eq 64 ]
  t subscription create --endpoint "$ENDPOINT/2" --p256dh "$UA_PUB" --auth "short"
  [ "$status" -eq 64 ]
  # remove: -n keeps it; then gone; again: missing (69)
  t subscription rm -n "$id"
  [[ "$output" == *"would be removed"* ]]
  [ -f "$SUBS/$id.json" ]
  t subscription rm "$id"
  [ "$status" -eq 0 ]
  [ ! -e "$SUBS/$id.json" ]
  t subscription rm "$id"
  [ "$status" -eq 69 ]
  t subscription rm ../x
  [ "$status" -eq 64 ]
  grep -q "notify: web-push subscription $id (push.example.test) created: Safari on the iPhone" "$LOG"
}

@test "show: the notifier, Web Push's state and public key, how many subscriptions; no key without a secrets command" {
  t notification show --json
  [ "$status" -eq 0 ]
  [ "$(jq -r .subscriptions <<< "$output")" = 0 ]
  [ "$(jq -r .public_key <<< "$output")" = null ]
  [[ "$(jq -r .web_push <<< "$output")" == *"ANFS_SECRETS_CMD"* || "$(jq -r .web_push <<< "$output")" == "no curl" ]]
  fakecurl
  vapid
  t ANFS_SECRETS_CMD=secrets notification show --json
  [ "$status" -eq 0 ]
  [ "$(jq -r .web_push <<< "$output")" = ready ]
  [ "$(jq -r .public_key <<< "$output")" = "$VAPID_PUB" ]
  # only the public key was read
  [ "$(cat "$T/secrets-calls")" = "get ANFS_NOTIFY_VAPID_PUBLIC_KEY" ]
  t ANFS_SECRETS_CMD=nope notification show --json
  [[ "$(jq -r .web_push <<< "$output")" == *"nope is not installed"* ]]
  # the environment first (a secrets manager's exec)
  t ANFS_NOTIFY_VAPID_PUBLIC_KEY="$VAPID_PUB" notification show --json
  [ "$(jq -r .web_push <<< "$output")" = ready ]
  [ "$(cat "$T/secrets-calls")" = "get ANFS_NOTIFY_VAPID_PUBLIC_KEY" ]
}

@test "send: a push to each subscription, the title and link only, encrypted for it, VAPID-signed; the OS too" {
  fakecurl
  vapid
  browser
  t subscription create --endpoint "$ENDPOINT" --p256dh "$UA_PUB" --auth "$UA_AUTH"
  printf 'ANFS_NOTIFY_CMD=printf %%s "$ANFS_NOTIFY_TITLE" > %s\n' "$T/os" > "$CFG/anfs/anfs.local.env"
  t ANFS_SECRETS_CMD=secrets ANFS_NOTIFY_VAPID_SUBJECT=mailto:me@example.test notification send --json --from anfsd --group anfs-tkj76 \
    --link /anfs/items/waiting -- 'anfs: 2 approvals waiting' 'agm message ls --to person'
  [ "$status" -eq 0 ]
  [[ "${lines[-1]}" == '{"item":"anfs: 2 approvals waiting","status":"sent","detail":"ANFS_NOTIFY_CMD; web-push 1 of 1"}' ]]
  [ "$(cat "$T/os")" = 'anfs: 2 approvals waiting' ]
  [ "$(cat "$T/push/1.url")" = "$ENDPOINT" ]
  grep -qx 'TTL: 86400' "$T/push/1.headers"
  grep -qx 'Content-Encoding: aes128gcm' "$T/push/1.headers"
  grep -qx 'Urgency: high' "$T/push/1.headers"
  grep -qx 'Topic: anfs-tkj76' "$T/push/1.headers"
  # the token is in a file, not curl's argv
  not grep -q 'vapid' "$T/push/1.args"
  local auth jwt k
  auth=$(grep '^Authorization: vapid ' "$T/push/1.headers")
  [[ "$auth" =~ ^Authorization:\ vapid\ t=([^,]+),\ k=(.+)$ ]]
  jwt="${BASH_REMATCH[1]}" k="${BASH_REMATCH[2]}"
  [ "$k" = "$VAPID_PUB" ]
  verify_jwt "$jwt" "$VAPID_PUB"
  [[ "$CLAIMS" =~ ^\{\"aud\":\"https://push.example.test\",\"exp\":[0-9]+,\"sub\":\"mailto:me@example.test\"\}$ ]]
  # the body: for this browser alone, the title and the link, never the message
  decrypt "$T/push/1.body"
  [ "$REPLY" = '{"title":"anfs: 2 approvals waiting","link":"/anfs/items/waiting"}' ]
  # the private key never reaches the output or the log
  not grep -q "$VAPID_PRIV" <<< "$output$stderr"
  not grep -q "$VAPID_PRIV" "$LOG"
  grep -q 'notify: sent via ANFS_NOTIFY_CMD; web-push 1 of 1 (from anfsd): anfs: 2 approvals waiting' "$LOG"
}

@test "send: --badge puts the count on the installed app's icon (app_badge), 0 clears it; anything else refused" {
  fakecurl
  vapid
  browser
  t subscription create --endpoint "$ENDPOINT" --p256dh "$UA_PUB" --auth "$UA_AUTH"
  t ANFS_SECRETS_CMD=secrets notification send --badge 3 --link /admin/items/waiting T M
  [ "$status" -eq 0 ]
  decrypt "$T/push/1.body"
  [ "$REPLY" = '{"title":"T","link":"/admin/items/waiting","app_badge":3}' ]
  t ANFS_SECRETS_CMD=secrets notification send --badge 0 T M
  [ "$status" -eq 0 ]
  decrypt "$T/push/2.body"
  [ "$REPLY" = '{"title":"T","link":"/","app_badge":0}' ]
  local bad
  for bad in -1 01 2.5 x '3,"x":1'; do
    t ANFS_SECRETS_CMD=secrets notification send --badge "$bad" T M
    [ "$status" -eq 64 ]
    [[ "$stderr$output" == *"--badge is a whole number"* ]]
  done
  [ ! -e "$T/push/3.body" ]
}

@test "send: no OS notifier is fine when a browser is subscribed; a gone one (410) is removed; a failure is said" {
  fakecurl
  vapid
  browser
  t subscription create --endpoint "$ENDPOINT" --p256dh "$UA_PUB" --auth "$UA_AUTH"
  t subscription create --endpoint "$ENDPOINT/2" --p256dh "$UA_PUB" --auth "$UA_AUTH"
  t ANFS_SECRETS_CMD=secrets notification send T M
  [ "$status" -eq 0 ]
  [[ "$output" == *"sent"*"web-push 2 of 2"* ]]
  # a topic only when the group is one (32 URL-safe characters at most)
  not grep -q '^Topic:' "$T/push/1.headers"
  # 500: failed (1), said and logged; nothing removed
  echo 500 > "$T/curl-status"
  t ANFS_SECRETS_CMD=secrets notification send T M
  [ "$status" -eq 1 ]
  [[ "$output" == *"failed"*"web-push 0 of 2: 500: from the fake"* ]]
  grep -q 'notify: web-push to [0-9a-f]* (push.example.test) failed (500: from the fake): T' "$LOG"
  [ "$(ls "$SUBS" | wc -l | tr -d ' ')" = 2 ]
  # 410: the subscriptions are gone
  echo 410 > "$T/curl-status"
  t ANFS_SECRETS_CMD=secrets notification send T M
  [ "$status" -eq 1 ]
  [ "$(ls "$SUBS" | wc -l | tr -d ' ')" = 0 ]
  grep -q 'notify: web-push subscription [0-9a-f]* (push.example.test) removed: 410: the subscription is gone' "$LOG"
  # none left, no notifier: 69, as before
  t ANFS_SECRETS_CMD=secrets notification send T M
  [ "$status" -eq 69 ]
}

@test "send: ANFS_NOTIFY=off and -n send nothing; no key is said; a bad --link is refused" {
  fakecurl
  vapid
  browser
  t subscription create --endpoint "$ENDPOINT" --p256dh "$UA_PUB" --auth "$UA_AUTH"
  t ANFS_SECRETS_CMD=secrets ANFS_NOTIFY=off notification send T M
  [ "$status" -eq 0 ]
  [[ "$output" == *"dropped"* ]]
  t ANFS_SECRETS_CMD=secrets notification send --json -n T M
  [ "$status" -eq 0 ]
  [[ "$output" == *'"status":"would send","detail":"web-push 1"'* ]]
  [ ! -e "$T/push/1.args" ]
  # -n never reads the private key
  not grep -q PRIVATE "$T/secrets-calls"
  # no secrets command: nothing to send it on
  t notification send T M
  [ "$status" -eq 69 ]
  [[ "$output" == *"web-push: no ANFS_NOTIFY_VAPID_PUBLIC_KEY"* ]]
  t ANFS_SECRETS_CMD=secrets notification send --link //evil.test T M
  [ "$status" -eq 64 ]
  t ANFS_SECRETS_CMD=secrets notification send --link 'relative' T M
  [ "$status" -eq 64 ]
  [ ! -e "$T/push/1.args" ]
}

@test "the methods: anfs.notification.send, show, anfs.subscription list (read), create and remove (write)" {
  t __grant notification show
  [[ "$output" == read* ]]
  t __grant subscription list
  [[ "$output" == read* ]]
  t __grant subscription create --endpoint x
  [[ "$output" == write* ]]
  t __grant subscription rm 0123456789ab
  [[ "$output" == write* ]]
  t __grant notification send T M
  [[ "$output" == write* ]]
  t __schema
  [ "$status" -eq 0 ]
  local names
  names=$(jq -r '.methods[].name' <<< "$output" | grep -E '^anfs\.(notification|subscription)\.' | sort | tr '\n' ' ')
  [ "$names" = "anfs.notification.send anfs.notification.show anfs.subscription.create anfs.subscription.list anfs.subscription.remove " ]
}
