#!/usr/bin/env bash
# anfs: git over https as an organisation's GitHub App (mesa, anfs-zud2s): git's credential helper
# protocol (gitcredentials(7), git-credential(1)) answered with the app's installation token
# (lib/anfs/github-app.sh), one GitHub owner a helper, and that helper's place in a git config.
# A command calls it (the one mesa Q1 settles); it reads nothing of a tool's settings itself.
#
#   anfs_gitcred <get|store|erase>
#       the helper: git's request on stdin, the answer on stdout. get answers username
#       x-access-token, the token as password and password_expiry_utc, for a request whose
#       protocol is https and host GC_HOST's; anything else gets no answer (git asks the next
#       helper, or fails). store does nothing: a token is minted, never given by git. erase
#       drops the cached token git names (git got a 401 with it). 1 with GC_WHY (what is
#       missing or refused, never a value) when get cannot answer
#   anfs_gitcred_config_set <owner> <helper> [<scope>...]
#   anfs_gitcred_config_unset <owner> <helper> [<scope>...]
#   anfs_gitcred_config_state <owner> <helper> [<scope>...]
#       the owner's helper in a git config (<scope>: git config's --global, the default, or
#       --file <path>): credential.https://<GC_HOST>/<owner>.helper, an empty value first (it
#       resets the helpers of the system's and global config for that URL alone: macOS's
#       osxkeychain never sees or stores an app's token), then <helper> (git's form: `!cmd
#       args`, git appends the action). state says none, ours (exactly those two) or foreign
#       (anything else) into REPLY; set refuses a foreign one (1, GC_WHY) and changes nothing
#       when it is ours (GC_CHANGED=false); unset takes ours away, and the section with it
#       when nothing else of the person's is in it, and refuses a foreign one
#
# What get reads (the caller sets them; only GC_OWNER, GC_ORG and GC_SECRETS have no default):
#   GC_OWNER        the GitHub owner the helper answers for (rws-io)
#   GC_ORG          the organisation's label (rws): its secrets' names and its cache's directory
#   GC_SECRETS      the command that resolves a secret, as words, the name appended: core's
#                   secrets contract (`<cmd> get <name>`, as ANFS_SECRETS_CMD: notify.sh) gives
#                   "<cmd> get". It is asked for <org>/github-app-client-id and
#                   <org>/github-app-private-key (parade anfs-mrzy0 Q4: tools name <org>/<name>;
#                   sardine's secrets map resolves them). Its stderr is never relayed
#   GC_HOST         github.com
#   GC_API          https://api.github.com
#   GC_PERMISSIONS  {"contents":"read"}: what the token may do, never more than the app has
#                   (a host that pushes asks {"contents":"write"})
#   GC_CACHE        the cache's directory; else the paths register's credential activity
#                   (runtime: credentials/<org>)
#
# The cache: git runs a helper once an operation, so the token is kept between them: one file a
# permission set (contents-read.token: its expiry, then the token), 0600 in a 0700 directory of
# the runtime base (tmpfs on Linux; the state base on macOS), reused until GC_MARGIN seconds (600)
# before it expires, removed when found expired or erased. The private key is never kept: it is
# read from the secrets manager for each mint (at most one an hour a permission set), written to
# a private temporary file for openssl alone, and removed when the mint returns.
#
# Functions only, the bash floor (5.2). Sources github-app.sh beside it.

# GC_* are what a call tells its caller
# shellcheck disable=SC2034

# shellcheck source=/dev/null
declare -F anfs_github_app_token >/dev/null || source "${BASH_SOURCE[0]%/*}/github-app.sh"

# The git user an installation token goes with (GitHub's docs: "Authenticating as a GitHub App
# installation")
_GC_USER=x-access-token

# git's request (key=value lines up to a blank one or the end) into GC_REQ
_gc_read() {
  local line
  declare -gA GC_REQ=()
  while IFS= read -r line; do
    [[ -n "$line" ]] || break
    [[ "$line" == *=* ]] || continue
    GC_REQ["${line%%=*}"]="${line#*=}"
  done
}

# The secret <org>/<name> into REPLY through GC_SECRETS; 1 with GC_WHY naming it (never its value)
_gc_secret() {
  local ref="$GC_ORG/$1" rc=0
  local -a cmd=()
  read -ra cmd <<< "${GC_SECRETS:-}"
  if (( ${#cmd[@]} == 0 )); then
    GC_WHY="no secrets command to resolve $ref (the secrets manager's, as \`<cmd> get\`)"
    return 1
  fi
  if ! command -v "${cmd[0]}" >/dev/null 2>&1; then
    GC_WHY="the secrets command ${cmd[0]} is not installed (to resolve $ref)"
    return 1
  fi
  REPLY=$("${cmd[@]}" "$ref" </dev/null 2>/dev/null) || rc=$?
  REPLY="${REPLY%$'\n'}"
  if (( rc != 0 )) || [[ -z "$REPLY" ]]; then
    REPLY=""
    GC_WHY="$2: the secrets manager did not resolve $ref (${cmd[0]}: exit $rc)"
    return 1
  fi
}

# The cache's directory into REPLY, made 0700 and checked ours; 1 with GC_WHY
_gc_cache_dir() {
  local d="${GC_CACHE:-}"
  if [[ -z "$d" ]]; then
    if ! declare -F anfs_path_reply >/dev/null || ! anfs_path_reply credential runtime "org=$GC_ORG"; then
      GC_WHY="no directory for $GC_ORG's credentials (the paths register's credential activity)"
      return 1
    fi
    d="$REPLY"
  fi
  if [[ -L "$d" ]] || ! (umask 077; mkdir -p "$d") || [[ ! -O "$d" ]]; then
    GC_WHY="the credentials directory is not this user's own: $d"
    return 1
  fi
  chmod 700 "$d" || { GC_WHY="cannot make the credentials directory private: $d"; return 1; }
  REPLY="$d"
}

# The permission set's file name (contents-read.token) into REPLY; 1 with GC_WHY
_gc_cache_name() {
  local k
  k=$(jq -r 'to_entries | sort_by(.key) | map("\(.key)-\(.value)") | join(".")' <<< "$1" 2>/dev/null) || k=""
  if [[ -z "$k" || ! "$k" =~ ^[a-z0-9_.-]+$ ]]; then
    GC_WHY="the permissions are not a JSON object of names and levels: $1"
    return 1
  fi
  REPLY="$k.token"
}

# The cached token of <file>, when it is good for GC_MARGIN more seconds: GC_TOKEN, GC_EXPIRES.
# One that is not is removed. 1 when there is none
_gc_cache_load() {
  local f="$1" exp="" tok="" now
  GC_TOKEN="" GC_EXPIRES=""
  [[ -f "$f" && ! -L "$f" && -O "$f" ]] || return 1
  { IFS= read -r exp; IFS= read -r tok; } < "$f" || true
  printf -v now '%(%s)T' -1
  if [[ ! "$exp" =~ ^[0-9]+$ || -z "$tok" ]] || (( now + ${GC_MARGIN:-600} >= exp )); then
    rm -f "$f"
    return 1
  fi
  GC_TOKEN="$tok" GC_EXPIRES="$exp"
}

# Keep GC_TOKEN (GC_EXPIRES) in <file>, 0600, whole (a temporary file moved over it)
_gc_cache_save() {
  local f="$1"
  (umask 077; printf '%s\n%s\n' "$GC_EXPIRES" "$GC_TOKEN" > "$f.$$") && mv -f "$f.$$" "$f" || {
    rm -f "$f.$$"
    return 1
  }
}

# A new token for GC_OWNER: the app's client id and key from the secrets manager, then GitHub
_gc_mint() {
  local iss rc=0
  _gc_secret github-app-client-id "no GitHub App for $GC_OWNER" || return 1
  iss="$REPLY"
  ga_begin || { GC_WHY="$GA_WHY"; return 1; }
  if ! _gc_secret github-app-private-key "the app's private key is unresolved"; then
    ga_done
    return 1
  fi
  (umask 077; printf '%s\n' "$REPLY" > "$GA_DIR/key.pem")
  REPLY=""
  anfs_github_app_token "${GC_API:-https://api.github.com}" "$GC_OWNER" "$iss" "$GA_DIR/key.pem" "$GC_PERMS" || rc=1
  ga_done
  if (( rc != 0 )); then GC_WHY="$GA_WHY"; return 1; fi
  GC_TOKEN="$GA_TOKEN" GC_EXPIRES="$GA_EXPIRES"
  GA_TOKEN=""
}

anfs_gitcred() {
  local action="${1:-}" host dir file
  GC_WHY="" GC_TOKEN="" GC_EXPIRES=""
  GC_PERMS='{"contents":"read"}'
  [[ -z "${GC_PERMISSIONS:-}" ]] || GC_PERMS="$GC_PERMISSIONS"
  host="${GC_HOST:-github.com}"
  case "$action" in
    get|store|erase) ;;
    *) GC_WHY="no such credential action: '$action' (get, store, erase)"; return 64 ;;
  esac
  _gc_read
  # git's own requests only: https to this host; the rest is not this helper's
  [[ "${GC_REQ[protocol]:-}" == https && "${GC_REQ[host]:-}" == "$host" ]] || return 0
  [[ "$action" != store ]] || return 0
  if [[ -z "${GC_OWNER:-}" || -z "${GC_ORG:-}" ]]; then
    GC_WHY="the helper names no owner and organisation"
    return 1
  fi
  _gc_cache_dir || return 1
  dir="$REPLY"
  _gc_cache_name "$GC_PERMS" || return 1
  file="$dir/$REPLY"
  if [[ "$action" == erase ]]; then
    if _gc_cache_load "$file" && [[ -n "${GC_REQ[password]:-}" && "${GC_REQ[password]}" == "$GC_TOKEN" ]]; then
      rm -f "$file"
    fi
    GC_TOKEN=""
    return 0
  fi
  if ! _gc_cache_load "$file"; then
    _gc_mint || return 1
    # a token that cannot be kept is still given: the next operation mints again
    _gc_cache_save "$file" || true
  fi
  printf 'username=%s\npassword=%s\npassword_expiry_utc=%s\n' "$_GC_USER" "$GC_TOKEN" "$GC_EXPIRES"
  GC_TOKEN=""
}

# --- The helper in a git config ---------------------------------------------------------------

# <owner> [scope...] -> GC_KEY, GC_SECTION, GC_SCOPE (the scope's args; --global by default)
_gc_scope() {
  local owner="$1"
  shift
  GC_SCOPE=("$@")
  (( ${#GC_SCOPE[@]} )) || GC_SCOPE=(--global)
  GC_SECTION="credential.https://${GC_HOST:-github.com}/$owner"
  GC_KEY="$GC_SECTION.helper"
  [[ "$owner" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]] || { GC_WHY="'$owner' is not a GitHub owner"; return 1; }
}

anfs_gitcred_config_state() {
  local owner="$1" helper="$2" vals
  shift 2
  _gc_scope "$owner" "$@" || return 1
  vals=$(git config "${GC_SCOPE[@]}" --get-all "$GC_KEY" 2>/dev/null) || vals=""
  local n
  n=$(git config "${GC_SCOPE[@]}" --get-all "$GC_KEY" 2>/dev/null | wc -l) || n=0
  n="${n//[[:space:]]/}"
  if [[ "$n" == 0 ]]; then REPLY=none
  elif [[ "$n" == 2 && -n "$helper" && "$vals" == $'\n'"$helper" ]]; then REPLY=ours
  else REPLY=foreign
  fi
}

anfs_gitcred_config_set() {
  local owner="$1" helper="$2"
  shift 2
  GC_CHANGED=false GC_WHY=""
  [[ -n "$helper" ]] || { GC_WHY="no helper to set for $owner"; return 1; }
  anfs_gitcred_config_state "$owner" "$helper" "$@" || return 1
  case "$REPLY" in
    ours) return 0 ;;
    foreign) GC_WHY="$GC_KEY already has a helper of its own (left as it is)"; return 1 ;;
  esac
  git config "${GC_SCOPE[@]}" --add "$GC_KEY" "" &&
    git config "${GC_SCOPE[@]}" --add "$GC_KEY" "$helper" || {
    git config "${GC_SCOPE[@]}" --unset-all "$GC_KEY" 2>/dev/null || true
    GC_WHY="git config could not set $GC_KEY"
    return 1
  }
  GC_CHANGED=true
}

anfs_gitcred_config_unset() {
  local owner="$1" helper="$2"
  shift 2
  GC_CHANGED=false GC_WHY=""
  anfs_gitcred_config_state "$owner" "$helper" "$@" || return 1
  case "$REPLY" in
    none) return 0 ;;
    foreign) GC_WHY="$GC_KEY has a helper that is not this one (left as it is)"; return 1 ;;
  esac
  git config "${GC_SCOPE[@]}" --unset-all "$GC_KEY" || { GC_WHY="git config could not unset $GC_KEY"; return 1; }
  # the section too, when nothing else of the person's is in it (git leaves its empty header)
  if ! git config "${GC_SCOPE[@]}" --list --name-only 2>/dev/null | grep -qiF -- "$GC_SECTION."; then
    git config "${GC_SCOPE[@]}" --remove-section "$GC_SECTION" 2>/dev/null || true
  fi
  GC_CHANGED=true
}
