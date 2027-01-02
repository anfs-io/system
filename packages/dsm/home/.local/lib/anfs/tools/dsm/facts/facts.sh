#!/usr/bin/env bash
# dsm's facts (beret, 1z8u88k7lm, Decided 29; rsm's facts.sh moved): what happened in a window of
# a store's space, gathered with no AI, from the store and the repos of its space: what a report
# states. Sourced by dsm (dsm fact list|reconcile, dsm activity show: facts/window.sh) after its
# libraries; what a store holds is asked of dsm's own commands (store show, doc list, question
# list, git history ls), the items and units at a commit of wim's (list --at, stats show) until
# they are dsm's (beret stage 6).
#
#   claims    the store at the window's end against its start: items whose state changed, added,
#             done and dropped; decisions; documents; ROADMAP lines ticked; what waits on the
#             owner (an open item with needs: person); the items open
#   evidence  each repo's commits in the window (its default branch): grouped by the items their
#             trailers name (dsm git history ls), else inferred from the message or the files;
#             version bumps (ppm's and stm's git history list); branches not merged; and, for the
#             reconcile, every commit that names an item done in the window, whenever it was made
#   events    the event log's (anfs event ls) in the window
#
# The repos: the store's (its space's tree, source: entries too: dsm store show's), narrowed by
# --repos, and the store itself. A repo is read from the commit the last report of the entry read
# up to (its window_to_commits) to the commit at the window's end; with no such commit, by time.
# The store is always read (its claims' evidence); --repos may name it.
#
# The bash floor.

# --- Time -------------------------------------------------------------------------------------

# Now, as epoch seconds (_DSM_NOW: tests) into REPLY
_fa_now() { REPLY="${_DSM_NOW:-$EPOCHSECONDS}"; }

# Days from 1970-01-01 to <y> <m> <d> (proleptic Gregorian) into REPLY
_fa_days() {
  local y=$1 m=$2 d=$3 era yoe doy doe
  (( m <= 2 )) && y=$(( y - 1 ))
  era=$(( (y >= 0 ? y : y - 399) / 400 ))
  yoe=$(( y - era * 400 ))
  doy=$(( (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1 ))
  doe=$(( yoe * 365 + yoe / 4 - yoe / 100 + doy ))
  REPLY=$(( era * 146097 + doe - 719468 ))
}

# The local zone's offset from UTC at <epoch>, in seconds, into REPLY
_fa_offset() {
  local z
  printf -v z '%(%z)T' "$1"
  _fa_zone_secs "$z"
}

# A zone written Z, +08, +0800 or +08:00 as seconds east of UTC into REPLY
_fa_zone_secs() {
  local z="${1//:/}" sign=1
  if [[ "$z" == Z || "$z" == z ]]; then REPLY=0; return 0; fi
  [[ "$z" == -* ]] && sign=-1
  z="${z#[+-]}"
  [[ ${#z} -eq 2 ]] && z+="00"
  REPLY=$(( sign * (10#${z:0:2} * 3600 + 10#${z:2:2} * 60) ))
}

# The local zone at <epoch> as a report writes it (+08, +05:30, -03) into REPLY
_fa_tz() {
  local z
  printf -v z '%(%z)T' "$1"
  if [[ "${z:3:2}" == 00 ]]; then REPLY="${z:0:3}"; else REPLY="${z:0:3}:${z:3:2}"; fi
}

# <text> as epoch seconds into REPLY; 1 when it is no time this reads:
#   now; 30m, 12h, 2d, 1w (that long ago); YYYY-MM-DD (local midnight); YYYY-MM-DD[T ]HH:MM[:SS];
#   either followed by a zone (Z, +08, +0800, +08:00; a space before it allowed), else local time
_fa_when() {
  local t="$1" now n u y mo d h=0 mi=0 s=0 z="" re utc
  _fa_now; now="$REPLY"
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
  _fa_days "$((10#$y))" "$mo" "$d"
  utc=$(( REPLY * 86400 + h * 3600 + mi * 60 + s ))
  if [[ -n "$z" ]]; then
    _fa_zone_secs "$z"; REPLY=$(( utc - REPLY ))
  else
    # local: the offset at the guess, then at the answer (a change of offset between them)
    _fa_offset "$utc"; local g=$(( utc - REPLY ))
    _fa_offset "$g"; REPLY=$(( utc - REPLY ))
  fi
}

# <epoch> in <strftime format>, local, C locale, into REPLY
_fa_fmt() {
  local LC_ALL=C
  printf -v REPLY "%($2)T" "$1"
}

# The Period line of [<start>, <end>) into REPLY: **Period: 15 Dec 2026, 13:05 → 15 Dec 2026, 18:00 (+08)**
_fa_period_line() {
  local a b
  _fa_fmt "$1" '%d %b %Y, %H:%M'; a="${REPLY#0}"
  _fa_fmt "$2" '%d %b %Y, %H:%M'; b="${REPLY#0}"
  _fa_tz "$2"
  REPLY="**Period: $a → $b ($REPLY)**"
}

# <epoch> as ISO 8601 with the local offset into REPLY
_fa_iso() {
  local z
  _fa_fmt "$1" '%Y-%m-%dT%H:%M:%S%z'
  z="${REPLY: -5}"
  REPLY="${REPLY%?????}${z:0:3}:${z:3:2}"
}

# --- The repos ----------------------------------------------------------------------------------

# The repos a report of the store in use reads, into FA_REPOS (each "<label> TAB <dir>"; a repo
# that did not resolve here "<label> TAB" with no dir): the store's (its tree, source: entries too,
# as dsm store show and list say them) in its space.yml's order, narrowed by <names> (\x1e-joined:
# an id as written, its last segment, or a directory of its clone: a path, /... or ~/..., matched
# by its git common directory, any worktree of it), then the store itself (label: its name in its
# space, else docs). A name that matches no repo is a usage error.
#
# Narrowed to code repos (the store not named), the report's items are those repos' (anfs-5a2ey):
# FA_SCOPED true and FA_SCOPE_LABELS (a JSON list) the labels an item's repo_names may name them by
# (each repo's label and its clone's directory name); _fa_space_facts keeps only the items whose
# commits touch them or that name them. Not narrowed, or the store named: every item, FA_SCOPED false.
_fa_repos() {
  local want="${1:-}" id label dir w ok c store_named=false
  local -a ids=() wants=() labels=()
  local -A path=() hit=() wcommon=()
  FA_REPOS=() FA_SCOPED=false FA_SCOPE_LABELS='[]'
  _fa_stores
  # the ids in the order written (dsm store list's ids), each one's clone (store show's repos)
  while IFS=$'\t' read -r id dir; do [[ -z "$id" ]] || path[$id]="$dir"; done < <(jq -r '.repos // [] | .[] | [.id, .path] | @tsv' <<< "$FA_JSON")
  # both documents on stdin, never a JSON value as an argument (ARG_MAX; a store show grows)
  while IFS= read -r id; do [[ -z "$id" ]] || ids+=("$id"); done < <(
    printf '%s\n%s\n' "$FA_STORES" "$FA_JSON" | jq -rs --arg s "$_FA_NAME" '.[1] as $me | (.[0] | map(select(.store == $s)) | first | .ids // null) //
      (($me.repos // [] | map(.id)) + ($me.unresolved // [] | map(.id))) | .[]')
  [[ -z "$want" ]] || IFS=$'\x1e' read -ra wants <<< "$want"
  # a directory named: its clone's git common directory (a worktree of it is the clone)
  for w in "${wants[@]}"; do
    case "$w" in
      /* | "~" | "~"/*)
        c="${w/#\~/$HOME}"
        wcommon[$w]=$(_fa_common "$c" 2>/dev/null) || cli_usage_err "repos: $w is no git repository" ;;
    esac
  done
  for id in "${ids[@]}"; do
    label="${id##*/}" dir="${path[$id]:-}"
    [[ -z "$dir" || ! -d "$dir" ]] || dir=$(cd -P -- "$dir" && pwd -P)
    if [[ ${#wants[@]} -gt 0 ]]; then
      ok=false c=""
      for w in "${wants[@]}"; do
        if [[ -n "${wcommon[$w]:-}" ]]; then
          [[ -n "$c" || -z "$dir" ]] || c=$(_fa_common "$dir" 2>/dev/null) || c=-
          [[ "$c" != "${wcommon[$w]}" ]] || { ok=true; hit[$w]=1; }
        elif [[ "$w" == "$id" || "$w" == "$label" ]]; then ok=true; hit[$w]=1; fi
      done
      $ok || continue
    fi
    FA_REPOS+=("$label"$'\t'"$dir")
    labels+=("$label")
    [[ -z "$dir" ]] || labels+=("${dir##*/}")
  done
  label="${FA_SID##*/}"
  [[ -n "$label" && "$label" != "$FA_SID" ]] || label=docs
  c=$(_fa_common "$FA_DIR" 2>/dev/null) || c=""
  for w in "${wants[@]}"; do
    if [[ "$w" == "$label" || "$w" == "$FA_SID" || ( -n "${wcommon[$w]:-}" && "${wcommon[$w]}" == "$c" ) ]]; then
      store_named=true; continue
    fi
    [[ -n "${hit[$w]:-}" ]] || cli_usage_err "repos: $w is none of the store's repos (dsm store show lists them)"
  done
  if [[ ${#wants[@]} -gt 0 ]] && ! $store_named; then
    FA_SCOPED=true
    FA_SCOPE_LABELS=$(printf '%s\n' "${labels[@]}" | jq -Rsc 'split("\n") | map(select(length > 0)) | unique')
  fi
  FA_DOCS_LABEL="$label"
  FA_REPOS+=("$label"$'\t'"$FA_DIR")
}

# The canonical git common directory of the repo at <dir> on stdout; 1 when it is none
_fa_common() {
  local c
  c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [[ -n "$c" ]] || return 1
  (cd -P -- "$c" 2>/dev/null && pwd -P) || printf '%s\n' "$c"
}

# The commit of <dir>'s default branch (lib/anfs/repo.sh's: origin/HEAD, else main, else master)
# at <epoch> (the newest made before it) into REPLY, and the branch into FA_REF; 1 when none
_fa_head_at() {
  local dir="$1" at="$2"
  REPLY="" FA_REF=main
  git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || return 1
  if anfs_repo_default_branch "$dir"; then FA_REF="$REPLY"; fi
  git -C "$dir" show-ref -q --verify "refs/heads/$FA_REF" 2>/dev/null || FA_REF=HEAD
  REPLY=$(git -C "$dir" rev-list -1 --before="@$(( at - 1 ))" "$FA_REF" 2>/dev/null) || REPLY=""
  [[ -n "$REPLY" ]]
}

# --- Facts ------------------------------------------------------------------------------------

# One repo's facts but its commits' groups, into <out>.json, and its commits as git logs them
# (the window's: \x1e records, fields \x1f, files after them) into <out>.log: <label> <dir> <start>
# <end> <from commit, or ""> <out>. The .json: {repo, path, branch, status, head, versions,
# branches, lo, hi} (lo, hi: the window of its commits by time; the whole range when it is read from
# the commit the last report read up to)
_fa_repo_facts() {
  local label="$1" dir="$2" start="$3" end="$4" from="$5" out="$6"
  local ref head range versions branches b t ahead subj lo hi top
  : > "$out.log"
  top=""
  [[ -z "$dir" || ! -d "$dir" ]] || top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || top=""
  if [[ -z "$top" ]] || [[ "$(cd -P -- "$top" && pwd -P)" != "$(cd -P -- "$dir" && pwd -P)" ]]; then
    jq -n --arg r "$label" --arg p "$dir" '{repo:$r, path:$p, status:"missing", versions:[], branches:[], head:null, lo:0, hi:0}' > "$out.json"
    return 0
  fi
  _fa_head_at "$dir" "$end" || REPLY=""
  head="$REPLY" ref="$FA_REF"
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
  versions="[]"
  if [[ ${#range[@]} -gt 0 ]]; then
    git -C "$dir" log --no-merges "${range[@]}" --no-color \
      --format='%x1e%H%x1f%h%x1f%ct%x1f%an%x1f%s%x1f%b%x1f' --name-only > "$out.log" 2>/dev/null || : > "$out.log"
    # the version bumps: ppm's and stm's history of the packages and stacks, each record's version
    # at the commit and its parent's (their git history list; anfs-y7xwg, anfs-3l4nz)
    _fa_history ppm "$dir" "${range[0]}" > "$out.ppm-history"
    _fa_history stm "$dir" "${range[0]}" > "$out.stm-history"
    versions=$(jq -n --arg repo "$label" --argjson s "$lo" --argjson e "$hi" \
      --slurpfile p "$out.ppm-history" --slurpfile k "$out.stm-history" "$_FA_JQ_VERSIONS")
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
  jq -n --arg r "$label" --arg p "$dir" --arg b "$ref" --arg h "${head:0:12}" --argjson v "$versions" \
    --argjson br "$branches" --argjson lo "$lo" --argjson hi "$hi" \
    '{repo:$r, path:$p, branch:$b, status:"ok", head:(if $h == "" then null else $h end), versions:$v, branches:$br, lo:$lo, hi:$hi}' > "$out.json"
}

# Commits from git log's records (\x1e, fields \x1f), in [$s, $e), grouped by item or unit: the
# items its trailers name ($named: {sha: [id]}, dsm git history ls' items); else (inferred) an item's id in
# the message, an old name of an item (aka: machines/09) or a unit/NN in the message, an item's
# file, a unit's file (dsm's paths: $units.items, $units.paths), a unit's name before "decision",
# "plan" or "unit". trailer: the first item its trailers name
# shellcheck disable=SC2016
_FA_JQ_COMMITS='
def clean: gsub("\r"; "") | split("\n") | map(select(test("^([A-Za-z]+-)+[A-Za-z]+: "; "i") | not)) | join("\n") | sub("^\\s+"; "") | sub("\\s+$"; "");
($units.names | sort_by(-length) | join("|")) as $alt |
($units.aka // {}) as $aka |
(($units.items // []) | map({key:.id, value:true}) | from_entries) as $isid |
(($units.items // []) | map({key:.path, value:.id}) | from_entries) as $itemof |
(($units.units // []) | map({key:.path, value:.unit}) | from_entries) as $unitof |
($named[0] // {}) as $N |
def toid: if . == null then null else ($aka[.] // .) end;
split("\u001e")[1:] | map(split("\u001f")) |
map({repo:$repo, sha:.[0], short:.[1], time:(.[2]|tonumber), author:.[3], subject:.[4],
     trailer:(($N[.[0]] // []) | first),
     body:(.[5] | clean | .[0:1500]),
     files:((.[6] // "") | split("\n") | map(select(length > 0)) | .[0:40])}) |
map(select(.time >= $s and .time < $e)) |
map(. as $c | ($c.subject + "\n" + $c.body) as $msg |
  ([$msg | scan("(?<![A-Za-z0-9_/.-])(" + $idp + ")(?![A-Za-z0-9_-])")] | map(.[0]) | map(select($isid[.])) | first) as $byid |
  ( if $alt == "" then null
    else ([$msg | scan("(?<![A-Za-z0-9_/.-])(" + $alt + ")/([0-9]{2}[a-z0-9]?)(?![0-9])")] | first | if . then "\(.[0])/\(.[1])" | toid else null end) end ) as $byref |
  ( if $isdocs then [$c.files[] | $itemof[.] // empty] | first else null end ) as $byitem |
  ( if $isdocs then [$c.files[] | $unitof[.] // empty] | first else null end ) as $byunit |
  ( if $alt == "" then null
    else ([$msg | scan("(?<![A-Za-z0-9_/.-])(" + $alt + ") (decision|plan|unit)s? ")] | first | if . then .[0] else null end) end ) as $byword |
  ($c.trailer // $byid // $byref // $byitem // $byunit // $byword) as $g |
  $c + {time:($c.time|strflocaltime("%Y-%m-%dT%H:%M")), group:$g, inferred:($c.trailer == null and $g != null)})
'

# <tool>'s git history list of <dir> at <rev>, as JSON ([] when it cannot say): ppm's packages,
# stm's stacks, each record's version at the commit (versions) and before it (was)
_fa_history() {
  local out
  out=$("$1" git history list --repo "$2" --rev "$3" --json </dev/null 2>/dev/null) && [[ "$out" == \[* ]] || out="[]"
  printf '%s' "$out"
}

# The version bumps of $p[0] (ppm's history) and $k[0] (stm's) in [$s, $e), oldest first: {repo, sha,
# file, package (a stack's stacks/<name>), from (null: none before), to}
# shellcheck disable=SC2016
_FA_JQ_VERSIONS='
def bumps($dir; $man; $pre): reverse | .[] | select(.time >= $s and .time < $e) | . as $c |
  range(0; .records | length) as $i | select(.versions[$i] != "-" and .versions[$i] != .was[$i]) |
  {time: $c.time, repo: $repo, sha: $c.sha[0:7], file: "\($dir)/\($c.records[$i])/\($man)", package: ($pre + $c.records[$i]),
   from: (if $c.was[$i] == "-" then null else $c.was[$i] end), to: $c.versions[$i]};
[($p[0] | bumps("packages"; "package.yml"; "")), ($k[0] | bumps("stacks"; "stack.yml"; "stacks/"))] | sort_by(.time) | map(del(.time))
'

# A git diff -U0 of the docs → records, tab-separated (tabs in text made spaces):
#   F file status(A|M|D) · E file sign text (an entry: a bullet, a numbered item or a heading, with
#   the lines that go on under it in the same hunk, at most 600 characters)
# shellcheck disable=SC2016
_FA_AWK_DIFF='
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
  if (line ~ /^[ \t]*([-*] |[0-9]+\. |#+ )/ && !(etext != "" && sign == esign && indent(line) > eind)) {
    flush(); etext = line; esign = sign; eind = indent(line); sub(/^[ \t]+/, "", etext); next
  }
  if (etext != "" && sign == esign && line !~ /^[ \t]*$/) { l = line; sub(/^[ \t]+/, "", l); etext = etext " " l; next }
  flush(); next
}
{ flush() }
END { flush() }
'

# Where the store in use keeps reports, relative (the kind's files: _fa_records_dir), into REPLY
_fa_report_home() { _fa_records_dir; }

# The store's claims as a JSON object on stdout: <start> <end> <base> <head> (the store's commits at
# the window's start and end, "" none) <units file> <units then file> (_fa_units' at head and
# base) <stats file> (wim stats show's for the window: _fa_stats). The items added and closed are
# wim stats show's (padlock, anfs-60e8g Q14: wim counts, the facts read it), the other changes the two
# holdings' (wim list --at); the documents and what was written in them the diff of the store's
# Markdown between them (git's), the reports left out
_fa_docs_facts() {
  local start="$1" end="$2" base="$3" head="$4" units="$5" was="$6" stats="$7" dir="$FA_DIR" tmp from home
  if ! git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    jq -n --arg p "$dir" '{path:$p, status:"not a git repository"}'
    return 0
  fi
  from="$base"
  [[ -n "$from" ]] || from=$(git -C "$dir" hash-object -t tree /dev/null)
  # the reports left out: their files (a store's records share records/, FORMAT.md 1: a report
  # is one by its kind, never its directory)
  local -a ex=() reps=()
  _fa_records "$dir"
  while IFS= read -r home; do [[ -z "$home" ]] || { ex+=(":(exclude)$home"); reps+=("$home"); }; done \
    < <(jq -r '.[] | .file // empty' <<< "${FA_RECORDS[$dir]}" 2>/dev/null)
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/dsm-docs.XXXXXX")
  : > "$tmp/diff"
  if [[ -n "$head" && "$from" != "$head" ]]; then
    git -C "$dir" diff -U0 --no-color --no-ext-diff --no-renames "$from" "$head" -- \
      '*.md' "${ex[@]}" 2>/dev/null | awk "$_FA_AWK_DIFF" > "$tmp/diff" || true
  fi
  local uncommitted=0
  _fa_now
  if (( end >= REPLY - 60 )); then
    uncommitted=$(git -C "$dir" status --porcelain 2>/dev/null |
      awk -v R="${reps[*]:-}" 'BEGIN { n = split(R, a, " "); for (i = 1; i <= n; i++) x[a[i]] = 1 } { p = substr($0, 4); if (!(p in x)) c++ } END { print c + 0 }' || true)
  fi
  _fa_docs "$dir" > "$tmp/docs.json"
  jq -n --arg p "$dir" --arg base "${from:0:7}" --arg head "${head:0:7}" --argjson unc "${uncommitted:-0}" \
    --slurpfile units "$units" --slurpfile was "$was" --slurpfile docs "$tmp/docs.json" --rawfile diff "$tmp/diff" \
    --slurpfile stats "$stats" "$_FA_JQ_DOCS"
  rm -rf -- "$tmp"
}

# shellcheck disable=SC2016
_FA_JQ_DOCS='
def rows($s): $s | split("\n") | map(select(length > 0) | split("\t"));
def norm: gsub("\\s+"; " ") | sub("^ "; "") | sub(" $"; "");
($units[0].items // []) as $now |
($stats[0] // {}) as $S |
($was[0].items // []) as $then |
($now | map({key:.id, value:.}) | from_entries) as $I |
($then | map({key:.id, value:.state}) | from_entries) as $W |
# a path is an item, a unit (wim list, list --kind unit: then or now), else the document dsm says it is
((($now + $then) | map({key:.path, value:"item"})) + ((($units[0].units // []) + ($was[0].units // [])) | map({key:.path, value:"unit"})) |
  from_entries) as $rec |
(($docs[0] // []) | map({key:.path, value:(if (.kind | IN("note", "review", "adr", "log")) then .kind
   elif .attached_to != null then "attachment" else "doc" end)}) | from_entries) as $D |
def kindof: $rec[.] // $D[.] // "doc";
rows($diff) as $R |
($R | map(select(.[0] == "E") | {file:.[1], sign:.[2], text:.[3]})) as $E |
($E | map(select(.sign == "-") | .text | norm)) as $minus |
($E | map(select(.sign == "+" and ((.text | norm) as $t | $minus | index([$t]) | not)))) as $plus |
($now | map(select(.state != null and ($W[.id] // null) != .state)) |
   map({path, from:($W[.id] // null), to:.state, id, title, kind, unit, aka})) as $changed |
{
  path: $p, status: (if $S.now == null then "wim stats show failed" else "ok" end), base: $base, head: $head, uncommitted_files: $unc,
  items_changed: ($changed | map(select(.from != null))),
  items_added: (($S.created // []) | map({id, title, kind, state, unit:.unit_id})),
  items_closed: ((($S.done // []) + ($S.dropped // [])) | map({id, title, kind, unit:.unit_id, aka:([.name] | map(select(. != null))), state})),
  roadmap_ticked: ($plus | map(select((.file | test("^ROADMAP")) and (.text | test("\\[x\\]|~~")))) | map({file, text})),
  decisions: ($plus | map(select(
                 (.text | test("^### D[0-9]+\\. "))
              or (.text[0:160] | test("(Decided|Decision [0-9]+|Agreed)[^.]{0,40}\\(the person"))
              or ((.text | test("^#+ .*(Decided|Decision|Agreed)")) and (.text | test("^#+ Decisions?$") | not)))) | map({file, text})),
  documents: ($R | map(select(.[0] == "F")) | map({path:.[1], change:({"A":"added","M":"changed","D":"deleted"}[.[2]]), kind:(.[1] | kindof)})),
  open_items: ($now | map(select(.kind == "plan" and (.state == "draft" or .state == "ready"))) |
               map({id, title, kind, unit, state})),
  open_counts: ($now | map(select(.state == "draft" or .state == "ready")) | group_by(.kind) | map({key:.[0].kind, value:length}) | from_entries),
  waits: ($now | map(select(.wait != null)) | map({file:.path, line:.wait.line, entry:.title, text:.wait.text, id}))
}
'

# wim stats show's object for the window <start> <end> (epoch seconds, end exclusive) of the store
# in use, on stdout ({} when it failed)
_fa_stats() {
  local si ui
  _fa_iso "$1"; si="$REPLY"
  _fa_iso "$(( $2 - 1 ))"; ui="$REPLY"
  wim stats show --since "$si" --until "$ui" --source "$FA_DIR" --json </dev/null 2>/dev/null || echo '{}'
}

# The units and items the store in use held at <commit> ("": none), as wim reads them (wim list
# --at, list --kind unit --at), on stdout: {names, units: [{unit, path}], items: [{id, path, kind, state,
# unit, title, aka, repo_names, tags, wait}], aka: {old name: id}}, each path the store's (relative). wait: an open
# item that needs the person, its Needs the person line ({line, text}: needs_at, needs_line)
_fa_units() {
  local at="$1" tmp
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/dsm-units.XXXXXX")
  echo '[]' > "$tmp/items"; echo '[]' > "$tmp/units"
  if [[ -n "$at" ]]; then
    # the two reads at once (dsm's own processes; neither writes)
    { wim list --at "$at" --json "$FA_DIR" </dev/null 2>/dev/null > "$tmp/items.n" && [[ -s "$tmp/items.n" ]] && mv -- "$tmp/items.n" "$tmp/items"; } &
    local p=$!
    { wim list --kind unit --at "$at" --json "$FA_DIR" </dev/null 2>/dev/null > "$tmp/units.n" && [[ -s "$tmp/units.n" ]] && mv -- "$tmp/units.n" "$tmp/units"; } || true
    wait "$p" || true
  fi
  jq -cn --slurpfile i "$tmp/items" --slurpfile u "$tmp/units" --arg root "$FA_DIR/" '
    ($u[0] | map({unit: .id, path:(.path | ltrimstr($root))})) as $U |
    ($i[0] | map({id, path:(.path | ltrimstr($root)), kind, state, unit:.unit_id, title, aka:(.aka // []), needs,
       repo_names:(.repo_names // []), tags:(.tags // [])} as $x |
       $x + {wait:(if (($x.needs // "") | tostring | test("person")) and ($x.state != "done" and $x.state != "dropped")
                   then {line:(.needs_at // 1), text:((.needs_line // "") | sub("^[ \t]*([-*] )?"; "") | .[0:300])} else null end)})) as $items |
    {names:($U | map(.unit)), units:$U, items:$items,
     aka:($items | map(.id as $id | .aka[] | {key:., value:$id}) | from_entries)}'
  rm -rf -- "$tmp"
}

# Which items each commit of the store's repos names (dsm git history ls: its trailers as dsm reads them),
# for the commits git logged in <dir>/repo-*.log, into <dir>/named.json ({sha: [id]}); and every
# commit to <end> naming one of <claimed> (comma-separated), whenever it was made, into
# <dir>/evidence.json ({<dsm's repository label>: {id: [{sha, time, files}]}}, the store's under
# "/store", which no directory's name is)
_fa_named() {
  local dir="$1" end="$2" claimed="$3" lo="" hi="" t f
  # the times of the commits each repo keeps (its own window: <out>.json's lo and hi)
  while IFS= read -r t; do
    [[ "$t" =~ ^[0-9]+$ ]] || continue
    [[ -n "$lo" ]] && (( t >= lo )) || lo="$t"
    [[ -n "$hi" ]] && (( t <= hi )) || hi="$t"
  done < <(for f in "$dir"/repo-*.json; do
             [[ -s "${f%.json}.log" ]] || continue
             awk -v RS='\036' -F'\037' -v lo="$(jq .lo "$f")" -v hi="$(jq .hi "$f")" 'NF > 2 && $3 >= lo && $3 < hi { print $3 }' "${f%.json}.log"
           done)
  echo '{}' > "$dir/named.json"
  local p=""
  if [[ -n "$lo" ]]; then
    # at once with the evidence's read below
    { dsm git history ls --since "@$lo" --until "@$(( hi + 1 ))" --json --source "$FA_DIR" </dev/null 2>/dev/null |
        jq -c 'map({key:.sha, value:.items}) | from_entries' > "$dir/named.json.n" 2>/dev/null &&
        [[ -s "$dir/named.json.n" ]] && mv -- "$dir/named.json.n" "$dir/named.json"; } &
    p=$!
  fi
  echo '{}' > "$dir/evidence.json"
  if [[ -z "$claimed" ]]; then [[ -z "$p" ]] || wait "$p" || true; return 0; fi
  local out
  out=$(dsm git history ls "$claimed" --until "@$end" --json --source "$FA_DIR" </dev/null 2>/dev/null) || {
    # one no longer there fails the call: each alone, the others kept
    local id
    out="[]"
    for id in ${claimed//,/ }; do
      out=$(jq -c --argjson a "$out" '$a + .' <(dsm git history ls "$id" --until "@$end" --json --source "$FA_DIR" </dev/null 2>/dev/null || echo '[]') 2>/dev/null) || true
    done
  }
  jq -c --arg claimed "$claimed" '
    ($claimed | split(",") | map({key:., value:true}) | from_entries) as $want |
    map(. as $c | (if .store then "/store" else .repository end) as $k | .items[] | select($want[.]) |
      {k:$k, id:., c:{sha:$c.commit, time:($c.time | strflocaltime("%Y-%m-%dT%H:%M")), files:($c.files // [] | .[0:40])}}) |
    group_by(.k) | map({key:.[0].k, value:(group_by(.id) | map({key:.[0].id, value:map(.c)}) | from_entries)}) | from_entries' \
    <<< "${out:-[]}" > "$dir/evidence.json" 2>/dev/null || echo '{}' > "$dir/evidence.json"
  [[ -z "$p" ]] || wait "$p" || true
}

# Events in the window from the event log (anfs event ls), as a JSON object
_fa_events() {
  local start="$1" end="$2" since
  if ! command -v anfs >/dev/null 2>&1; then
    jq -n '{status:"anfs is not installed", counts:{}, items:[]}'
    return 0
  fi
  TZ=UTC printf -v since '%(%Y-%m-%dT%H:%M:%S)T' "$start"
  anfs event ls --all --since "$since" --json 2>/dev/null </dev/null |
    jq -s --argjson s "$start" --argjson e "$end" '
      map(select((.time // "") | sub("\\.[0-9]+"; "") | (fromdateiso8601? // 0) | . >= $s and . < $e)) |
      map({time:(.time | sub("\\.[0-9]+"; "") | fromdateiso8601 | strflocaltime("%Y-%m-%dT%H:%M")),
           type:(.type | sub("^io\\.anfs\\."; "")), subject, actor,
           version:(.data.version? // null), from:(.data.from? // null)}) |
      {status:"ok", counts:(group_by(.type) | map({key:.[0].type, value:length}) | from_entries), items:(.[0:300])}' ||
    jq -n '{status:"anfs event ls failed", counts:{}, items:[]}'
}

# Every fact of a space's window, as one JSON object on stdout: <start> <end> <from commits json:
# {label: sha}> (the store in use; FA_REPOS set by _fa_repos)
_fa_space_facts() {
  local start="$1" end="$2" from="${3:-"{}"}" tmp n=0 r label dir host head base claimed sha c f key
  local seen=" "
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/dsm-facts.XXXXXX")
  _fa_head_at "$FA_DIR" "$end" || REPLY=""
  head="$REPLY"
  _fa_head_at "$FA_DIR" "$start" || REPLY=""
  base="$REPLY"
  # dsm's reads at once, each its own process, none writing: the holdings at the window's end and
  # start, the documents (once a process), the questions, where reports go
  local -a pids=()
  _fa_units "$head" > "$tmp/units.json" & pids+=($!)
  if [[ "$base" != "$head" ]]; then _fa_units "$base" > "$tmp/was.json" & pids+=($!); fi
  if [[ -z "${FA_DOCS[$FA_DIR]:-}" ]]; then
    { dsm doc list --all --front-matter --json "$FA_DIR" </dev/null 2>/dev/null > "$tmp/docs-all.json" || echo '[]' > "$tmp/docs-all.json"; } & pids+=($!)
  fi
  { (cd "$FA_DIR" && dsm question list --json </dev/null 2>/dev/null) > "$tmp/questions.json" || echo '[]' > "$tmp/questions.json"; } & pids+=($!)
  _fa_stats "$start" "$end" > "$tmp/stats.json" & pids+=($!)
  _fa_report_home
  wait "${pids[@]}" || true
  [[ "$base" != "$head" ]] || cp -- "$tmp/units.json" "$tmp/was.json"
  if [[ -z "${FA_DOCS[$FA_DIR]:-}" ]]; then FA_DOCS[$FA_DIR]=$(< "$tmp/docs-all.json"); [[ -n "${FA_DOCS[$FA_DIR]}" ]] || FA_DOCS[$FA_DIR]='[]'; fi
  [[ -s "$tmp/stats.json" ]] || echo '{}' > "$tmp/stats.json"
  _fa_docs_facts "$start" "$end" "$base" "$head" "$tmp/units.json" "$tmp/was.json" "$tmp/stats.json" > "$tmp/docs.json"
  # the items whose evidence is read: those done (the claims); narrowed to code repos (FA_SCOPED),
  # every item closed or added too, so each is the report's or not by its commits there
  claimed=$(jq -r --argjson sc "${FA_SCOPED:-false}" '[(.items_closed[]? | select($sc or .state == "done") | .id),
    (if $sc then .items_added[]?.id else empty end)] | unique | join(",")' "$tmp/docs.json")
  # the store's records: its items' and units' files (then and now) and their questions, whose
  # commits are no item's evidence
  { jq -r '(.items + .units)[] | .path' "$tmp/units.json" "$tmp/was.json"
    jq -r '.[]? | .file // empty' "$tmp/questions.json" 2>/dev/null || true
  } | jq -Rsc 'split("\n") | map(select(length > 0)) | unique' > "$tmp/records.json"
  for r in "${FA_REPOS[@]}"; do
    label="${r%%$'\t'*}" dir="${r#*$'\t'}"
    if [[ -n "$dir" ]] && c=$(_fa_common "$dir"); then [[ "$seen" != *" $c "* ]] || continue; seen+="$c "; fi
    n=$(( n + 1 ))
    sha=$(jq -r --arg l "$label" '.[$l] // ""' <<< "$from")
    _fa_repo_facts "$label" "$dir" "$start" "$end" "$sha" "$tmp/repo-$(printf %03d "$n")"
  done
  _fa_named "$tmp" "$end" "$claimed"
  # each repo's commits, grouped; its evidence, under dsm's label of it (the store: its own)
  for f in "$tmp"/repo-*.json; do
    [[ -e "$f" ]] || continue
    label=$(jq -r .repo "$f") dir=$(jq -r .path "$f")
    if [[ "$dir" == "$FA_DIR" ]]; then key=/store; else key="${dir##*/}"; fi
    jq -Rs --arg repo "$label" --argjson s "$(jq .lo "$f")" --argjson e "$(jq .hi "$f")" --slurpfile units "$tmp/units.json" \
      --slurpfile named "$tmp/named.json" --arg idp "$FA_ID_PAT" --argjson isdocs "$([[ "$dir" == "$FA_DIR" ]] && echo true || echo false)" \
      '($units[0]) as $units | '"$_FA_JQ_COMMITS" "${f%.json}.log" > "$f.commits" || echo '[]' > "$f.commits"
    # a commit of the store that changes only its records is marked (record: no item's evidence)
    jq -c --slurpfile c "$f.commits" --slurpfile ev "$tmp/evidence.json" --slurpfile rec "$tmp/records.json" --arg k "$key" '
      ($rec[0] | map({key:., value:true}) | from_entries) as $R |
      . + {commits:$c[0], evidence:(if .status == "ok" and .head != null then ($ev[0][$k] // {}) else {} end |
             map_values(map(. + {record:($k == "/store" and ((.files | length) == 0 or (.files | all($R[.] // false))))})))} |
      del(.lo, .hi)' "$f" > "$f.full"
  done
  _fa_events "$start" "$end" > "$tmp/events.json"
  host="${_DSM_HOST:-$(hostname -s 2>/dev/null || hostname 2>/dev/null || echo "")}"
  _fa_iso "$start"; local s_iso="$REPLY"
  _fa_iso "$end"; local e_iso="$REPLY"
  _fa_tz "$end"; local tz="$REPLY"
  jq -n --arg space "$_FA_SPACE" --arg store "$FA_SID" --arg prefix "$FA_PREFIX" --arg docsrepo "$FA_DOCS_LABEL" \
    --arg s "$s_iso" --arg e "$e_iso" --arg tz "$tz" \
    --argjson se "$start" --argjson ee "$end" --arg host "$host" --slurpfile units "$tmp/units.json" \
    --slurpfile repos <(cat "$tmp"/repo-*.json.full) --slurpfile docs "$tmp/docs.json" \
    --slurpfile events "$tmp/events.json" --argjson sc "${FA_SCOPED:-false}" --argjson labels "${FA_SCOPE_LABELS:-[]}" '
    ($units[0]) as $units |
    (($repos | map(.repo as $r | (.evidence // {}) | to_entries | map({id:.key, repo:$r, commits:.value})) | add // [] |
      group_by(.id) | map({key:.[0].id, value:(map(.repo as $r | .commits | map(. + {repo:$r})) | add)}) | from_entries)) as $evidence |
    # the report'"'"'s items (anfs-5a2ey): narrowed to code repos, those whose commits touch them (their
    # evidence, or a commit of the window naming them) or whose repo_names name one; else every one
    (if $sc then
       ([($evidence | to_entries[] | select(any(.value[]; .repo != $docsrepo)) | .key),
         ($repos[] | select(.repo != $docsrepo) | .commits[] | .group // empty),
         (($units.items // [])[] | select(any((.repo_names // [])[]; . as $n | $labels | index([$n]))) | .id)]
        | map({key:., value:true}) | from_entries)
     else null end) as $S |
    def ours: $S == null or ($S[.] // false);
    (($units.items // []) | map(select(.id | ours)) | map({key:.id, value:{id, path, title, kind, state, unit, aka, repo_names, tags}}) | from_entries) as $items |
    ($items | to_entries | map({key:.value.path, value:true}) | from_entries) as $paths |
    # the store'"'"'s commits, narrowed: only those of the report'"'"'s items, their files its items'"'"' only, no
    # message (a record'"'"'s message may name another item); its branches none
    def recs: map(.files |= map(select($paths[.] // false)));
    ($repos | map(if $sc and .repo == $docsrepo then
       .commits |= (map(select((.group // "") | ours) | .subject = "" | .body = "") | recs) | .branches = [] else . end)) as $repos |
    ($repos | map(.commits[]) | sort_by(.time)) as $commits |
    ($evidence | if $sc then map_values(map(if .repo == $docsrepo then [.] | recs | .[0] else . end)) else . end) as $evidence |
    ($docs[0] | if $sc then
       .items_changed |= map(select(.id | ours)) | .items_added |= map(select(.id | ours)) |
       .items_closed |= map(select(.id | ours)) | .open_items |= map(select(.id | ours)) |
       .waits |= map(select(.id | ours)) | .documents |= map(select($paths[.path] // false)) |
       .decisions |= map(select($paths[.file] // false)) | .roadmap_ticked = [] |
       # every open item of the scope, of any kind (open_items holds the plans alone)
       .open_counts = (($units.items // []) | map(select((.id | ours) and (.state == "draft" or .state == "ready"))) |
         group_by(.kind) | map({key:(.[0].kind // "item"), value:length}) | from_entries)
     else . end) as $docs |
    {
      space:$space, store:$store, prefix:$prefix, docs_repo:$docsrepo, host:$host,
      window:{start:$s, end:$e, tz:$tz, start_epoch:$se, end_epoch:$ee},
      sources:($repos | map({repo, path, branch:(.branch // null), status, head, commits:(.commits | length)})),
      groups:($commits | group_by(.group // "") | map({group:(.[0].group // null), item:($items[.[0].group // ""] // null),
                inferred:(map(.inferred) | all), commits:map("\(.repo) \(.short)")}) | sort_by(.group == null)),
      commits:$commits,
      versions:($repos | map(.versions[])),
      branches:[$repos[] | .repo as $r | .branches[] | {repo:$r} + .],
      docs:($docs | del(.waits)),
      waits:($docs.waits // []),
      events:$events[0],
      items:$items,
      evidence:($evidence | with_entries(select(.key | ours)))
    } + (if $sc then {scope:{repos:$labels, items:($S | keys)}} else {} end)' > "$tmp/facts.json" ||
    { rm -rf -- "$tmp"; anfs_warn "the facts could not be put together: jq failed"; return 1; }
  cat -- "$tmp/facts.json"
  rm -rf -- "$tmp"
}

# The facts' counts: {commits, versions, documents, waits, events}
# shellcheck disable=SC2016
_FA_JQ_COUNTS='{commits:(.commits // [] | length), versions:(.versions // [] | length),
  documents:(.docs.documents // [] | length), waits:(.waits // [] | length),
  events:(.events.items // [] | length), subspaces:(.subspaces // [] | map(select(.reports | length > 0)) | length)}'

# True when the facts hold nothing that was done (no commit, no docs change, no event, no
# subspace's report)
_fa_nothing() {
  jq -e "$_FA_JQ_COUNTS"' | .commits == 0 and .documents == 0 and .events == 0 and .subspaces == 0' <<< "$1" >/dev/null
}

