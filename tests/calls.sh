#!/usr/bin/env bash
# calls.sh: the calls ratchet. A package's executables and libraries call only the tools of the
# packages it declares in depends: (core's always), and load no other package's library: core's
# is the only shared one (core AGENTS.md, "A package calls what it declares"; anfs-vkbjd,
# anfs-860hm Q5). Fails on a hit, unless <repo>/.calls-allow lists that file, package and what.
#
#   tests/calls.sh [--cached] [--print] [<repo> [<path>...]]
#
#   <repo>    the checkout to scan (default: the core checkout this script is in); extensions:
#             `tests/calls.sh <extensions>`. With paths, only those files are scanned (a staged
#             package.yml: its package's code too) and only their .calls-allow entries can be
#             stale, so a pre-commit hook may pass just the staged files
#   --cached  scan the index, not the working tree (a pre-commit hook)
#   --print   print every hit as an allowlist key (`<path>:<package>:<what>`), then exit 0
#
# The packages: every package.yml of <repo>, of this checkout and of the checkouts in
# $CALLS_DECLARED (colon-separated; default: the kernel and extensions beside <repo> and in
# $XDG_DATA_HOME/anfs/sources/anfs), a package's first one found winning. Each package's tools are
# what it ships in home/.local/bin (anfs-<word> is `anfs <word>` too); its libraries the
# directories in home/.local/lib/anfs/tools and home/.local/lib (<tool>.d/<name>, a drop-in, its own too). The core layer's
# (meta.layer: core; core's distro/: anfs, ppm, stm, lib/anfs) are everyone's.
#
# WHAT IS A HIT (<what>), in a package's code (packages/<p>/home/.local/bin and lib; distro/ is
# core's, distro/bin/ppm and distro/lib/ppm ppm's), shell files only:
#   call     a tool of package <package> in a command's place (a line's start, after | ; && || (
#            $( ` then do else if while exec command [-v] env xargs timeout N, VAR=... before it),
#            or by its path (.local/bin/<tool>, BIN_DIR/<tool>), and <package> is not one the
#            caller declares in depends: (a name, or <org>/<name>), its own or core's
#   library  another package's library by its directory (anfs_lib_dir <name>, .local/lib/anfs/tools/<name>,
#            LIB_LOCAL/<name>.d), declared or not: commands only (anfs-860hm Q5)
# Never a hit: a comment, a string's text (a message, help: only $( ) inside one is code), a
# heredoc's or a multi-line string's lines, tests, docs.
# What it cannot see: a tool in a variable (`"$tool" list`), software a package installs (brew,
# mise: podman, qemu), Ruby or Go.
# .calls-allow: one `<path>:<package>:<call|library> <item-id> [# why]` a line, the item the one
# that removes the hit; blank lines and `#` lines skipped. An entry that no longer matches is
# reported (remove it: the debt is paid), not a failure; an entry without an item fails.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

cached=() print=0 args=()
while [ $# -gt 0 ]; do
  case $1 in
    --cached) cached=(--cached) ;;
    --print) print=1 ;;
    -h|--help) sed -n '2,37p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --) shift; args+=("$@"); break ;;
    -*) echo "calls: unknown flag $1" >&2; exit 64 ;;
    *) args+=("$1") ;;
  esac
  shift
done
repo=$(cd "${args[0]:-$here/..}" && pwd)
paths=("${args[@]:1}") scoped=1; [ ${#paths[@]} -gt 0 ] || { paths=(.) scoped=0; }

declared=("$repo" "$here/..")
if [ -n "${CALLS_DECLARED:-}" ]; then
  IFS=: read -r -a more <<< "$CALLS_DECLARED"
  declared+=("${more[@]}")
else
  src="${XDG_DATA_HOME:-$HOME/.local/share}/anfs/sources/anfs"
  declared+=("$repo/../kernel" "$repo/../extensions" "$src/kernel" "$src/extensions")
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/calls.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

# The packages: <package> TAB <layer> TAB <depends, space-separated names> per line (pkgs), and
# what they ship: tool TAB <name> TAB <package>, lib TAB <name> TAB <package> (ships)
seen=" "
: > "$tmp/pkgs"; : > "$tmp/ships"
for c in "${declared[@]}"; do
  [ -d "$c/packages" ] || continue
  ymls=()
  for yml in "$c"/packages/*/package.yml; do
    [ -f "$yml" ] || continue
    p=${yml%/package.yml} p=${p##*/}
    case "$seen" in *" $p "*) continue ;; esac
    seen+="$p "
    ymls+=("$yml")
    d=${yml%/package.yml}/home/.local
    for b in "$d"/bin/*; do
      [ -f "$b" ] || continue
      b=${b##*/}
      printf 'tool\t%s\t%s\n' "$b" "$p" >> "$tmp/ships"
      case $b in anfs-?*) printf 'tool\tanfs %s\t%s\n' "${b#anfs-}" "$p" >> "$tmp/ships" ;; esac
    done
    for l in "$d"/lib/*/; do
      [ -d "$l" ] || continue
      l=${l%/} l=${l##*/}
      case $l in
        # a tool's library (anfs-3bcqh): lib/anfs/tools/<tool>
        anfs) for s in "$d/lib/anfs/tools"/*/; do
               [ -d "$s" ] || continue
               s=${s%/} s=${s##*/}
               printf 'lib\t%s\t%s\n' "$s" "$p" >> "$tmp/ships"
             done ;;
        *.d) for s in "$d/lib/$l"/*/; do
               [ -d "$s" ] || continue
               s=${s%/} s=${s##*/}
               printf 'lib\t%s/%s\t%s\n' "$l" "$s" "$p" >> "$tmp/ships"
             done ;;
        *) printf 'lib\t%s\t%s\n' "$l" "$p" >> "$tmp/ships" ;;
      esac
    done
  done
  [ ${#ymls[@]} -eq 0 ] ||
    yq -N -r '(filename | sub("/package.yml$"; "") | sub("^.*/"; "")) + "\t" + ((.meta.layer // "") | tostring)
      + "\t" + ([.depends // []] | flatten | map(tostring | sub("^.*/"; "")) | join(" "))' "${ymls[@]}" >> "$tmp/pkgs"
done
# core's distro: its tools and library (core's checkout: distro/bin)
for c in "${declared[@]}"; do
  [ -d "$c/distro/bin" ] || continue
  for b in "$c"/distro/bin/*; do [ -f "$b" ] && printf 'tool\t%s\tcore\n' "${b##*/}" >> "$tmp/ships"; done
  printf 'lib\tanfs\tcore\n' >> "$tmp/ships"
  break
done

# The files: shell code of a package's bin and lib, or core's distro (with paths, those named; a
# package.yml named: its package's code)
spec=()
if [ $scoped -eq 1 ]; then
  for x in "${paths[@]}"; do
    x=${x#:(literal)} x=${x#./}
    case $x in
      packages/*/package.yml) x=${x%/package.yml}; spec+=("$x/home/.local/bin/" "$x/home/.local/lib/") ;;
      *) spec+=(":(literal)$x") ;;
    esac
  done
else
  spec=('packages/*/home/.local/bin/*' 'packages/*/home/.local/lib/*' 'distro/bin' 'distro/lib')
fi
(cd "$repo" && git ls-files "${cached[@]}" -- "${spec[@]}" \
  ':(exclude,glob)**/tests/**' ':(exclude,glob)**/test/**' ':(exclude,glob)**/fixtures/**' \
  ':(exclude,glob)**/testdata/**' ':(exclude,glob)**/vendor/**') |
  awk '
    /^(packages\/[^\/]+\/home\/\.local\/(bin|lib)|distro\/(bin|lib))\// {
      n = split($0, s, "/"); f = s[n]
      if (f ~ /[.]/ && f !~ /[.](sh|bash)$/) next
      print
    }' > "$tmp/files"

hits() {
  [ -s "$tmp/files" ] || return 0
  local -a files=()
  while IFS= read -r f; do files+=("$f"); done < "$tmp/files"
  (cd "$repo" && git grep "${cached[@]}" -I -n --no-color -e '' -- "${files[@]}") |
  awk -v pkgs="$tmp/pkgs" -v ships="$tmp/ships" '
    BEGIN {
      FS = "\t"
      while ((getline line < pkgs) > 0) {
        split(line, f, "\t"); layer[f[1]] = f[2]
        nd = split(f[3], d, " "); for (i = 1; i <= nd; i++) dep[f[1], d[i]] = 1
      }
      while ((getline line < ships) > 0) {
        split(line, f, "\t")
        if (f[1] == "tool") { if (!(f[2] in tool)) tool[f[2]] = f[3] }
        else if (!(f[2] in lib)) lib[f[2]] = f[3]
      }
      # what may run before a command, on its line; then VAR=value words
      pre = "(^|[;&|(`{}!]|[$][(]|(^|[^A-Za-z0-9_-])(then|do|else|elif|if|while|until|exec|command|command[ \t]+-v|env|xargs|time|nohup|timeout[ \t]+[0-9]+[a-z]?)[ \t])[ \t]*([A-Za-z_][A-Za-z0-9_]*=[^ \t]*[ \t]+)*"
      post = "([ \t;|&<>]|$)"
      anytool = ""; anylib = ""
      for (t in tool) {
        w = t; gsub(/[.+]/, "[&]", w); gsub(/ /, "[ \t]+", w)
        anytool = anytool (anytool == "" ? "" : "|") w
        cre[t] = pre w post
        pre_path[t] = "([.]local/bin/|BIN_DIR[}]?/|bin_dir[}]?/)" w "([^A-Za-z0-9_.-]|$)"
      }
      # anfs_tool_bin <name>: a tool, or a package by its name (anfsd: the program it installs)
      for (pk in layer) tb[pk] = pk
      for (t in tool) if (t !~ / /) tb[t] = tool[t]
      for (t in tb) { w = t; gsub(/[.+]/, "[&]", w); tbre[t] = "anfs_tool_bin[ \t]+" w "([ \t;|&)]|$)" }
      for (l in lib) {
        w = l; gsub(/[.+]/, "[&]", w)
        anylib = anylib (anylib == "" ? "" : "|") w
        lre[l] = "(anfs_lib_dir[ \t]+|[.]local/lib/(anfs/tools/)?|LIB_LOCAL[}]?/)" w "([/\"'"'"' \t)]|$)"
      }
      # a line that names none of them is only read for its state
      anytool = "(^|[^A-Za-z0-9_-])(" anytool ")([^A-Za-z0-9_.-]|$)"
      anylib = "lib[^ \t]*[ \t/](" anylib ")"
      FS = ":"
    }
    function owner(path,   p) {
      split(path, p, "/")
      if (p[1] == "packages") return p[2]
      if (p[2] == "bin" && p[3] == "ppm") return "ppm"
      if (p[2] == "lib" && p[3] == "ppm") return "ppm"
      return "core"
    }
    function core(pk) { return pk == "core" || layer[pk] == "core" }
    # the line with every quoted text blanked but $( ) inside double quotes, and a comment cut;
    # the state (st: a stack of C code, D double, S single, P a $( ) in a D) runs across lines
    function mask(s,   out, i, c, n, top) {
      top = st[sp]
      # the lines that change no state: code with no quote or #, a quote with no end on it
      if (top == "C" && !index(s, "\"") && !index(s, "'"'"'") && !index(s, "#") && !index(s, "\\")) return s
      if ((top == "S" || top == "A") && !index(s, "'"'"'")) return ""
      if (top == "D" && !index(s, "\"") && !index(s, "$(")) return ""
      out = ""; n = length(s)
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1); top = st[sp]
        if (top == "S") { if (c == "'"'"'") { sp--; out = out c } else out = out " "; continue }
        if (top == "A") {
          if (c == "\\") { out = out "  "; i++; continue }
          if (c == "'"'"'") { sp--; out = out c } else out = out " "; continue
        }
        if (top == "D") {
          if (c == "\\") { out = out "  "; i++; continue }
          if (c == "\"") { sp--; out = out c; continue }
          if (c == "$" && substr(s, i + 1, 1) == "(" && substr(s, i + 2, 1) != "(") { st[++sp] = "P"; depth[sp] = 0; out = out "$("; i++; continue }
          out = out " "; continue
        }
        # code (C or P)
        if (c == "\\") { out = out substr(s, i, 2); i++; continue }
        if (c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[ \t;(]/)) break
        if (c == "$" && substr(s, i + 1, 1) == "'"'"'") { st[++sp] = "A"; out = out "$'"'"'"; i++; continue }
        if (c == "'"'"'") { st[++sp] = "S"; out = out c; continue }
        if (c == "\"") { st[++sp] = "D"; out = out c; continue }
        if (top == "P") {
          if (c == "(") depth[sp]++
          else if (c == ")") { if (depth[sp] == 0) { sp--; out = out c; continue } depth[sp]-- }
        }
        out = out c
      }
      return out
    }
    {
      path = $1; lno = $2; text = $0; sub(/^[^:]*:[0-9]+:/, "", text)
      if (path != cur) { cur = path; sp = 1; st[1] = "C"; hd = ""; me = owner(path) }
      if (hd != "") {
        t = text; if (hdtab) sub(/^\t+/, "", t)
        if (t == hd) hd = ""
        next
      }
      if (lno == 1 && text ~ /^#!/) next
      # a line that starts in code, and is no message: its quoted paths count too
      raw = (sp == 1 && text !~ /^[ \t]*(#|echo|printf|_?anfs_(die|warn|info|fail|note|hint|next|summary)[a-z_]*|log|warn|die|fail|info|note)([ \t(]|$)/)
      code = mask(text)
      # a case arm'"'"'s pattern (agm|dsm) ...) is no command
      sub(/^[ \t]*[(]?[^ \t()=$"'"'"';&|]+([|][^ \t()=$"'"'"';&|]+)*[)]/, " ", code)
      # a heredoc starts after this line (<<EOF, <<-'"'"'EOF'"'"'; not <<<)
      if (match(code, /(^|[^<])<<-?[ \t]*["'"'"']?[A-Za-z_][A-Za-z0-9_]*/)) {
        if (substr(code, RSTART, 1) != "<") { RSTART++; RLENGTH-- }
        h = substr(text, RSTART, RLENGTH); hdtab = (h ~ /^<<-/)
        sub(/^<<-?[ \t]*["'"'"']?/, "", h); hd = h
      }
      if (text !~ anytool && !index(text, "anfs_tool_bin") && !(index(text, "lib") && text ~ anylib)) next
      for (t in cre) {
        pk = tool[t]
        if (pk == me || core(pk) || dep[me, pk]) continue
        if (!index(text, t)) continue
        if (code ~ cre[t] || code ~ pre_path[t] || (raw && text ~ pre_path[t])) {
          k = path SUBSEP pk SUBSEP "call"
          if (!(k in done)) { done[k] = 1; print path "\t" pk "\tcall\t" lno "\t" t }
        }
      }
      if (index(text, "anfs_tool_bin")) for (t in tbre) {
        pk = tb[t]
        if (pk == me || core(pk) || dep[me, pk] || !index(text, t)) continue
        if (code ~ tbre[t]) {
          k = path SUBSEP pk SUBSEP "call"
          if (!(k in done)) { done[k] = 1; print path "\t" pk "\tcall\t" lno "\t" t }
        }
      }
      for (l in lre) {
        pk = lib[l]
        if (pk == me || core(pk)) continue
        if (!index(text, l)) continue
        if (code ~ lre[l] || (raw && text ~ lre[l])) {
          k = path SUBSEP pk SUBSEP "library"
          if (!(k in done)) { done[k] = 1; print path "\t" pk "\tlibrary\t" lno "\t" l }
        }
      }
    }'
}
hits > "$tmp/hits"

if [ $print -eq 1 ]; then
  awk -F'\t' '{ print $1 ":" $2 ":" $3 }' "$tmp/hits" | sort -u
  exit 0
fi

allow=$repo/.calls-allow; [ -f "$allow" ] || allow=/dev/null
report=$(awk -v hits_file="$tmp/hits" -v scoped=$scoped -v scanned_file="$tmp/files" '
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
      printf "new\t%s:%s\t%s\t%s\t%s\n", f[1], f[4], f[2], f[3], f[5]
    }
    for (k in used) if (!used[k]) printf "stale\t%s\n", k
  }' "$allow" /dev/null)

noitem=$(awk -F'\t' '$1 == "noitem" { print "  " $2 }' <<<"$report" | sort)
stale=$(awk -F'\t' '$1 == "stale" { print "  " $2 }' <<<"$report" | sort)
new=$(awk -F'\t' '$1 == "new" {
    if ($4 == "call") printf "  %s: calls %s, %s'"'"'s, which it does not declare in depends:\n", $2, $5, $3
    else printf "  %s: loads %s, %s'"'"'s library\n", $2, $5, $3
  }' <<<"$report" | sort -t: -k1,1 -k2,2n)
if [ -n "$stale" ]; then
  printf 'calls: %s: these .calls-allow entries no longer match: remove them (the debt is paid)\n%s\n' \
    "$repo" "$stale" >&2
fi
rc=0
if [ -n "$noitem" ]; then
  printf 'calls: %s: these .calls-allow entries name no item (the one that removes the hit):\n%s\n' \
    "$repo" "$noitem" >&2
  rc=1
fi
if [ -n "$new" ]; then
  cat >&2 <<EOF
calls: $repo calls what it does not declare, or loads another package's library. A package calls
only the tools of the packages in its depends: (core's always), and loads no library but its own
and core's: every other tool through its commands (core AGENTS.md, "A package calls what it
declares"):
$new
Declare the package in depends: (when its layer may: ppm validate), or call its command instead
of its library. Or, if this is a known debt, add \`<path>:<package>:<call|library> <item-id>\` to
its .calls-allow ($repo), the item saying how it goes away.
EOF
  rc=1
fi
exit $rc
