#!/usr/bin/env bash
# cxm's library: a space's context, gathered with no AI, written as a record in its docs store
# and rendered as CONTEXT.md beside its space.yml. Sourced by cxm after lib/anfs's libraries.
#
#   the space    dsm's commands (dsm store list: each store's spaces): its directory, its docs store,
#                its repos; its space.yml (followed to the source it is linked from) and the
#                definition there (cxm.context, its cxm: block)
#   the facts    rsm's command (rsm activity show --json: the window's commits, items, decisions,
#                events); wim list (the items open); rsm list (the latest report of each
#                entry); the repos' files at HEAD (languages, manifests, the detectors' topics)
#   the record   context/<YYYY-MM-DD>THHMM-<space>.md in the store, a record of Quire's document
#                type: its kind the one Quire says cxm generates (context), its fields that
#                kind's, read through core's reflection library (lib/anfs/quire.sh), never a list
#                of cxm's; checked by Quire's rules before dsm writes it (dsm doc create --from);
#                the facts and their digest in the front matter, the rendering below; written
#                only when the digest changed
#   CONTEXT.md   the latest record's rendering, cut to max_lines, written only when it differs
#
# cxm calls dsm's, rsm's and quire's commands, never their internals; rsm never calls cxm. The
# bash floor.

# --- Time -------------------------------------------------------------------------------------

# Now, as epoch seconds (_CXM_NOW: tests) into REPLY
_cx_now() { REPLY="${_CXM_NOW:-$EPOCHSECONDS}"; }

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

# Whether <schedule> is due at <now>, the last run at <last> (lib/anfs/schedule.sh)
_cx_is_due() { anfs_schedule_due "$@"; }

# --- The definition -------------------------------------------------------------------------------

# The settings in effect when a space says cxm.context with none of them
CX_DEFAULTS='{"schedule":"none","since":"14d","repos":"all","events":[],"composition":true,"reports":true,"max_lines":60}'
CX_KEYS="schedule since repos events composition reports max_lines"

# jq: the problems of a definition (. the cxm.context value), one string each
# shellcheck disable=SC2016
_CX_JQ_PROBLEMS='
def sched: test("^(none|every [0-9]+[mhd]|daily ([01][0-9]|2[0-3]):[0-5][0-9]|weekly (mon|tue|wed|thu|fri|sat|sun) ([01][0-9]|2[0-3]):[0-5][0-9])$");
if type != "object" then ["cxm.context is a map of settings (cxm help contexts)"] else
  [ (keys[] | select(. as $k | $keys | index([$k]) | not) | "cxm.context.\(.): not a setting cxm reads"),
    (select(has("schedule") and ((.schedule | type) != "string" or (.schedule | sched | not))) |
      "cxm.context.schedule: \(.schedule | tostring): none, every <n>m|h|d, daily HH:MM or weekly <day> HH:MM"),
    (select(has("since") and ((.since | type) != "string" or (.since | test("^[0-9]+[hdw]$") | not))) |
      "cxm.context.since: \(.since | tostring): a duration (14d, 2w, 48h)"),
    (select(has("repos") and .repos != "all" and ((.repos | type) != "array" or (.repos | all(type == "string") | not))) |
      "cxm.context.repos: all, or a list of the space'"'"'s repos"),
    (select(has("events") and ((.events | type) != "array" or (.events | all(type == "string") | not))) |
      "cxm.context.events: a list of event types (approval.requested)"),
    (select(has("composition") and (.composition | type) != "boolean") | "cxm.context.composition: true or false"),
    (select(has("reports") and (.reports | type) != "boolean" and ((.reports | type) != "array" or (.reports | all(type == "string") | not))) |
      "cxm.context.reports: true, false, or a list of rsm entries"),
    (select(has("max_lines") and ((.max_lines | type) != "number" or .max_lines < 10 or .max_lines > 400)) |
      "cxm.context.max_lines: a number from 10 to 400")
  ] end'

# The definition of the space CX_SPACE into CX_DEF (the settings in effect, JSON) and CX_HAS
# (true when its space.yml says cxm.context); 1 with CX_PROBLEMS (newline-separated) when it is wrong
_cx_def() {
  local raw
  CX_DEF="$CX_DEFAULTS" CX_HAS=false CX_PROBLEMS=""
  [[ -f "$CX_SPACEYML" ]] || { CX_PROBLEMS="no space.yml at $(anfs_display "$CX_SPACEYML")"; return 1; }
  raw=$(yq -o=json -I=0 '.cxm | select(tag == "!!map") | .context' "$CX_SPACEYML" 2>/dev/null) || { CX_PROBLEMS="$(anfs_display "$CX_SPACEYML"): not YAML"; return 1; }
  [[ -n "$raw" && "$raw" != null ]] || return 0
  CX_HAS=true
  CX_PROBLEMS=$(jq -r --argjson keys "$(jq -cn --arg k "$CX_KEYS" '$k | split(" ")')" "$_CX_JQ_PROBLEMS"' | .[]' <<< "$raw")
  [[ -z "$CX_PROBLEMS" ]] || return 1
  CX_DEF=$(jq -c --argjson d "$CX_DEFAULTS" '$d + .' <<< "$raw")
}

# The cxm: block's one-line comment, written above it: its schema's title (the package's
# section.schema.yml; tests/cxm.bats checks they agree)
CX_BLOCK_TITLE="what the space's context gathers"

# Space.yml's <block>: in <file> with the yq expression <expr> applied (to a document of that block
# alone), into REPLY: the file's new text. The block's lines (from `<block>:` to its last indented
# line) are replaced by what yq makes of them and every other line is kept as it was (yq would
# reflow the whole file: its blank lines between the blocks gone). No block: it is appended at the
# end, after a blank line and its comment (`# <block>: <title>`, its schema's title); a block the
# expression empties goes, with its comment. 1 when yq fails.
_cx_space_block() {
  local file="$1" block="$2" title="$3" expr="$4" i start=-1 end=-1 out="" new
  local -a lines=()
  [[ ! -f "$file" ]] || mapfile -t lines < "$file"
  for i in "${!lines[@]}"; do
    if (( start < 0 )); then
      [[ ! "${lines[$i]}" =~ ^$block:([[:space:]]|$) ]] || start=$i end=$i
    elif [[ "${lines[$i]}" =~ ^[[:space:]]*$ ]]; then continue
    elif [[ "${lines[$i]}" =~ ^[[:space:]] ]]; then end=$i
    else break
    fi
  done
  if (( start < 0 )); then
    new=$(yq -n "$expr") || return 1
    for i in "${!lines[@]}"; do out+="${lines[$i]}"$'\n'; done
    [[ -z "$out" || "$out" == *$'\n\n' ]] || out+=$'\n'
    REPLY="$out# $block: $title"$'\n'"$new"$'\n'
    return 0
  fi
  new=""
  for (( i = start; i <= end; i++ )); do new+="${lines[$i]}"$'\n'; done
  new=$(yq "$expr" - <<< "$new") || return 1
  if [[ "$new" == "{}" || -z "$new" ]]; then
    new=""
    # its comment above it, and the blank line before that
    if (( start > 0 )) && [[ "${lines[$((start - 1))]}" == "# $block:"* ]]; then
      start=$((start - 1))
      (( start == 0 )) || [[ ! "${lines[$((start - 1))]}" =~ ^[[:space:]]*$ ]] || start=$((start - 1))
    fi
  else
    new+=$'\n'
  fi
  for (( i = 0; i < start; i++ )); do out+="${lines[$i]}"$'\n'; done
  out+="$new"
  for (( i = end + 1; i < ${#lines[@]}; i++ )); do out+="${lines[$i]}"$'\n'; done
  REPLY="$out"
}

# --- The space ------------------------------------------------------------------------------------

# Every docs store (dsm store list --json) and every installed space that reads one (each store's
# spaces: {space, dir, docs, register}, by space), once a run
_cx_spaces_load() {
  [[ -z "${_CX_SPACES:-}" ]] || return 0
  _CX_STORES=$(dsm store list --json 2>/dev/null </dev/null) || _CX_STORES='[]'
  [[ -n "$_CX_STORES" ]] || _CX_STORES='[]'
  _CX_SPACES=$(jq -c '[.[] | (.source_id // .store) as $d | (.spaces // {}) | to_entries[]
    | {space: .key, dir: .value.dir, docs: $d, register: .value.register}] | sort_by(.space)' <<< "$_CX_STORES" 2>/dev/null) ||
    _CX_SPACES='[]'
  [[ -n "$_CX_SPACES" ]] || _CX_SPACES='[]'
}

# The space <spec> (its path, anfs/marketing, or its last word when one space has it), else the
# space the current directory is in, into CX_SPACE, CX_DIR, CX_DOCS (its docs store's label),
# CX_STORE_DIR, CX_STORE_ID (the store as a repository id), CX_SPACEYML (followed to its source),
# CX_SRCDIR (beside it: where CONTEXT.md goes), CX_SLUG (the path, / made -), CX_REPOS (JSON: the
# store's repos' directories), CX_REGISTER, CX_ABOVE (JSON)
_cx_space() {
  local spec="${1:-}"
  if [[ -n "$spec" ]]; then
    _cx_space_find "$spec" || anfs_fail_next "$EX_NOTFOUND" "dsm store list" "$spec: no installed space of that name"
  else
    _cx_space_find "" || cli_usage_err "which space? give one (dsm store list), or run it in a space"
  fi
  _cx_space_row "$REPLY"
}

# The row of _CX_SPACES of space <spec> (as _cx_space takes it: a path, a space id, a name; empty:
# the active space, scope.sh's anfs_active_space: ANFS_SPACE, else the current directory's, or the
# nearest space above it with a context) into REPLY; 1 when there is none
_cx_space_find() {
  local spec="${1:-}" sp=""
  _cx_spaces_load
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  if [[ -n "$spec" ]]; then
    ! anfs_active_space --space "$spec" --quiet || sp="$_ANFS_ACTIVE_SPACE"
    REPLY=$(jq -c --arg s "$spec" --arg p "$sp" '(map(select(.space == $p or .space == $s)) | first) // (map(select(.space | split("/") | last == $s)) | if length == 1 then first else empty end) // empty' <<< "$_CX_SPACES")
  else
    REPLY=""
    if _ANFS_SPACE_OPT="" anfs_active_space; then
      REPLY=$(jq -c --arg p "$_ANFS_ACTIVE_SPACE/" 'map(select(.space as $s | $p | startswith($s + "/"))) | sort_by(.space | length) | last // empty' <<< "$_CX_SPACES")
    elif [[ -n "${ANFS_SPACE:-}" ]]; then
      return 1
    fi
    # else the deepest one whose directory (dsm's) holds the current one
    [[ -n "$REPLY" ]] || REPLY=$(jq -c --arg h "$(pwd -P)/" 'map(select(.dir != null) | select(.dir as $d | $h | startswith(($d | rtrimstr("/")) + "/"))) | sort_by(.dir | length) | last // empty' <<< "$_CX_SPACES")
  fi
  [[ -n "$REPLY" ]]
}

# The globals of _cx_space from a row of _CX_SPACES
_cx_space_row() {
  local row="$1" store f
  CX_SPACE=$(jq -r .space <<< "$row") CX_DIR=$(jq -r .dir <<< "$row") CX_DOCS=$(jq -r '.docs // ""' <<< "$row")
  CX_REGISTER=$(jq -r '.register // ""' <<< "$row")
  CX_SLUG="${CX_SPACE//\//-}"
  [[ -n "$CX_DOCS" ]] || anfs_fail_next 1 "dsm store list" "$CX_SPACE: no document store, its own or above it: a context is kept in one"
  store=$(jq -c --arg d "$CX_DOCS" 'map(select(.store == $d or .source_id == $d)) | first // empty' <<< "$_CX_STORES")
  [[ -n "$store" ]] || anfs_fail_next 1 "dsm store list" "$CX_SPACE: its document store $CX_DOCS is not one dsm finds"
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

# Every installed space whose space.yml says cxm.context, one row (of _CX_SPACES) a line
_cx_with_context() {
  local row
  _cx_spaces_load
  while IFS= read -r row; do
    [[ -n "$row" ]] || continue
    ( _cx_space_row "$row" 2>/dev/null && [[ -f "$CX_SPACEYML" ]] &&
      [[ "$(yq -r '.cxm | select(tag == "!!map") | .context | type' "$CX_SPACEYML" 2>/dev/null)" == !![!n]* ]] ) || continue
    printf '%s\n' "$row"
  done < <(jq -c '.[] | select(.docs != null)' <<< "$_CX_SPACES")
}

# --- Quire: what a record is ---------------------------------------------------------------------

# A record is a document of Quire's (its type CX_TYPE): cxm's kind is the one the type's generated
# capability says cxm writes (CX_KIND: context), its fields that kind's (CX_FIELDS, in the schema's
# order), all read from Quire at the store (its quire.yml over it) through lib/anfs/quire.sh, once
# a store. 69 when quire is missing or no kind is cxm's (or more than one)
CX_TYPE=document
_cx_quire() {
  local dir="${1-$CX_STORE_DIR}" rc=0 k
  [[ "${_CX_QUIRE_AT:-}" != "$dir/" ]] || return 0
  anfs_quire_load "$CX_TYPE" "$dir" || rc=$?
  (( rc == 0 )) || anfs_fail_next 69 "ppm install anfs/quire" "${ANFS_QUIRE_WHY:-quire is not installed}"
  CX_KIND=""
  anfs_quire_kinds "$CX_TYPE"
  for k in $REPLY; do
    anfs_quire_generated_by "$CX_TYPE" "$k" && [[ "$REPLY" == cxm ]] || continue
    [[ -z "$CX_KIND" ]] || anfs_fail_next 69 "quire show $CX_TYPE" "Quire's $CX_TYPE has two kinds cxm generates ($CX_KIND, $k): one is a context"
    CX_KIND="$k"
  done
  [[ -n "$CX_KIND" ]] || anfs_fail_next 69 "ppm install anfs/quire" "Quire's $CX_TYPE has no kind cxm generates (its generated capability): a context record is one"
  anfs_quire_fields "$CX_TYPE" "$CX_KIND"; CX_FIELDS="$REPLY"
  _CX_QUIRE_AT="$dir/"
}

# A record's front matter <json> by Quire's rules (lib/anfs/quire.sh's anfs_quire_record_rules: its
# type and kind, the fields its kind has and requires, each value), one line each (level TAB field
# TAB message) into REPLY; 1 when one is an error. A key Quire's kind has not is an error here
# (Quire's a warning: kept, never read): a record cxm writes holds Quire's fields alone
_cx_record_rules() {
  local f rule lvl msg rc=0
  REPLY=""
  while IFS=$'\x1f' read -r f rule lvl msg; do
    [[ -n "$f" ]] || continue
    [[ "$rule" != field ]] || lvl=error
    REPLY+="${REPLY:+$'\n'}$lvl"$'\t'"$f"$'\t'"$msg"
    [[ "$lvl" != error ]] || rc=1
  done < <(anfs_quire_record_rules "$CX_TYPE" "$1")
  return "$rc"
}

# --- The records ----------------------------------------------------------------------------------

# The records of CX_SPACE in its store, oldest first, one path (relative to the store) a line:
# the store's documents of cxm's kind as dsm lists them (dsm doc list --kind <kind>), this space's
# by name
_cx_records() {
  local f b re
  _cx_quire
  # <id>-<YYYY-MM-DD>t<HHMM>-<space>.md (a record of records/, its name its time: FORMAT.md 1),
  # oldest first by its name
  re="^([a-z0-9]{10}-)?([0-9]{4}-[0-9]{2}-[0-9]{2}[Tt][0-9]{4}-${CX_SLUG})\\.md$"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    b="${f##*/}"
    [[ "$b" =~ $re ]] || continue
    printf '%s\t%s\n' "${BASH_REMATCH[2],,}" "${f#"$CX_STORE_DIR"/}"
  done < <(cd "$CX_STORE_DIR" 2>/dev/null && dsm doc list --kind "$CX_KIND" --json 2>/dev/null |
    jq -r '.[] | .file // .path // empty' 2>/dev/null) | LC_ALL=C sort | cut -f2
}

# The latest record into CX_LAST (relative) and CX_LAST_FM (its front matter, JSON); 1 when none
_cx_last() {
  _cx_quire
  CX_LAST=$(_cx_records | tail -n 1) CX_LAST_FM='{}'
  [[ -n "$CX_LAST" ]] || return 1
  CX_LAST_FM=$(_cx_fm "$CX_STORE_DIR/$CX_LAST") || CX_LAST_FM='{}'
  [[ -n "$CX_LAST_FM" ]] || CX_LAST_FM='{}'
}

# A record's front matter as JSON on stdout (dsm show --front-matter)
_cx_fm() { (cd "$CX_STORE_DIR" && dsm show "$1" --front-matter 2>/dev/null); }

# The last run of CX_SPACE on this machine (epoch; 0: never) into REPLY: its state file, else the
# latest record's time
_cx_last_run() {
  local f="$ANFS_CXM_STATE_HOME/runs/$CX_SLUG"
  REPLY=0
  if [[ -f "$f" ]]; then IFS= read -r REPLY < "$f" || REPLY=0; fi
  [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=0
  if (( REPLY == 0 )) && _cx_last; then REPLY=$(jq -r '.generated.epoch // 0' <<< "$CX_LAST_FM"); fi
  [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=0
}

# --- The facts ------------------------------------------------------------------------------------

# The detectors (~/.local/lib/anfs/tools/cxm/detectors.yml), a line each: kind (lang|file) and its fields,
# a unit separator between them (a field may be empty)
_cx_detectors() {
  yq -o=json -I=0 '.' "$ANFS_CXM_LIB_HOME/detectors.yml" |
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
  local -a ra=(activity show --json --store "$CX_STORE_LABEL" --since "$s" --until "$e")
  [[ -z "$repos" ]] || ra+=(--repos "$repos")
  if ! _RSM_NOW="${_CXM_NOW:-}" rsm "${ra[@]}" > "$tmp/activity.json" 2> "$tmp/err" </dev/null; then
    local why
    why=$(tail -n 1 "$tmp/err")
    rm -rf -- "$tmp"
    anfs_fail_next 69 "ppm install anfs/rsm" "$CX_SPACE: rsm activity show failed${why:+: $why}"
  fi
  wim list --json --store "$CX_STORE_ID" > "$tmp/items.json" 2>/dev/null </dev/null || echo '[]' > "$tmp/items.json"
  jq -e 'type == "array"' "$tmp/items.json" >/dev/null 2>&1 || echo '[]' > "$tmp/items.json"
  echo '[]' > "$tmp/reports.json"
  if [[ "$(jq -r '.reports' <<< "$CX_DEF")" != false ]]; then
    rsm list --json --store "$CX_STORE_LABEL" > "$tmp/reports.json" 2>/dev/null </dev/null || echo '[]' > "$tmp/reports.json"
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
          needs_person:($open | map(select(.needs == "person")) | sort_by(.created_at // "") | reverse | .[0:10] | map({id, title})),
          recent:($open | sort_by(.created_at // "") | reverse | .[0:5] | map({id, title, state, created: .created_at})),
          done:($A.docs.items_closed // [] | map(select(.state == "done") | .id)),
          dropped:($A.docs.items_closed // [] | map(select(.state == "dropped") | .id)),
          added:($A.docs.items_added // [] | map({id, title})),
          decisions:($A.docs.decisions // [] | .[0:10] | map({file, text:(.text // "" | sub("^#+ *"; "") | .[0:140])}))
        },
        activity:(
          # cxm'"'"'s own commits (its records, CONTEXT.md) are not the space'"'"'s activity
          ($A.commits | map(select((.files // []) as $f | ($f | length) == 0 or
             ($f | all(test("(^|/)([a-z0-9]{10}-)?[0-9]{4}-[0-9]{2}-[0-9]{2}[Tt][0-9]{4}-[^/]*[.]md$") or . == "CONTEXT.md" or endswith("/CONTEXT.md")) | not)))) as $C |
          {repos:($C | group_by(.repo) | map({repo:.[0].repo, commits:length})),
           items:($C | map(select(.group != null)) | group_by(.group) |
                  map({id:.[0].group, title:($A.items[.[0].group].title // null), commits:length}) | sort_by(-.commits, .id) | .[0:10]),
           untrailered:($C | map(select(.trailer == null)) | length)}),
        events:($A.events.counts // {} | if ($def.events | length) > 0 then with_entries(select(.key as $k | $def.events | index([$k]))) else . end),
        composition:$c[0],
        reports:($r[0] | group_by(.entry) | map(last | {entry, id, name, end:.window_to_at, findings:.findings_count, coverage}))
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
(if ($F.reports | length) > 0 then "## Reports", "", list($F.reports; "- \(.entry): \(.name) (\(.id))\(if .findings then " (" + (.findings | tostring) + " findings)" else "" end)"), "" else empty end),
"## How work is done here",
"",
"- Work is written down in the document store \($R.store) (wim list, wim show <id>); a commit for an item carries the trailer Dsm-Item: <id>.",
(if ($R.x_repos | length) > 0 then "- Its repos: " + ($R.x_repos | join(", ")) + "." else empty end),
(if ($R.x_above | length) > 0 then "- Above it, read with it: " + ($R.x_above | join(", ")) + " (wim list --up)." else empty end),
(if ($R.x_register // "") != "" then "- What is in force: dsm notice list --in-force (the register, \($R.x_register))." else empty end)
'

# The front matter of a record, JSON on stdout: <window+facts json> <digest> <summary json>
# <epoch>. Its values are cxm's (what it gathered), its keys Quire's: type and kind first, then
# each field of the kind with a value, in the schema's order (_cx_record_check: a value of a field
# the kind has not is refused)
_cx_record_fm() {
  local wf="$1" digest="$2" summary="$3" now="$4" iso
  _cx_iso "$now"; iso="$REPLY"
  _cx_quire
  jq -c --arg sp "$CX_SPACE" --arg sid "$CX_SPACE_ID" --arg st "$CX_STORE_ID" --arg file "$(anfs_display "$CX_SPACEYML")" \
    --arg d "$digest" --arg at "$iso" --argjson epoch "$now" --argjson sum "$summary" '
    .facts as $F |
    {title:"Context of \($sp)",
     description:"\($sp): \($F.store.open) open (\($F.store.needs_person | length) for the person), \($F.activity.repos | map(.commits) | add // 0) commits in the window\(if ($F.composition.languages // {} | length) > 0 then ", " + ($F.composition.languages | keys_unsorted | .[0:3] | join(", ")) else "" end)",
     created_at:$at, generated:{by:"cxm", at:$at, epoch:$epoch},
     space:$sp, store:$st, definition:{file:$file},
     space_id:(if ($sid | length) > 0 then $sid else null end),
     window, digest:$d, summary:$sum, facts:$F}' <<< "$wf" | _cx_record_keys
}

# The values on stdin (JSON, a key each) as a record's front matter, on stdout: {type, kind}, then
# Quire's fields of the kind in the schema's order, those with a value (none: left out); a key
# that is no field of the kind kept last, for _cx_record_check to refuse
_cx_record_keys() {
  jq -c --arg t "$CX_TYPE" --arg k "$CX_KIND" --arg fields "$CX_FIELDS" '
    with_entries(select(.value != null)) as $v | ($fields | split(" ") | map(select(. != "type" and . != "kind"))) as $f |
    {type:$t, kind:$k} + ([$f[] as $x | select($v | has($x)) | {key:$x, value:$v[$x]}] | from_entries)
      + ($v | with_entries(select(.key as $x | ($f | index([$x])) == null and $x != "type" and $x != "kind")))'
}

# Whether a record's front matter <json> keeps Quire's rules (_cx_record_rules), checked before dsm
# writes it; 1 with REPLY the failure's message, the first rule it breaks (cxm's own fault, never
# the space's: its caller exits 70)
_cx_record_check() {
  _cx_quire
  _cx_record_rules "$1" && return 0
  local first
  first=$(grep -m 1 $'^error\t' <<< "$REPLY")
  # its message (Quire's: it names the field)
  first="${first#*$'\t'}" first="${first#*$'\t'}"
  REPLY="$CX_SPACE: its record breaks Quire's $CX_TYPE kind $CX_KIND: $first"
  return 1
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

# Write a record, <name> its file at its kind's home, from <doc> (front matter and body),
# committed with <message>: dsm's (dsm doc create --kind <kind> --from -), a record a commit by
# design, as dsm's writes are. Its path (relative to the store) into REPLY; a warning
# when the commit is refused (the file left as written), 1 when dsm wrote nothing
_cx_store_write() {
  local name="$1" doc="$2" msg="$3" out rc=0 f
  out=$(cd "$CX_STORE_DIR" && ANFS_ACTOR=process:cxm dsm doc create --kind "$CX_KIND" --name "$name" --replace \
    --from - --commit -m "$msg" --json <<< "$doc" 2>&1) || rc=$?
  f=$(jq -r '.result.path // empty' <<< "${out##*$'\n'}" 2>/dev/null) || f=""
  if [[ -z "$f" ]]; then
    f=$(cd "$CX_STORE_DIR" && dsm doc list --kind "$CX_KIND" --json 2>/dev/null | jq -r --arg n "$name" '.[] | (.file // .path // empty) | select(endswith("/" + $n))' 2>/dev/null | head -n 1) || f=""
    [[ -n "$f" ]] || { anfs_warn "$name: not written (${out##*$'\n'})"; return 1; }
  fi
  REPLY="${f#"$CX_STORE_DIR"/}"
  (( rc == 0 )) || anfs_warn "$REPLY: written, not committed (${out##*$'\n'})"
  return 0
}
