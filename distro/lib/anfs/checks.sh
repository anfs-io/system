#!/usr/bin/env bash
# anfs: checks of what a tool or an agent wrote, against the facts it was written from (beret,
# 1z8u88k7lm, Decided 29: rsm's checks of a report's narrative moved here, a library with a command:
# anfs report check). Functions and variables only, the bash floor; needs jq.
#
#   anfs_check_known <checks>
#       0 when every check of the list is one; 64 and ANFS_CHECK_WHY when one is not
#
#   anfs_check_report <file> <facts file> <checks>
#       the findings of <checks> (comma- or space-separated: trace, internals, percent) for the
#       report <file> (Markdown, its front matter left out) against <facts file> (dsm fact list
#       --json's), a line each on stdout: <check> TAB <detail>; none: it passed. 0 read, 64 a check
#       it does not know (ANFS_CHECK_WHY), 66 a file it cannot read. Only the narrative is read: the
#       front matter, the Period line and the appendix (## Findings to the end) are not.
#
#   trace      every commit (a short hash), version (1.2.3) and item (an id of the facts' grammar)
#              it names is in the facts
#   internals  no tool, repository, package, command, path, address, host, commit, version or id:
#              a report for a reader outside the tools
#   percent    no percentages: say it in words
#
# ANFS_CHECK_PLAIN_WORDS: words the internals check lets a report use though a repository or a
# package has the name (default: core stack system docs dev events setup ui base). The facts' id
# grammar is theirs (id_pattern, dsm's: anfs-89xei), else dsm's record id.

[[ -z "${_ANFS_CHECKS_SH:-}" ]] || return 0
_ANFS_CHECKS_SH=1

ANFS_CHECKS_KNOWN="trace internals percent"

# anfs_check_known <checks>: 0 when every check of the list is one (ANFS_CHECK_WHY says which is not)
anfs_check_known() {
  local c
  ANFS_CHECK_WHY=""
  for c in ${1//,/ }; do
    [[ " $ANFS_CHECKS_KNOWN " == *" $c "* ]] || { ANFS_CHECK_WHY="$c: no such check (${ANFS_CHECKS_KNOWN// /, })"; return 64; }
  done
}

anfs_check_report() {
  local file="$1" facts="$2" list="${3:-trace}" plain="${ANFS_CHECK_PLAIN_WORDS-core stack system docs dev events setup ui base}" idp checks
  ANFS_CHECK_WHY=""
  [[ -r "$file" ]] || { ANFS_CHECK_WHY="$file: cannot read it"; return 66; }
  [[ -r "$facts" ]] || { ANFS_CHECK_WHY="$facts: cannot read the facts"; return 66; }
  anfs_check_known "$list" || return 64
  checks=$(printf '%s\n' ${list//,/ } | jq -Rsc 'split("\n") | map(select(length > 0))')
  idp=$(jq -r '.id_pattern // "" | ltrimstr("^") | rtrimstr("$")' "$facts" 2>/dev/null) || idp=""
  [[ -n "$idp" ]] || idp='[0-9a-z]{10}'
  jq -rn --rawfile text "$file" --slurpfile f "$facts" --argjson checks "$checks" --arg plain "$plain" --arg idp "$idp" "$_ANFS_JQ_CHECK"
}

# shellcheck disable=SC2016
_ANFS_JQ_CHECK='
$f[0] as $F |
($F | del(.reconcile) | tostring) as $FT |
($text | sub("\\A---\\n[\\s\\S]*?\\n---\\n"; "") | split("\n") | map(select(test("^\\*\\*Period:") | not)) | join("\n") | sub("\\n## Findings\\n[\\s\\S]*\\z"; "")) as $body |
($F.commits | map(.sha)) as $shas |
($plain | split(" ") | map(select(length > 0))) as $plainw |
(($F.sources | map(.repo)) + (($F.versions // []) | map(.package | split("/") | .[-1])) +
 (($F.events.items // []) | map(.subject // "" | split("/") | .[-1] // "" | select(test("^[a-z][a-z0-9-]+$")))) +
 ["git"] + (if ($F.host // "") != "" then [$F.host | ascii_downcase] else [] end)
 | unique | map(select(length > 1)) - $plainw) as $ids |
def tokens($re): [$body | scan($re)] | map(if type == "array" then .[0] else . end) | unique;
([$FT | scan("(?<![A-Za-z0-9_/.-])(" + $idp + ")(?![A-Za-z0-9_-])") | .[0] | select(test("[0-9]"))] | unique) as $fids |
($fids | map(split("-")[0]) | unique) as $prefixes |
# an id of a prefixed grammar (acme-d0n1) counts when its prefix is a store'"'"'s of the facts; of one
# with none (dsm'"'"'s record id), every token of the grammar with a digit
def itemtokens: tokens("(?<![A-Za-z0-9_/.-])(" + $idp + ")(?![A-Za-z0-9_-])") | map(select(test("[0-9]") and (test("-") | not) or ((split("-")[0]) as $p | $prefixes | index([$p]))));
def finding($c; $d): "\($c)\t\($d)";
def on($c): $checks | index([$c]) != null;
(if on("trace") then
   (tokens("(?<![0-9A-Za-z_-])[0-9a-f]{7,40}(?![0-9A-Za-z_-])") | map(select(test("[a-f]") and test("[0-9]"))) |
      map(. as $s | select(($shas | map(startswith($s)) | any) | not)) | .[] | finding("commit"; "\(.) is no commit of the window")),
   (tokens("(?<![0-9A-Za-z.])v?([0-9]+\\.[0-9]+\\.[0-9]+)(?![0-9.])") |
      map(select(. as $v | $FT | test("(?<![0-9.])" + ($v | gsub("\\."; "\\.")) + "(?![0-9])") | not)) | .[] | finding("version"; "\(.) is in no fact")),
   (itemtokens | map(select(. as $i | $fids | index([$i]) | not)) | .[] | finding("item"; "\(.) is in no fact"))
 else empty end),
(if on("internals") then
   (tokens("`[^`\n]+`") | .[] | finding("internals"; "code: \(.)")),
   (tokens("(?<![A-Za-z0-9])(?:~|/Users|/home|/etc|/var|/opt|/tmp)/[^\\s)]+") | .[] | finding("internals"; "path: \(.)")),
   (tokens("(?<![A-Za-z0-9])[A-Za-z0-9_.-]+/[A-Za-z0-9_./-]*\\.(?:md|sh|yml|yaml|json|bats|rb|ts|go|toml|env|plist)(?![A-Za-z0-9])") | .[] | finding("internals"; "path: \(.)")),
   (tokens("https?://[^\\s)>]+") | .[] | finding("internals"; "address: \(.)")),
   (tokens("(?<![0-9.])[0-9]{1,3}(?:\\.[0-9]{1,3}){3}(?![0-9.])") | .[] | finding("internals"; "address: \(.)")),
   (tokens("(?<![A-Za-z0-9-])[a-z0-9-]+\\.(?:local|lan|internal|home\\.arpa|ts\\.net)(?![A-Za-z0-9])") | .[] | finding("internals"; "host: \(.)")),
   (tokens("(?<![0-9A-Za-z_-])[0-9a-f]{7,40}(?![0-9A-Za-z_-])") |
      map(select((test("[a-f]") and test("[0-9]")) or (. as $s | $shas | map(startswith($s)) | any))) | .[] | finding("internals"; "commit: \(.)")),
   (tokens("(?<![0-9A-Za-z.])v?[0-9]+\\.[0-9]+\\.[0-9]+(?![0-9.])") | .[] | finding("internals"; "version: \(.)")),
   (itemtokens | .[] | finding("internals"; "item: \(.)")),
   ($ids | map(. as $id | select($body | test("(?<![A-Za-z0-9_/.@-])" + ($id | gsub("(?<c>[.+*?()\\[\\]{}|^$\\\\])"; "\\\(.c)")) + "(?![A-Za-z0-9_@-])"))) | .[] | finding("internals"; "tool or host: \(.)"))
 else empty end),
(if on("percent") then
   (tokens("[0-9]+(?:\\.[0-9]+)? ?(?:%|percent)") | .[] | finding("percent"; "\(.): say it in words"))
 else empty end)
'
