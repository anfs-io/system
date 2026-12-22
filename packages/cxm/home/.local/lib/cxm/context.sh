#!/usr/bin/env bash
# cxm's library: a space's context, gathered with no AI, written as a record in its docs store
# and rendered as CONTEXT.md beside its space.yml. Sourced by cxm after lib/anfs's libraries.
#
#   the space    dsm's commands (dsm store spaces, dsm store list): its directory, its docs store,
#                its repos; its space.yml (followed to the source it is linked from) and the
#                definition there (context:)
#   the facts    rsm's command (rsm activity --json: the window's commits, items, decisions,
#                events); dsm list (the items open); rsm history (the latest report of each
#                entry); the repos' files at HEAD (languages, manifests, the detectors' topics)
#   the record   context/<YYYY-MM-DD>THHMM-<space>.md in the store (a dsm document, type
#                context): the facts and their digest in the front matter, the rendering below;
#                written only when the digest changed
#   CONTEXT.md   the latest record's rendering, cut to max_lines, written only when it differs
#
# cxm calls dsm's and rsm's commands, never their internals; rsm never calls cxm. The bash floor.

# --- Time -------------------------------------------------------------------------------------

# Now, as epoch seconds (CXM_NOW: tests) into REPLY
_cx_now() { REPLY="${CXM_NOW:-$EPOCHSECONDS}"; }

# <epoch> as ISO 8601 with the local zone (2026-12-23T09:00:00+08:00) into REPLY
_cx_iso() {
  local LC_ALL=C z
  printf -v REPLY '%(%Y-%m-%dT%H:%M:%S)T' "$1"
  printf -v z '%(%z)T' "$1"
  REPLY+="${z:0:3}:${z:3:2}"
}

# A duration (30m, 12h, 14d, 2w) as seconds into REPLY; 1 when it is none
_cx_secs() {
  [[ "$1" =~ ^([0-9]+)([mhdw])$ ]] || return 1
  local u
  case "${BASH_REMATCH[2]}" in m) u=60 ;; h) u=3600 ;; d) u=86400 ;; w) u=604800 ;; esac
  REPLY=$(( 10#${BASH_REMATCH[1]} * u ))
}

# The latest time <schedule> fell due at or before <now> into REPLY (epoch); 1 for none (none, or
# a schedule this does not read):
#   every <n>m|h|d       REPLY: <last> + n (0 when it never ran)
#   daily HH:MM          every day at that local time
#   weekly <day> HH:MM   mon .. sun, at that local time
_cx_due_at() {
  local s="$1" now="$2" last="${3:-0}" h m s0 mid wd want back
  case "$s" in
    none|"") return 1 ;;
    "every "*)
      _cx_secs "${s#every }" || return 1
      REPLY=$(( last > 0 ? last + REPLY : 0 )); return 0 ;;
  esac
  local re='^(daily|weekly (mon|tue|wed|thu|fri|sat|sun)) ([0-2][0-9]):([0-5][0-9])$'
  [[ "$s" =~ $re ]] || return 1
  local kind="${BASH_REMATCH[1]}" day="${BASH_REMATCH[2]}"
  h=$(( 10#${BASH_REMATCH[3]} )) m=$(( 10#${BASH_REMATCH[4]} ))
  local LC_ALL=C th tm ts
  printf -v th '%(%H)T' "$now"; printf -v tm '%(%M)T' "$now"; printf -v ts '%(%S)T' "$now"
  mid=$(( now - 10#$th * 3600 - 10#$tm * 60 - 10#$ts ))
  s0=$(( mid + h * 3600 + m * 60 ))
  if [[ "$kind" == daily ]]; then
    (( s0 <= now )) || s0=$(( s0 - 86400 ))
  else
    printf -v wd '%(%u)T' "$now"
    case "$day" in mon) want=1 ;; tue) want=2 ;; wed) want=3 ;; thu) want=4 ;; fri) want=5 ;; sat) want=6 ;; sun) want=7 ;; esac
    back=$(( (wd - want + 7) % 7 ))
    s0=$(( s0 - back * 86400 ))
    (( s0 <= now )) || s0=$(( s0 - 7 * 86400 ))
  fi
  REPLY="$s0"
}

# True when <schedule> is due at <now>, the last run at <last> (0: never): never run, or the
# latest time it fell due is after the last run (every: that long has passed since it)
_cx_is_due() {
  local s="$1" now="$2" last="$3"
  _cx_due_at "$s" "$now" "$last" || return 1
  (( last == 0 )) && return 0
  if [[ "$s" == "every "* ]]; then (( now >= REPLY )); else (( REPLY > last )); fi
}

# --- The definition -------------------------------------------------------------------------------

# The settings in effect when a space says context: with none of them
CX_DEFAULTS='{"schedule":"none","since":"14d","repos":"all","events":[],"composition":true,"reports":true,"max_lines":60}'
CX_KEYS="schedule since repos events composition reports max_lines"

# jq: the problems of a definition (. the context: value), one string each
# shellcheck disable=SC2016
_CX_JQ_PROBLEMS='
def sched: test("^(none|every [0-9]+[mhd]|daily [0-2][0-9]:[0-5][0-9]|weekly (mon|tue|wed|thu|fri|sat|sun) [0-2][0-9]:[0-5][0-9])$");
if type != "object" then ["context: is a map of settings (cxm help contexts)"] else
  [ (keys[] | select(. as $k | $keys | index([$k]) | not) | "context.\(.): not a setting cxm reads"),
    (select(has("schedule") and ((.schedule | type) != "string" or (.schedule | sched | not))) |
      "context.schedule: \(.schedule | tostring): none, every <n>m|h|d, daily HH:MM or weekly <day> HH:MM"),
    (select(has("since") and ((.since | type) != "string" or (.since | test("^[0-9]+[hdw]$") | not))) |
      "context.since: \(.since | tostring): a duration (14d, 2w, 48h)"),
    (select(has("repos") and .repos != "all" and ((.repos | type) != "array" or (.repos | all(type == "string") | not))) |
      "context.repos: all, or a list of the space'"'"'s repos"),
    (select(has("events") and ((.events | type) != "array" or (.events | all(type == "string") | not))) |
      "context.events: a list of event types (report.created)"),
    (select(has("composition") and (.composition | type) != "boolean") | "context.composition: true or false"),
    (select(has("reports") and (.reports | type) != "boolean" and ((.reports | type) != "array" or (.reports | all(type == "string") | not))) |
      "context.reports: true, false, or a list of rsm entries"),
    (select(has("max_lines") and ((.max_lines | type) != "number" or .max_lines < 10 or .max_lines > 400)) |
      "context.max_lines: a number from 10 to 400")
  ] end'

# The definition of the space CX_SPACE into CX_DEF (the settings in effect, JSON) and CX_HAS
# (true when its space.yml says context:); 1 with CX_PROBLEMS (newline-separated) when it is wrong
_cx_def() {
  local raw
  CX_DEF="$CX_DEFAULTS" CX_HAS=false CX_PROBLEMS=""
  [[ -f "$CX_SPACEYML" ]] || { CX_PROBLEMS="no space.yml at $(anfs_display "$CX_SPACEYML")"; return 1; }
  raw=$(yq -o=json -I=0 '.context' "$CX_SPACEYML" 2>/dev/null) || { CX_PROBLEMS="$(anfs_display "$CX_SPACEYML"): not YAML"; return 1; }
  [[ "$raw" != null ]] || return 0
  CX_HAS=true
  CX_PROBLEMS=$(jq -r --argjson keys "$(jq -cn --arg k "$CX_KEYS" '$k | split(" ")')" "$_CX_JQ_PROBLEMS"' | .[]' <<< "$raw")
  [[ -z "$CX_PROBLEMS" ]] || return 1
  CX_DEF=$(jq -c --argjson d "$CX_DEFAULTS" '$d + .' <<< "$raw")
}

# --- The space ------------------------------------------------------------------------------------

# Every installed space (dsm store spaces --json) and every docs store (dsm store list --json),
# once a run
_cx_spaces_load() {
  [[ -z "${_CX_SPACES:-}" ]] || return 0
  _CX_SPACES=$(dsm store spaces --json 2>/dev/null </dev/null) || _CX_SPACES='[]'
  _CX_STORES=$(dsm store list --json 2>/dev/null </dev/null) || _CX_STORES='[]'
  [[ -n "$_CX_SPACES" ]] || _CX_SPACES='[]'
  [[ -n "$_CX_STORES" ]] || _CX_STORES='[]'
}

# The space <spec> (its path, anfs/marketing, or its last word when one space has it), else the
# space the current directory is in, into CX_SPACE, CX_DIR, CX_DOCS (its docs store's label),
# CX_STORE_DIR, CX_STORE_ID (the store as a repository id), CX_SPACEYML (followed to its source),
# CX_SRCDIR (beside it: where CONTEXT.md goes), CX_SLUG (the path, / made -), CX_REPOS (JSON: the
# store's repos' directories), CX_REGISTER, CX_ABOVE (JSON)
_cx_space() {
  local spec="${1:-}" row here
  _cx_spaces_load
  if [[ -n "$spec" ]]; then
    row=$(jq -c --arg s "$spec" '(map(select(.space == $s)) | first) // (map(select(.space | split("/") | last == $s)) | if length == 1 then first else empty end) // empty' <<< "$_CX_SPACES")
    [[ -n "$row" ]] || anfs_fail_next "$EX_NOTFOUND" "dsm store spaces" "$spec: no installed space of that name"
  else
    here=$(pwd -P)
    row=$(jq -c --arg h "$here/" 'map(select(.dir != null) | select(.dir as $d | $h | startswith(($d | rtrimstr("/")) + "/"))) | sort_by(.dir | length) | last // empty' <<< "$_CX_SPACES")
    [[ -n "$row" ]] || cli_usage_err "which space? give one (dsm store spaces), or run it in a space"
  fi
  _cx_space_row "$row"
}

# The globals of _cx_space from a row of dsm store spaces --json
_cx_space_row() {
  local row="$1" store f
  CX_SPACE=$(jq -r .space <<< "$row") CX_DIR=$(jq -r .dir <<< "$row") CX_DOCS=$(jq -r '.docs // ""' <<< "$row")
  CX_REGISTER=$(jq -r '.register // ""' <<< "$row")
  CX_SLUG="${CX_SPACE//\//-}"
  [[ -n "$CX_DOCS" ]] || anfs_fail_next 1 "dsm store list" "$CX_SPACE: no docs store, its own or above it: a context is kept in one"
  store=$(jq -c --arg d "$CX_DOCS" 'map(select(.store == $d or .source_id == $d)) | first // empty' <<< "$_CX_STORES")
  [[ -n "$store" ]] || anfs_fail_next 1 "dsm store list" "$CX_SPACE: its docs store $CX_DOCS is not one dsm finds"
  CX_STORE_DIR=$(jq -r .source <<< "$store") CX_STORE_ID=$(jq -r '.source_id // ""' <<< "$store")
  CX_STORE_LABEL=$(jq -r .store <<< "$store")
  CX_REPOS=$(jq -c '.repos // []' <<< "$store") CX_ABOVE=$(jq -c '.above // []' <<< "$store")
  f="$CX_DIR/space.yml"
  if [[ -e "$f" ]]; then
    f=$(cd -P -- "$(dirname -- "$f")" && pwd -P)/space.yml
    while [[ -L "$f" ]]; do
      local t
      t=$(readlink -- "$f")
      [[ "$t" == /* ]] || t="${f%/*}/$t"
      f=$(cd -P -- "${t%/*}" && pwd -P)/${t##*/}
    done
  fi
  CX_SPACEYML="$f" CX_SRCDIR="${f%/*}"
  CX_SPACE_ID=$(yq -r '.id // ""' "$f" 2>/dev/null) || CX_SPACE_ID=""
}

# Every installed space whose space.yml says context:, one row (of dsm store spaces) a line
_cx_with_context() {
  local row
  _cx_spaces_load
  while IFS= read -r row; do
    [[ -n "$row" ]] || continue
    ( _cx_space_row "$row" 2>/dev/null && [[ -f "$CX_SPACEYML" ]] &&
      [[ "$(yq -r '.context | type' "$CX_SPACEYML" 2>/dev/null)" != "!!null" ]] ) || continue
    printf '%s\n' "$row"
  done < <(jq -c '.[] | select(.docs != null)' <<< "$_CX_SPACES")
}

# --- The records ----------------------------------------------------------------------------------

# The records of CX_SPACE in its store, oldest first, one path (relative to the store) a line
_cx_records() {
  local f b re
  re="^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{4}-${CX_SLUG}\\.md$"
  for f in "$CX_STORE_DIR"/context/*.md; do
    [[ -f "$f" ]] || continue
    b="${f##*/}"
    [[ "$b" =~ $re ]] || continue
    printf 'context/%s\n' "$b"
  done
}

# The latest record into CX_LAST (relative) and CX_LAST_FM (its front matter, JSON); 1 when none
_cx_last() {
  CX_LAST=$(_cx_records | tail -n 1) CX_LAST_FM='{}'
  [[ -n "$CX_LAST" ]] || return 1
  CX_LAST_FM=$(_cx_fm "$CX_STORE_DIR/$CX_LAST") || CX_LAST_FM='{}'
}

# A document's front matter as JSON on stdout
_cx_fm() { yq --front-matter=extract -o=json -I=0 '.' "$1" 2>/dev/null; }

# The last run of CX_SPACE on this machine (epoch; 0: never) into REPLY: its state file, else the
# latest record's time
_cx_last_run() {
  local f="$CXM_STATE_HOME/runs/$CX_SLUG"
  REPLY=0
  if [[ -f "$f" ]]; then IFS= read -r REPLY < "$f" || REPLY=0; fi
  [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=0
  if (( REPLY == 0 )) && _cx_last; then REPLY=$(jq -r '.generated.epoch // 0' <<< "$CX_LAST_FM"); fi
  [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=0
}

# --- The facts ------------------------------------------------------------------------------------

# The detectors (~/.local/lib/cxm/detectors.yml), a line each: kind (lang|file) and its fields,
# a unit separator between them (a field may be empty)
_cx_detectors() {
  yq -o=json -I=0 '.' "$CXM_LIB/detectors.yml" |
    jq -r '(.languages // {} | to_entries[] | ["lang", .key, .value] | join("\u001f")),
           (.detectors // [] | .[] | ["file", .file, (.contains // ""), (.topics | join(","))] | join("\u001f"))'
}

# One repo's composition, as a JSON object on stdout: <dir> (its files at HEAD)
_cx_repo_comp() {
  local dir="$1" kind a b c path n i
  local -a globs=() contains=() topics=()
  local -A langs=()
  while IFS=$'\x1f' read -r kind a b c; do
    case "$kind" in
      lang) langs[$a]="$b" ;;
      file) globs+=("$a") contains+=("$b") topics+=("$c") ;;
    esac
  done < <(_cx_detectors)
  local tmp
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/cxm-comp.XXXXXX")
  git -C "$dir" ls-tree -r --name-only HEAD > "$tmp/files" 2>/dev/null || : > "$tmp/files"
  # languages: files by extension
  local lmap=""
  for a in "${!langs[@]}"; do lmap+="$a=${langs[$a]} "; done
  awk -v map="$lmap" 'BEGIN { n = split(map, kv, " "); for (i = 1; i <= n; i++) { split(kv[i], p, "="); L[p[1]] = p[2] } }
    { b = $0; sub(/.*\//, "", b); if (b !~ /\./) next; e = b; sub(/.*\./, "", e); if (e in L) C[L[e]]++ }
    END { for (l in C) printf "%s\t%d\n", l, C[l] }' "$tmp/files" > "$tmp/langs"
  # manifests and topics: each detector's file name (a glob) at any depth, its contains: read in
  # at most 20 of them
  : > "$tmp/hits"
  for i in "${!globs[@]}"; do
    local re="${globs[$i]}"
    re="${re//./\\.}"; re="${re//\*/.*}"; re="${re//\?/.}"
    awk -v re="^${re}\$" '{ b = $0; sub(/.*\//, "", b); if (b ~ re) print }' "$tmp/files" | head -n 20 > "$tmp/m"
    [[ -s "$tmp/m" ]] || continue
    if [[ -n "${contains[$i]}" ]]; then
      local ok=false
      while IFS= read -r path; do
        if git -C "$dir" show "HEAD:$path" 2>/dev/null | head -c 200000 | grep -Eq -- "${contains[$i]}"; then ok=true; break; fi
      done < "$tmp/m"
      $ok || continue
    fi
    n=$(head -n 1 "$tmp/m"); n="${n##*/}"
    printf '%s\t%s\n' "$n" "${topics[$i]}" >> "$tmp/hits"
  done
  jq -n --rawfile l "$tmp/langs" --rawfile h "$tmp/hits" --argjson files "$(wc -l < "$tmp/files" | tr -d ' ')" '
    {files:$files,
     languages:($l | split("\n") | map(select(length > 0) | split("\t") | {key:.[0], value:(.[1] | tonumber)}) | from_entries),
     manifests:($h | split("\n") | map(select(length > 0) | split("\t")[0]) | unique),
     topics:($h | split("\n") | map(select(length > 0) | split("\t")[1] | split(",")[]) | map(select(length > 0)) | unique)}'
  rm -rf -- "$tmp"
}

# The composition of every repo of the space (its docs store is not what it makes): JSON on stdout
_cx_composition() {
  local d out=""
  while IFS= read -r d; do
    [[ -n "$d" && -d "$d" ]] || continue
    out+=$(_cx_repo_comp "$d")$'\n'
  done < <(jq -r '.[]' <<< "$CX_REPOS")
  jq -cs '{files:(map(.files) | add // 0),
           languages:(map(.languages | to_entries[]) | group_by(.key) | map({key:.[0].key, value:(map(.value) | add)}) | from_entries) } as $t |
          {files:$t.files,
           languages:($t.languages | to_entries | (map(.value) | add // 0) as $all |
                      map(select($all > 0) | {key, value:((.value * 100 / $all) | round)}) | map(select(.value > 0)) |
                      sort_by(-.value, .key) | from_entries),
           manifests:(map(.manifests[]) | unique), topics:(map(.topics[]) | unique)}' <<< "$out"
}

# Every fact of CX_SPACE's window [<start>, <end>), as one JSON object on stdout ({window, facts}),
# the definition CX_DEF's
_cx_facts() {
  local start="$1" end="$2" s e tmp repos
  _cx_iso "$start"; s="$REPLY"
  _cx_iso "$end"; e="$REPLY"
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/cxm-facts.XXXXXX")
  repos=$(jq -r '.repos | if type == "array" then join(",") else "" end' <<< "$CX_DEF")
  local -a ra=(activity --json --store "$CX_STORE_LABEL" --since "$s" --until "$e")
  [[ -z "$repos" ]] || ra+=(--repos "$repos")
  if ! RSM_NOW="${CXM_NOW:-}" rsm "${ra[@]}" > "$tmp/activity.json" 2> "$tmp/err" </dev/null; then
    local why
    why=$(tail -n 1 "$tmp/err")
    rm -rf -- "$tmp"
    anfs_fail_next 69 "ppm install anfs/rsm" "$CX_SPACE: rsm activity failed${why:+: $why}"
  fi
  dsm list --json --repo "$CX_STORE_ID" > "$tmp/items.json" 2>/dev/null </dev/null || echo '[]' > "$tmp/items.json"
  jq -e 'type == "array"' "$tmp/items.json" >/dev/null 2>&1 || echo '[]' > "$tmp/items.json"
  echo '[]' > "$tmp/reports.json"
  if [[ "$(jq -r '.reports' <<< "$CX_DEF")" != false ]]; then
    rsm history --json --store "$CX_STORE_LABEL" > "$tmp/reports.json" 2>/dev/null </dev/null || echo '[]' > "$tmp/reports.json"
    jq -e 'type == "array"' "$tmp/reports.json" >/dev/null 2>&1 || echo '[]' > "$tmp/reports.json"
  fi
  echo '{}' > "$tmp/comp.json"
  if [[ "$(jq -r '.composition' <<< "$CX_DEF")" == true ]]; then _cx_composition > "$tmp/comp.json"; fi
  jq -n --slurpfile a "$tmp/activity.json" --slurpfile it "$tmp/items.json" --slurpfile r "$tmp/reports.json" \
    --slurpfile c "$tmp/comp.json" --argjson def "$CX_DEF" --arg s "$s" --arg e "$e" '
    $a[0] as $A | $it[0] as $I |
    ($I | map(select(.state != "done" and .state != "dropped"))) as $open |
    {
      window:{from:{at:$s}, to:{at:$e, commits:($A.sources | map(select(.head != null) | {key:.repo, value:.head}) | from_entries)}},
      facts:{
        store:{
          open:($open | length),
          states:($open | group_by(.state) | map({key:.[0].state, value:length}) | from_entries),
          needs_person:($open | map(select(.needs == "person")) | sort_by(.created // "") | reverse | .[0:10] | map({id, title})),
          recent:($open | sort_by(.created // "") | reverse | .[0:5] | map({id, title, state, created})),
          done:($A.docs.items_closed // [] | map(select(.state == "done") | .id)),
          dropped:($A.docs.items_closed // [] | map(select(.state == "dropped") | .id)),
          added:($A.docs.items_added // [] | map({id, title})),
          decisions:($A.docs.decisions // [] | .[0:10] | map({file, text:(.text // "" | sub("^#+ *"; "") | .[0:140])}))
        },
        activity:(
          # cxm'"'"'s own commits (its records, CONTEXT.md) are not the space'"'"'s activity
          ($A.commits | map(select((.files // []) as $f | ($f | length) == 0 or
             ($f | all(startswith("context/") or . == "CONTEXT.md" or endswith("/CONTEXT.md")) | not)))) as $C |
          {repos:($C | group_by(.repo) | map({repo:.[0].repo, commits:length})),
           items:($C | map(select(.group != null)) | group_by(.group) |
                  map({id:.[0].group, title:($A.items[.[0].group].title // null), commits:length}) | sort_by(-.commits, .id) | .[0:10]),
           untrailered:($C | map(select(.trailer == null)) | length)}),
        events:($A.events.counts // {} | if ($def.events | length) > 0 then with_entries(select(.key as $k | $def.events | index([$k]))) else . end),
        composition:$c[0],
        reports:($r[0] | group_by(.entry) | map(last | {entry, file:(.file | sub(".*/reports/"; "reports/")), end, findings, coverage}))
      }
    }' > "$tmp/out.json"
  cat -- "$tmp/out.json"
  rm -rf -- "$tmp"
}

# The digest of <facts json> (what changed is what a new record is for)
_cx_digest() {
  local d
  if command -v sha256sum >/dev/null 2>&1; then d=$(jq -cS . <<< "$1" | sha256sum)
  else d=$(jq -cS . <<< "$1" | shasum -a 256); fi
  REPLY="sha256:${d%% *}"
}

# --- The rendering --------------------------------------------------------------------------------

# AGENTS.md's first paragraph (beside space.yml), the summary when no agent has written one, on
# stdout; nothing when there is none
_cx_agents_para() {
  local f="$CX_SRCDIR/AGENTS.md"
  [[ -f "$f" ]] || return 0
  awk 'BEGIN { p = 0 } /^#/ { if (p) exit; next } /^[ \t]*$/ { if (p) exit; next } /^```/ { if (p) exit; next }
       { print; p++; if (p >= 8) exit }' "$f"
}

# The rendering of a record, Markdown on stdout: <record front matter, JSON>
# shellcheck disable=SC2016
_CX_JQ_BODY='
def list(xs; f): xs | map(f) | .[];
. as $R | $R.facts as $F |
"# Context: \($R.space)",
"",
(if ($R.summary.text // "") != "" then $R.summary.text, "" else empty end),
"## Active",
"",
(if ($F.activity.items | length) > 0 then list($F.activity.items; "- \(.id)\(if .title then ": " + .title else "" end) (\(.commits) commit\(if .commits == 1 then "" else "s" end))") else "- No item had commits in the window." end),
(if ($F.store.needs_person | length) > 0 then "- Waiting on the person: " + ($F.store.needs_person | .[0:5] | map(.id) | join(", ")) + "." else empty end),
"- Open: \($F.store.open) item\(if $F.store.open == 1 then "" else "s" end)\(if ($F.store.states | length) > 0 then " (" + ($F.store.states | to_entries | map("\(.key) \(.value)") | join(", ")) + ")" else "" end); done in the window: \($F.store.done | length), added: \($F.store.added | length).",
"",
(if ($F.store.decisions | length) > 0 then "## Decided lately", "", list($F.store.decisions; "- \(.text) (\(.file))"), "" else empty end),
"## Made of",
"",
(if ($F.composition.languages // {} | length) > 0 then "- Languages: " + ($F.composition.languages | to_entries | .[0:6] | map("\(.key) \(.value)%") | join(", ")) + "." else empty end),
(if ($F.composition.topics // [] | length) > 0 then "- Topics: " + ($F.composition.topics | join(", ")) + "." else empty end),
(if ($F.activity.repos | length) > 0 then "- Commits in the window: " + ($F.activity.repos | map("\(.repo) \(.commits)") | join(", ")) + "." else "- No commits in the window." end),
"",
(if ($F.reports | length) > 0 then "## Reports", "", list($F.reports; "- \(.entry): \(.file)\(if .findings then " (" + (.findings | tostring) + " findings)" else "" end)"), "" else empty end),
"## How work is done here",
"",
"- Work is written down in the docs store \($R.store) (dsm list, dsm show <id>); a commit for an item carries the trailer Dsm-Item: <id>.",
(if ($R.x_repos | length) > 0 then "- Its repos: " + ($R.x_repos | join(", ")) + "." else empty end),
(if ($R.x_above | length) > 0 then "- Above it, read with it: " + ($R.x_above | join(", ")) + " (dsm list --up)." else empty end),
(if ($R.x_register // "") != "" then "- What is in force: dsm notice list --in-force (the register, \($R.x_register))." else empty end)
'

# The front matter of a record, JSON on stdout: <window+facts json> <digest> <summary json>
_cx_record_fm() {
  local wf="$1" digest="$2" summary="$3" now="$4" iso date
  _cx_iso "$now"; iso="$REPLY"
  date="${iso:0:10}"
  jq -c --arg sp "$CX_SPACE" --arg sid "$CX_SPACE_ID" --arg st "$CX_STORE_ID" --arg file "$(anfs_display "$CX_SPACEYML")" \
    --arg d "$digest" --arg at "$iso" --arg date "$date" --argjson epoch "$now" --argjson sum "$summary" '
    .facts as $F |
    {type:"context", title:"Context of \($sp)",
     description:"\($sp): \($F.store.open) open (\($F.store.needs_person | length) for the person), \($F.activity.repos | map(.commits) | add // 0) commits in the window\(if ($F.composition.languages // {} | length) > 0 then ", " + ($F.composition.languages | keys_unsorted | .[0:3] | join(", ")) else "" end)",
     date:$date, generated:{by:"cxm", at:$at, epoch:$epoch},
     space:$sp, space_id:$sid, store:$st, definition:{file:$file},
     window, digest:$d, summary:$sum, facts:$F}' <<< "$wf"
}

# The record's body (Markdown) on stdout: <front matter json>
_cx_body() {
  jq -r --argjson repos "$(jq -c 'map(split("/") | last)' <<< "$CX_REPOS")" --argjson above "$CX_ABOVE" --arg reg "$CX_REGISTER" \
    '. + {x_repos:$repos, x_above:($above | map(if type == "object" then (.store // .space // tostring) else . end)),
          x_register:(if $reg == .store then "" else $reg end)} | '"$_CX_JQ_BODY" <<< "$1"
}

# A record document: <front matter json> on stdout (YAML front matter, the body)
_cx_record_doc() {
  printf -- '---\n'
  jq 'del(.x_repos, .x_above, .x_register)' <<< "$1" | yq -P -o=yaml '.'
  printf -- '---\n\n'
  _cx_body "$1"
}

# CONTEXT.md's text on stdout: <record front matter json> <record path>; cut to max_lines
_cx_context_md() {
  local fm="$1" rel="$2" max body n
  max=$(jq -r '.max_lines' <<< "$CX_DEF")
  body=$(_cx_body "$fm")
  printf '<!-- Written by cxm from %s:%s (cxm render); not edited by hand: the rules are in AGENTS.md. -->\n\n' "$CX_STORE_ID" "$rel"
  n=$(wc -l <<< "$body" | tr -d ' ')
  if (( n + 2 > max )); then
    head -n $(( max - 3 )) <<< "$body"
    printf '\n(cut at %s lines: cxm show %s has the rest)\n' "$max" "$CX_SPACE"
  else
    printf '%s\n' "$body"
  fi
}

# --- Writing --------------------------------------------------------------------------------------

# Commit <rel> in the store CX_STORE_DIR with <message> (a record is a commit by design, as dsm's
# writes are); a warning when git refuses, the file left as written
_cx_store_commit() {
  local rel="$1" msg="$2" g
  g=$(git -C "$CX_STORE_DIR" rev-parse --git-dir 2>/dev/null) || { anfs_warn "$rel: written; the store is no git repository"; return 0; }
  [[ "$g" == /* ]] || g="$CX_STORE_DIR/$g"
  if [[ -e "$g/MERGE_HEAD" || -d "$g/rebase-merge" || -d "$g/rebase-apply" || -e "$g/CHERRY_PICK_HEAD" ]]; then
    anfs_warn "$rel: written, not committed: the store is in a merge or rebase"; return 0
  fi
  git -C "$CX_STORE_DIR" add -- "$rel" 2>/dev/null &&
    git -C "$CX_STORE_DIR" commit -q -m "$msg" --only -- "$rel" >/dev/null 2>&1 ||
    anfs_warn "$rel: written, not committed (git commit failed)"
}
