#!/usr/bin/env bash
# layering.sh: the layering ratchet. Core never calls or names anything in stack, and knows no
# specific agent (core AGENTS.md, "Layering"). Fails when a tracked non-doc file names a stack
# resource, a stack tool or a harness, unless <repo>/.layering-allow lists that file and term.
#
#   tests/layering.sh [--cached] [--print] [<repo> [<path>...]]
#
#   <repo>    the checkout to scan (default: the core checkout this script is in)
#   <path>    pathspecs inside it (default: all of it); runtime: `tests/layering.sh <runtime> go`.
#             With paths, only the .layering-allow entries of the files they name can be stale,
#             so a pre-commit hook may pass just the staged files (`--cached <repo> -- <files>`)
#   --cached  scan the index, not the working tree (a pre-commit hook)
#   --print   print every hit as an allowlist line (`<path>:<term>`), then exit 0
#
# The terms: every package, stack and shipped executable of the stack checkout
# ($LAYERING_STACK, else ../extensions or ../stack beside <repo>, else
# $XDG_DATA_HOME/anfs/sources/anfs/extensions), plus the
# fixed harness and stack-tool lists below; whole words, case-insensitive.
# .layering-allow: one `<path>:<term> <item-id> [# why]` a line; blank lines and `#` lines skipped.
# An entry that no longer matches is reported (remove it), not a failure.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Harnesses and stack tools, named whether or not the stack checkout is here.
HARNESSES=(claude claudecode claude-code codex opencode pi herdr firstmate gemini aider goose
  antigravity hermes)
STACK_TOOLS=(cim ctm vsm ovm opm fnox)
# Stack resources whose names are also the software core is built on, or ordinary words: core
# may run git or ssh, but never depend on stack's resource of them (`stack/git`): not checked
# here, so review those by hand.
# mise: ppm installs the tools a package's mise toml names (a software manager, as brew); the
# common package that brings mise (anfs/mise, anfs-k61py) is never named by core.
# telemetry: an ordinary word and the uis' own (their traces and errors settings, their Telemetry
# page, Anfs::Telemetry); the stack package of a collector (anfs/telemetry) is never named by core.
# elixir phoenix ethereum solana: technologies, as ruby and rust: cxm's detectors name them as a
# project's topics, pmm's and wsm's examples as a machine's or a space's name; never their packages.
# mx: Tailwind's margin utility (mx-auto) in the uis' classes; the stack tool of that name
# (anfs/mx, coordinator sessions in tmux) is never named by core.
# age: the ordinary word (an item's age, columns.yml's AGE); the stack package of the encryption
# tool (anfs/age, vsm's age-in-git) is never named by core.
IGNORE=(git bash zsh ssh go ruby rails python rust node tmux mosh nfs ansible tailscale cli op amp
  cursor mise telemetry elixir phoenix ethereum solana mx age)
# Paths never scanned: docs, vendored third-party code, the uis' vendored Ruby SDK (generated from
# the toolkit API's schema, its tools' docs included) and ui toolkit (anfs-ui-kit, anfs-k61py):
# check them in the SDK's own repo; the vendored copy
# of anfs-io/events' conformance examples (fix those in anfs-io/events), and this check itself.
EXCLUDE=(':(exclude,glob)**/*.md' ':(exclude,glob)containers/*/public/vendor/**'
  ':(exclude,glob)containers/*/vendor/**'
  ':(exclude,glob)**/testdata/spec/**' ':(exclude,glob)**/fixtures/events-spec/**'
  ':(exclude,glob)tests/layering.*' ':(exclude).layering-allow')

cached=() print=0 args=()
while [ $# -gt 0 ]; do
  case $1 in
    --cached) cached=(--cached) ;;
    --print) print=1 ;;
    -h|--help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --) shift; args+=("$@"); break ;;
    -*) echo "layering: unknown flag $1" >&2; exit 64 ;;
    *) args+=("$1") ;;
  esac
  shift
done
repo=$(cd "${args[0]:-$here/..}" && pwd)
paths=("${args[@]:1}") scoped=1; [ ${#paths[@]} -gt 0 ] || { paths=(.) scoped=0; }

stack=${LAYERING_STACK:-}
if [ -z "$stack" ]; then
  for d in "$repo/../extensions" "$repo/../stack" "${XDG_DATA_HOME:-$HOME/.local/share}/anfs/sources/anfs/extensions"; do
    [ -d "$d/packages" ] && { stack=$d; break; }
  done
fi
terms=("${HARNESSES[@]}" "${STACK_TOOLS[@]}") full=1
if [ -n "$stack" ] && [ -d "$stack/packages" ]; then
  for p in "$stack"/packages/* "$stack"/stacks/*; do
    [ -d "$p" ] || continue
    terms+=("$(basename "$p")")
    [ -d "$p/home/.local/bin" ] && for b in "$p"/home/.local/bin/*; do terms+=("$(basename "$b")"); done
  done
else
  echo "layering: no stack checkout (set LAYERING_STACK): checking the fixed lists only" >&2
  full=0
fi
re=$(printf '%s\n' "${terms[@]}" | tr 'A-Z' 'a-z' | sort -u | grep -vxF -f <(printf '%s\n' "${IGNORE[@]}") |
  sed 's/[.[\*^$+?(){}|]/\\&/g' | paste -sd'|' -)

hits=$(cd "$repo" && git grep "${cached[@]}" -I -n -i -w -o -E "($re)" -- "${paths[@]}" "${EXCLUDE[@]}") || {
  rc=$?; [ $rc -eq 1 ] || exit $rc; hits=; }

if [ $print -eq 1 ]; then
  [ -z "$hits" ] || awk -F: '{ print $1 ":" tolower($NF) }' <<<"$hits" | sort -u
  exit 0
fi

allow=$repo/.layering-allow; [ -f "$allow" ] || allow=/dev/null
# Scoped to paths: an entry can be stale only when the scan read its file
scanned=
[ $scoped -eq 0 ] || scanned=$(cd "$repo" && git ls-files "${cached[@]}" -- "${paths[@]}" "${EXCLUDE[@]}")
report=$(awk -v hits_file=<(printf '%s\n' "$hits") -v scoped=$scoped -v scanned_file=<(printf '%s\n' "$scanned") '
  BEGIN { if (scoped) while ((getline line < scanned_file) > 0) scanned[line] = 1 }
  FNR == NR {                                   # the allowlist
    sub(/#.*/, ""); if (NF == 0) next
    allowed[$1] = 1
    file = $1; sub(/:[^:]*$/, "", file)
    if (!scoped || (file in scanned)) used[$1] = 0
    next
  }
  END {
    while ((getline line < hits_file) > 0) {
      if (line == "") continue
      n = split(line, f, ":"); key = f[1] ":" tolower(f[n])
      if (key in allowed) { used[key] = 1; continue }
      printf "new\t%s:%s\t%s\n", f[1], f[2], tolower(f[n])
    }
    for (k in used) if (!used[k]) printf "stale\t%s\n", k
  }' "$allow" /dev/null)

stale=$(awk -F'\t' '$1 == "stale" { print "  " $2 }' <<<"$report" | sort)
new=$(awk -F'\t' '$1 == "new" { printf "  %s names %s\n", $2, $3 }' <<<"$report" | sort -t: -k1,1 -k2,2n)
name=$repo
if [ -n "$stale" ] && [ $full -eq 1 ]; then  # with the fixed lists only, a stack term is not stale
  printf 'layering: %s: these .layering-allow entries no longer match: remove them (the debt is paid)\n%s\n' \
    "$name" "$stale" >&2
fi
if [ -n "$new" ]; then
  cat >&2 <<EOF
layering: $name names stack or a specific agent. Core never calls or names anything in stack,
and knows no specific harness (core AGENTS.md, "Layering"):
$new
Define a contract in core (an event, a file format, an extension point such as a ui plugin or a
declared rpc verb) and put the adapter in stack, which core discovers. Or, if this is a known
debt, add \`<path>:<term> <item-id>\` to its .layering-allow ($name), the item saying how
it goes away.
EOF
  exit 1
fi
exit 0
