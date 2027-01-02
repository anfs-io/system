#!/usr/bin/env bash
# anfs: what a feed's fetch sources (rhino, nz6w7f3k91): a GET that asks only for what changed,
# and a Link header's pages followed. A feed is feeds/<name>/ in a source, its feed.yml and an
# executable fetch beside it that knows its URL and its format (lib/anfs/feed.sh, the commands'
# side). anfs feed refresh runs the fetch with:
#
#   ANFS_FEED        the feed's address (<org>/<name>)
#   ANFS_FEED_DIR    its directory (the fetch's own; a file beside it, a jq program, is there)
#   ANFS_FEED_LIB    this file: `source "$ANFS_FEED_LIB"`
#   ANFS_FEED_ETAG   the ETag of the last load that committed, empty for none
#   ANFS_FEED_WORK   a directory of its own for this run, removed after it (the working directory)
#
# The fetch prints one JSON object per row on stdout, each the feed's schema's fields (a field it
# does not know left out, never null), and exits 0; or exits 3: nothing changed since the last
# load (what anfs_feed_get returns on a 304). Any other exit, a row that is not its schema's, or
# no rows at all: the load is refused and the last one stands. What it says on stderr is the
# refresh's reason when it fails.
#
#   anfs_feed_get <url> [<file>]      the body into <file> (default $ANFS_FEED_WORK/body; REPLY
#                                     the file): the first GET of a run sends If-None-Match with
#                                     ANFS_FEED_ETAG and keeps the answer's ETag
#                                     ($ANFS_FEED_WORK/etag, which refresh stores once the load
#                                     commits). 0 got it, 3 not changed (304), 1 failed (said)
#   anfs_feed_pages <url> [<dir>]     every page: the first through anfs_feed_get (3: not
#                                     changed), then each Link header's rel="next" in turn, into
#                                     <dir> (default $ANFS_FEED_WORK/pages) as 0001.json, 0002.json,
#                                     ... (REPLY the directory); at most ANFS_FEED_MAX_PAGES (100)
#   anfs_feed_next <headers file>     a Link header's rel="next" URL into REPLY; 1 when none
#
# A request is anonymous: no credentials, no cookie, a plain User-Agent (ANFS_FEED_AGENT), gzip
# asked for, ANFS_FEED_TIMEOUT seconds at most (120), redirects followed. file:// URLs are read as
# they are (tests, a copy on disk): they have no ETag and are never 304. Needs curl. Functions
# only, the bash floor (5.2).

ANFS_FEED_MAX_PAGES="${ANFS_FEED_MAX_PAGES:-100}"
ANFS_FEED_TIMEOUT="${ANFS_FEED_TIMEOUT:-120}"
ANFS_FEED_AGENT="${ANFS_FEED_AGENT:-anfs-feed/1}"
_ANFS_FEED_ASKED=""

# One request: the body into <file>, the headers into <file>.headers; the status into REPLY
_anfs_feed_curl() {
  local url="$1" file="$2" etag="${3:-}" code
  local -a args=(-sS -L --compressed --max-time "$ANFS_FEED_TIMEOUT" --retry 2 --proto '=https,http,file'
    -A "$ANFS_FEED_AGENT" -D "$file.headers" -o "$file" -w '%{http_code}')
  [[ -z "$etag" ]] || args+=(-H "If-None-Match: $etag")
  : > "$file.headers"
  code=$(curl "${args[@]}" "$url" </dev/null) || { REPLY="${code:-000}"; return 1; }
  REPLY="$code"
}

# A header's value (the last response's, after redirects), case ignored, into REPLY
_anfs_feed_header() {
  local name="${2,,}" line k v
  REPLY=""
  [[ -f "$1" ]] || return 1
  while IFS= read -r line; do
    line="${line%$'\r'}"
    # a new response (a redirect's, or a 100's) starts again
    [[ "$line" != HTTP/* ]] || { REPLY=""; continue; }
    [[ "$line" == *:* ]] || continue
    k="${line%%:*}" v="${line#*:}"
    [[ "${k,,}" == "$name" ]] || continue
    v="${v#"${v%%[![:space:]]*}"}"
    REPLY="$v"
  done < "$1"
  [[ -n "$REPLY" ]]
}

anfs_feed_get() {
  local url="${1:-}" file="${2:-${ANFS_FEED_WORK:-.}/body}" etag=""
  [[ -n "$url" ]] || { echo "anfs_feed_get: <url> [<file>]" >&2; return 64; }
  # only the run's first request is conditional: its ETag is the feed's
  [[ -n "$_ANFS_FEED_ASKED" || "$url" == file://* ]] || etag="${ANFS_FEED_ETAG:-}"
  if ! _anfs_feed_curl "$url" "$file" "$etag"; then
    echo "could not fetch $url" >&2
    return 1
  fi
  case "$REPLY" in
    304) REPLY="$file"; return 3 ;;
    2??|000) ;;
    *) echo "$url answered $REPLY" >&2; return 1 ;;
  esac
  if [[ -z "$_ANFS_FEED_ASKED" ]]; then
    _ANFS_FEED_ASKED=1
    if [[ -n "${ANFS_FEED_WORK:-}" ]]; then
      if _anfs_feed_header "$file.headers" etag; then printf '%s\n' "$REPLY" > "$ANFS_FEED_WORK/etag"
      else rm -f -- "$ANFS_FEED_WORK/etag"
      fi
    fi
  fi
  REPLY="$file"
}

anfs_feed_next() {
  local link url params part='<([^>]*)>([^<]*)(.*)$' rel='rel="?([^";]* )?next([ ";]|$)'
  REPLY=""
  _anfs_feed_header "$1" link || return 1
  link="$REPLY" REPLY=""
  # <url>; rel="next", <url>; rel="prev" ... (RFC 8288): the first part whose rel names next
  while [[ "$link" =~ $part ]]; do
    url="${BASH_REMATCH[1]}" params="${BASH_REMATCH[2],,}" link="${BASH_REMATCH[3]}"
    if [[ "$params" =~ $rel ]]; then
      REPLY="$url"
      return 0
    fi
  done
  return 1
}

anfs_feed_pages() {
  local url="${1:-}" dir="${2:-${ANFS_FEED_WORK:-.}/pages}" n=1 f rc=0
  [[ -n "$url" ]] || { echo "anfs_feed_pages: <url> [<dir>]" >&2; return 64; }
  mkdir -p -- "$dir" || return 1
  while [[ -n "$url" ]]; do
    if (( n > ANFS_FEED_MAX_PAGES )); then
      echo "more than $ANFS_FEED_MAX_PAGES pages from $1 (ANFS_FEED_MAX_PAGES)" >&2
      return 1
    fi
    printf -v f '%s/%04d.json' "$dir" "$n"
    anfs_feed_get "$url" "$f" || { rc=$?; return "$rc"; }
    anfs_feed_next "$f.headers" || REPLY=""
    url="$REPLY"
    n=$(( n + 1 ))
  done
  REPLY="$dir"
}
