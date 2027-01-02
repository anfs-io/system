#!/usr/bin/env bash
# dsm's context library (beret, 1z8u88k7lm: cxm's gather and render moved): a space's context,
# gathered with no AI, written as a record in its document store and rendered as CONTEXT.md beside
# its space.yml. Sourced by dsm (_context_lib) after its libraries; its commands are
# context/commands.sh's. The judgement (the summary at the top) is the context keeper's skill
# (skills/context-keeper), run by the routine routines/context between gather and render.
#
#   the space    dsm store list --json (each store's spaces): its directory, its document store,
#                its repos; its space.yml (followed to the source it is linked from)
#   the facts    dsm fact list --json with no --entry (what a space did in the window: commits,
#                items done and added, decisions, events, the items at its end and what waits on
#                the person); dsm document list --kind report (the latest report of
#                each entry: anfs/report's documents); the repos' files at HEAD (languages, manifests, the detectors' topics,
#                context/detectors.yml)
#   the record   records/<id>-<YYYY-MM-DD>tHHMM-<space>.md, a document of the kind the schema
#                anfs/context says dsm generates (context), its fields that kind's, read by
#                reflection (schema/reflect.sh), never a list of this file's; checked by the
#                schema's rules before dsm document create writes it; the facts and their digest in
#                the front matter, the rendering below; written only when the digest changed
#   CONTEXT.md   the latest record's rendering, cut to --max-lines, written only when it differs
#
# The bash floor.

# --- Time -------------------------------------------------------------------------------------

# Now, as epoch seconds (_DSM_NOW: tests, as the facts') into REPLY
_cx_now() { REPLY="${_DSM_NOW:-$EPOCHSECONDS}"; }

# <epoch> as ISO 8601 with the local zone (2026-12-23T09:00:00+08:00) into REPLY
_cx_iso() {
  local LC_ALL=C z
  printf -v REPLY '%(%Y-%m-%dT%H:%M:%S)T' "$1"
  printf -v z '%(%z)T' "$1"
  REPLY+="${z:0:3}:${z:3:2}"
}

# <epoch> as YYYY-MM-DDTHHMM, local, into REPLY
_cx_fmt_minute() { local LC_ALL=C; printf -v REPLY '%(%Y-%m-%dT%H%M)T' "$1"; }

# A duration (30m, 12h, 14d, 2w) as seconds into REPLY; 1 when it is none
_cx_secs() {
  [[ "$1" =~ ^([0-9]+)([mhdw])$ ]] || return 1
  local u
  case "${BASH_REMATCH[2]}" in m) u=60 ;; h) u=3600 ;; d) u=86400 ;; w) u=604800 ;; esac
  REPLY=$(( 10#${BASH_REMATCH[1]} * u ))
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
# CX_STORE_DIR, CX_STORE_ID (the store as a repository id), CX_STORE_LABEL, CX_SPACEYML (followed
# to its source), CX_SRCDIR (beside it: where CONTEXT.md goes), CX_SLUG (the path, / made -),
# CX_REPOS (JSON: the store's repos' directories), CX_REGISTER, CX_ABOVE (JSON), CX_SPACE_ID
_cx_space() {
  local spec="${1:-}"
  if [[ -n "$spec" ]]; then
    _cx_space_find "$spec" || anfs_fail_next 1 "dsm store list" "$spec: no installed space of that name"
  else
    _cx_space_find "" || cli_usage_err "which space? --space <space> (dsm store list), or run it in a space"
  fi
  _cx_space_row "$REPLY"
}

# The row of _CX_SPACES of space <spec> (a path, a space id, a name; empty: the current
# directory's, the deepest space whose directory holds it) into REPLY; 1 when there is none
_cx_space_find() {
  local spec="${1:-}" sp=""
  _cx_spaces_load
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  if [[ -n "$spec" ]]; then
    ! _ANFS_SPACE_OPT="" anfs_active_space --space "$spec" --quiet 2>/dev/null || sp="$_ANFS_ACTIVE_SPACE"
    REPLY=$(jq -c --arg s "$spec" --arg p "$sp" '(map(select(.space == $p or .space == $s)) | first) // (map(select(.space | split("/") | last == $s)) | if length == 1 then first else empty end) // empty' <<< "$_CX_SPACES")
  else
    REPLY=$(jq -c --arg h "$(pwd -P)/" 'map(select(.dir != null) | select(.dir as $d | $h | startswith(($d | rtrimstr("/")) + "/"))) | sort_by(.dir | length) | last // empty' <<< "$_CX_SPACES")
  fi
  [[ -n "$REPLY" ]]
}

# The globals of _cx_space from a row of _CX_SPACES
_cx_space_row() {
  local row="$1" store f t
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
      t=$(readlink -- "$f")
      [[ "$t" == /* ]] || t="${f%/*}/$t"
      f=$(cd -P -- "${t%/*}" && pwd -P)/${t##*/}
    done
  fi
  CX_SPACEYML="$f" CX_SRCDIR="${f%/*}"
  CX_SPACE_ID=$(yq -r '.id // ""' "$f" 2>/dev/null) || CX_SPACE_ID=""
}

# --- The schema: what a record is -----------------------------------------------------------------

# A record is a document (CX_TYPE) of the kind context (CX_KIND, anfs/context's), one the
# schemas' generated capability says dsm writes, its fields that kind's (CX_FIELDS, in the
# schema's order), read by reflection at the store (its store.yml's schemas), once a store. 69
# when its schemas are not in the catalog, or the store reads no kind context dsm generates
CX_TYPE=document CX_KIND=context
_cx_schema() {
  local dir="${1-$CX_STORE_DIR}" rc=0
  [[ "${_CX_SCHEMA_AT:-}" != "$dir/" ]] || return 0
  dsm_schema_load "$CX_TYPE" "$dir" || rc=$?
  (( rc == 0 )) || anfs_fail_next 69 "dsm schema list --store $CX_STORE_LABEL" "${DSM_SCHEMA_WHY:-the schemas of the store are not in the catalog}"
  dsm_schema_kinds "$CX_TYPE"
  [[ " $REPLY " == *" $CX_KIND "* ]] && dsm_schema_generated_by "$CX_TYPE" "$CX_KIND" && [[ "$REPLY" == dsm ]] ||
    anfs_fail_next 69 "dsm schema add $CX_STORE_LABEL anfs/context" "the store reads no kind $CX_KIND dsm generates (anfs/context's): a context record is one"
  dsm_schema_fields "$CX_TYPE" "$CX_KIND"; CX_FIELDS="$REPLY"
  _CX_SCHEMA_AT="$dir/"
}

# A record's front matter <json> by the schema's rules (dsm_schema_record_rules: its type and
# kind, the fields its kind has and requires, each value), one line each (level TAB field TAB
# message) into REPLY; 1 when one is an error. A key the kind has not is an error here (the
# schema's a warning: kept, never read): a record dsm gathers holds the schema's fields alone
_cx_record_rules() {
  local f rule lvl msg rc=0
  REPLY=""
  while IFS=$'\x1f' read -r f rule lvl msg; do
    [[ -n "$f" ]] || continue
    [[ "$rule" != field ]] || lvl=error
    REPLY+="${REPLY:+$'\n'}$lvl"$'\t'"$f"$'\t'"$msg"
    [[ "$lvl" != error ]] || rc=1
  done < <(dsm_schema_record_rules "$CX_TYPE" "$1")
  return "$rc"
}

# Whether a record's front matter <json> keeps the schema's rules, checked before dsm writes it;
# 1 with REPLY the failure's message, the first rule it breaks (dsm's own fault, never the
# space's: its caller exits 70)
_cx_record_check() {
  _cx_schema
  _cx_record_rules "$1" && return 0
  local first
  first=$(grep -m 1 $'^error\t' <<< "$REPLY")
  first="${first#*$'\t'}" first="${first#*$'\t'}"
  REPLY="$CX_SPACE: its record breaks the $CX_TYPE kind $CX_KIND: $first"
  return 1
}

# --- The records ----------------------------------------------------------------------------------

# The records of CX_SPACE in its store, oldest first, one path (relative to the store) a line:
# the store's documents of the kind (dsm document list --kind <kind>), this space's by name
_cx_records() {
  local f b re
  _cx_schema
  # <id>-<YYYY-MM-DD>t<HHMM>-<space>.md (a record of records/, its name its time: FORMAT.md 1)
  re="^([a-z0-9]{10}-)?([0-9]{4}-[0-9]{2}-[0-9]{2}[Tt][0-9]{4}-${CX_SLUG})\\.md$"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    b="${f##*/}"
    [[ "$b" =~ $re ]] || continue
    printf '%s\t%s\n' "${BASH_REMATCH[2],,}" "${f#"$CX_STORE_DIR"/}"
  done < <(cd "$CX_STORE_DIR" 2>/dev/null && dsm document list --kind "$CX_KIND" --json 2>/dev/null </dev/null |
    jq -r '.[] | .file // .path // empty' 2>/dev/null) | LC_ALL=C sort | cut -f2
}

# The latest record into CX_LAST (relative) and CX_LAST_FM (its front matter, JSON); 1 when none
_cx_last() {
  _cx_schema
  CX_LAST=$(_cx_records | tail -n 1) CX_LAST_FM='{}'
  [[ -n "$CX_LAST" ]] || return 1
  CX_LAST_FM=$(_cx_fm "$CX_STORE_DIR/$CX_LAST") || CX_LAST_FM='{}'
  [[ -n "$CX_LAST_FM" ]] || CX_LAST_FM='{}'
}

# A record's front matter as JSON on stdout (dsm show --front-matter)
_cx_fm() { (cd "$CX_STORE_DIR" && dsm show "$1" --front-matter 2>/dev/null </dev/null); }

# --- The facts ------------------------------------------------------------------------------------

# The detectors (context/detectors.yml), a line each: kind (lang|file) and its fields, a unit
# separator between them (a field may be empty)
_cx_detectors() {
  yq -o=json -I=0 '.' "$ANFS_DSM_LIB_HOME/context/detectors.yml" |
    jq -r '(.languages // {} | to_entries[] | ["lang", .key, .value] | join("\u001f")),
           (.detectors // [] | .[] | ["file", .file, (.contains // ""), (.topics | join(","))] | join("\u001f"))'
}

# One repo's composition, as a JSON object on stdout: <dir> (its files at HEAD)
_cx_repo_comp() {
  local dir="$1" kind a b c path n i tmp lmap="" re ok
  local -a globs=() contains=() topics=()
  local -A langs=()
  while IFS=$'\x1f' read -r kind a b c; do
    case "$kind" in
      lang) langs[$a]="$b" ;;
      file) globs+=("$a") contains+=("$b") topics+=("$c") ;;
    esac
  done < <(_cx_detectors)
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/dsm-context.XXXXXX")
  git -C "$dir" ls-tree -r --name-only HEAD > "$tmp/files" 2>/dev/null || : > "$tmp/files"
  # languages: files by extension
  for a in "${!langs[@]}"; do lmap+="$a=${langs[$a]} "; done
  awk -v map="$lmap" 'BEGIN { n = split(map, kv, " "); for (i = 1; i <= n; i++) { split(kv[i], p, "="); L[p[1]] = p[2] } }
    { b = $0; sub(/.*\//, "", b); if (b !~ /\./) next; e = b; sub(/.*\./, "", e); if (e in L) C[L[e]]++ }
    END { for (l in C) printf "%s\t%d\n", l, C[l] }' "$tmp/files" > "$tmp/langs"
  # manifests and topics: each detector's file name (a glob) at any depth, its contains: read in
  # at most 20 of them
  : > "$tmp/hits"
  for i in "${!globs[@]}"; do
    re="${globs[$i]}"
    re="${re//./\\.}"; re="${re//\*/.*}"; re="${re//\?/.}"
    awk -v re="^${re}\$" '{ b = $0; sub(/.*\//, "", b); if (b ~ re) print }' "$tmp/files" | head -n 20 > "$tmp/m"
    [[ -s "$tmp/m" ]] || continue
    if [[ -n "${contains[$i]}" ]]; then
      ok=false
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
# the settings CX_DEF's ({since, repos, events})
_cx_facts() {
  local start="$1" end="$2" s e tmp repos why
  _cx_iso "$start"; s="$REPLY"
  _cx_iso "$end"; e="$REPLY"
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/dsm-context.XXXXXX")
  repos=$(jq -r '.repos | if type == "array" then join(",") else "" end' <<< "$CX_DEF")
  # what the space did in the window: dsm fact list with no --entry (rsm's activity, moved)
  local -a fa=(fact list --json --store "$CX_STORE_LABEL" --since "$s" --until "$e")
  [[ -z "$repos" ]] || fa+=(--repos "$repos")
  if ! (cd "$CX_STORE_DIR" && dsm "${fa[@]}") > "$tmp/activity.json" 2> "$tmp/err" </dev/null; then
    why=$(tail -n 1 "$tmp/err")
    rm -rf -- "$tmp"
    anfs_fail 1 "$CX_SPACE: dsm fact list failed${why:+: $why}"
  fi
  # the reports (the store's documents of kind report, anfs/report's), their front matter each with
  # its id, the latest of each entry
  { dsm document list "$CX_STORE_DIR" --kind report --front-matter --json </dev/null 2>/dev/null |
      jq -c 'map((.fields // {}) + {id:(.fields.id // (.path | sub("^.*/"; "") | sub("-.*$"; "")))})' > "$tmp/reports.json"; } 2>/dev/null ||
    echo '[]' > "$tmp/reports.json"
  jq -e 'type == "array"' "$tmp/reports.json" >/dev/null 2>&1 || echo '[]' > "$tmp/reports.json"
  _cx_composition > "$tmp/comp.json"
  jq -n --slurpfile a "$tmp/activity.json" --slurpfile r "$tmp/reports.json" \
    --slurpfile c "$tmp/comp.json" --argjson def "$CX_DEF" --arg s "$s" --arg e "$e" '
    # the items at the window'"'"'s end (the facts'"'"' items), what waits on the person (their waits)
    $a[0] as $A | ($A.items // {}) as $items | ($items | [.[]]) as $I |
    ($I | map(select(.state != "done" and .state != "dropped"))) as $open |
    ($open | map({key:.id, value:true}) | from_entries) as $isopen |
    {
      window:{from:{at:$s}, to:{at:$e, commits:($A.sources | map(select(.head != null) | {key:.repo, value:.head}) | from_entries)}},
      facts:{
        store:{
          open:($open | length),
          states:($open | group_by(.state) | map({key:.[0].state, value:length}) | from_entries),
          needs_person:($A.waits // [] | map(select($isopen[.id] // false)) | unique_by(.id) | .[0:10] | map({id, title:($items[.id].title // null)})),
          recent:($A.docs.items_added // [] | map(select($isopen[.id] // false)) | reverse | .[0:5] | map({id, title, state:($items[.id].state // null)})),
          done:($A.docs.items_closed // [] | map(select(.state == "done") | .id)),
          dropped:($A.docs.items_closed // [] | map(select(.state == "dropped") | .id)),
          added:($A.docs.items_added // [] | map({id, title})),
          decisions:($A.docs.decisions // [] | .[0:10] | map({file, text:(.text // "" | sub("^#+ *"; "") | .[0:140])}))
        },
        activity:(
          # the context'"'"'s own commits (its records, CONTEXT.md) are not the space'"'"'s activity
          ($A.commits | map(select((.files // []) as $f | ($f | length) == 0 or
             ($f | all(test("(^|/)([a-z0-9]{10}-)?[0-9]{4}-[0-9]{2}-[0-9]{2}[Tt][0-9]{4}-[^/]*[.]md$") or . == "CONTEXT.md" or endswith("/CONTEXT.md")) | not)))) as $C |
          {repos:($C | group_by(.repo) | map({repo:.[0].repo, commits:length})),
           items:($C | map(select(.group != null)) | group_by(.group) |
                  map({id:.[0].group, title:($A.items[.[0].group].title // null), commits:length}) | sort_by(-.commits, .id) | .[0:10]),
           untrailered:($C | map(select(.trailer == null)) | length)}),
        events:($A.events.counts // {} | if ($def.events | length) > 0 then with_entries(select(.key as $k | $def.events | index([$k]))) else . end),
        composition:$c[0],
        reports:($r[0] | map(select(.entry != null)) | sort_by(.window_to_at // "") | group_by(.entry) |
                 map(last | {entry, id, name:(.title // .name // null), end:(.window_to_at // null),
                             findings:(.findings_count // null), coverage:(.coverage // null)}))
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

# AGENTS.md's first paragraph (beside space.yml), the summary when none is written yet, on stdout;
# nothing when there is none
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
(if ($F.reports | length) > 0 then "## Reports", "", list($F.reports; "- \(.entry): \(.name // "report") (\(.id))\(if .findings then " (" + (.findings | tostring) + " findings)" else "" end)"), "" else empty end),
"## How work is done here",
"",
"- Work is written down in the document store \($R.store) (dsm list, dsm show <id>); a commit for an item carries the trailer Dsm-Item: <id>.",
(if ($R.x_repos | length) > 0 then "- Its repos: " + ($R.x_repos | join(", ")) + "." else empty end),
(if ($R.x_above | length) > 0 then "- Above it, read with it: " + ($R.x_above | join(", ")) + "." else empty end),
(if ($R.x_register // "") != "" then "- What is in force: dsm notice list --in-force (the register, \($R.x_register))." else empty end)
'

# The front matter of a record, JSON on stdout: <window+facts json> <digest> <summary json>
# <epoch>. Its values are what dsm gathered, its keys the schema's: type and kind first, then
# each field of the kind with a value, in the schema's order (_cx_record_check: a value of a field
# the kind has not is refused)
_cx_record_fm() {
  local wf="$1" digest="$2" summary="$3" now="$4" iso
  _cx_iso "$now"; iso="$REPLY"
  _cx_schema
  jq -c --arg sp "$CX_SPACE" --arg sid "$CX_SPACE_ID" --arg st "$CX_STORE_ID" --argjson def "$CX_DEF" \
    --arg d "$digest" --arg at "$iso" --argjson epoch "$now" --argjson sum "$summary" '
    .facts as $F |
    {title:"Context of \($sp)",
     description:"\($sp): \($F.store.open) open (\($F.store.needs_person | length) for the person), \($F.activity.repos | map(.commits) | add // 0) commits in the window\(if ($F.composition.languages // {} | length) > 0 then ", " + ($F.composition.languages | keys_unsorted | .[0:3] | join(", ")) else "" end)",
     created_at:$at, generated:{by:"dsm", at:$at, epoch:$epoch},
     space:$sp, store:$st, definition:$def,
     space_id:(if ($sid | length) > 0 then $sid else null end),
     window, digest:$d, summary:$sum, facts:$F}' <<< "$wf" | _cx_record_keys
}

# The values on stdin (JSON, a key each) as a record's front matter, on stdout: {type, kind}, then
# the schema's fields of the kind in its order, those with a value (none: left out); a key that
# is no field of the kind kept last, for _cx_record_check to refuse
_cx_record_keys() {
  jq -c --arg t "$CX_TYPE" --arg k "$CX_KIND" --arg fields "$CX_FIELDS" '
    with_entries(select(.value != null)) as $v | ($fields | split(" ") | map(select(. != "type" and . != "kind"))) as $f |
    {type:$t, kind:$k} + ([$f[] as $x | select($v | has($x)) | {key:$x, value:$v[$x]}] | from_entries)
      + ($v | with_entries(select(.key as $x | ($f | index([$x])) == null and $x != "type" and $x != "kind")))'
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

# CONTEXT.md's text on stdout: <record front matter json> <record path> <max lines>
_cx_context_md() {
  local fm="$1" rel="$2" max="$3" body n
  body=$(_cx_body "$fm")
  printf '<!-- Written by dsm from %s:%s (dsm context render); not edited by hand: the rules are in AGENTS.md. -->\n\n' "$CX_STORE_ID" "$rel"
  n=$(wc -l <<< "$body" | tr -d ' ')
  if (( n + 2 > max )); then
    head -n $(( max - 3 )) <<< "$body"
    printf '\n(cut at %s lines: dsm context show --space %s has the rest)\n' "$max" "$CX_SPACE"
  else
    printf '%s\n' "$body"
  fi
}

# --- Writing --------------------------------------------------------------------------------------

# Write a record, <name> its file at its kind's home, from <doc> (front matter and body),
# committed with <message> (dsm document create --kind <kind> --from -: a record a commit, as dsm's
# writes are). Its path (relative to the store) into REPLY; a warning when the commit is refused
# (the file left as written), 1 when dsm wrote nothing
_cx_store_write() {
  local name="$1" doc="$2" msg="$3" out rc=0 f
  out=$(cd "$CX_STORE_DIR" && ANFS_ACTOR=process:dsm dsm document create --kind "$CX_KIND" --name "$name" --replace \
    --from - --commit -m "$msg" --json <<< "$doc" 2>&1) || rc=$?
  f=$(jq -r '.result.path // empty' <<< "${out##*$'\n'}" 2>/dev/null) || f=""
  if [[ -z "$f" ]]; then
    f=$(cd "$CX_STORE_DIR" && dsm document list --kind "$CX_KIND" --json 2>/dev/null </dev/null | jq -r --arg n "$name" '.[] | (.file // .path // empty) | select(endswith("/" + $n) or endswith("-" + $n))' 2>/dev/null | head -n 1) || f=""
    [[ -n "$f" ]] || { anfs_warn "$name: not written (${out##*$'\n'})"; return 1; }
  fi
  REPLY="${f#"$CX_STORE_DIR"/}"
  (( rc == 0 )) || anfs_warn "$REPLY: written, not committed (${out##*$'\n'})"
  return 0
}
