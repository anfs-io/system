#!/usr/bin/env bash
# rsm's facts: what happened in a window, gathered with no AI, from a docs store and the repos of
# its space. Sourced by rsm after lib/anfs's libraries; what reads a store needs dsm's (dsm.sh: the
# store finder, _locate, _frontmatter, _common_of).
#
#   claims    the store at the window's end against its start: items whose state changed, added,
#             done and dropped; decisions; documents; ROADMAP lines ticked; what waits on the
#             owner (an open item with needs: person); the items open
#   evidence  each repo's commits in the window (its default branch): grouped by their Dsm-Item:
#             trailer (an old store's trailer too), else inferred from the message or the files;
#             version bumps (package.yml, stack.yml); branches not merged; and, for the
#             reconcile, every commit that names an item done in the window, whenever it was made
#   events    the event log's (anfs events ls) in the window
#
# The repos: the store's (its space's tree, source: entries too, dsm's P_RCANON), narrowed by the
# entry's repos:, and the store itself. A repo is read from the commit the last report read up to
# (its window.to.commits) to the commit at the window's end; with no such commit, by time.
# The store is always read (its claims' evidence); the entry's repos: may name it.
#
# The bash floor.

# --- Time -------------------------------------------------------------------------------------

# Now, as epoch seconds (RSM_NOW: tests) into REPLY
_rs_now() { REPLY="${RSM_NOW:-$EPOCHSECONDS}"; }

# Days from 1970-01-01 to <y> <m> <d> (proleptic Gregorian) into REPLY
_rs_days() {
  local y=$1 m=$2 d=$3 era yoe doy doe
  (( m <= 2 )) && y=$(( y - 1 ))
  era=$(( (y >= 0 ? y : y - 399) / 400 ))
  yoe=$(( y - era * 400 ))
  doy=$(( (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1 ))
  doe=$(( yoe * 365 + yoe / 4 - yoe / 100 + doy ))
  REPLY=$(( era * 146097 + doe - 719468 ))
}

# The local zone's offset from UTC at <epoch>, in seconds, into REPLY
_rs_offset() {
  local z
  printf -v z '%(%z)T' "$1"
  _rs_zone_secs "$z"
}

# A zone written Z, +08, +0800 or +08:00 as seconds east of UTC into REPLY
_rs_zone_secs() {
  local z="${1//:/}" sign=1
  if [[ "$z" == Z || "$z" == z ]]; then REPLY=0; return 0; fi
  [[ "$z" == -* ]] && sign=-1
  z="${z#[+-]}"
  [[ ${#z} -eq 2 ]] && z+="00"
  REPLY=$(( sign * (10#${z:0:2} * 3600 + 10#${z:2:2} * 60) ))
}

# The local zone at <epoch> as a report writes it (+08, +05:30, -03) into REPLY
_rs_tz() {
  local z
  printf -v z '%(%z)T' "$1"
  if [[ "${z:3:2}" == 00 ]]; then REPLY="${z:0:3}"; else REPLY="${z:0:3}:${z:3:2}"; fi
}

# <text> as epoch seconds into REPLY; 1 when it is no time this reads:
#   now; 30m, 12h, 2d, 1w (that long ago); YYYY-MM-DD (local midnight); YYYY-MM-DD[T ]HH:MM[:SS];
#   either followed by a zone (Z, +08, +0800, +08:00; a space before it allowed), else local time
_rs_when() {
  local t="$1" now n u y mo d h=0 mi=0 s=0 z="" re utc
  _rs_now; now="$REPLY"
  if [[ "$t" == now ]]; then REPLY="$now"; return 0; fi
  if [[ "$t" =~ ^([0-9]+)([mhdw])$ ]]; then
    n="${BASH_REMATCH[1]}"
    case "${BASH_REMATCH[2]}" in m) u=60 ;; h) u=3600 ;; d) u=86400 ;; w) u=604800 ;; esac
    REPLY=$(( now - 10#$n * u )); return 0
  fi
  re='^([0-9]{4})-([0-9]{2})-([0-9]{2})([T ]([0-9]{2}):([0-9]{2})(:([0-9]{2}))?)?[ ]*(Z|[+-][0-9]{2}(:?[0-9]{2})?)?$'
  [[ "$t" =~ $re ]] || return 1
  y="${BASH_REMATCH[1]}" mo=$(( 10#${BASH_REMATCH[2]} )) d=$(( 10#${BASH_REMATCH[3]} ))
  [[ -z "${BASH_REMATCH[5]}" ]] || h=$(( 10#${BASH_REMATCH[5]} )) mi=$(( 10#${BASH_REMATCH[6]} ))
  [[ -z "${BASH_REMATCH[8]}" ]] || s=$(( 10#${BASH_REMATCH[8]} ))
  z="${BASH_REMATCH[9]}"
  (( mo >= 1 && mo <= 12 && d >= 1 && d <= 31 && h < 24 && mi < 60 && s < 60 )) || return 1
  _rs_days "$((10#$y))" "$mo" "$d"
  utc=$(( REPLY * 86400 + h * 3600 + mi * 60 + s ))
  if [[ -n "$z" ]]; then
    _rs_zone_secs "$z"; REPLY=$(( utc - REPLY ))
  else
    # local: the offset at the guess, then at the answer (a change of offset between them)
    _rs_offset "$utc"; local g=$(( utc - REPLY ))
    _rs_offset "$g"; REPLY=$(( utc - REPLY ))
  fi
}

# <epoch> in <strftime format>, local, C locale, into REPLY
_rs_fmt() {
  local LC_ALL=C
  printf -v REPLY "%($2)T" "$1"
}

# The Period line of [<start>, <end>) into REPLY: **Period: 15 Dec 2026, 13:05 → 15 Dec 2026, 18:00 (+08)**
_rs_period_line() {
  local a b
  _rs_fmt "$1" '%d %b %Y, %H:%M'; a="${REPLY#0}"
  _rs_fmt "$2" '%d %b %Y, %H:%M'; b="${REPLY#0}"
  _rs_tz "$2"
  REPLY="**Period: $a → $b ($REPLY)**"
}

# <epoch> as ISO 8601 with the local offset into REPLY
_rs_iso() {
  local z
  _rs_fmt "$1" '%Y-%m-%dT%H:%M:%S%z'
  z="${REPLY: -5}"
  REPLY="${REPLY%?????}${z:0:3}:${z:3:2}"
}

# --- The repos ----------------------------------------------------------------------------------

# The repos a report of store <i> reads, into RS_REPOS (each "<label> TAB <dir>"; a repo that did
# not resolve here "<label> TAB" with no dir): the store's (its tree, source: entries too, as dsm found
# them) in its space.yml's order, narrowed by <names> (RS-joined: an id as written, its
# <space>/<name>, or its last segment), then the store itself (label: its name in its space, else
# docs). A name that matches no repo is a usage error.
_rs_repos() {
  local i="$1" want="${2:-}" k=0 id u miss label n
  local -a canon=() ids=() inames=() us=() wants=()
  local -A hit=()
  RS_REPOS=()
  IFS="$RS" read -ra canon <<< "${P_RCANON[$i]}"
  IFS="$RS" read -ra ids <<< "${P_IDS[$i]}"
  IFS="$RS" read -ra inames <<< "${P_INAMES[$i]:-}"
  IFS="$RS" read -ra us <<< "${P_UNRES[$i]}"
  [[ -z "$want" ]] || IFS="$RS" read -ra wants <<< "$want"
  for n in "${!ids[@]}"; do
    id="${ids[$n]}"
    miss=false
    for u in ${us[@]+"${us[@]}"}; do
      u="${u#* }"
      [[ "${u%% *}" != "$id" ]] || { miss=true; break; }
    done
    local dir=""
    if ! $miss; then dir="${canon[$k]:-}"; k=$(( k + 1 )); fi
    label="${id##*/}"
    if [[ ${#wants[@]} -gt 0 ]]; then
      local w ok=false
      for w in "${wants[@]}"; do
        if [[ "$w" == "$id" || "$w" == "${inames[$n]:-}" || "$w" == "$label" ]]; then ok=true; hit[$w]=1; fi
      done
      $ok || continue
    fi
    RS_REPOS+=("$label"$'\t'"$dir")
  done
  label="${P_SID[$i]##*/}"
  [[ -n "$label" && "$label" != "${P_SID[$i]}" ]] || label=docs
  for n in ${wants[@]+"${wants[@]}"}; do
    [[ -n "${hit[$n]:-}" || "$n" == "$label" || "$n" == "${P_SID[$i]}" ]] ||
      cli_usage_err "repos: $n is none of the store's repos (rsm space shows them)"
  done
  RS_DOCS_LABEL="$label"
  RS_REPOS+=("$label"$'\t'"${P_SCANON[$i]}")
}

# The commit of <dir>'s default branch at <epoch> (the newest made before it) into REPLY, and the
# branch into RS_REF; 1 when none
_rs_head_at() {
  local dir="$1" at="$2"
  REPLY=""
  _locate "$dir" || return 1
  RS_REF="$L_DEFAULT"
  git -C "$dir" show-ref -q --verify "refs/heads/$RS_REF" 2>/dev/null || RS_REF=HEAD
  REPLY=$(git -C "$dir" rev-list -1 --before="@$(( at - 1 ))" "$RS_REF" 2>/dev/null) || REPLY=""
  [[ -n "$REPLY" ]]
}

# --- Facts ------------------------------------------------------------------------------------

# One repo's facts as a JSON object on stdout: <label> <dir> <start> <end> <units json> <from
# commit, or ""> <claimed ids, space-separated> <docs: true for the store itself>
_rs_repo_facts() {
  local label="$1" dir="$2" start="$3" end="$4" units="$5" from="$6" claimed="$7" isdocs="$8"
  local ref head range commits versions branches b t ahead subj evidence lo hi
  if [[ -z "$dir" || ! -d "$dir" ]] || ! _locate "$dir" || [[ "$L_TOP" != "$(cd -P "$dir" && pwd -P)" ]]; then
    jq -n --arg r "$label" --arg p "$dir" '{repo:$r, path:$p, status:"missing", commits:[], versions:[], branches:[], evidence:{}, head:null}'
    return 0
  fi
  _rs_head_at "$dir" "$end" || REPLY=""
  head="$REPLY" ref="$RS_REF"
  # the range: from the commit the last report read up to, when this repo has it; else by time
  lo="$start" hi="$end"
  if [[ -n "$from" ]] && git -C "$dir" merge-base --is-ancestor "$from" "${head:-$ref}" 2>/dev/null; then
    range=("$from..${head:-$ref}") lo=0 hi=99999999999
  elif [[ -n "$head" ]]; then
    # the whole branch, filtered by time below: git log --since stops at the first older commit
    # it meets, and a commit's date need not follow the graph
    range=("$head")
  else
    range=()
  fi
  commits="[]" versions="[]"
  if [[ ${#range[@]} -gt 0 ]]; then
    commits=$(git -C "$dir" log --no-merges "${range[@]}" --no-color \
      --format='%x1e%H%x1f%h%x1f%ct%x1f%an%x1f%s%x1f%b%x1f' --name-only 2>/dev/null |
      jq -Rs --arg repo "$label" --argjson s "$lo" --argjson e "$hi" --argjson units "$units" --arg tr "$(_rs_trailers)" "$_RS_JQ_COMMITS")
    versions=$(git -C "$dir" log --no-merges "${range[@]}" --no-color --no-ext-diff \
      --no-renames -U0 -p --format='%x1e%H%x1f%ct' -- '*package.yml' '*stack.yml' 2>/dev/null | awk "$_RS_AWK_VERSIONS" |
      jq -Rn --arg repo "$label" --argjson s "$lo" --argjson e "$hi" '[inputs | split("\t") |
        select((.[1]|tonumber) >= $s and (.[1]|tonumber) < $e) |
        {repo:$repo, sha:.[0][0:7], file:.[2], package:(.[2] | if test("^stacks/") then sub("/stack.yml$";"") else (split("/") | .[-2] // .[0]) end),
         from:(if .[3] == "" then null else .[3] end), to:.[4]}] | reverse')
  fi
  branches="[]"
  while IFS=$'\t' read -r b t; do
    [[ -n "$b" && "$b" != "$ref" && "$t" =~ ^[0-9]+$ ]] && (( t >= start )) || continue
    ahead=$(git -C "$dir" rev-list --count "$ref..$b" 2>/dev/null) || continue
    [[ "$ahead" -gt 0 ]] || continue
    subj=$(git -C "$dir" log --format=%s "$ref..$b" -n 10 2>/dev/null)
    branches=$(jq -c --arg b "$b" --argjson a "$ahead" --arg s "$subj" --argjson t "$t" \
      '. + [{branch:$b, ahead:$a, last:($t|strflocaltime("%Y-%m-%dT%H:%M")), commits:($s|split("\n")|map(select(length>0)))}]' <<< "$branches")
  done < <(git -C "$dir" for-each-ref refs/heads --format='%(refname:short)%09%(committerdate:unix)' 2>/dev/null)
  # the evidence for the items claimed done: every commit of the branch (to the window's end)
  # whose trailer names one, whenever it was made, with its files (the store's own commits of an
  # item's record are not its evidence: the reconcile leaves them out); and the store's map of
  # its commits from before dsm (.anfs/commits-map.tsv)
  evidence="{}"
  if [[ -n "$claimed" && -n "$head" ]]; then
    local map=""
    [[ "$isdocs" != true || ! -f "$dir/$DSM_MAP_FILE" ]] || map=$(< "$dir/$DSM_MAP_FILE")
    evidence=$(git -C "$dir" log --no-merges "$head" --no-color -E -i --grep="^($(_rs_trailers))-Item:" \
      --format='%x1e%h%x1f%ct%x1f%b%x1f' --name-only 2>/dev/null |
      jq -Rs --arg claimed "$claimed" --arg map "$map" --arg tr "$(_rs_trailers)" "$_RS_JQ_EVIDENCE")
  fi
  jq -n --arg r "$label" --arg p "$dir" --arg b "$ref" --arg h "${head:0:12}" --argjson c "$commits" --argjson v "$versions" \
    --argjson br "$branches" --argjson ev "$evidence" \
    '{repo:$r, path:$p, branch:$b, status:"ok", head:(if $h == "" then null else $h end), commits:$c, versions:$v, branches:$br, evidence:$ev}'
}

# Commits from git log's records (\x1e, fields \x1f), in [$s, $e), grouped by item or unit: its
# Dsm-Item trailer (or an old store's, before dsm: dsm.sh's DSM_OLD_TOOL); else (inferred) an item's id in the message, an
# old name of an item (aka: machines/09) or a unit/NN in the message, an item's file, a unit's
# file, a unit's name before "decision", "plan" or "unit". trailer: the trailer's id, as written
# shellcheck disable=SC2016
# The trailers' first words, an ERE alternation: dsm's, and the old store's (dsm.sh names it)
_rs_trailers() {
  local old="${DSM_OLD_TOOL:-}"
  printf '%s' "${DSM_TRAILER%-Item}${old:+|${old^}}"
}

_RS_JQ_COMMITS='
def clean: gsub("\r"; "") | split("\n") | map(select(test("^([A-Za-z]+-)+[A-Za-z]+: "; "i") | not)) | join("\n") | sub("^\\s+"; "") | sub("\\s+$"; "");
($units.names | sort_by(-length) | join("|")) as $alt |
($units.aka // {}) as $aka |
(($units.items // []) | map({key:.id, value:true}) | from_entries) as $isid |
def toid: if . == null then null else ($aka[.] // .) end;
split("\u001e")[1:] | map(split("\u001f")) |
map({repo:$repo, sha:.[0], short:.[1], time:(.[2]|tonumber), author:.[3], subject:.[4],
     trailer:([(.[5] // "") | scan("(?mi)^(?:" + $tr + ")-Item: *([a-z][a-z0-9]*-[0-9a-z]+)")] | map(.[0]) | first),
     body:(.[5] | clean | .[0:1500]),
     files:((.[6] // "") | split("\n") | map(select(length > 0)) | .[0:40])}) |
map(select(.time >= $s and .time < $e)) |
map(. as $c | ($c.subject + "\n" + $c.body) as $msg |
  ([$msg | scan("(?<![A-Za-z0-9_/.-])([a-z][a-z0-9]{0,11}-[0-9a-z]{4,8})(?![A-Za-z0-9_-])")] | map(.[0]) | map(select($isid[.])) | first) as $byid |
  ( if $alt == "" then null
    else ([$msg | scan("(?<![A-Za-z0-9_/.-])(" + $alt + ")/([0-9]{2}[a-z0-9]?)(?![0-9])")] | first | if . then "\(.[0])/\(.[1])" | toid else null end) end ) as $byref |
  ( [$c.files[] | capture("^items/(?<i>[a-z][a-z0-9]*-[0-9a-z]+)[-.]") | .i | select($isid[.])] | first ) as $byitem |
  ( [$c.files[] | capture("^units/(?<u>[^/.]+)\\.md$") | .u] | first ) as $byunit |
  ( if $alt == "" then null
    else ([$msg | scan("(?<![A-Za-z0-9_/.-])(" + $alt + ") (decision|plan|unit)s? ")] | first | if . then .[0] else null end) end ) as $byword |
  ($c.trailer // $byid // $byref // $byitem // $byunit // $byword) as $g |
  $c + {time:($c.time|strflocaltime("%Y-%m-%dT%H:%M")), group:$g, inferred:($c.trailer == null and $g != null)})
'

# The evidence for the claimed items, from git log's records of the commits with a trailer (and
# the store's map: <sha> TAB <ref> a line): {<id>: [{sha, time, files}]}
# shellcheck disable=SC2016
_RS_JQ_EVIDENCE='
($claimed | split(" ") | map(select(length > 0)) | map({key:., value:true}) | from_entries) as $want |
($map | split("\n") | map(select(length > 0) | split("\t")) | map({key:.[0][0:7], value:.[1]}) | from_entries) as $m |
[split("\u001e")[1:][] | split("\u001f") |
  {sha:.[0], time:(.[1]|tonumber|strflocaltime("%Y-%m-%dT%H:%M")),
   ids:([(.[2] // "") | scan("(?mi)^(?:" + $tr + ")-Item: *([a-z][a-z0-9]*-[0-9a-z]+)")] | map(.[0])),
   files:((.[3] // "") | split("\n") | map(select(length > 0)) | .[0:40])} |
  . as $c | ($c.ids + (if $m[$c.sha[0:7]] then [$m[$c.sha[0:7]]] else [] end)) | unique[] | select($want[.]) |
  {id:., c:{sha:$c.sha, time:$c.time, files:$c.files}}] |
group_by(.id) | map({key:.[0].id, value:map(.c)}) | from_entries
'

# git log -p -U0 of package.yml and stack.yml → sha TAB time TAB file TAB from TAB to, per bump
# shellcheck disable=SC2016
_RS_AWK_VERSIONS='
function val(s) { sub(/^[-+]version:[ \t]*/, "", s); sub(/[ \t]+#.*$/, "", s); gsub(/["'\'']/, "", s); sub(/[ \t\r]+$/, "", s); return s }
index($0, "\036") == 1 { split(substr($0, 2), a, "\037"); sha = a[1]; t = a[2]; file = ""; from = ""; next }
/^diff --git / { file = ""; from = ""; next }
/^\+\+\+ b\// { file = substr($0, 7); next }
/^\+\+\+ / { file = ""; next }
/^-version:/ && file != "" { from = val($0); next }
/^\+version:/ && file != "" { to = val($0); if (to != from) printf "%s\t%s\t%s\t%s\t%s\n", sha, t, file, from, to; from = ""; next }
'

# A git diff -U0 of the docs → records, tab-separated (tabs in text made spaces):
#   F file status(A|M|D) · S file sign value (a front matter state: line) · E file sign text (an
#   entry: a bullet, a numbered item or a heading, with the lines that go on under it in the same
#   hunk, at most 600 characters)
# shellcheck disable=SC2016
_RS_AWK_DIFF='
function flush() { if (etext != "") { gsub(/\t/, " ", etext); printf "E\t%s\t%s\t%s\n", file, esign, substr(etext, 1, 600) } etext = ""; esign = "" }
function indent(s) { match(s, /^[ \t]*/); return RLENGTH }
/^diff --git / { flush(); file = ""; st = "M"; next }
/^new file mode/ { st = "A"; next }
/^deleted file mode/ { st = "D"; next }
/^\+\+\+ b\// { file = substr($0, 7); printf "F\t%s\t%s\n", file, st; next }
/^\+\+\+ \/dev\/null/ { next }
/^--- / { if (st == "D") { file = substr($0, 7); printf "F\t%s\tD\n", file } next }
/^@@/ { flush(); next }
/^[-+]/ {
  if (file == "") next
  sign = substr($0, 1, 1); line = substr($0, 2)
  if (line ~ /^state:/ && !(file SUBSEP sign in seen)) { seen[file, sign] = 1; v = line; sub(/^state:[ \t]*/, "", v); gsub(/\t/, " ", v); printf "S\t%s\t%s\t%s\n", file, sign, v }
  if (line ~ /^[ \t]*([-*] |[0-9]+\. |#+ )/ && !(etext != "" && sign == esign && indent(line) > eind)) {
    flush(); etext = line; esign = sign; eind = indent(line); sub(/^[ \t]+/, "", etext); next
  }
  if (etext != "" && sign == esign && line !~ /^[ \t]*$/) { l = line; sub(/^[ \t]+/, "", l); etext = etext " " l; next }
  flush(); next
}
{ flush() }
END { flush() }
'

# The store's claims as a JSON object on stdout: <dir> <start> <end> <units json>. The items and
# units are <units json>'s (the store at the window's end); the window's changes come from the
# diff of the store between its start and its end
_rs_docs_facts() {
  local dir="$1" start="$2" end="$3" units="$4" ref base head tmp
  if ! _locate "$dir"; then
    jq -n --arg p "$dir" '{path:$p, status:"not a git repository"}'
    return 0
  fi
  ref="$L_DEFAULT"
  git -C "$dir" show-ref -q --verify "refs/heads/$ref" 2>/dev/null || ref=HEAD
  base=$(git -C "$dir" rev-list -1 --before="@$(( start - 1 ))" "$ref" 2>/dev/null) || base=""
  head=$(git -C "$dir" rev-list -1 --before="@$(( end - 1 ))" "$ref" 2>/dev/null) || head=""
  [[ -n "$base" ]] || base=$(git -C "$dir" hash-object -t tree /dev/null)
  tmp=$(mktemp "${TMPDIR:-/tmp}/rsm-docs.XXXXXX")
  if [[ -n "$head" && "$base" != "$head" ]]; then
    git -C "$dir" diff -U0 --no-color --no-ext-diff --no-renames "$base" "$head" -- \
      '*.md' ':(exclude)reports/' 2>/dev/null | awk "$_RS_AWK_DIFF" > "$tmp" || true
  fi
  local uncommitted=0
  _rs_now
  if (( end >= REPLY - 60 )); then
    uncommitted=$(git -C "$dir" status --porcelain 2>/dev/null | grep -vc ' reports/' || true)
  fi
  jq -n --arg p "$dir" --arg base "${base:0:7}" --arg head "${head:0:7}" --argjson unc "${uncommitted:-0}" \
    --argjson units "$units" --rawfile diff "$tmp" "$_RS_JQ_DOCS"
  rm -f -- "$tmp"
}

# shellcheck disable=SC2016
_RS_JQ_DOCS='
def rows($s): $s | split("\n") | map(select(length > 0) | split("\t"));
def norm: gsub("\\s+"; " ") | sub("^ "; "") | sub(" $"; "");
def kindof: if test("^notes/") then "note" elif test("^reviews/") or test("review[^/]*\\.md$") then "review"
  elif test("^adr/") then "adr" elif test("^items/[^/]+\\.log\\.md$") then "log" elif test("^items/[^/.]+\\.md$") then "item"
  elif test("^items/") then "attachment" elif test("^units/[^/.]+\\.md$") then "unit" else "doc" end;
def itemid: capture("^items/(?<i>[a-z][a-z0-9]*-[0-9a-z]+)") | .i;
rows($diff) as $R |
(($units.items // []) | map({key:.id, value:.}) | from_entries) as $I |
($R | map(select(.[0] == "E") | {file:.[1], sign:.[2], text:.[3]})) as $E |
($E | map(select(.sign == "-") | .text | norm)) as $minus |
($E | map(select(.sign == "+" and ((.text | norm) as $t | $minus | index([$t]) | not)))) as $plus |
($R | map(select(.[0] == "S" and (.[1] | test("^items/[^/.]+\\.md$")))) | group_by(.[1]) |
   map({path:.[0][1], from:(map(select(.[2] == "-"))[0][3] // null), to:(map(select(.[2] == "+"))[0][3] // null)}) |
   map(select(.from != .to and .to != null)) | map(. + {id:(.path | itemid)} | . + {title:($I[.id].title // null), kind:($I[.id].kind // null), unit:($I[.id].unit // null), aka:($I[.id].aka // [])})) as $changed |
{
  path: $p, status: "ok", base: $base, head: $head, uncommitted_files: $unc,
  items_changed: ($changed | map(select(.from != null))),
  items_added: ($R | map(select(.[0] == "F" and .[2] == "A" and (.[1] | test("^items/[^/.]+\\.md$")))) | map(.[1] | itemid) |
                map({id:., title:($I[.].title // null), kind:($I[.].kind // null), state:($I[.].state // null), unit:($I[.].unit // null)})),
  items_closed: ($changed | map(select(.to == "done" or .to == "dropped")) | map({id, title, kind, unit, aka, state:.to})),
  roadmap_ticked: ($plus | map(select((.file | test("^ROADMAP")) and (.text | test("\\[x\\]|~~")))) | map({file, text})),
  decisions: ($plus | map(select(
                 (.text | test("^### D[0-9]+\\. "))
              or (.text[0:160] | test("(Decided|Decision [0-9]+|Agreed)[^.]{0,40}\\(the person"))
              or ((.text | test("^#+ .*(Decided|Decision|Agreed)")) and (.text | test("^#+ Decisions?$") | not)))) | map({file, text})),
  documents: ($R | map(select(.[0] == "F")) | map({path:.[1], change:({"A":"added","M":"changed","D":"deleted"}[.[2]]), kind:(.[1] | kindof)})),
  open_items: (($units.items // []) | map(select(.kind == "plan" and (.state == "draft" or .state == "ready"))) |
               map({id, title, unit, state})),
  open_counts: (($units.items // []) | map(select(.state == "draft" or .state == "ready")) | group_by(.kind) | map({key:.[0].kind, value:length}) | from_entries),
  waits: (($units.items // []) | map(select(.wait != null)) | map({file:.path, line:.wait.line, entry:.title, text:.wait.text, id}))
}
'

# The units and items the store holds at <commit> (FORMAT.md), as {names, items: [{id, path,
# kind, state, unit, title, aka, wait}], aka: {old name: id}}
_rs_units() {
  local dir="$1" at="$2" tmp f base
  local -a files=()
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/rsm-units.XXXXXX")
  local -a paths=()
  if [[ -n "$at" ]]; then
    # only the ones there: git archive refuses a path the commit does not have
    while IFS= read -r f; do paths+=("$f"); done < <(git -C "$dir" ls-tree --name-only "$at" -- units items 2>/dev/null)
    [[ ${#paths[@]} -eq 0 ]] || git -C "$dir" archive "$at" -- "${paths[@]}" 2>/dev/null | tar -x -C "$tmp" 2>/dev/null || true
  fi
  shopt -s nullglob
  for f in "$tmp"/units/*.md "$tmp"/items/*.md; do
    base="${f##*/}"; base="${base%.md}"
    [[ "$base" != *.* ]] && files+=("$f")
  done
  shopt -u nullglob
  : > "$tmp/fm"; : > "$tmp/extra"
  if [[ ${#files[@]} -gt 0 ]]; then
    _frontmatter "${files[@]}" > "$tmp/fm"
    for f in "${files[@]}"; do
      [[ "$f" == "$tmp/items/"* ]] || continue
      local rel="${f#"$tmp"/}" wait=""
      wait=$(grep -n -m1 'Needs the person:' "$f" 2>/dev/null || true)
      printf '%s\t%s\n' "$rel" "${wait//$'\t'/ }" >> "$tmp/extra"
    done
  fi
  jq -Rn --arg root "$tmp/" --rawfile extra "$tmp/extra" '
    def rows($s): $s | split("\n") | map(select(length > 0) | split("\t"));
    (rows($extra) | map({key:.[0], value:(if (.[1] // "") == "" then null else
       (.[1] | capture("^(?<l>[0-9]+):(?<t>.*)$") | {line:(.l | tonumber), text:(.t | sub("^[ \t]*([-*] )?"; "") | .[0:300])}) end)}) | from_entries) as $X |
    [inputs | split("\u001f") | select(.[1] != "") | {file:(.[0] | ltrimstr($root)), key:.[1], kind:.[2], val:(.[3] // "")}] |
    group_by(.file) | map({file:.[0].file, f:(map({key, value:(if .kind == "l" then (.val | split("\u001e")) elif .kind == "n" then null else .val end)}) | from_entries)}) as $docs |
    ($docs | map(select(.file | startswith("units/")))) as $U |
    ($docs | map(select(.file | startswith("items/"))) | map(.file as $path | .f as $f |
       {id:($f.id // ($path | capture("^items/(?<i>[a-z][a-z0-9]*-[0-9a-z]+)") | .i)), path:$path, kind:($f.kind // null), state:($f.state // null),
        unit:($f.unit // null), title:($f.title // null), aka:($f.aka // [] | if type == "array" then . else [.] end),
        needs:($f.needs // null)} as $i |
       $i + {wait:(if (($i.needs // "") | tostring | test("person")) and ($i.state != "done" and $i.state != "dropped")
                   then ($X[$path] // {line:1, text:""}) else null end)})) as $items |
    {names:($U | map(.file | ltrimstr("units/") | rtrimstr(".md"))),
     items:$items,
     aka:($items | map(.id as $id | .aka[] | {key:., value:$id}) | from_entries)}' < "$tmp/fm"
  rm -rf -- "$tmp"
}

# Events in the window from the event log (anfs events ls), as a JSON object
_rs_events() {
  local start="$1" end="$2" since
  if ! command -v anfs >/dev/null 2>&1; then
    jq -n '{status:"anfs is not installed", counts:{}, items:[]}'
    return 0
  fi
  TZ=UTC printf -v since '%(%Y-%m-%dT%H:%M:%S)T' "$start"
  anfs events ls --all --since "$since" --json 2>/dev/null </dev/null |
    jq -s --argjson s "$start" --argjson e "$end" '
      map(select((.time // "") | sub("\\.[0-9]+"; "") | (fromdateiso8601? // 0) | . >= $s and . < $e)) |
      map({time:(.time | sub("\\.[0-9]+"; "") | fromdateiso8601 | strflocaltime("%Y-%m-%dT%H:%M")),
           type:(.type | sub("^io\\.anfs\\."; "")), subject, actor,
           version:(.data.version? // null), from:(.data.from? // null)}) |
      {status:"ok", counts:(group_by(.type) | map({key:.[0].type, value:length}) | from_entries), items:(.[0:300])}' ||
    jq -n '{status:"anfs events ls failed", counts:{}, items:[]}'
}

# Every fact of a space's window, as one JSON object on stdout: <store index> <start> <end>
# <from commits json: {label: sha}> (RS_REPOS set by _rs_repos)
_rs_space_facts() {
  local i="$1" start="$2" end="$3" from="${4:-"{}"}" units tmp n=0 r label dir host head claimed sha
  _rs_head_at "${P_SCANON[$i]}" "$end" || REPLY=""
  head="$REPLY"
  units=$(_rs_units "${P_SCANON[$i]}" "$head")
  [[ -n "$units" ]] || units='{"names":[],"items":[],"aka":{}}'
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/rsm-facts.XXXXXX")
  _rs_docs_facts "${P_SCANON[$i]}" "$start" "$end" "$units" > "$tmp/docs.json"
  claimed=$(jq -r '[.items_closed[]? | select(.state == "done") | .id] | join(" ")' "$tmp/docs.json")
  local seen=" "
  for r in "${RS_REPOS[@]}"; do
    label="${r%%$'\t'*}" dir="${r#*$'\t'}"
    if [[ -n "$dir" ]] && _common_of "$dir"; then [[ "$seen" != *" $REPLY "* ]] || continue; seen+="$REPLY "; fi
    n=$(( n + 1 ))
    sha=$(jq -r --arg l "$label" '.[$l] // ""' <<< "$from")
    _rs_repo_facts "$label" "$dir" "$start" "$end" "$units" "$sha" "$claimed" \
      "$([[ "$dir" == "${P_SCANON[$i]}" ]] && echo true || echo false)" > "$tmp/repo-$(printf %03d "$n").json"
  done
  _rs_events "$start" "$end" > "$tmp/events.json"
  host="${RSM_HOST:-$(hostname -s 2>/dev/null || hostname 2>/dev/null || echo "")}"
  _rs_iso "$start"; local s_iso="$REPLY"
  _rs_iso "$end"; local e_iso="$REPLY"
  _rs_tz "$end"; local tz="$REPLY"
  jq -n --arg space "${P_SPACE[$i]}" --arg store "${P_SID[$i]}" --arg prefix "${P_PREFIX[$i]}" --arg docsrepo "$RS_DOCS_LABEL" \
    --arg s "$s_iso" --arg e "$e_iso" --arg tz "$tz" \
    --argjson se "$start" --argjson ee "$end" --arg host "$host" --argjson units "$units" \
    --slurpfile repos <(cat "$tmp"/repo-*.json) --slurpfile docs "$tmp/docs.json" \
    --slurpfile events "$tmp/events.json" '
    ($repos | map(.commits[]) | sort_by(.time)) as $commits |
    (($units.items // []) | map({key:.id, value:{id, path, title, kind, state, unit, aka}}) | from_entries) as $items |
    {
      space:$space, store:$store, prefix:$prefix, docs_repo:$docsrepo, host:$host,
      window:{start:$s, end:$e, tz:$tz, start_epoch:$se, end_epoch:$ee},
      sources:($repos | map({repo, path, branch:(.branch // null), status, head, commits:(.commits | length)})),
      groups:($commits | group_by(.group // "") | map({group:(.[0].group // null), item:($items[.[0].group // ""] // null),
                inferred:(map(.inferred) | all), commits:map("\(.repo) \(.short)")}) | sort_by(.group == null)),
      commits:$commits,
      versions:($repos | map(.versions[])),
      branches:[$repos[] | .repo as $r | .branches[] | {repo:$r} + .],
      docs:($docs[0] | del(.waits)),
      waits:($docs[0].waits // []),
      events:$events[0],
      items:$items,
      evidence:($repos | map(.repo as $r | (.evidence // {}) | to_entries | map({id:.key, repo:$r, commits:.value})) | add // [] |
                group_by(.id) | map({key:.[0].id, value:(map(.repo as $r | .commits | map(. + {repo:$r})) | add)}) | from_entries)
    }' > "$tmp/facts.json"
  cat -- "$tmp/facts.json"
  rm -rf -- "$tmp"
}

# The facts' counts: {commits, versions, documents, waits, events}
# shellcheck disable=SC2016
_RS_JQ_COUNTS='{commits:(.commits // [] | length), versions:(.versions // [] | length),
  documents:(.docs.documents // [] | length), waits:(.waits // [] | length),
  events:(.events.items // [] | length), subspaces:(.subspaces // [] | map(select(.reports | length > 0)) | length)}'

# True when the facts hold nothing that was done (no commit, no docs change, no event, no
# subspace's report)
_rs_nothing() {
  jq -e "$_RS_JQ_COUNTS"' | .commits == 0 and .documents == 0 and .events == 0 and .subspaces == 0' <<< "$1" >/dev/null
}
