#!/usr/bin/env bash
# Two web apps' response times, endpoint by endpoint (anfs-gptfs Q18): the same pages of two apps,
# requested in turn, sequentially, after a warm-up. Nothing in it knows either app: two base URLs
# and a file of path pairs.
#
#   packages/ui/tests/timing.sh [-n N] [-w W] [-H 'Name: value']... A_URL B_URL PAIRS
#
#   A_URL, B_URL   base URLs, each optionally labelled: ui=http://127.0.0.1:9292 (else host:port)
#   PAIRS          a file, one endpoint a line: NAME<tab>A_PATH<tab>B_PATH ('-': that app has none;
#                  blank lines and # comments skipped)
#   -n N           timed requests per endpoint and app (default 20); -w W warm-up requests (2)
#   -H             a header for every request (repeatable)
#
# Every request carries a W3C traceparent of its own (a fresh trace id, sampled): an app traced
# with OpenTelemetry continues that trace, so TRACE, the slowest request's trace id, finds it in
# the trace store. A response that is not 2xx or 3xx is counted in ERR and reported on stderr.
# Prints ENDPOINT APP N ERR P50 P95 MAX (milliseconds, nearest rank) TRACE.
set -euo pipefail

usage() {
  sed -n '6,13p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 64
}

n=20 warm=2
headers=()
while getopts 'n:w:H:h' opt; do
  case "$opt" in
    n) n=$OPTARG ;;
    w) warm=$OPTARG ;;
    H) headers+=(-H "$OPTARG") ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[ $# -eq 3 ] || usage
case "$n$warm" in *[!0-9]*) echo "timing: -n and -w are counts" >&2; exit 64 ;; esac
[ "$n" -ge 1 ] || { echo "timing: -n is at least 1" >&2; exit 64; }
pairs=$3
[ -r "$pairs" ] || { echo "timing: no file $pairs" >&2; exit 66; }

# label=url, or the URL's host:port as its label
label() { case "$1" in *=*) printf '%s' "${1%%=*}" ;; *) printf '%s' "$1" | sed -E 's#^[a-z]+://##; s#/.*##' ;; esac; }
base() { case "$1" in *=*) printf '%s' "${1#*=}" ;; *) printf '%s' "$1" ;; esac; }
labels=("$(label "$1")" "$(label "$2")")
bases=("$(base "$1")" "$(base "$2")")

hex() { od -An -tx1 -N"$1" /dev/urandom | tr -d ' \n'; }

# One request: "<ms> <status> <trace id>"
request() {
  local trace span out
  trace=$(hex 16) span=$(hex 8)
  out=$(curl -sS -o /dev/null --max-time 120 -w '%{time_total} %{http_code}' \
    -H "traceparent: 00-$trace-$span-01" ${headers[@]+"${headers[@]}"} "$1" 2>/dev/null) || out="${out:-0} 000"
  awk -v o="$out" -v t="$trace" 'BEGIN { split(o, f, " "); printf "%d %s %s\n", f[1] * 1000 + 0.5, f[2], t }'
}

printf '%-24s %-12s %4s %4s %7s %7s %7s  %s\n' ENDPOINT APP N ERR P50 P95 MAX TRACE
while IFS=$'\t' read -r name a b || [ -n "${name:-}" ]; do
  case "$name" in '' | '#'*) continue ;; esac
  paths=("$a" "$b")
  for i in 0 1; do
    path=${paths[$i]:-}
    [ -n "$path" ] && [ "$path" != - ] || continue
    url="${bases[$i]%/}$path"
    for ((k = 0; k < warm; k++)); do request "$url" >/dev/null; done
    runs=""
    for ((k = 0; k < n; k++)); do
      line=$(request "$url")
      runs+="$line"$'\n'
      case "${line#* }" in [23]??\ *) ;; *) echo "timing: $name ${labels[$i]} $url: status ${line#* }" >&2 ;; esac
    done
    printf '%s' "$runs" | sort -n | awk -v name="$name" -v app="${labels[$i]}" '
      { ms[NR] = $1; if ($2 !~ /^[23]/) err++; trace = $3 }
      function rank(p,  r) { r = int(p * NR / 100); if (r < p * NR / 100) r++; return ms[r < 1 ? 1 : r] }
      END { printf "%-24s %-12s %4d %4d %7d %7d %7d  %s\n", name, app, NR, err, rank(50), rank(95), ms[NR], trace }'
  done
done < "$pairs"
