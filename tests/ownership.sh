#!/usr/bin/env bash
# ownership.sh: the ownership ratchet. One tool keeps each kind: every other tool goes through its
# commands, never its files (core AGENTS.md, "One tool keeps each kind"; anfs-860hm). Fails when a
# tracked file's code reads or writes what another package declares it keeps (package.yml
# meta.kinds[].files and fields, meta.keeps, meta.sections, a resource kind's manifest: the hits are
# lib/anfs/ownership.sh's), or hands out a path to its own files in --json (a key file, manifest or
# <x>_file, never a record's path: [handout], anfs-860hm Q10), unless <repo>/.ownership-allow lists
# that file, tool and what.
#
#   tests/ownership.sh [--cached] [--print] [<repo> [<path>...]]
#
#   <repo>    the checkout to scan (default: the core checkout this script is in); extensions:
#             `tests/ownership.sh <extensions>`. With paths, only the .ownership-allow entries of the
#             files they name can be stale, so a pre-commit hook may pass just the staged files
#   --cached  scan the index, not the working tree (a pre-commit hook)
#   --print   print every hit as an allowlist key (`<path>:<tool>:<what>`), then exit 0
#
# The declarations: every package.yml of <repo>, of this checkout and of the checkouts in
# $OWNERSHIP_DECLARED (colon-separated; default: the kernel and extensions beside <repo> and in
# $XDG_DATA_HOME/anfs/sources/anfs), a package's first one found winning.
# .ownership-allow: one `<path>:<tool>:<what> <item-id> [# why]` a line, the item the one that
# removes the hit; blank lines and `#` lines skipped. An entry that no longer matches is reported
# (remove it: the debt is paid), not a failure; an entry without an item fails.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../distro/lib/anfs/ownership.sh
source "$here/../distro/lib/anfs/ownership.sh"

cached=() print=0 args=()
while [ $# -gt 0 ]; do
  case $1 in
    --cached) cached=(--cached) ;;
    --print) print=1 ;;
    -h|--help) sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --) shift; args+=("$@"); break ;;
    -*) echo "ownership: unknown flag $1" >&2; exit 64 ;;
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

tmp=$(mktemp -d "${TMPDIR:-/tmp}/ownership.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
anfs_ownership_rules "${declared[@]}" > "$tmp/rules"
anfs_ownership_scan "${cached[@]}" "$repo" "$tmp/rules" "${paths[@]}" > "$tmp/hits"
# a path handed out in --json (a key file, manifest or <x>_file: anfs-860hm Q10)
anfs_ownership_handouts "${cached[@]}" "$repo" "${paths[@]}" >> "$tmp/hits"

if [ $print -eq 1 ]; then
  awk -F'\t' '{ print $1 ":" $2 ":" $3 }' "$tmp/hits" | sort -u
  exit 0
fi

allow=$repo/.ownership-allow; [ -f "$allow" ] || allow=/dev/null
# Scoped to paths: an entry can be stale only when the scan read its file
scanned=
[ $scoped -eq 0 ] || scanned=$(cd "$repo" && git ls-files "${cached[@]}" -- "${paths[@]}")
report=$(awk -v hits_file="$tmp/hits" -v scoped=$scoped -v scanned_file=<(printf '%s\n' "$scanned") '
  BEGIN { if (scoped) while ((getline line < scanned_file) > 0) scanned[line] = 1 }
  FNR == NR {                                   # the allowlist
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
new=$(awk -F'\t' '$1 == "new" { printf "  %s: %s'"'"'s %s\n", $2, $3, $4 }' <<<"$report" | sort -t: -k1,1 -k2,2n)
if [ -n "$stale" ]; then
  printf 'ownership: %s: these .ownership-allow entries no longer match: remove them (the debt is paid)\n%s\n' \
    "$repo" "$stale" >&2
fi
rc=0
if [ -n "$noitem" ]; then
  printf 'ownership: %s: these .ownership-allow entries name no item (the one that removes the hit):\n%s\n' \
    "$repo" "$noitem" >&2
  rc=1
fi
if [ -n "$new" ]; then
  cat >&2 <<EOF
ownership: $repo reads or writes what another tool keeps. One tool keeps each kind: every other
tool goes through its commands (--json) or the toolkit API, never its files or its library (core
AGENTS.md, "One tool keeps each kind"):
$new
Call the keeper's command; if it has none that gives what you need, file one on it rather than
reading around it. A handout is the keeper's own: hand out the data its callers need, not the path. Or, if this is a known debt, add \`<path>:<tool>:<what> <item-id>\` to its
.ownership-allow ($repo), the item saying how it goes away.
EOF
  rc=1
fi
exit $rc
