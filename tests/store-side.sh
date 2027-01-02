#!/usr/bin/env bash
# store-side.sh: the store-side ratchet (core AGENTS.md, "The document layers"; anfs-tzel4). The
# store engine keeps the bytes, never the meaning: fails when the store tool's code (dsm's, the
# `store:` of wim's and rsm's record kinds) names a place or a field of a kind another package
# declares, or any package's code copies the id grammar, whose one definition is the store tool's
# (the hits are lib/anfs/ownership.sh's anfs_ownership_store_scan), unless <repo>/.store-side-allow
# lists that file, kind and what.
#
#   tests/store-side.sh [--cached] [--print] [<repo> [<path>...]]
#
#   <repo>    the checkout to scan (default: the core checkout this script is in). With paths, only
#             the .store-side-allow entries of the files they name can be stale
#   --cached  scan the index, not the working tree (a pre-commit hook)
#   --print   print every hit as an allowlist key (`<path>:<kind>:<what>`), then exit 0
#
# The declarations: as tests/ownership.sh's (every package.yml of <repo>, of this checkout and of
# the checkouts in $OWNERSHIP_DECLARED, colon-separated; default: the kernel and extensions beside
# <repo> and in $XDG_DATA_HOME/anfs/sources/anfs), a package's first one found winning.
# .store-side-allow: one `<path>:<kind>:<what> <item-id> [# why]` a line, the item the one that
# removes the hit (<what>: place, a field's name, or id for the id grammar, kind records); blank
# lines and `#` lines skipped. An entry that no longer matches is reported (remove it: the debt is
# paid), not a failure; an entry without an item fails. It only shrinks, and is empty once the
# debts' items land (the ui's last copies of the id grammar: anfs-89xei Q5).
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../distro/lib/anfs/ownership.sh
source "$here/../distro/lib/anfs/ownership.sh"

cached=() print=0 args=()
while [ $# -gt 0 ]; do
  case $1 in
    --cached) cached=(--cached) ;;
    --print) print=1 ;;
    -h|--help) sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --) shift; args+=("$@"); break ;;
    -*) echo "store-side: unknown flag $1" >&2; exit 64 ;;
    *) args+=("$1") ;;
  esac
  shift
done
repo=$(cd "${args[0]:-$here/..}" && pwd)
paths=("${args[@]:1}") scoped=1; [ ${#paths[@]} -gt 0 ] || { paths=(.) scoped=0; }

declared=("$repo" "$here/..")
if [ -n "${OWNERSHIP_DECLARED:-}" ]; then
  IFS=: read -r -a more <<< "$OWNERSHIP_DECLARED"
  declared+=("${more[@]}")
else
  src="${XDG_DATA_HOME:-$HOME/.local/share}/anfs/sources/anfs"
  declared+=("$repo/../kernel" "$repo/../extensions" "$src/kernel" "$src/extensions")
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/store-side.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
anfs_ownership_store_rules "${declared[@]}" > "$tmp/rules"
anfs_ownership_store_scan "${cached[@]}" "$repo" "$tmp/rules" "${paths[@]}" > "$tmp/hits"

if [ $print -eq 1 ]; then
  awk -F'\t' '{ print $1 ":" $2 ":" $3 }' "$tmp/hits" | sort -u
  exit 0
fi

allow=$repo/.store-side-allow; [ -f "$allow" ] || allow=/dev/null
scanned=
[ $scoped -eq 0 ] || scanned=$(cd "$repo" && git ls-files "${cached[@]}" -- "${paths[@]}")
report=$(awk -v hits_file="$tmp/hits" -v scoped=$scoped -v scanned_file=<(printf '%s\n' "$scanned") '
  BEGIN { if (scoped) while ((getline line < scanned_file) > 0) scanned[line] = 1 }
  FNR == NR {
    sub(/#.*/, ""); if (NF == 0) next
    if (NF < 2 || ($2 !~ /^[a-z][a-z0-9]*-[0-9a-z]+$/ && !(length($2) == 10 && $2 ~ /^[0-9a-z]+$/))) { printf "noitem\t%s\n", $1; next }
    allowed[$1] = 1
    file = $1; sub(/:[^:]*:[^:]*$/, "", file)
    if (!scoped || (file in scanned)) used[$1] = 0
    next
  }
  END {
    FS = "\t"
    while ((getline line < hits_file) > 0) {
      split(line, f, "\t"); key = f[1] ":" f[2] ":" f[3]
      if (key in allowed) { used[key] = 1; continue }
      printf "new\t%s:%s\t%s\t%s\n", f[1], f[4], f[2], f[3]
    }
    for (k in used) if (!used[k]) printf "stale\t%s\n", k
  }' "$allow" /dev/null)

noitem=$(awk -F'\t' '$1 == "noitem" { print "  " $2 }' <<<"$report" | sort)
stale=$(awk -F'\t' '$1 == "stale" { print "  " $2 }' <<<"$report" | sort)
new=$(awk -F'\t' '$1 == "new" { if ($4 == "id") printf "  %s: a copy of the id grammar\n", $2;
  else if ($4 == "place") printf "  %s: the %s'"'"' place\n", $2, $3;
  else printf "  %s: the %s'"'"' field %s\n", $2, $3, $4 }' <<<"$report" | sort -t: -k1,1 -k2,2n)
if [ -n "$stale" ]; then
  printf 'store-side: %s: these .store-side-allow entries no longer match: remove them (the debt is paid)\n%s\n' \
    "$repo" "$stale" >&2
fi
rc=0
if [ -n "$noitem" ]; then
  printf 'store-side: %s: these .store-side-allow entries name no item (the one that removes the hit):\n%s\n' \
    "$repo" "$noitem" >&2
  rc=1
fi
if [ -n "$new" ]; then
  cat >&2 <<EOF2
store-side: $repo: the store engine keeps the bytes, never the meaning (core AGENTS.md, "The
document layers"): its code names no place or field of a kind another tool declares, and no code
copies the id grammar (its one definition is the store engine's, given out by dsm store show --json):
$new
Ask the kind's tool through its commands (dsm reaches it by its declaration), take the place from the
kind's declaration and the grammar from the store engine; or, if this is a known debt, add
\`<path>:<kind>:<what> <item-id>\` to its .store-side-allow ($repo), the item saying how it goes away.
EOF2
  rc=1
fi
exit $rc
