#!/usr/bin/env bash
# anfs: Web Push, the sender's side (anfs-k8nhl): a message encrypted for one browser's
# subscription (RFC 8291, aes128gcm: RFC 8188) and the VAPID token that says who sends it
# (RFC 8292), posted to the browser's push service. `anfs notification send`'s web-push channel
# (notify.sh) is its one caller.
#
#   anfs_webpush_encrypt <ua_public> <auth> <plaintext file> <out file> [<as_private hex> <salt hex>]
#       the request's body: the header (salt, record size 4096, the sender's ephemeral public
#       key) and the one record, the plaintext with its 0x02 delimiter, AES-128-GCM. ua_public
#       and auth are the subscription's p256dh and auth (base64url). A fresh key pair and salt
#       unless given (a test's: RFC 8291's worked example)
#   anfs_webpush_jwt <audience> <subject> <exp> <private> <public>
#       the VAPID JWT (ES256) into REPLY: aud the endpoint's origin, exp a Unix time, sub a
#       mailto: or https: contact; private and public the VAPID key pair (base64url, raw: the
#       32-byte scalar, the 65-byte point)
#   anfs_webpush_send <endpoint> <p256dh> <auth> <payload> <topic> <subject> <private> <public>
#       one push: the body, the token, curl (--max-time 10). WP_CODE is the HTTP status (000 when
#       none), WP_WHY what went wrong. 0 when the push service took it (201, 202), 2 when the
#       subscription is gone (404, 410), else 1
#
# Only the openssl CLI (LibreSSL 3.3, OpenSSL 3 and later), od and curl: ECDH by pkeyutl -derive,
# ES256 by dgst -sign, HMAC and HKDF by hand over dgst -sha256, AES-128-GCM as AES-128-CTR from the
# second counter block plus GHASH in bash's arithmetic (neither CLI's enc does GCM). Bytes are hex
# strings in bash; a secret goes to a file of a private temporary directory by printf (a builtin:
# never in a process's argv) and is gone when the call returns.
#
# Functions only, the bash floor (5.2). notify.sh sources it.

# WP_CODE, WP_WHY and WP_DIR are what a call tells its caller
# shellcheck disable=SC2034

# The DER prefix of a P-256 public key's SubjectPublicKeyInfo: the point (65 bytes) follows
_WP_SPKI=3059301306072a8648ce3d020106082a8648ce3d030107034200
# A P-256 private key's SEC1 ECPrivateKey around the scalar: then the curve, then the point
_WP_SEC1_HEAD=30770201010420
_WP_SEC1_CURVE=a00a06082a8648ce3d030107a144034200
# The record size the body declares (one record: a push message is at most 4 KB)
_WP_RS=00001000

# The openssl the channel runs, into WP_OPENSSL (_ANFS_WEBPUSH_OPENSSL, a test's; else PATH's);
# 1 when there is none
_wp_openssl() {
  WP_OPENSSL="${_ANFS_WEBPUSH_OPENSSL:-}"
  [[ -n "$WP_OPENSSL" ]] || WP_OPENSSL=$(command -v openssl 2>/dev/null) || return 1
  [[ -x "$WP_OPENSSL" ]]
}

# hex -> the bytes, into file $2
_wp_hexbin() {
  local h="$1" esc="" i
  for (( i = 0; i < ${#h}; i += 2 )); do esc+="\\x${h:i:2}"; done
  # shellcheck disable=SC2059 # the format is the escapes
  printf "$esc" > "$2"
}

# file -> hex, into REPLY
_wp_binhex() {
  REPLY=$(od -An -v -tx1 "$1") || return 1
  REPLY="${REPLY//[$' \n\t']/}"
}

# base64url -> hex, into REPLY; 1 when it is not base64url
_wp_b64u_hex() {
  local s="$1" f="$WP_DIR/b64"
  [[ "$s" =~ ^[A-Za-z0-9_-]*$ ]] || return 1
  s="${s//-/+}" s="${s//_//}"
  while (( ${#s} % 4 )); do s+="="; done
  printf '%s' "$s" | "$WP_OPENSSL" base64 -d -A > "$f" 2>/dev/null || return 1
  _wp_binhex "$f"
}

# hex -> base64url (no padding), into REPLY
_wp_hex_b64u() {
  local f="$WP_DIR/hex"
  _wp_hexbin "$1" "$f"
  REPLY=$("$WP_OPENSSL" base64 -A < "$f") || return 1
  REPLY="${REPLY//+/-}" REPLY="${REPLY//\//_}" REPLY="${REPLY//=/}"
}

# text -> base64url, into REPLY
_wp_text_b64u() {
  local f="$WP_DIR/text"
  printf '%s' "$1" > "$f"
  REPLY=$("$WP_OPENSSL" base64 -A < "$f") || return 1
  REPLY="${REPLY//+/-}" REPLY="${REPLY//\//_}" REPLY="${REPLY//=/}"
}

# SHA-256 of hex bytes, into REPLY (hex)
_wp_sha256() {
  local f="$WP_DIR/sha"
  _wp_hexbin "$1" "$f"
  "$WP_OPENSSL" dgst -sha256 -binary < "$f" > "$f.out" || return 1
  _wp_binhex "$f.out"
}

# HMAC-SHA-256 <key hex> <message hex>, into REPLY (hex). The keys here are at most 32 bytes
_wp_hmac() {
  local key="$1" msg="$2" ipad="" opad="" i b inner
  while (( ${#key} < 128 )); do key+="00"; done
  for (( i = 0; i < 128; i += 2 )); do
    b=$(( 16#${key:i:2} ))
    printf -v ipad '%s%02x' "$ipad" $(( b ^ 0x36 ))
    printf -v opad '%s%02x' "$opad" $(( b ^ 0x5c ))
  done
  _wp_sha256 "$ipad$msg" || return 1
  inner="$REPLY"
  _wp_sha256 "$opad$inner"
}

# The two halves of a 128-bit block (hex) as signed 64-bit numbers, into WP_HI WP_LO
_wp_halves() { WP_HI=$(( 16#${1:0:16} )) WP_LO=$(( 16#${1:16:16} )); }

# X * Y in GF(2^128) as GCM has it (bit 0 the first byte's highest; R = 0xE1 || 0^120), X and Y
# as halves, into WP_HI WP_LO
_wp_gmul() {
  local xh=$1 xl=$2 vh=$3 vl=$4 zh=0 zl=0 i bit lsb
  for (( i = 0; i < 128; i++ )); do
    if (( i < 64 )); then bit=$(( (xh >> (63 - i)) & 1 )); else bit=$(( (xl >> (127 - i)) & 1 )); fi
    if (( bit )); then zh=$(( zh ^ vh )) zl=$(( zl ^ vl )); fi
    lsb=$(( vl & 1 ))
    vl=$(( ((vl >> 1) & 0x7FFFFFFFFFFFFFFF) | ((vh & 1) << 63) ))
    vh=$(( (vh >> 1) & 0x7FFFFFFFFFFFFFFF ))
    # R's top byte, 0xE1: bash's numbers are signed, so 0xE100000000000000 is written as its negative
    (( lsb == 0 )) || vh=$(( vh ^ -0x1F00000000000000 ))
  done
  WP_HI=$zh WP_LO=$zl
}

# AES-128 of one block: <key hex> <block hex>, into REPLY (hex)
_wp_aes_block() {
  local f="$WP_DIR/blk"
  _wp_hexbin "$2" "$f"
  "$WP_OPENSSL" enc -aes-128-ecb -nopad -K "$1" -in "$f" -out "$f.out" 2>/dev/null || return 1
  _wp_binhex "$f.out"
}

# AES-128-GCM with a 96-bit nonce and no associated data: <key hex> <nonce hex> <plaintext hex>,
# into REPLY: the ciphertext then the 16-byte tag (hex)
_wp_gcm() {
  local key="$1" nonce="$2" pt="$3" f="$WP_DIR/gcm" ct h hh hl xh=0 xl=0 i blk s ek
  _wp_hexbin "$pt" "$f"
  # the ciphertext: CTR from J0 + 1 (nonce || 00000002); openssl's counter carries over the whole
  # block, GCM's over its last 32 bits: the same for a message under 2^32 blocks
  "$WP_OPENSSL" enc -aes-128-ctr -K "$key" -iv "${nonce}00000002" -in "$f" -out "$f.ct" 2>/dev/null || return 1
  _wp_binhex "$f.ct" || return 1
  ct="$REPLY"
  _wp_aes_block "$key" 00000000000000000000000000000000 || return 1
  h="$REPLY"
  _wp_halves "$h"; hh=$WP_HI hl=$WP_LO
  for (( i = 0; i < ${#ct}; i += 32 )); do
    blk="${ct:i:32}"
    while (( ${#blk} < 32 )); do blk+="0"; done
    _wp_halves "$blk"
    _wp_gmul $(( xh ^ WP_HI )) $(( xl ^ WP_LO )) "$hh" "$hl"
    xh=$WP_HI xl=$WP_LO
  done
  # the lengths' block: 64 bits of the associated data's (none), 64 of the ciphertext's, in bits
  _wp_gmul "$xh" $(( xl ^ (${#ct} * 4) )) "$hh" "$hl"
  printf -v s '%016x%016x' "$WP_HI" "$WP_LO"
  _wp_aes_block "$key" "${nonce}00000001" || return 1
  ek="$REPLY"
  _wp_halves "$s"; xh=$WP_HI xl=$WP_LO
  _wp_halves "$ek"
  printf -v REPLY '%s%016x%016x' "$ct" $(( xh ^ WP_HI )) $(( xl ^ WP_LO ))
}

# A P-256 private key as a PEM file: <scalar hex> <point hex> <file>
_wp_key_pem() {
  _wp_hexbin "$_WP_SEC1_HEAD$1$_WP_SEC1_CURVE$2" "$3.der"
  "$WP_OPENSSL" ec -inform DER -in "$3.der" -out "$3" 2>/dev/null || return 1
  rm -f "$3.der"
}

# A private temporary directory for one call, into WP_DIR (removed by _wp_done)
_wp_begin() {
  _wp_openssl || { WP_WHY="no openssl"; return 1; }
  WP_DIR=$(umask 077; mktemp -d "${TMPDIR:-/tmp}/anfs-webpush.XXXXXX") || { WP_WHY="no temporary directory"; return 1; }
}

_wp_done() { [[ -z "${WP_DIR:-}" ]] || rm -rf "$WP_DIR"; WP_DIR=""; }

# The body for one subscription (see the header); 1 with WP_WHY when it cannot be made
anfs_webpush_encrypt() {
  local own=false rc=0
  if [[ -z "${WP_DIR:-}" ]]; then _wp_begin || return 1; own=true; fi
  _wp_encrypt "$@" || rc=1
  ! $own || _wp_done
  return $rc
}

_wp_encrypt() {
  local ua="$1" auth="$2" in="$3" out="$4" asd="${5:-}" salt="${6:-}" uah authh asp ecdh prk ikm prk2 cek nonce pt
  _wp_b64u_hex "$ua" || { WP_WHY="p256dh is not base64url"; return 1; }
  uah="$REPLY"
  [[ ${#uah} -eq 130 && "$uah" == 04* ]] || { WP_WHY="p256dh is not a P-256 point"; return 1; }
  _wp_b64u_hex "$auth" || { WP_WHY="auth is not base64url"; return 1; }
  authh="$REPLY"
  [[ ${#authh} -eq 32 ]] || { WP_WHY="auth is not 16 bytes"; return 1; }
  if [[ -z "$asd" ]]; then
    "$WP_OPENSSL" ecparam -name prime256v1 -genkey -noout -out "$WP_DIR/as.pem" 2>/dev/null || { WP_WHY="openssl: no key pair"; return 1; }
  else
    # SEC1 without the point: openssl works it out
    _wp_hexbin "30310201010420${asd}a00a06082a8648ce3d030107" "$WP_DIR/as.der"
    "$WP_OPENSSL" ec -inform DER -in "$WP_DIR/as.der" -out "$WP_DIR/as.pem" 2>/dev/null || { WP_WHY="openssl: the sender's key"; return 1; }
  fi
  "$WP_OPENSSL" ec -in "$WP_DIR/as.pem" -pubout -outform DER -out "$WP_DIR/as.pub" 2>/dev/null || { WP_WHY="openssl: the sender's public key"; return 1; }
  _wp_binhex "$WP_DIR/as.pub"; asp="${REPLY: -130}"
  if [[ -z "$salt" ]]; then
    "$WP_OPENSSL" rand 16 > "$WP_DIR/salt" 2>/dev/null || { WP_WHY="openssl: no salt"; return 1; }
    _wp_binhex "$WP_DIR/salt"; salt="$REPLY"
  fi
  # ECDH with the browser's key
  # the peer as PEM (LibreSSL's pkeyutl reads no DER peer): the SPKI's base64 in 64-column lines
  _wp_hexbin "$_WP_SPKI$uah" "$WP_DIR/ua.der"
  { echo "-----BEGIN PUBLIC KEY-----"; "$WP_OPENSSL" base64 < "$WP_DIR/ua.der"; echo "-----END PUBLIC KEY-----"; } > "$WP_DIR/ua.pem" ||
    { WP_WHY="openssl: the subscription's key"; return 1; }
  "$WP_OPENSSL" pkeyutl -derive -inkey "$WP_DIR/as.pem" -peerkey "$WP_DIR/ua.pem" -out "$WP_DIR/ecdh" 2>/dev/null ||
    { WP_WHY="openssl: ECDH with the subscription's key"; return 1; }
  _wp_binhex "$WP_DIR/ecdh"; ecdh="$REPLY"
  # RFC 8291 3.4: the key combined with the auth secret, then RFC 8188's key and nonce. "WebPush:
  # info" 0x00 ua_public as_public; then 0x01 (HKDF's one block)
  _wp_hmac "$authh" "$ecdh" || return 1; prk="$REPLY"
  _wp_hmac "$prk" "576562507573683a20696e666f00$uah${asp}01" || return 1; ikm="$REPLY"
  _wp_hmac "$salt" "$ikm" || return 1; prk2="$REPLY"
  # "Content-Encoding: aes128gcm" 0x00 0x01, "Content-Encoding: nonce" 0x00 0x01
  _wp_hmac "$prk2" "436f6e74656e742d456e636f64696e673a2061657331323867636d0001" || return 1; cek="${REPLY:0:32}"
  _wp_hmac "$prk2" "436f6e74656e742d456e636f64696e673a206e6f6e63650001" || return 1; nonce="${REPLY:0:24}"
  _wp_binhex "$in"; pt="${REPLY}02"
  _wp_gcm "$cek" "$nonce" "$pt" || { WP_WHY="openssl: AES-128"; return 1; }
  # the header: salt, rs, idlen 65, the sender's public key; then the record
  _wp_hexbin "$salt${_WP_RS}41$asp$REPLY" "$out"
}

# The VAPID JWT (see the header), into REPLY; 1 with WP_WHY
anfs_webpush_jwt() {
  local own=false rc=0
  if [[ -z "${WP_DIR:-}" ]]; then _wp_begin || return 1; own=true; fi
  _wp_jwt "$@" || rc=1
  local jwt="$REPLY"
  ! $own || _wp_done
  REPLY="$jwt"
  return $rc
}

_wp_jwt() {
  local aud="$1" sub="$2" exp="$3" priv="$4" pub="$5" d p head claims sig r s i rl sl
  [[ "$sub" =~ ^(mailto:|https://)[^\"\\[:cntrl:][:space:]]+$ ]] || { WP_WHY="ANFS_NOTIFY_VAPID_SUBJECT is no mailto: or https: contact"; return 1; }
  _wp_b64u_hex "$priv" || { WP_WHY="the VAPID private key is not base64url"; return 1; }
  d="$REPLY"
  [[ ${#d} -eq 64 ]] || { WP_WHY="the VAPID private key is not 32 bytes"; return 1; }
  _wp_b64u_hex "$pub" || { WP_WHY="the VAPID public key is not base64url"; return 1; }
  p="$REPLY"
  [[ ${#p} -eq 130 && "$p" == 04* ]] || { WP_WHY="the VAPID public key is not a P-256 point"; return 1; }
  _wp_key_pem "$d" "$p" "$WP_DIR/vapid.pem" || { WP_WHY="openssl: the VAPID key pair"; return 1; }
  _wp_text_b64u '{"typ":"JWT","alg":"ES256"}'; head="$REPLY"
  _wp_text_b64u "{\"aud\":\"$aud\",\"exp\":$exp,\"sub\":\"$sub\"}"; claims="$REPLY"
  printf '%s' "$head.$claims" > "$WP_DIR/jwt"
  "$WP_OPENSSL" dgst -sha256 -sign "$WP_DIR/vapid.pem" -out "$WP_DIR/jwt.sig" "$WP_DIR/jwt" 2>/dev/null || { WP_WHY="openssl: the signature"; return 1; }
  rm -f "$WP_DIR/vapid.pem"
  _wp_binhex "$WP_DIR/jwt.sig"; sig="$REPLY"
  # DER: 30 len 02 rlen r 02 slen s -> r || s, 32 bytes each (a leading 00 dropped, a short one padded)
  i=4; [[ "${sig:2:2}" != 81 ]] || i=6
  rl=$(( 16#${sig:i+2:2} * 2 )); r="${sig:i+4:rl}"; i=$(( i + 4 + rl ))
  sl=$(( 16#${sig:i+2:2} * 2 )); s="${sig:i+4:sl}"
  while (( ${#r} > 64 )); do r="${r:2}"; done; while (( ${#r} < 64 )); do r="00$r"; done
  while (( ${#s} > 64 )); do s="${s:2}"; done; while (( ${#s} < 64 )); do s="00$s"; done
  _wp_hex_b64u "$r$s" || return 1
  REPLY="$head.$claims.$REPLY"
}

# One push (see the header)
anfs_webpush_send() {
  local endpoint="$1" p256dh="$2" auth="$3" payload="$4" topic="$5" sub="$6" priv="$7" pub="$8" aud jwt rc=0
  WP_CODE=000 WP_WHY=""
  _wp_begin || return 1
  [[ "$endpoint" =~ ^(https://[^/?#]+) ]] || { WP_WHY="the endpoint is not https"; _wp_done; return 1; }
  aud="${BASH_REMATCH[1]}"
  printf '%s' "$payload" > "$WP_DIR/payload"
  if ! _wp_encrypt "$p256dh" "$auth" "$WP_DIR/payload" "$WP_DIR/body" ||
     ! _wp_jwt "$aud" "$sub" $(( $(date +%s) + 43200 )) "$priv" "$pub"; then
    _wp_done; return 1
  fi
  jwt="$REPLY"
  local -a h=(-H "TTL: 86400" -H "Content-Encoding: aes128gcm" -H "Content-Type: application/octet-stream" -H "Urgency: high")
  [[ ! "$topic" =~ ^[A-Za-z0-9_-]{1,32}$ ]] || h+=(-H "Topic: $topic")
  # the token is no secret of ours (it proves the key, it is not the key) but stays out of argv:
  # curl reads it from a file (-H @file, curl 7.55)
  printf 'Authorization: vapid t=%s, k=%s\n' "$jwt" "$pub" > "$WP_DIR/auth"
  WP_CODE=$(curl -sS -o "$WP_DIR/response" -w '%{http_code}' --max-time 10 -X POST "${h[@]}" \
    -H "@$WP_DIR/auth" --data-binary "@$WP_DIR/body" -- "$endpoint" 2>"$WP_DIR/err" </dev/null) || rc=$?
  case "$WP_CODE" in
    201|202) _wp_done; return 0 ;;
    404|410) WP_WHY="$WP_CODE: the subscription is gone"; _wp_done; return 2 ;;
  esac
  if (( rc != 0 )) && [[ "$WP_CODE" == 000 || -z "$WP_CODE" ]]; then
    WP_CODE=000
    WP_WHY="curl: $(tr '\n' ' ' < "$WP_DIR/err" | cut -c1-200)"
  else
    WP_WHY="$WP_CODE: $(tr -d '\r' < "$WP_DIR/response" | tr '\n' ' ' | cut -c1-200)"
  fi
  _wp_done
  return 1
}
