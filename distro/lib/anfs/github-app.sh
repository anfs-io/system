#!/usr/bin/env bash
# anfs: a GitHub App's installation token (mesa, anfs-zud2s): what automation is on GitHub, never
# the person (starling, anfs-bjxsp). The app's JWT (RS256, signed with its private key), the
# app's installation on an owner, and the token for it, narrowed to the permissions asked for.
# lib/anfs/git-credential.sh hands the token to git; it is the one caller today.
#
#   anfs_github_app_jwt <client_id> <key file>
#       the app's JWT into REPLY: iss the client id, iat 60 s back (GitHub's clock drift), exp
#       9 minutes on (GitHub's limit is 10). The key file is a PEM RSA private key
#   anfs_github_app_token <api> <owner> <client_id> <key file> <permissions json>
#       the JWT, the installation on <owner> (GET /orgs/<owner>/installation), then its token
#       (POST /app/installations/<id>/access_tokens with {"permissions": ...}): GA_TOKEN, and
#       GA_EXPIRES its expiry (Unix time). 1 with GA_WHY (what is wrong, never a value) and
#       GA_CODE (the HTTP status, 000 when none)
#   ga_begin, ga_done
#       the private temporary directory one token's files live in (GA_DIR): a caller that
#       writes the key there (git-credential.sh) opens it first; a call that finds none opens
#       and removes its own
#
# Only the openssl CLI (LibreSSL's and OpenSSL's: dgst -sha256 -sign), curl and jq. The key, the
# JWT and the token never reach a process's argv, a log or an event: the JWT goes to curl as a
# header file of the private directory (curl -H @file), the request's body likewise, the answer
# to a file there, read back by jq. <api> is https, or http on the loopback only (a test's stub):
# a JWT is never sent in the clear.
#
# Functions only, the bash floor (5.2).

# GA_* are what a call tells its caller
# shellcheck disable=SC2034

# The GitHub REST API's version every request names
_GA_API_VERSION=2022-11-28

# The private temporary directory for one call, into GA_DIR (removed by ga_done)
ga_begin() {
  GA_DIR=$(umask 077; mktemp -d "${TMPDIR:-/tmp}/anfs-github-app.XXXXXX") || { GA_WHY="no temporary directory"; return 1; }
}

ga_done() { [[ -z "${GA_DIR:-}" ]] || rm -rf "$GA_DIR"; GA_DIR=""; }

# <text> -> base64url without padding, into REPLY
_ga_b64u() {
  REPLY=$(printf '%s' "$1" | openssl base64 -A) || return 1
  REPLY="${REPLY//+/-}"; REPLY="${REPLY//\//_}"; REPLY="${REPLY%%=*}"
}

# <file> -> base64url without padding, into REPLY
_ga_b64u_file() {
  REPLY=$(openssl base64 -A -in "$1") || return 1
  REPLY="${REPLY//+/-}"; REPLY="${REPLY//\//_}"; REPLY="${REPLY%%=*}"
}

anfs_github_app_jwt() {
  local own=false rc=0
  if [[ -z "${GA_DIR:-}" ]]; then ga_begin || return 1; own=true; fi
  _ga_jwt "$@" || rc=1
  local jwt="$REPLY"
  ! $own || ga_done
  REPLY="$jwt"
  return $rc
}

_ga_jwt() {
  local iss="$1" key="$2" now head claims
  GA_WHY=""
  command -v openssl >/dev/null 2>&1 || { GA_WHY="no openssl"; return 1; }
  [[ "$iss" =~ ^[A-Za-z0-9._-]+$ ]] || { GA_WHY="the app's client id is not one (letters, digits, . _ -)"; return 1; }
  [[ -s "$key" ]] || { GA_WHY="no private key"; return 1; }
  printf -v now '%(%s)T' -1
  _ga_b64u '{"alg":"RS256","typ":"JWT"}'; head="$REPLY"
  _ga_b64u "{\"iat\":$(( now - 60 )),\"exp\":$(( now + 540 )),\"iss\":\"$iss\"}"; claims="$REPLY"
  printf '%s' "$head.$claims" > "$GA_DIR/jwt.in"
  if ! openssl dgst -sha256 -sign "$key" -out "$GA_DIR/jwt.sig" "$GA_DIR/jwt.in" 2>/dev/null; then
    rm -f "$GA_DIR/jwt.in" "$GA_DIR/jwt.sig"
    GA_WHY="the private key could not sign (not an RSA private key in PEM?)"
    return 1
  fi
  _ga_b64u_file "$GA_DIR/jwt.sig" || { GA_WHY="openssl: the signature"; return 1; }
  rm -f "$GA_DIR/jwt.in" "$GA_DIR/jwt.sig"
  REPLY="$head.$claims.$REPLY"
}

# <api> is https, or http to the loopback; 1 with GA_WHY otherwise
_ga_api_ok() {
  case "$1" in
    https://*) return 0 ;;
    http://127.0.0.1|http://127.0.0.1:*|http://127.0.0.1/*|http://localhost|http://localhost:*|http://localhost/*) return 0 ;;
  esac
  GA_WHY="the GitHub API must be https (not $1)"
  return 1
}

# One request as the app: <method> <url> <body file or ""> into $GA_DIR/answer; GA_CODE the
# status. The JWT (REPLY's, from _ga_jwt) is in $GA_DIR/auth, written there by the caller
_ga_request() {
  local method="$1" url="$2" body="${3:-}"
  local -a args=(-sS --max-time 20 -X "$method" -H "@$GA_DIR/auth" -H "Accept: application/vnd.github+json"
    -H "X-GitHub-Api-Version: $_GA_API_VERSION" -o "$GA_DIR/answer" -w '%{http_code}')
  [[ -z "$body" ]] || args+=(-H "Content-Type: application/json" --data-binary "@$body")
  GA_CODE=$(curl "${args[@]}" "$url" 2>"$GA_DIR/curl.err") || GA_CODE="${GA_CODE:-000}"
  [[ "$GA_CODE" =~ ^[0-9]{3}$ ]] || GA_CODE=000
}

# What GitHub said, for GA_WHY: its answer's message (no value of ours is ever in one), else
# curl's error, else the status alone
_ga_said() {
  local msg=""
  if [[ "$GA_CODE" == 000 ]]; then
    msg=$(head -1 "$GA_DIR/curl.err" 2>/dev/null) || msg=""
    REPLY="no answer${msg:+ ($msg)}"
    return 0
  fi
  msg=$(jq -r '.message // empty' "$GA_DIR/answer" 2>/dev/null | head -1) || msg=""
  REPLY="HTTP $GA_CODE${msg:+: $msg}"
}

anfs_github_app_token() {
  local own=false rc=0
  if [[ -z "${GA_DIR:-}" ]]; then ga_begin || return 1; own=true; fi
  _ga_token "$@" || rc=1
  ! $own || ga_done
  return $rc
}

_ga_token() {
  local api="${1%/}" owner="$2" iss="$3" key="$4" perms="$5" id
  GA_TOKEN="" GA_EXPIRES="" GA_CODE=000 GA_WHY=""
  _ga_api_ok "$api" || return 1
  [[ "$owner" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]] || { GA_WHY="'$owner' is not a GitHub owner"; return 1; }
  jq -e 'type == "object"' <<< "$perms" >/dev/null 2>&1 || { GA_WHY="the permissions are not a JSON object"; return 1; }
  _ga_jwt "$iss" "$key" || return 1
  printf 'Authorization: Bearer %s\n' "$REPLY" > "$GA_DIR/auth"
  REPLY=""
  _ga_request GET "$api/orgs/$owner/installation"
  if [[ "$GA_CODE" != 200 ]]; then
    _ga_said
    GA_WHY="GitHub refused the app's installation on $owner ($REPLY)"
    rm -f "$GA_DIR/auth"
    return 1
  fi
  id=$(jq -r '.id // empty' "$GA_DIR/answer" 2>/dev/null) || id=""
  [[ "$id" =~ ^[0-9]+$ ]] || { GA_WHY="GitHub's answer for $owner's installation has no id"; rm -f "$GA_DIR/auth"; return 1; }
  jq -c '{permissions: .}' <<< "$perms" > "$GA_DIR/body"
  _ga_request POST "$api/app/installations/$id/access_tokens" "$GA_DIR/body"
  rm -f "$GA_DIR/auth"
  if [[ "$GA_CODE" != 201 ]]; then
    _ga_said
    GA_WHY="GitHub refused a token for $owner's installation $id ($REPLY)"
    return 1
  fi
  # token TAB expiry, the expiry as Unix time (jq's fromdateiso8601 takes GitHub's ...Z form)
  local line
  line=$(jq -r 'select(.token and .expires_at) | [.token, (.expires_at | fromdateiso8601 | tostring)] | @tsv' "$GA_DIR/answer" 2>/dev/null) || line=""
  rm -f "$GA_DIR/answer"
  GA_TOKEN="${line%%$'\t'*}" GA_EXPIRES="${line#*$'\t'}"
  if [[ -z "$line" || -z "$GA_TOKEN" || ! "$GA_EXPIRES" =~ ^[0-9]+$ ]]; then
    GA_TOKEN="" GA_EXPIRES=""
    GA_WHY="GitHub's answer for $owner has no token and expiry"
    return 1
  fi
}
