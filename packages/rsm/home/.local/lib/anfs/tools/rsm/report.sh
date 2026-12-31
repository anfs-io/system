#!/usr/bin/env bash
# rsm's reports: the definitions (a source's report-definitions/<name>/report.md), a space's
# entries (space.yml's rsm.reports), the reconcile of the facts (facts.sh) into findings and
# counted scores, the narrative, the checks (report validate's) and the record written to the
# space's docs store (Quire's document of kind report, read by reflection through core's
# lib/anfs/quire.sh: its fields in their order, each value checked before it is written; scholar,
# anfs-9w5zq; treasure, anfs-ax51s). Sourced by rsm after facts.sh. The bash floor.
#
#   definition  report-definitions/<name>/report.md: front matter (its settings, below) and a
#               body (what the narrative is told: the reader, the sections). Found in the sources
#               by priority (resolve.sh: anfs_find report-definitions <name>), the
#               highest-priority source's winning
#   entry       one of space.yml's rsm.reports [{name, report, ...}]: a definition run in the
#               space, any of its settings given again (the entry's win). A name no entry has, but
#               a definition has, is that definition with its own settings
#   report      a record of the store (dsm record create --type reports: its id the store's, its
#               file where the kind's place: says), read through dsm record list --type reports
#
# The settings, a definition's front matter or an entry's keys (RS_SETTINGS: each with its
# default):
#   title        the report's title (default: its name)
#   audience     the seat it is written for, a role (default owner: the space's owner)
#   reads        what it reads: [space] (the space's records and repos), [subspaces] (the
#                reports of the spaces below, through dsm), or both (default [space])
#   checks       the checks of the narrative: trace (every commit, version and item it names is
#                in the facts), internals (no tool, path, address, host, commit, version or id),
#                percent (no percentages) (default [trace])
#   waits        none: the report goes out listing its findings; blocking: not written while a
#                blocking finding is open; all: not while any is (default none)
#   since        the start of the first window, when the store has no report of the entry
#                (default 7d)
#   appendix     what rsm adds below the narrative: findings (each finding), counts (their
#                counts only), none (default findings)
#   severity     a finding's weight by its check, blocking or minor (default: claim blocking,
#                untrailered, unknown-item, undocumented and silent minor)
#   repos        (an entry's) the repos it reads, by name: the space's (its tree and
#                source: entries) narrowed to these (default all, and the store); narrowed
#                to code repos, its items are theirs: those whose commits touch them, or
#                whose repo_names name one (anfs-5a2ey). fact list's and run's --repos
#                give them instead
#   subspaces    (an entry's) the spaces below it reads, by name (default all)
#   subspace_report  the definition whose reports a rollup reads in the subspaces (default any)
#   schedule     when the entry is due (lib/anfs/schedule.sh: daily 06:00, weekly mon 06:00, every 6h):
#                rsm run --due, which anfsd runs (rsm's meta.schedule)

RS_KIND=report-definitions RS_MARKER=report.md RS_TYPE=reports
# shellcheck disable=SC2016
RS_DEFAULTS='{"audience":"owner","reads":["space"],"checks":["trace"],"waits":"none","since":"7d","appendix":"findings",
  "severity":{"claim":"blocking","untrailered":"minor","unknown-item":"minor","undocumented":"minor","silent":"minor"}}'
RS_SETTINGS="title audience reads checks waits since appendix severity repos subspaces subspace_report schedule description"

# --- Definitions -----------------------------------------------------------------------------

# The sources' report-definitions/, once
_rs_catalog() {
  [[ -z "${_RS_CATALOG:-}" ]] || return 0
  anfs_sources "$RS_KIND"
  _RS_CATALOG=1
}

# Every definition, a line each: <name> TAB <source> TAB <dir> TAB <shadowed: true|false>
_rs_defs() {
  local id src name d
  local -A seen=()
  _rs_catalog
  while IFS= read -r id; do
    src="${id%%/*}" name="${id#*/}"
    d=$(anfs_source_kdir "$src")/"$name"
    if [[ -n "${seen[$name]:-}" ]]; then printf '%s\t%s\t%s\ttrue\n' "$name" "$src" "$d"
    else seen[$name]=1; printf '%s\t%s\t%s\tfalse\n' "$name" "$src" "$d"; fi
  done < <(_ANFS_RESOLVE_MARKER="$RS_MARKER" anfs_list "$RS_KIND")
}

# Definition <name> (or <source>/<name>) into RD_NAME, RD_SOURCE, RD_DIR, RD_FILE, RD_JSON (its
# front matter as JSON), RD_SHADOWS (the sources it shadows); 1 when no source has it
_rs_def() {
  local m line
  RD_NAME="" RD_SOURCE="" RD_DIR="" RD_FILE="" RD_JSON="{}" RD_SHADOWS=()
  [[ "$1" =~ ^([a-z0-9][a-z0-9._-]*/)?[a-z0-9][a-z0-9._-]*$ ]] || return 1
  _rs_catalog
  m=$(_ANFS_RESOLVE_MARKER="$RS_MARKER" _ANFS_NAME_NEST=false anfs_find "$RS_KIND" "$1") || return 1
  line="${m%%$'\n'*}"
  RD_SOURCE=$(cut -f2 <<< "$line") RD_DIR=$(cut -f3 <<< "$line")
  RD_NAME="${1#*/}" RD_FILE="$RD_DIR/$RS_MARKER"
  while IFS=$'\t' read -r _ src _; do RD_SHADOWS+=("$src"); done < <(tail -n +2 <<< "$m")
  RD_JSON=$(_rs_frontmatter "$RD_FILE") ||
    anfs_fail_next 1 "rsm definition validate $1" "$(anfs_display "$RD_FILE"): its front matter is not YAML"
}

# Definition <name> (or <source>/<name>)'s file, its front matter not read (_rs_def stops on one
# that does not parse; definition validate says so): RD_FILE, and its id into REPLY; 1 when no source
# has it
_rs_def_file() {
  local m line
  [[ "$1" =~ ^([a-z0-9][a-z0-9._-]*/)?[a-z0-9][a-z0-9._-]*$ ]] || return 1
  _rs_catalog
  m=$(_ANFS_RESOLVE_MARKER="$RS_MARKER" _ANFS_NAME_NEST=false anfs_find "$RS_KIND" "$1") || return 1
  line="${m%%$'\n'*}"
  RD_FILE="$(cut -f3 <<< "$line")/$RS_MARKER"
  REPLY="$(cut -f2 <<< "$line")/${1#*/}"
}

# The definition at path <arg> (its directory, or its report.md): RD_FILE, and its id into REPLY:
# <source>/<name> when the directory is in a source's report-definitions/ (in validate's tree, --staged and
# --at: where the repository has it), else the path. 1, and a fail row, when it has no report.md
_rs_report_at() {
  local arg="${1/#\~/$HOME}" dir real j kd
  if [[ -f "$arg" && "${arg##*/}" == "$RS_MARKER" ]]; then dir="${arg%/*}"; else dir="${arg%/}"; fi
  if [[ ! -f "$dir/$RS_MARKER" ]]; then
    anfs_finding "$1" definition fail "no $RS_MARKER: a report definition is report-definitions/<name>/$RS_MARKER" fix="rsm definition list"
    return 1
  fi
  dir=$(cd -P -- "$dir" && pwd -P)
  real="$dir" RD_FILE="$dir/$RS_MARKER" REPLY="$dir"
  [[ -z "${_ANFS_VALIDATE_TREE:-}" || "$dir" != "$_ANFS_VALIDATE_TREE"/* ]] || real="$ANFS_VALIDATE_REAL${dir#"$_ANFS_VALIDATE_TREE"}"
  _rs_catalog
  for j in "${!ANFS_SRC_NAMES[@]}"; do
    kd=$(cd -P -- "${ANFS_SRC_KDIRS[$j]}" 2>/dev/null && pwd -P) || continue
    [[ "$kd" == "${real%/*}" ]] || continue
    REPLY="${ANFS_SRC_NAMES[$j]}/${real##*/}"
    break
  done
}

# <file>'s front matter as JSON on stdout ({} with none); 1 when it is not YAML
_rs_frontmatter() {
  local out
  if [[ "$(head -n 1 "$1" 2>/dev/null)" != --- ]]; then echo '{}'; return 0; fi
  out=$(yq --front-matter=extract -o=json -I=0 '. // {}' "$1" 2>/dev/null) || return 1
  [[ "$out" == "{"* ]] || return 1
  printf '%s\n' "$out"
}

# <file>'s body (below its front matter) on stdout: a definition of rsm's own (its report.md, a draft)
_rs_body_of() {
  awk 'NR == 1 && /^---[ \t]*$/ { fm = 1; next } fm && /^---[ \t]*$/ { fm = 0; next } !fm' "$1"
}

# A written report's body on stdout, as dsm gives it (dsm show --json's body: a record of the
# store at <dir> is dsm's, its body read through it, never its file: anfs-860hm Q10); <id> its id.
# 1 when dsm cannot read it
_rs_report_body() {
  local dir="$1" id="$2" out
  out=$(dsm show "$id" --source "$dir" --json </dev/null 2>/dev/null) || return 1
  jq -r '.body // ""' <<< "$out"
}

# --- Entries ----------------------------------------------------------------------------------

# The store's space's rsm.reports entries (its space.yml's rsm: block: the file dsm store show names)
# as a JSON array on stdout ([] with none); a usage error when the key is not a list of maps with a
# name
_rs_entries() {
  local f="$RS_FILE" out
  [[ -f "$f" ]] || { echo '[]'; return 0; }
  out=$(yq -o=json -I=0 '.rsm.reports // []' "$f" 2>/dev/null) || anfs_fail 1 "$(anfs_display "$f"): not YAML"
  jq -e 'type == "array" and all(.[]; type == "object" and ((.name // "") | type == "string" and length > 0))' <<< "$out" >/dev/null ||
    anfs_fail 1 "$(anfs_display "$f"): rsm.reports is a list of {name, report, ...} (rsm help reports)"
  printf '%s\n' "$out"
}

# Entry <name> of the store in use into RE_NAME, RE_JSON (the entry), RS_EFF (the settings in
# effect: the defaults, the definition's, the entry's; report_definition the definition's id,
# <source>/<name>), with the definition's (_rs_def); 1 when the space has no such entry and no
# source such a definition
_rs_entry() {
  local name="$1" entries entry report
  entries=$(_rs_entries)
  entry=$(jq -c --arg n "$name" 'map(select(.name == $n)) | first // empty' <<< "$entries")
  if [[ -n "$entry" ]]; then
    report=$(jq -r '.report // .name' <<< "$entry")
  else
    entry=$(jq -cn --arg n "$name" '{name:$n}') report="$name"
  fi
  if ! _rs_def "$report"; then
    if jq -e --arg n "$name" 'any(.[]; .name == $n)' <<< "$entries" >/dev/null; then
      anfs_fail_next "$EX_NOTFOUND" "rsm definition list" "$name: its report definition $report is in no source"
    fi
    return 1
  fi
  RE_NAME="$name" RE_JSON="$entry"
  RS_EFF=$(jq -cn --argjson d "$RS_DEFAULTS" --argjson f "$RD_JSON" --argjson e "$entry" --arg n "$RD_NAME" --arg src "$RD_SOURCE" --arg keys "$RS_SETTINGS" '
    ($keys | split(" ")) as $k |
    ($d + ($f | with_entries(select(.key as $x | $k | index([$x])))) + ($e | with_entries(select(.key as $x | $k | index([$x]))))) as $s |
    $s + {severity:($d.severity + ($f.severity // {}) + ($e.severity // {})), report:$n, report_definition:"\($src)/\($n)", title:($s.title // $n),
          reads:($s.reads | if type == "string" then [.] else . end), checks:($s.checks | if type == "string" then [.] else . end)}')
  jq -e '(.reads | all(. == "space" or . == "subspaces")) and (.checks | all(. == "trace" or . == "internals" or . == "percent"))
         and (.waits | IN("none","blocking","all")) and (.appendix | IN("findings","counts","none"))
         and (.severity | all(.[]; IN("blocking","minor")))' <<< "$RS_EFF" >/dev/null ||
    anfs_fail_next 1 "rsm definition validate $report" "$name: a setting is not one rsm reads (rsm help reports): $(jq -c '{reads, checks, waits, appendix, severity}' <<< "$RS_EFF")"
}

# --- The store and the window ------------------------------------------------------------------

# The stores dsm finds (dsm store list --json), once a process, into RS_STORES
_rs_stores() {
  [[ -z "${RS_STORES:-}" ]] || return 0
  RS_STORES=$(dsm store list --json </dev/null) || anfs_fail 1 "dsm store list failed"
  [[ -n "$RS_STORES" ]] || RS_STORES='[]'
}

# The store a report is for, in use (_rs_use): --store's (any of its names: its id, its
# repository id, its label) or --space's, else the current directory's, else the only one; dsm
# store show says which, and what it is
_rs_store() {
  local name="${CLI_OPT[store]:-}" out n
  local -a how=()
  [[ -z "$name" || -z "${CLI_OPT[space]:-}" ]] || cli_usage_err "give --store or --space, not both"
  if [[ -n "$name" ]]; then how=("$name")
  elif [[ -n "${CLI_OPT[space]:-}" ]]; then how=(--space "${CLI_OPT[space]}")
  fi
  if [[ ${#how[@]} -gt 0 ]]; then
    out=$(dsm store show "${how[@]}" --json </dev/null 2>/dev/null) ||
      anfs_fail_next "$EX_NOTFOUND" "dsm store list" "${name:-${CLI_OPT[space]}}: no such store"
  elif ! out=$(dsm store show --json </dev/null 2>/dev/null); then
    _rs_stores
    n=$(jq '[.[] | select(.kind != "register")] | length' <<< "$RS_STORES")
    [[ $n -eq 1 ]] || {
      [[ $n -eq 0 ]] && anfs_fail_next 69 "dsm store list" "no document store here: a report is of a space's document store"
      cli_usage_err "which store? --store STORE or --space (dsm store list)"
    }
    out=$(dsm store show "$(jq -r '.[] | select(.kind != "register") | .store' <<< "$RS_STORES")" --json </dev/null) ||
      anfs_fail 1 "dsm store show failed"
  fi
  _rs_use "$out"
}

# The store <json> (dsm store show --json's) in use: RS_JSON, _RS_NAME (its label), _RS_SPACE,
# RS_SID (its repository's id), RS_STORE_ID (the store's id: a report's store_id), RS_PREFIX,
# RS_FILE (its space's space.yml), RS_DIR (its directory, canonical), RS_ID_PAT (the id grammar, dsm's)
_rs_use() {
  local d
  RS_JSON="$1"
  { IFS= read -r _RS_NAME; IFS= read -r _RS_SPACE; IFS= read -r RS_SID; IFS= read -r RS_STORE_ID; IFS= read -r RS_PREFIX; IFS= read -r RS_FILE; IFS= read -r d; IFS= read -r RS_ID_PAT; } < <(
    jq -r '.store, (.space // ""), (.source.id // ""), (.id // ""), (.prefix // ""), (.file // ""), (.source.path // ""), (.id_pattern // "")' <<< "$1")
  [[ -n "$d" && -d "$d" ]] || anfs_fail 1 "store ${_RS_NAME:-?}: its directory is not here"
  # the id grammar, the store engine's one definition (its id_pattern, anchored: anfs-89xei)
  [[ "$RS_ID_PAT" == ^*$ ]] || anfs_fail 1 "store ${_RS_NAME:-?}: dsm gives no id grammar (store show's id_pattern): ppm install anfs/dsm"
  RS_ID_PAT="${RS_ID_PAT#^}" RS_ID_PAT="${RS_ID_PAT%$}"
  RS_DIR=$(cd -P -- "$d" && pwd -P)
}

# Quire's document type, its kind report, once a process (core's anfs_quire_load document, the
# store's model over it: what a report means, every tool that keeps a kind reads Quire through the
# library, never its files): RS_FIELDS (the kind's fields, in order). The kind is generated by
# rsm (Quire's capability generated): a Quire whose report is another tool's is refused
RS_QTYPE=document RS_QKIND=report
_rs_quire() {
  [[ -z "${RS_FIELDS:-}" ]] || return 0
  declare -F anfs_quire_load >/dev/null || source "$_ANFS_LIB_DIR/quire.sh"
  local rc=0
  anfs_quire_load "$RS_QTYPE" "${RS_DIR:-}" || rc=$?
  (( rc == 0 )) || anfs_fail 69 "${ANFS_QUIRE_WHY:-quire show $RS_QTYPE failed}"
  anfs_quire_kinds "$RS_QTYPE"
  [[ " $REPLY " == *" $RS_QKIND "* ]] || anfs_fail 69 "Quire's $RS_QTYPE type has no kind $RS_QKIND: ppm install anfs/quire"
  anfs_quire_generated_by "$RS_QTYPE" "$RS_QKIND" && [[ "$REPLY" == rsm ]] ||
    anfs_fail 69 "Quire's $RS_QKIND is not generated by rsm (its generated capability): ppm install anfs/quire"
  anfs_quire_fields "$RS_QTYPE" "$RS_QKIND"
  RS_FIELDS="$REPLY"
}

# A field's shape, by reflection, into REPLY: value (a string), list (a list of strings: ids,
# paths), number (a count, a score), "" (a map, or a list of maps: shown as rsm shows them)
_rs_shape() {
  anfs_quire_attr "$RS_QTYPE" "$1" type
  case "$REPLY" in
    string) REPLY=value ;;
    integer|number|oneOf) REPLY=number ;;
    array) anfs_quire_attr "$RS_QTYPE" "$1" items; [[ "$REPLY" == string ]] && REPLY=list || REPLY="" ;;
    *) REPLY="" ;;
  esac
}

# A report's front matter <JSON> against Quire (core's anfs_quire_record_rules: its type and
# kind, the fields its kind has and requires, each value), a line each: field US rule US level
# (error, warning) US message. A report written before Quire 3 (type: report) is checked as moved,
# and a line says so (rsm migrate moves the store's)
_rs_rules() {
  local fm="$1"
  _rs_quire
  if [[ "$(jq -r '.type // "" | tostring' <<< "$fm")" == report ]]; then
    printf 'type\x1ftype\x1fwarning\x1ftype: report is Quire 2'"'"'s: a report is type: document, kind: report (rsm migrate moves the store'"'"'s)\n'
    fm=$(jq -c '.type = "document" | .kind = (.kind // "report")' <<< "$fm")
  fi
  anfs_quire_record_rules "$RS_QTYPE" "$fm"
  if [[ "$(jq -r '.kind // "" | tostring' <<< "$fm")" != "$RS_QKIND" ]]; then
    printf 'kind\x1fkind\x1ferror\x1fkind: %s in reports/: a report is kind: report\n' "$(jq -r '.kind // "none" | tostring' <<< "$fm")"
  fi
}

# Where the store keeps reports, relative (the kind's files: in the kinds register, rsm's own
# declaration), into REPLY: dsm's code writes them there, rsm's names no path of them
_rs_records_dir() {
  local g
  anfs_kinds_load
  read -r g _ <<< "${ANFS_KIND_FILES[$RS_TYPE]:-}"
  [[ -n "$g" ]] || anfs_fail 69 "the kinds register has no $RS_TYPE: install anfs/rsm again (ppm install anfs/rsm)"
  REPLY="${g%/*}"
}

# jq: a report's name, derived, never stored (Quire's report: its title, then the day of
# generated.at, else created_at): "Release notes, 2026-12-29"
# shellcheck disable=SC2016
_RS_JQ_NAME='(.title // "") as $t | (((.generated.at // .created_at // "") | tostring)[0:10]) as $d
  | [$t, $d] | map(select(. != "")) | join(", ")'

# The slug of a report's file: its derived name's (dsm's slug rule makes it: release-notes-2026-12-29)
_rs_slug() {
  local s="${1,,}"
  s=$(LC_ALL=C sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' <<< "$s")
  REPLY="${s:-report}"
}

# The documents of store directory <dir> (dsm doc list --all --front-matter --json: each one's path,
# type, attachment and front matter) into RS_DOCS[<dir>] ([] when dsm reads none), once a process
# each: a caller loads it before a subshell reads it (_rs_written in $(...))
declare -gA RS_DOCS=()
_rs_docs() {
  local dir="$1"
  [[ -z "${RS_DOCS[$dir]:-}" ]] || return 0
  RS_DOCS[$dir]=$(dsm doc list --all --front-matter --json "$dir" </dev/null 2>/dev/null) || RS_DOCS[$dir]='[]'
  [[ -n "${RS_DOCS[$dir]}" ]] || RS_DOCS[$dir]='[]'
}

# The reports of store directory <dir> (dsm record list --type reports --json: each one's id, path,
# url and fields, the index's: a scalar's text, a map's flattened) into RS_RECORDS[<dir>] ([] when
# dsm reads none), once a process each, as RS_DOCS
declare -gA RS_RECORDS=()
_rs_records() {
  local dir="$1"
  [[ -z "${RS_RECORDS[$dir]:-}" ]] || return 0
  RS_RECORDS[$dir]=$(dsm record list "$dir" --type "$RS_TYPE" --json </dev/null 2>/dev/null) || RS_RECORDS[$dir]='[]'
  [[ -n "${RS_RECORDS[$dir]}" ]] || RS_RECORDS[$dir]='[]'
}

# Report <id> of store directory <dir>: its front matter whole, as JSON on stdout (its text as
# dsm gives it, dsm show --text: the fields are rsm's, their maps and numbers as written); 1 when
# dsm cannot read it or it is not YAML
_rs_fields() {
  local dir="$1" id="$2" text
  text=$(dsm show "$id" --text --source "$dir" </dev/null 2>/dev/null) || return 1
  [[ "${text%%$'\n'*}" == --- ]] || { echo '{}'; return 0; }
  yq --front-matter=extract -o=json -I=0 '. // {}' <<< "$text" 2>/dev/null
}

# A report of _rs_written's (<json>, of store directory <dir>), its fm its front matter whole
_rs_full() {
  local fm
  fm=$(_rs_fields "$1" "$(jq -r .id <<< "$2")") || { printf '%s\n' "$2"; return 0; }
  # as files to jq, never as arguments: a release's report is past ARG_MAX
  printf '%s\n%s\n' "$2" "$fm" | jq -cs '.[0] + {fm:.[1]}'
}

# The reports rsm wrote in store directory <dir>, of entry <name> (every one: ""), a JSON object
# a line ({id, file, url, fm: its fields, the index's: _rs_full has them whole}), oldest first (by
# the window's end): the store's reports whose fields have a window
_rs_written() {
  local dir="$1" name="${2:-}"
  _rs_records "$dir"
  jq -c --arg n "$name" '.[] | {id, file:.path, url:(.url // ""), fm:(.fields // {})} |
    select((.fm.window_to_at // null) != null and ($n == "" or .fm.entry == $n))' <<< "${RS_RECORDS[$dir]}" |
    jq -cs 'sort_by(.fm.window_to_at)[]'
}

# Report <ref> of the store in use (its id, or its path) into RR_ID, RR_PATH, RR_URL, RR_FM (its
# fields as JSON); 1 when the store has none
_rs_record() {
  local ref="$1" row p
  _rs_records "$RS_DIR"
  p="$ref"
  [[ "$p" != "~"/* ]] || p="$HOME/${p#"~"/}"
  [[ "$p" != /* && "$p" != */* ]] || { [[ "$p" == /* ]] || p="$PWD/$p"; }
  [[ ! -f "$p" ]] || p="$(cd -P -- "$(dirname -- "$p")" && pwd -P)/${p##*/}"
  row=$(jq -c --arg r "$ref" --arg p "$p" 'map(select(.id == $r or .path == $p)) | first // empty' <<< "${RS_RECORDS[$RS_DIR]}")
  [[ -n "$row" ]] || return 1
  { IFS= read -r RR_ID; IFS= read -r RR_PATH; IFS= read -r RR_URL; } < <(jq -r '.id, .path, (.url // "")' <<< "$row")
  RR_FM=$(_rs_fields "$RS_DIR" "$RR_ID") || RR_FM=$(jq -c '.fields // {}' <<< "$row")
}

# The window of entry RE_NAME into RS_START, RS_END, RS_FROM (the commits the last report read up
# to, {label: sha}) and RS_PREV (the last report: {id, file, fm}; "" with none): --since/--until's,
# else the last report's end → now, else the setting since's → now
_rs_window() {
  local since="${CLI_OPT[since]:-}" until="${CLI_OPT[until]:-}" last
  RS_FROM="{}" RS_PREV=""
  if [[ -n "$until" ]]; then
    _rs_when "$until" || cli_usage_err "--until $until: not a time (now, 2d, 2026-12-15, 2026-12-15 13:05 +08)"
    RS_END="$REPLY"
  else
    _rs_now; RS_END=$(( REPLY - REPLY % 60 ))
  fi
  _rs_records "$RS_DIR"
  last=$(_rs_written "$RS_DIR" "$RE_NAME" | tail -n 1)
  [[ -z "$last" ]] || { last=$(_rs_full "$RS_DIR" "$last"); RS_PREV="$last"; }
  if [[ -n "$since" ]]; then
    _rs_when "$since" || cli_usage_err "--since $since: not a time (now, 2d, 2026-12-15, 2026-12-15 13:05 +08)"
    RS_START="$REPLY"
  elif [[ -n "$last" ]]; then
    _rs_when "$(jq -r '.fm.window_to_at' <<< "$last")" || anfs_fail 1 "$(jq -r .file <<< "$last"): its window_to_at is not a time"
    RS_START="$REPLY"
    RS_FROM=$(jq -c '.fm.window_to_commits // {}' <<< "$last")
  else
    local s
    s=$(jq -r '.since' <<< "$RS_EFF")
    _rs_when "$s" || anfs_fail 1 "$RE_NAME: since: $s is not a time (7d, 2026-12-15)"
    RS_START="$REPLY"
  fi
  (( RS_START < RS_END )) || anfs_fail 64 "the window is empty: its start is not before its end"
}

# --- Subspaces (a rollup's) ---------------------------------------------------------------------

# The reports of the spaces below the store in use in [<start>, <end>], as a JSON array on stdout:
# each child space's store (the stores whose up is it: dsm store list), its space, its id, and
# the reports it wrote whose window ended in the window (of the definition subspace_report names,
# else any): their id, fields and body. RS_EFF's subspaces: narrows them by space name
_rs_subspaces() {
  local start="$1" end="$2" want only out="" r f body sp st sid dir
  want=$(jq -c '.subspaces // [] | if type == "string" then [.] else . end' <<< "$RS_EFF")
  only=$(jq -r '.subspace_report // ""' <<< "$RS_EFF")
  _rs_stores
  while IFS=$'\t' read -r sp st sid dir; do
    [[ -n "$dir" && -d "$dir" ]] || continue
    dir=$(cd -P -- "$dir" && pwd -P)
    jq -e --arg s "$sp" 'length == 0 or index([$s]) != null' <<< "$want" >/dev/null || continue
    local reps="[]"
    _rs_records "$dir"
    while IFS= read -r r; do
      [[ -n "$r" ]] || continue
      f=$(jq -r .file <<< "$r")
      _rs_when "$(jq -r '.fm.window_to_at' <<< "$r")" || continue
      r=$(_rs_full "$dir" "$r")
      (( REPLY > start && REPLY <= end )) || continue
      [[ -z "$only" || "$(jq -r '.fm.report_definition // "" | sub("^.*/"; "")' <<< "$r")" == "${only##*/}" ]] || continue
      body=$(_rs_report_body "$dir" "$(jq -r .id <<< "$r")" | head -c 8000)
      reps=$(jq -c --argjson r "$r" --arg b "$body" --arg p "${f#"$dir"/}" --arg sid "$sid" \
        '. + [{id:$r.id, store_id:$sid, path:$p, report_definition:$r.fm.report_definition, entry:$r.fm.entry,
               title:$r.fm.title, fields:$r.fm, body:$b}]' <<< "$reps")
    done < <(_rs_written "$dir" "")
    out+=$(jq -cn --arg s "$sp" --arg st "$st" --arg sid "$sid" --argjson r "$reps" '{space:$s, store:$st, store_id:$sid, reports:$r}')$'\n'
  done < <(jq -r --arg me "$_RS_NAME" '.[] | select(.up == $me and .store != $me) |
    [(if .space == "-" then "" else .space end), .source_id, (.id // ""), .source] | @tsv' <<< "$RS_STORES")
  jq -cs '.' <<< "$out"
}

# Every fact of entry RE_NAME's window, the reconcile's included, on stdout (JSON)
_rs_facts() {
  local start="$1" end="$2" from="$3" reads space sub
  reads=$(jq -c .reads <<< "$RS_EFF")
  if jq -e 'index("space") != null' <<< "$reads" >/dev/null; then
    # --repos (fact list's, run's: vrm's gate names a release's parts) narrows them in the entry's place
    if [[ -n "${CLI_OPT[repos]:-}" ]]; then _rs_repos "${CLI_OPT[repos]//,/$'\x1e'}"
    else _rs_repos "$(jq -r '.repos // [] | if type == "string" then [.] else . end | join("\u001e")' <<< "$RS_EFF")"; fi
    space=$(_rs_space_facts "$start" "$end" "$from") || return 1
  else
    _rs_iso "$start"; local s="$REPLY"; _rs_iso "$end"; local e="$REPLY"; _rs_tz "$end"
    space=$(jq -cn --arg sp "$_RS_SPACE" --arg st "$RS_SID" --arg pf "$RS_PREFIX" --arg s "$s" --arg e "$e" --arg tz "$REPLY" \
      --argjson se "$start" --argjson ee "$end" \
      '{space:$sp, store:$st, prefix:$pf, window:{start:$s, end:$e, tz:$tz, start_epoch:$se, end_epoch:$ee}, sources:[], commits:[], groups:[], versions:[], branches:[], docs:{}, waits:[], events:{items:[]}, items:{}, evidence:{}}')
  fi
  sub="[]"
  if jq -e 'index("subspaces") != null' <<< "$reads" >/dev/null; then sub=$(_rs_subspaces "$start" "$end"); fi
  jq -c --argjson sub "$sub" --argjson eff "$RS_EFF" --arg entry "$RE_NAME" \
    '. + {entry:$entry, report:$eff.report, audience:$eff.audience, reads:$eff.reads} + (if ($eff.reads | index("subspaces")) then {subspaces:$sub} else {} end)' <<< "$space" |
    jq -c --argjson eff "$RS_EFF" '. + {reconcile:(. | '"$_RS_JQ_RECONCILE"')}'
}

# --- The reconcile ------------------------------------------------------------------------------

# The facts' claims against their evidence: {claims, findings: [{key, check, severity, subject,
# detail, fix}], counts: {claims, backed, commits, trailered}, scores: {claim_accuracy,
# docs_accuracy, coverage, misses}}. A commit of the store that changes only an item's own
# records (items' files, their questions, the units: dsm's paths; the evidence's record) is no
# item's evidence. $eff: the settings
# shellcheck disable=SC2016
_RS_JQ_RECONCILE='
. as $F |
($eff.severity) as $sev |
(($F.docs.items_closed // []) | map(select(.state == "done"))) as $done |
(($F.docs.items_closed // []) | map(select(.state == "dropped"))) as $dropped |

def docfile: test("(^|/)docs/") or test("\\.md$") or test("(^|/)README[^/]*$");
def ev($id): ($F.evidence[$id] // []) | map(select(.repo != $F.docs_repo or (.record | not)));
def f($check; $subject; $detail; $fix): {key:"\($check):\($subject)", check:$check, severity:($sev[$check] // "minor"), subject:$subject, detail:$detail, fix:$fix};
($done | map(.id as $id | {id:$id, title, kind, commits:(ev($id) | map("\(.repo) \(.sha)"))})) as $claimed |
($F.commits // []) as $C |
[
  ($claimed[] | select((.commits | length) == 0) |
    f("claim"; .id; "done in the window, and no commit names it (Dsm-Item: \(.id)) beyond its own record"; "reopen it, or attach its commits (the trailer)")),
  ($C | map(select(.trailer == null)) | group_by(.repo)[] |
    f("untrailered"; .[0].repo; "\(length) commit\(if length > 1 then "s" else "" end) with no Dsm-Item: trailer: \(map(.short) | join(" "))"; "attach each to its item, or create the item it was for")),
  (($F.items | to_entries | map(.value.aka // []) | add // []) as $akas |
   $C | map(select(.trailer != null) | select(.trailer as $t | ($t | split("-")[0]) == ($F.prefix // "") and $F.items[$t] == null and ($akas | index([$t]) | not))) |
    group_by(.trailer)[] |
    f("unknown-item"; .[0].trailer; "named by \(map("\(.repo) \(.short)") | join(", ")), and no item of the store has that id"; "correct the trailer, or create the item")),
  ($claimed[] | .id as $id | (ev($id) | map(select(.repo != $F.docs_repo))) as $code |
    select(($code | length) > 0 and ($code | map(.files[]) | any(docfile) | not)) |
    f("undocumented"; $id; "shipped (\($code | map("\(.repo) \(.sha)") | join(", "))) with no change to any document"; "check the docs that describe it, and update them or say why not")),
  (($F.subspaces // [])[] | select((.reports | length) == 0) |
    f("silent"; .space; "wrote no report in the window"; "run its reports, or leave it out of subspaces:"))
] as $findings |
(($F.subspaces // []) | map(.reports[] | .fields // {} |
   {claims:.claims_count, backed:.backed_count, commits:.commits_count, trailered:.trailered_count})) as $subc |
{claims:(($done | length) + ($subc | map(.claims // 0) | add // 0)),
 backed:(($claimed | map(select((.commits | length) > 0)) | length) + ($subc | map(.backed // 0) | add // 0)),
 commits:(($C | length) + ($subc | map(.commits // 0) | add // 0)),
 trailered:(($C | map(select(.trailer != null)) | length) + ($subc | map(.trailered // 0) | add // 0))} as $n |
def ratio($a; $b): if $b == 0 then null else (($a / $b) * 100 | round) / 100 end;
{
  claims:{done:$claimed, dropped:($dropped | map({id, title})), added:(($F.docs.items_added // []) | map({id, title, kind})),
          decisions:(($F.docs.decisions // []) | length)},
  findings:$findings,
  counts:$n,
  scores:{claim_accuracy:ratio($n.backed; $n.claims), docs_accuracy:null, coverage:ratio($n.trailered; $n.commits), misses:0},
  docs_checked:[]
}
'

# --- The narrative ----------------------------------------------------------------------------

# The newest report of the entry in the store (the format's example) into REPLY
_rs_example() {
  REPLY=""
  [[ -n "${RS_PREV:-}" ]] || return 1
  REPLY=$(jq -r .file <<< "$RS_PREV")
  [[ -f "$REPLY" ]]
}

# The prompt from <facts file> [<the checks' findings>], on stdout
_rs_prompt() {
  local facts="$1" findings="${2:-}" title audience
  title=$(jq -r .title <<< "$RS_EFF") audience=$(jq -r .audience <<< "$RS_EFF")
  cat "$ANFS_RSM_LIB_HOME/prompt.md"
  printf '\n## This report: %s\n\nIts reader: the space'"'"'s %s.\n\n' "$title" "$audience"
  _rs_body_of "$RD_FILE"
  if _rs_example; then
    printf '\n## The format: the previous report of this space\n\nFollow its sections, order and tone (not its facts, which are of another window):\n\n<example>\n'
    _rs_report_body "$RS_DIR" "$REPLY" | awk '/^## Findings$/ { exit } { print }'
    printf '\n</example>\n'
  fi
  printf '\n## The report you write\n\nIts title is "# %s" and its first line is the Period line; rsm writes both, and the findings below the body. You write the body: start at its first "## " heading.\n' "$title"
  if [[ -n "$findings" ]]; then
    printf '\n## Your previous draft failed these checks: fix every one\n\n%s\n' "$findings"
  fi
  printf '\n## The facts (JSON)\n\n<facts>\n'
  cat "$facts"
  printf '\n</facts>\n'
}

# Run the narrative command (ANFS_RSM_NARRATIVE, a shell command line): the prompt on stdin (<prompt
# file>), its stdout into <out file>, in an empty directory, ANFS_RSM_NARRATIVE_TIMEOUT seconds at
# most; its stderr into <err file>. Returns its status (124: timed out)
_rs_narrate() {
  local prompt="$1" out="$2" err="$3" cmd="${ANFS_RSM_NARRATIVE:-}"
  local limit="${ANFS_RSM_NARRATIVE_TIMEOUT:-900}" pid w rc=0 dir
  [[ "$limit" =~ ^[0-9]+$ ]] || limit=900
  dir=$(mktemp -d "${TMPDIR:-/tmp}/rsm-narrative.XXXXXX")
  ( cd "$dir" && RSM_REPORT="$RD_NAME" RSM_ENTRY="$RE_NAME" RSM_AUDIENCE="$(jq -r .audience <<< "$RS_EFF")" exec sh -c "$cmd" ) < "$prompt" > "$out" 2> "$err" &
  pid=$!
  # the watchdog: its sleep is killed with it, and it holds none of our output open
  (
    trap 'kill "$s" 2>/dev/null; exit 0' TERM
    sleep "$limit" & s=$!
    wait "$s"
    kill -TERM "$pid" 2>/dev/null && echo "rsm: timed out after ${limit}s" >> "$err"
  ) >/dev/null 2>&1 &
  w=$!
  wait "$pid" || rc=$?
  kill "$w" 2>/dev/null || true
  wait "$w" 2>/dev/null || true
  rm -rf -- "$dir"
  grep -q '^rsm: timed out after' "$err" 2>/dev/null && rc=124
  return "$rc"
}

# The narrative's body, cleaned (a fence around it, a title or a Period line it wrote anyway,
# anything before its first ## heading taken out), from <file> on stdout
_rs_body() {
  awk '
    NR == 1 && /^```/ { fence = 1; next }
    { lines[++n] = $0 }
    END {
      if (fence) { while (n > 0 && lines[n] ~ /^[ \t]*$/) n--; if (lines[n] ~ /^```/) n-- }
      start = 0
      for (i = 1; i <= n; i++) if (lines[i] ~ /^## /) { start = i; break }
      if (!start) for (i = 1; i <= n; i++) if (lines[i] !~ /^# / && lines[i] !~ /^\*\*Period:/ && lines[i] !~ /^[ \t]*$/) { start = i; break }
      if (!start) exit
      while (n >= start && lines[n] ~ /^[ \t]*$/) n--
      for (i = start; i <= n; i++) print lines[i]
    }' "$1"
}

# The body rsm writes with no narrative command: the claims, from the facts on stdin
# shellcheck disable=SC2016
_RS_JQ_PLAIN='
.reconcile as $R |
($eff.checks | index("internals") != null) as $plain |
def name: if $plain then (.title // .entry // .id) else "\(.title // .entry // .id) (\(.id))" end;
def sec($h; $xs): if ($xs | length) > 0 then "## \($h)\n\n" + ($xs | map("- " + .) | join("\n")) + "\n" else empty end;
[ sec("Done"; $R.claims.done | map(name)),
  sec("Dropped"; $R.claims.dropped | map(name)),
  sec("Added"; $R.claims.added | map(name)),
  sec("Waiting on the owner"; (.waits // []) | map(name)),
  sec("Subspaces"; (.subspaces // []) | map("\(.space): \(.reports | length) report\(if (.reports | length) == 1 then "" else "s" end)")),
  (if ($R.claims.done | length) == 0 and (.commits // [] | length) > 0 then "## Work\n\n- \(.commits | length) commits, no item done.\n" else empty end)
] | if length == 0 then "## Done\n\n- Nothing done in the window.\n" else join("\n") end
'

# The appendix rsm adds below the body: <setting: findings|counts|none> <facts file>, on stdout
_rs_appendix() {
  [[ "$1" != none ]] || return 0
  jq -r --arg how "$1" '.reconcile as $R |
    ($R.findings | map(select(.severity == "blocking")) | length) as $b | ($R.findings | length - $b) as $m |
    "## Findings\n",
    (if ($R.findings | length) == 0 then "None." else "\($b) blocking, \($m) minor." end),
    (if $how == "findings" and ($R.findings | length) > 0 then "", ($R.findings[] | "- **\(.severity)**, \(.check): \(.subject): \(.detail). Fix: \(.fix).") else empty end)' "$2"
}

# --- Validate: a definition, a written report ----------------------------------------------------

# A definition's front matter against what rsm reads of it (RS_SETTINGS), one jq: rule TAB status
# TAB field TAB detail per line
# shellcheck disable=SC2016
_RS_JQ_REPORT='
def str($k): if has($k) and (.[$k] | type) != "string" then "\($k)\tfail\t\($k)\t\($k): is text, not \(.[$k] | type)" else empty end;
def strs($k; $ok): if has($k) then (.[$k] | if type == "string" then [.] else . end) as $v |
  if ($v | type) != "array" or ($v | all(type == "string") | not) then "\($k)\tfail\t\($k)\t\($k): is a list of \($ok | join(", "))"
  else ($v[] | select(. as $x | $ok | index([$x]) | not) | "\($k)\tfail\t\($k)\t\($k): \(.) is not one of \($ok | join(", "))") end else empty end;
def one($k; $ok): if has($k) and ((.[$k] | type) != "string" or (.[$k] as $x | $ok | index([$x]) | not)) then
  "\($k)\tfail\t\($k)\t\($k): \(.[$k] | tostring) is not one of \($ok | join(", "))" else empty end;
def names($k): if has($k) and ((.[$k] | if type == "string" then [.] else . end) | (type != "array" or (all(type == "string") | not))) then
  "\($k)\tfail\t\($k)\t\($k): is a list of names" else empty end;
(keys[] | select(. as $x | $keys | index([$x]) | not) | "key\twarn\t\(.)\t\(.): not a setting rsm reads (rsm help reports)"),
str("title"), str("description"), str("audience"), str("since"), str("schedule"), str("subspace_report"),
(if (.description // "" | type) == "string" and (.description // "" | test("\n")) then "description\tfail\tdescription\tdescription: one line" else empty end),
(if has("description") | not then "description\twarn\tdescription\tno description: rsm list shows none" else empty end),
strs("reads"; ["space", "subspaces"]), strs("checks"; ["trace", "internals", "percent"]),
one("waits"; ["none", "blocking", "all"]), one("appendix"; ["findings", "counts", "none"]),
names("repos"), names("subspaces"),
(if has("severity") then .severity | if type != "object" then "severity\tfail\tseverity\tseverity: is a map of a check to blocking or minor"
  else (to_entries[] | (select(.value | IN("blocking", "minor") | not) | "severity\tfail\tseverity.\(.key)\tseverity.\(.key): \(.value | tostring) is not blocking or minor"),
       (select(.key as $c | $checks | index([$c]) | not) | "severity\twarn\tseverity.\(.key)\tseverity.\(.key): no check of the reconcile (\($checks | join(", ")))")) end else empty end)
'

# A definition's rows: <thing> <its report.md>. Its name, its front matter (YAML, a map, each setting
# as rsm reads it, since: a time, schedule: one rsm runs) and its body (what the narrative is told)
_rs_validate_definition() {
  local thing="$1" file="$2" name fm rows rule st field detail bad=false v
  name="${file%/*}" name="${name##*/}"
  if [[ ! "$name" =~ ^[a-z0-9][a-z0-9._-]*$ ]]; then
    anfs_finding "$thing" name fail "'$name' is not a report definition's name (a-z, 0-9, ., _ and -)" file="$file"; bad=true
  fi
  if ! fm=$(_rs_frontmatter "$file"); then
    anfs_finding "$thing" front-matter fail "its front matter is not YAML, or no map" file="$file" line=1
    return 0
  fi
  rows=$(jq -r --arg keys "$RS_SETTINGS" --arg checks "claim untrailered unknown-item undocumented silent" \
    '($keys | split(" ")) as $keys | ($checks | split(" ")) as $checks | '"$_RS_JQ_REPORT" <<< "$fm")
  while IFS=$'\t' read -r rule st field detail; do
    [[ -n "$rule" ]] || continue
    anfs_finding "$thing" "$rule" "$st" "$detail" file="$file" field="$field"
    bad=true
  done <<< "$rows"
  v=$(jq -r '.since // "" | strings' <<< "$fm")
  if [[ -n "$v" ]] && ! _rs_when "$v"; then
    anfs_finding "$thing" since fail "since: $v is not a time (7d, 2026-12-15, 2026-12-15 13:05 +08)" file="$file" field=since; bad=true
  fi
  v=$(jq -r '.schedule // "" | strings' <<< "$fm")
  if [[ -n "$v" && "$v" != none ]] && ! anfs_schedule_valid "$v"; then
    anfs_finding "$thing" schedule fail "schedule: $v: $ANFS_SCHEDULE_HELP" file="$file" field=schedule; bad=true
  fi
  if [[ -z "$(_rs_body_of "$file" | tr -d '[:space:]')" ]]; then
    anfs_finding "$thing" body warn "no body: the narrative is told nothing of its reader or its sections" file="$file"; bad=true
  fi
  $bad || anfs_finding "$thing" definition ok "its settings as rsm reads them, and a body" file="$file"
}

# A written report's rows: <ref> (its id, or its path). Its store (dsm's: the current one, or the
# store its path is in), its front matter (Quire's kind report: _rs_rules), its fields (rsm's: the
# entry, the window), the entry's settings, the facts
# of the window gathered again, and the narrative against them (_rs_output_findings, what rsm run
# checks a draft with)
_rs_validate_record() {
  local arg="$1" file fm facts out c d n=0 err rule thing="$1"
  if [[ "$arg" == */* || "$arg" == *.md ]]; then
    if [[ ! -f "$arg" ]]; then anfs_finding "$thing" report fail "no such file"; return 0; fi
    file="$(cd -P -- "$(dirname -- "$arg")" && pwd -P)/${arg##*/}"
    thing=$(anfs_display "$file")
    if ! out=$(dsm store show --path "$file" --json </dev/null 2>/dev/null); then
      anfs_finding "$thing" report fail "in no document store dsm finds" file="$file" fix="dsm store list"; return 0
    fi
    _rs_use "$out"
  elif [[ -z "${RS_DIR:-}" ]]; then
    _rs_store
  fi
  if ! _rs_record "${file:-$arg}"; then
    anfs_finding "$thing" report fail "no report of ${_RS_SPACE:-the store} has that id or path" ${file:+file="$file"} fix="rsm list"; return 0
  fi
  file="$RR_PATH" fm="$RR_FM"
  [[ "$thing" == */* ]] || thing="$RR_ID"
  # its front matter against Quire's kind report (_rs_rules: core's record rules), a row each
  local f lvl msg st
  while IFS=$'\x1f' read -r f rule lvl msg; do
    [[ -n "$rule" ]] || continue
    st=fail; [[ "$lvl" != warning ]] || st=warn
    if [[ "$rule" == type && "$msg" == *"rsm migrate"* ]]; then
      anfs_finding "$thing" quire.type "$st" "$msg" file="$file" field=type fix="rsm migrate"
    else
      anfs_finding "$thing" "quire.$rule" "$st" "$msg" file="$file" field="$f"
    fi
  done < <(_rs_rules "$fm")
  # a report written by hand holds what it has (Quire: its type and kind): no window to check it against
  if ! jq -e '.entry != null and .window_from_at != null and .window_to_at != null' <<< "$fm" >/dev/null; then
    anfs_finding "$thing" fields skip "written by hand (no entry or window): nothing of rsm's to check" file="$file"; return 0
  fi
  local entry
  entry=$(jq -r .entry <<< "$fm")
  # the entry's settings (a subshell first: _rs_entry stops the run on a setting rsm does not read)
  if ! err=$( (_rs_entry "$entry") 2>&1 >/dev/null); then
    err="${err%%$'\n'*}" err="${err#rsm: }"
    [[ -n "$err" ]] || err="$entry: no entry of the space's reports:, and no report definition of that name"
    anfs_finding "$thing" entry fail "$err" file="$file" field=entry fix="rsm entry list"
    return 0
  fi
  _rs_entry "$entry"
  if ! _rs_when "$(jq -r .window_from_at <<< "$fm")"; then
    anfs_finding "$thing" window fail "window_from_at is not a time" file="$file" field=window_from_at; return 0
  fi
  RS_START="$REPLY"
  if ! _rs_when "$(jq -r .window_to_at <<< "$fm")"; then
    anfs_finding "$thing" window fail "window_to_at is not a time" file="$file" field=window_to_at; return 0
  fi
  RS_END="$REPLY"
  RS_FROM=$(jq -c '.window_from_commits // {}' <<< "$fm") RS_PREV=""
  facts=$(mktemp "${TMPDIR:-/tmp}/rsm-validate.XXXXXX")
  if ! err=$( (_rs_facts "$RS_START" "$RS_END" "$RS_FROM") 2>&1 > "$facts"); then
    rm -f -- "$facts"
    anfs_finding "$thing" facts fail "its window's facts could not be gathered: ${err##*$'\n'}" file="$file"; return 0
  fi
  # its narrative as dsm gives it (Q10: a record's body through dsm, never its file)
  if ! _rs_report_body "$RS_DIR" "$RR_ID" > "$facts.body"; then
    rm -f -- "$facts" "$facts.body"
    anfs_finding "$thing" report fail "dsm cannot read it (dsm show --json)" file="$file"; return 0
  fi
  out=$(_rs_output_findings "$facts.body" "$facts")
  rm -f -- "$facts" "$facts.body"
  while IFS=$'\t' read -r c d; do
    [[ -n "$c" ]] || continue
    case "$c" in commit|version|item) rule="trace.$c" ;; *) rule="$c" ;; esac
    anfs_finding "$thing" "$rule" fail "$d" file="$file" fix="rsm run $entry -f"
    n=$(( n + 1 ))
  done <<< "$out"
  (( n )) || anfs_finding "$thing" report ok "the narrative against its window's facts ($(jq -r '.checks | join(", ")' <<< "$RS_EFF"))" file="$file"
}

# --- Checks -------------------------------------------------------------------------------------

# The findings of the checks RS_EFF names for the report <file> against <facts file>: check TAB
# detail per line (none: it passed). Only the narrative's part is read: the title, the Period
# line and rsm's own findings below it are not. rsm run's redraft and report validate's rows
_rs_output_findings() {
  local file="$1" facts="$2" plain="${ANFS_RSM_PLAIN_WORDS-core stack system docs dev events setup ui base}"
  jq -rn --rawfile text "$file" --slurpfile f "$facts" --argjson checks "$(jq -c .checks <<< "$RS_EFF")" --arg plain "$plain" --arg idp "$RS_ID_PAT" "$_RS_JQ_CHECK"
}

# shellcheck disable=SC2016
_RS_JQ_CHECK='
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
def itemtokens: tokens("(?<![A-Za-z0-9_/.-])(" + $idp + ")(?![A-Za-z0-9_-])") | map(select(test("[0-9]") and ((split("-")[0]) as $p | $prefixes | index([$p]))));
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

# --- Delivery -----------------------------------------------------------------------------------

# Tell the person: <title> <message>, through core's notifier (anfs notification send). Never fails the report
_rs_notify() {
  command -v anfs >/dev/null 2>&1 || { anfs_warn "not notified: no anfs on PATH"; return 0; }
  anfs notification send --from rsm -- "$1" "$2" >/dev/null 2>&1 </dev/null || anfs_warn "not notified (anfs logs anfs says why)"
  return 0
}

# The report's front matter (YAML, between its --- lines) on stdout, from <facts file>: Quire's
# kind report's fields (type: document, kind: report; cowboy, anfs-stvz8: flat, named by the
# naming standard), in the order its type gives them (_rs_quire's RS_FIELDS), those it does not
# name after them.
# Its id: RS_SAME_ID's, a report written again (-f, dsm record update), else none: the store gives
# it (dsm record create). generated: rsm, unless dsm writes the agent's
_rs_fm() {
  local facts="$1" at
  _rs_quire
  _rs_now; _rs_iso "$REPLY"; at="$REPLY"
  _rs_iso "$RS_START"; local s="$REPLY"
  _rs_iso "$RS_END"; local e="$REPLY"
  jq --arg at "$at" --arg s "$s" --arg e "$e" --argjson from "$RS_FROM" --argjson eff "$RS_EFF" \
    --arg space "$_RS_SPACE" --arg sid "$RS_STORE_ID" --arg order "$RS_FIELDS" --arg id "${RS_SAME_ID:-}" \
    --arg qtype "$RS_QTYPE" --arg qkind "$RS_QKIND" '
    .reconcile as $R |
    ($R.findings | map(select(.severity == "blocking")) | length) as $b |
    ({type:$qtype, kind:$qkind} + (if $id != "" then {id:$id} else {} end) + {title:$eff.title,
     description:"\($space): \($R.counts.claims) done, \($R.counts.commits) commits, \($R.findings | length) findings (\($b) blocking)",
     created_at:$at, generated:{by:"rsm", at:$at},
     item_ids:(($R.claims.done + $R.claims.dropped) | map(.id) | unique),
     report_definition:$eff.report_definition, entry:.entry, space_id:$space, store_id:$sid, audience:$eff.audience,
     window_from_at:$s, window_from_commits:$from,
     window_to_at:$e, window_to_commits:((.sources // []) | map(select(.head != null) | {key:.repo, value:.head}) | from_entries),
     done_item_ids:($R.claims.done | map(.id)), dropped_item_ids:($R.claims.dropped | map(.id)),
     added_item_ids:($R.claims.added | map(.id)), decisions_count:$R.claims.decisions,
     claims_count:$R.counts.claims, backed_count:$R.counts.backed, commits_count:$R.counts.commits,
     trailered_count:$R.counts.trailered,
     blocking_count:$b, minor_count:(($R.findings | length) - $b),
     findings:($R.findings | map({check, severity, subject, detail, fix})),
     missed_findings:($R.missed // []),
     claim_accuracy:$R.scores.claim_accuracy, docs_accuracy:$R.scores.docs_accuracy,
     coverage:$R.scores.coverage, misses_count:$R.scores.misses, docs_checked:$R.docs_checked} +
    (if .subspaces then {child_report_ids:([.subspaces[] | .reports[] | select(.id != null and .store_id != "") |
       {store_id, record_id:.id}])} else {} end)) as $r |
    ($order | split(" ") | map(select(. as $k | $r | has($k)))) as $known |
    reduce ($known + (($r | keys_unsorted) - $known))[] as $k ({}; . + {($k): $r[$k]})' "$facts" |
    yq -p=json -o=yaml -P '.'
}
