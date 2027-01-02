#!/usr/bin/env bash
# dsm's facts of an entry's window (beret, 1z8u88k7lm, Decided 29; rsm's report.sh's store, window,
# subspaces and reconcile moved): the store in use, the reports of an entry (the routine or name
# its reports' entry: says), where its window starts (where its last report ended), the facts of
# the window (facts/facts.sh), the reconcile of the claims against their evidence into findings and
# counted scores, and the draft of its report's record: the fields anfs/report declares, its
# heading and its appendix. A report skill writes the narrative between them (skills/weekly-summary
# ...). Sourced by dsm after facts/facts.sh. The bash floor.
#
# The settings (FA_EFF, from the command's options: _fa_settings):
#   entry        the reports it continues: their entry: (a routine's name; default the definition's)
#   definition   report_definition: of the report, <source>/<name> (a report skill's address)
#   title        the report's title (default: the entry)
#   audience     the role its narrative is for (default owner)
#   reads        space (the space's records and repos), subspaces (the reports of the spaces
#                below), or both (default space)
#   since_first  the first window's start, when the store has no report of the entry (default 7d)
#   appendix     what goes below the narrative: findings (each), counts (their counts), none
#   severity     a finding's weight by its check, blocking or minor (default: claim blocking,
#                untrailered, unknown-item, undocumented and silent minor)
#   subspaces    the spaces below it reads, by name (default all)
#   subspace_report  the definition whose reports it reads there (default any)

FA_TYPE=reports
# shellcheck disable=SC2016
FA_DEFAULTS='{"audience":"owner","reads":["space"],"since_first":"7d","appendix":"findings",
  "severity":{"claim":"blocking","untrailered":"minor","unknown-item":"minor","undocumented":"minor","silent":"minor"}}'

# The settings from the command's options into FA_EFF; a usage error on a value it does not read
_fa_settings() {
  local o sev="{}" kv k v
  o=$(jq -cn --arg e "${CLI_OPT[entry]:-}" --arg d "${CLI_OPT[definition]:-}" --arg t "${CLI_OPT[title]:-}" \
    --arg a "" --arg r "${CLI_OPT[reads]:-}" --arg s "${CLI_OPT[since-first]:-}" \
    --arg ap "${CLI_OPT[appendix]:-}" --arg sub "${CLI_OPT[subspaces]:-}" --arg sr "${CLI_OPT[subspace-report]:-}" '
    {entry:$e, report_definition:$d, title:$t, audience:$a, since_first:$s, appendix:$ap, subspace_report:$sr}
    | with_entries(select(.value != "")) +
    (if $r != "" then {reads:($r | split(",") | map(select(length > 0)))} else {} end) +
    (if $sub != "" then {subspaces:($sub | split(",") | map(select(length > 0)))} else {} end)')
  if [[ -n "${CLI_OPT[severity]:-}" ]]; then
    for kv in ${CLI_OPT[severity]//,/ }; do
      [[ "$kv" == *=* ]] || cli_usage_err "--severity $kv: <check>=blocking|minor"
      k="${kv%%=*}" v="${kv#*=}"
      [[ "$v" == blocking || "$v" == minor ]] || cli_usage_err "--severity $kv: blocking or minor"
      sev=$(jq -c --arg k "$k" --arg v "$v" '. + {($k): $v}' <<< "$sev")
    done
  fi
  FA_EFF=$(jq -cn --argjson d "$FA_DEFAULTS" --argjson o "$o" --argjson sev "$sev" '
    ($d + $o) | .severity = ($d.severity + $sev) |
    .report_definition = (.report_definition // "") |
    .entry = (.entry // (.report_definition | sub("^.*/"; "")) | if . == "" then null else . end) |
    .title = (.title // .entry // "Report")')
  jq -e '.reads | all(. == "space" or . == "subspaces")' <<< "$FA_EFF" >/dev/null ||
    cli_usage_err "--reads: space, subspaces or both (comma-separated)"
  jq -e '.appendix | IN("findings","counts","none")' <<< "$FA_EFF" >/dev/null ||
    cli_usage_err "--appendix: findings, counts or none"
  FA_ENTRY=$(jq -r '.entry // ""' <<< "$FA_EFF")
}

# A written report's body on stdout, as dsm gives it (dsm show --json's body: a record of the
# store at <dir> is dsm's, its body read through it, never its file: anfs-860hm Q10); <id> its id.
# 1 when dsm cannot read it
_fa_report_body() {
  local dir="$1" id="$2" out
  out=$(dsm show "$id" --source "$dir" --json </dev/null 2>/dev/null) || return 1
  jq -r '.body // ""' <<< "$out"
}

# --- The store and the window ------------------------------------------------------------------

# The stores dsm finds (dsm store list --json), once a process, into FA_STORES
_fa_stores() {
  [[ -z "${FA_STORES:-}" ]] || return 0
  FA_STORES=$(dsm store list --json </dev/null) || anfs_fail 1 "dsm store list failed"
  [[ -n "$FA_STORES" ]] || FA_STORES='[]'
}

# The store a report is for, in use (_fa_use): --store's (any of its names: its id, its
# repository id, its label) or --space's, else the current directory's, else the only one; dsm
# store show says which, and what it is
_fa_store() {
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
    _fa_stores
    n=$(jq '[.[] | select(.kind != "register")] | length' <<< "$FA_STORES")
    [[ $n -eq 1 ]] || {
      [[ $n -eq 0 ]] && anfs_fail_next 69 "dsm store list" "no document store here: a report is of a space's document store"
      cli_usage_err "which store? --store STORE or --space (dsm store list)"
    }
    out=$(dsm store show "$(jq -r '.[] | select(.kind != "register") | .store' <<< "$FA_STORES")" --json </dev/null) ||
      anfs_fail 1 "dsm store show failed"
  fi
  _fa_use "$out"
}

# The store <json> (dsm store show --json's) in use: FA_JSON, _FA_NAME (its label), _FA_SPACE,
# FA_SID (its repository's id), FA_STORE_ID (the store's id: a report's store_id), FA_PREFIX,
# FA_FILE (its space's space.yml), FA_DIR (its directory, canonical), FA_ID_PAT (the id grammar, dsm's)
_fa_use() {
  local d
  FA_JSON="$1"
  { IFS= read -r _FA_NAME; IFS= read -r _FA_SPACE; IFS= read -r FA_SID; IFS= read -r FA_STORE_ID; IFS= read -r FA_PREFIX; IFS= read -r FA_FILE; IFS= read -r d; IFS= read -r FA_ID_PAT; } < <(
    jq -r '.store, (.space // ""), (.source.id // ""), (.id // ""), (.prefix // ""), (.file // ""), (.source.path // ""), (.id_pattern // "")' <<< "$1")
  [[ -n "$d" && -d "$d" ]] || anfs_fail 1 "store ${_FA_NAME:-?}: its directory is not here"
  # the id grammar, the store engine's one definition (its id_pattern, anchored: anfs-89xei)
  [[ "$FA_ID_PAT" == ^*$ ]] || anfs_fail 1 "store ${_FA_NAME:-?}: dsm gives no id grammar (store show's id_pattern): ppm install anfs/dsm"
  FA_ID_PAT="${FA_ID_PAT#^}" FA_ID_PAT="${FA_ID_PAT%$}"
  FA_DIR=$(cd -P -- "$d" && pwd -P)
}

# Where the store keeps reports, relative (the record kind's files, the kinds register's), into REPLY
_fa_records_dir() {
  local g
  anfs_kinds_load
  read -r g _ <<< "${ANFS_KIND_FILES[$FA_TYPE]:-}"
  [[ -n "$g" ]] || anfs_fail 69 "the kinds register has no $FA_TYPE: install anfs/dsm again (ppm install anfs/dsm)"
  REPLY="${g%/*}"
}

# The documents of store directory <dir> (dsm doc list --all --front-matter --json) into
# FA_DOCS[<dir>] ([] when dsm reads none), once a process each
declare -gA FA_DOCS=()
_fa_docs() {
  local dir="$1"
  [[ -z "${FA_DOCS[$dir]:-}" ]] || return 0
  FA_DOCS[$dir]=$(dsm doc list --all --front-matter --json "$dir" </dev/null 2>/dev/null) || FA_DOCS[$dir]='[]'
  [[ -n "${FA_DOCS[$dir]}" ]] || FA_DOCS[$dir]='[]'
}

# The reports of store directory <dir> (dsm record list --type reports --json: each one's id, path,
# url and fields, the index's: a scalar's text, a map's flattened) into FA_RECORDS[<dir>] ([] when
# dsm reads none), once a process each, as FA_DOCS
declare -gA FA_RECORDS=()
_fa_records() {
  local dir="$1"
  [[ -z "${FA_RECORDS[$dir]:-}" ]] || return 0
  FA_RECORDS[$dir]=$(dsm record list "$dir" --type "$FA_TYPE" --json </dev/null 2>/dev/null) || FA_RECORDS[$dir]='[]'
  [[ -n "${FA_RECORDS[$dir]}" ]] || FA_RECORDS[$dir]='[]'
}

# Report <id> of store directory <dir>: its front matter whole, as JSON on stdout (its text as
# dsm gives it, dsm show --text: the fields as written, their maps and numbers too); 1 when
# dsm cannot read it or it is not YAML
_fa_fields() {
  local dir="$1" id="$2" text
  text=$(dsm show "$id" --text --source "$dir" </dev/null 2>/dev/null) || return 1
  [[ "${text%%$'\n'*}" == --- ]] || { echo '{}'; return 0; }
  yq --front-matter=extract -o=json -I=0 '. // {}' <<< "$text" 2>/dev/null
}

# A report of _fa_written's (<json>, of store directory <dir>), its fm its front matter whole
_fa_full() {
  local fm
  fm=$(_fa_fields "$1" "$(jq -r .id <<< "$2")") || { printf '%s\n' "$2"; return 0; }
  # as files to jq, never as arguments: a release's report is past ARG_MAX
  printf '%s\n%s\n' "$2" "$fm" | jq -cs '.[0] + {fm:.[1]}'
}

# The reports written in store directory <dir>, of entry <name> (every one: ""), a JSON object
# a line ({id, file, url, fm: its fields, the index's: _fa_full has them whole}), oldest first (by
# the window's end): the store's reports whose fields have a window
_fa_written() {
  local dir="$1" name="${2:-}"
  _fa_records "$dir"
  jq -c --arg n "$name" '.[] | {id, file:.path, url:(.url // ""), fm:(.fields // {})} |
    select((.fm.window_to_at // null) != null and ($n == "" or .fm.entry == $n))' <<< "${FA_RECORDS[$dir]}" |
    jq -cs 'sort_by(.fm.window_to_at)[]'
}

# The window of release <name> <version> (its record in the store: a document of kind release,
# anfs/release's, vrm's: its window's from and to, each an at and the repos' commits; its
# item_ids) into FA_START, FA_END, FA_FROM and FA_RELEASE ({release, version, item_ids}); a usage
# error when the store has none
_fa_release() {
  local name="${1%% *}" version="${1#* }" rows rec
  [[ "$1" == *" "* && -n "$name" && -n "$version" ]] || cli_usage_err "--release '<name> <version>' (vrm release list)"
  rows=$(cd -- "$FA_DIR" && dsm doc list --kind release --front-matter --json </dev/null 2>/dev/null) || rows='[]'
  rec=$(jq -c --arg n "$name" --arg v "$version" 'map(.fields // {}) |
    map(select((.release // "") == $n and ((.version // "") | tostring) == $v)) | first // empty' <<< "${rows:-[]}" 2>/dev/null) || rec=""
  [[ -n "$rec" ]] || anfs_fail_next 1 "vrm release list" "$name $version: no release record in the store"
  _fa_when "$(jq -r '.window.from.at // ""' <<< "$rec")" || anfs_fail 1 "$name $version: its record has no window.from.at"
  FA_START="$REPLY"
  _fa_when "$(jq -r '.window.to.at // ""' <<< "$rec")" || anfs_fail 1 "$name $version: its record has no window.to.at"
  FA_END="$REPLY"
  FA_FROM=$(jq -c '.window.from.commits // {}' <<< "$rec")
  FA_RELEASE=$(jq -c '{release, version, item_ids:(.item_ids // [])}' <<< "$rec")
  (( FA_START < FA_END )) || anfs_fail 1 "$name $version: its window is empty"
}

# The window of entry FA_ENTRY into FA_START, FA_END, FA_FROM (the commits the last report read up
# to, {label: sha}) and FA_PREV (the last report: {id, file, fm}; "" with none): --release's (the
# release record's window), else --since/--until's, else the last report's end -> now, else
# since_first's -> now. No entry: no last report
_fa_window() {
  local since="${CLI_OPT[since]:-}" until="${CLI_OPT[until]:-}" last=""
  FA_FROM="{}" FA_PREV="" FA_RELEASE=null
  if [[ -n "${CLI_OPT[release]:-}" ]]; then
    _fa_release "${CLI_OPT[release]}"
    return 0
  fi
  if [[ -n "$until" ]]; then
    _fa_when "$until" || cli_usage_err "--until $until: not a time (now, 2d, 2026-12-15, 2026-12-15 13:05 +08)"
    FA_END="$REPLY"
  else
    _fa_now; FA_END=$(( REPLY - REPLY % 60 ))
  fi
  _fa_records "$FA_DIR"
  [[ -z "$FA_ENTRY" ]] || last=$(_fa_written "$FA_DIR" "$FA_ENTRY" | tail -n 1)
  [[ -z "$last" ]] || { last=$(_fa_full "$FA_DIR" "$last"); FA_PREV="$last"; }
  if [[ -n "$since" ]]; then
    _fa_when "$since" || cli_usage_err "--since $since: not a time (now, 2d, 2026-12-15, 2026-12-15 13:05 +08)"
    FA_START="$REPLY"
  elif [[ -n "$last" ]]; then
    _fa_when "$(jq -r '.fm.window_to_at' <<< "$last")" || anfs_fail 1 "$(jq -r .file <<< "$last"): its window_to_at is not a time"
    FA_START="$REPLY"
    FA_FROM=$(jq -c '.fm.window_to_commits // {}' <<< "$last")
  else
    local s
    s=$(jq -r '.since_first' <<< "$FA_EFF")
    _fa_when "$s" || cli_usage_err "--since-first $s: not a time (7d, 2026-12-15)"
    FA_START="$REPLY"
  fi
  (( FA_START < FA_END )) || anfs_fail 64 "the window is empty: its start is not before its end"
}

# --- Subspaces (a rollup's) ---------------------------------------------------------------------

# The reports of the spaces below the store in use in [<start>, <end>], as a JSON array on stdout:
# each child space's store (the stores whose up is it: dsm store list), its space, its id, and
# the reports it wrote whose window ended in the window (of the definition subspace_report names,
# else any): their id, fields and body. FA_EFF's subspaces: narrows them by space name
_fa_subspaces() {
  local start="$1" end="$2" want only out="" r f body sp st sid dir
  want=$(jq -c '.subspaces // [] | if type == "string" then [.] else . end' <<< "$FA_EFF")
  only=$(jq -r '.subspace_report // ""' <<< "$FA_EFF")
  _fa_stores
  while IFS=$'\t' read -r sp st sid dir; do
    [[ -n "$dir" && -d "$dir" ]] || continue
    dir=$(cd -P -- "$dir" && pwd -P)
    jq -e --arg s "$sp" 'length == 0 or index([$s]) != null' <<< "$want" >/dev/null || continue
    local reps="[]"
    _fa_records "$dir"
    while IFS= read -r r; do
      [[ -n "$r" ]] || continue
      f=$(jq -r .file <<< "$r")
      _fa_when "$(jq -r '.fm.window_to_at' <<< "$r")" || continue
      r=$(_fa_full "$dir" "$r")
      (( REPLY > start && REPLY <= end )) || continue
      [[ -z "$only" || "$(jq -r '.fm.report_definition // "" | sub("^.*/"; "")' <<< "$r")" == "${only##*/}" ]] || continue
      body=$(_fa_report_body "$dir" "$(jq -r .id <<< "$r")" | head -c 8000)
      reps=$(jq -c --argjson r "$r" --arg b "$body" --arg p "${f#"$dir"/}" --arg sid "$sid" \
        '. + [{id:$r.id, store_id:$sid, path:$p, report_definition:$r.fm.report_definition, entry:$r.fm.entry,
               title:$r.fm.title, fields:$r.fm, body:$b}]' <<< "$reps")
    done < <(_fa_written "$dir" "")
    out+=$(jq -cn --arg s "$sp" --arg st "$st" --arg sid "$sid" --argjson r "$reps" '{space:$s, store:$st, store_id:$sid, reports:$r}')$'\n'
  done < <(jq -r --arg me "$_FA_NAME" '.[] | select(.up == $me and .store != $me) |
    [(if .space == "-" then "" else .space end), .source_id, (.id // ""), .source] | @tsv' <<< "$FA_STORES")
  jq -cs '.' <<< "$out"
}

# Every fact of entry FA_ENTRY's window, the reconcile's included, on stdout (JSON)
_fa_facts() {
  local start="$1" end="$2" from="$3" reads space sub
  reads=$(jq -c .reads <<< "$FA_EFF")
  if jq -e 'index("space") != null' <<< "$reads" >/dev/null; then
    # --repos (fact list's, run's: vrm's gate names a release's parts) narrows them in the entry's place
    if [[ -n "${CLI_OPT[repos]:-}" ]]; then _fa_repos "${CLI_OPT[repos]//,/$'\x1e'}"
    else _fa_repos "$(jq -r '.repos // [] | if type == "string" then [.] else . end | join("\u001e")' <<< "$FA_EFF")"; fi
    space=$(_fa_space_facts "$start" "$end" "$from") || return 1
  else
    _fa_iso "$start"; local s="$REPLY"; _fa_iso "$end"; local e="$REPLY"; _fa_tz "$end"
    space=$(jq -cn --arg sp "$_FA_SPACE" --arg st "$FA_SID" --arg pf "$FA_PREFIX" --arg s "$s" --arg e "$e" --arg tz "$REPLY" \
      --argjson se "$start" --argjson ee "$end" \
      '{space:$sp, store:$st, prefix:$pf, window:{start:$s, end:$e, tz:$tz, start_epoch:$se, end_epoch:$ee}, sources:[], commits:[], groups:[], versions:[], branches:[], docs:{}, waits:[], events:{items:[]}, items:{}, evidence:{}}')
  fi
  sub="[]"
  if jq -e 'index("subspaces") != null' <<< "$reads" >/dev/null; then sub=$(_fa_subspaces "$start" "$end"); fi
  jq -c --argjson sub "$sub" --argjson eff "$FA_EFF" --arg entry "$FA_ENTRY" \
    '. + {entry:(if $entry == "" then null else $entry end), definition:$eff.report_definition, audience:$eff.audience, reads:$eff.reads} + (if ($eff.reads | index("subspaces")) then {subspaces:$sub} else {} end)' <<< "$space" |
    jq -c --argjson eff "$FA_EFF" '. + {reconcile:(. | '"$_FA_JQ_RECONCILE"')}'
}

# --- The reconcile ------------------------------------------------------------------------------

# The facts' claims against their evidence: {claims, findings: [{key, check, severity, subject,
# detail, fix}], counts: {claims, backed, commits, trailered}, scores: {claim_accuracy,
# docs_accuracy, coverage, misses}}. A commit of the store that changes only an item's own
# records (items' files, their questions, the units: dsm's paths; the evidence's record) is no
# item's evidence. $eff: the settings
# shellcheck disable=SC2016
_FA_JQ_RECONCILE='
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


# The appendix below a report's narrative: <setting: findings|counts|none> <facts file>, on stdout
_fa_appendix() {
  [[ "$1" != none ]] || return 0
  jq -r --arg how "$1" '.reconcile as $R |
    ($R.findings | map(select(.severity == "blocking")) | length) as $b | ($R.findings | length - $b) as $m |
    "## Findings\n",
    (if ($R.findings | length) == 0 then "None." else "\($b) blocking, \($m) minor." end),
    (if $how == "findings" and ($R.findings | length) > 0 then "", ($R.findings[] | "- **\(.severity)**, \(.check): \(.subject): \(.detail). Fix: \(.fix).") else empty end)' "$2"
}

# The draft of the report of the facts in <facts file>, as one JSON object on stdout: report (its
# front matter: the fields anfs/report declares, counted here, in the schema's order: a skill
# writes them as they are), heading (its title and the Period line) and appendix (FA_EFF's:
# findings, counts or none). FA_START, FA_END, FA_FROM: the window
_fa_draft() {
  local facts="$1" at order="" s e period app
  dsm_schema_load document "$FA_DIR" >/dev/null 2>&1 && dsm_schema_fields document report && order="$REPLY"
  _fa_now; _fa_iso "$REPLY"; at="$REPLY"
  _fa_iso "$FA_START"; s="$REPLY"
  _fa_iso "$FA_END"; e="$REPLY"
  _fa_period_line "$FA_START" "$FA_END"; period="$REPLY"
  app=$(_fa_appendix "$(jq -r .appendix <<< "$FA_EFF")" "$facts")
  jq --arg at "$at" --arg s "$s" --arg e "$e" --argjson from "$FA_FROM" --argjson eff "$FA_EFF" \
    --arg space "$_FA_SPACE" --arg sid "$FA_STORE_ID" --arg order "$order" --arg period "$period" --arg app "$app" '
    .reconcile as $R |
    ($R.findings | map(select(.severity == "blocking")) | length) as $b |
    ({type:"document", kind:"report", title:$eff.title,
     description:"\($space): \($R.counts.claims) done, \($R.counts.commits) commits, \($R.findings | length) findings (\($b) blocking)",
     created_at:$at,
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
    (["type", "kind"] + ($order | split(" ") | map(select(length > 0)))) as $o |
    ($o | map(select(. as $k | $r | has($k))) | unique_by(.) as $u | $o | map(select(. as $k | $u | index([$k])))) as $known |
    {report:(reduce (($known | reduce .[] as $k ([]; if index([$k]) then . else . + [$k] end)) + (($r | keys_unsorted) - $known))[] as $k ({}; . + {($k): $r[$k]})),
     heading:"# \($eff.title)\n\n\($period)", appendix:$app}' "$facts"
}
