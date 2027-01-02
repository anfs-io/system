#!/usr/bin/env bash
# shellcheck disable=SC2034 # the globals are index.sh's
# dsm index validate [dir] (0ny367akjt): the index against what it is made from, read only. It
# walks the store's files and its schemas on its own, never through the loader (index.sh's refresh,
# records.sh's classification, schema.sh's spec), and compares them with the index as it is:
#
#   index.schema     the index is of this dsm's schema (index.sh's IDX_SCHEMA)
#   index.schemas    the store's schemas (store.yml's schemas: and the core, as the catalog resolves
#                    them: schema/catalog.sh) are those the index was made from, each its content
#                    hash (internal_metadata's types: its schema lines)
#   index.records    every file of a kind the store's schemas declare (its front matter's type and
#                    kind; a type's default kind when it says none) has its row in records, in its
#                    type's table and, where the index has one, its kind's
#   index.orphans    no row of records or docs without its file
#   index.blobs      each row's blob the file's (git hash-object)
#
# A row a finding; every finding's fix dsm index --rebuild. Sourced by dsm's cli_validate_index,
# after index.sh (its paths and its read, _idx_sql, alone).

# The front matter's type, kind and id of each Markdown file on stdin (a path a line, relative,
# read from the current directory): <path> TAB <type> TAB <kind> TAB <id>, the front matter alone
# shellcheck disable=SC2016
_IXV_AWK='
function val(v) { sub(/^[^:]*:[ \t]*/, "", v); sub(/[ \t]+#.*$/, "", v); sub(/[ \t]+$/, "", v)
  if (v ~ /^".*"$/ || v ~ /^\047.*\047$/) v = substr(v, 2, length(v) - 2); return v }
function out() { if (f != "") print f "\t" t "\t" k "\t" id; f = "" }
FNR == 1 { out(); f = FILENAME; t = k = id = ""; fm = ($0 ~ /^---[ \t]*$/); if (!fm) { out(); nextfile }; next }
fm && /^(---|\.\.\.)[ \t]*$/ { out(); nextfile }
fm && /^type:/ { t = val($0); next }
fm && /^kind:/ { k = val($0); next }
fm && /^id:/ { id = val($0); next }
END { out() }'

_ixv_fix() { REPLY="dsm index --rebuild"; }

_ixv_validate() {
  local thing fix n bad p t k id ty v tbl q file key
  _ixv_fix; fix="$REPLY"
  thing=$(anfs_display "$FMT_SRC")
  _idx_usable || { anfs_finding "$thing" index.schema fail "not the top of a git work tree: it has no index" fix="$fix"; return 0; }
  if [[ ! -s "$IDX_DB" ]]; then anfs_finding "$thing" index.schema fail "no index ($(anfs_display "$IDX_DB"))" fix="$fix"; return 0; fi
  local db="$IDX_DB"
  _ixv_sql() { sqlite3 -readonly -batch -noheader -list -separator $'\t' "file:$db?mode=ro" "$@"; }
  # its schema
  v=$(_ixv_sql "SELECT value FROM internal_metadata WHERE key = 'schema_version';" 2>/dev/null) || v=""
  # (another's: said, and the rest compared all the same: what it lacks is said too)
  if [[ "$v" != "$IDX_SCHEMA" ]]; then
    anfs_finding "$thing" index.schema fail "the index is of schema ${v:-none}, this dsm's $IDX_SCHEMA" file="$db" fix="$fix"
  else
    anfs_finding "$thing" index.schema ok "schema $IDX_SCHEMA" file="$db"
  fi
  # the store's schemas, as the catalog resolves them, against those the index was made from
  local -A want=() have=()
  if ! _sch_load "$FMT_SRC" 2>/dev/null; then
    anfs_finding "$thing" index.schemas fail "the store's schemas could not be read: ${SCH_WHY:-dsm schema list --store}" fix="dsm schema list --store"
    return 0
  fi
  for k in "${SCH_SET[@]}"; do want[$k]="${SCH_HASH[$k]:-}"; done
  while read -r t k p v; do
    [[ "$t" == schema && -n "$k" ]] || continue
    have[$k]="$v"
  done < <(_ixv_sql "SELECT value FROM internal_metadata WHERE key = 'types';" 2>/dev/null)
  bad=0
  for k in "${!want[@]}"; do
    if [[ -z "${have[$k]+x}" ]]; then anfs_finding "$k" index.schemas fail "the store's schema, not in the index" fix="$fix"; bad=1
    elif [[ "${have[$k]}" != "${want[$k]}" ]]; then anfs_finding "$k" index.schemas fail "changed since the index was made (its hash ${want[$k]:0:12}, the index's ${have[$k]:0:12})" fix="$fix"; bad=1
    fi
  done
  for k in "${!have[@]}"; do
    [[ -n "${want[$k]+x}" ]] || { anfs_finding "$k" index.schemas fail "in the index, no schema of the store's now" fix="$fix"; bad=1; }
  done
  (( bad )) || anfs_finding "$thing" index.schemas ok "${#want[@]} schemas, the index's"
  # the declared kinds: <type>/<kind>, and <type>/ for a type's default (the composed schemas)
  local -A decl=()
  while IFS= read -r v; do [[ -z "$v" ]] || decl[$v]=1; done < <(jq -r '(.type_of // {}) as $t
    | ((.kind // {}) | to_entries[] | select(($t[.value] // "") != "") | "\($t[.value])/\(.key)"),
      ((.types // {}) | to_entries[] | select((.value.default_kind // "") != "") | "\(.key)/", "\(.key)/\(.value.default_kind)")' \
    <<< "${SCH_COMPOSED:-{\}}" 2>/dev/null)
  local -A dflt=()
  while IFS=$'\t' read -r t k; do [[ -z "$t" ]] || dflt[$t]="$k"; done < <(jq -r '(.types // {}) | to_entries[]
    | select((.value.default_kind // "") != "") | "\(.key)\t\(.value.default_kind)"' <<< "${SCH_COMPOSED:-{\}}" 2>/dev/null)
  # the files, as git lists them (the work tree's: tracked and not ignored), but a child store's
  # (a directory below with its own store.yml: FORMAT.md 1.1, its records its own)
  local -a mds=()
  local d
  _fmt_children
  mapfile -t mds < <(git -C "$FMT_SRC" -c core.quotepath=off ls-files --cached --others --exclude-standard -- '*.md' 2>/dev/null |
    while IFS= read -r p; do
      for d in "${FMT_CHILDREN[@]}"; do [[ "$p" != "${d%/}/"* ]] || continue 2; done
      [[ -f "$FMT_SRC/$p" ]] && printf '%s\n' "$p"
    done | LC_ALL=C sort -u)
  # the index's rows: records (path, type, kind, id, blob), docs (path, blob), its tables
  local -A rrow=() rid=() rblob=() drow=() tabs=()
  while IFS=$'\t' read -r p t k id v; do [[ -z "$p" ]] || { rrow[$p]="$t" rid[$p]="$id" rblob[$p]="$v"; }; done < <(_ixv_sql "SELECT path, type, coalesce(kind, ''), coalesce(id, ''), coalesce(blob_sha, '') FROM records;" 2>/dev/null)
  while IFS=$'\t' read -r p v; do [[ -z "$p" ]] || drow[$p]="$v"; done < <(_ixv_sql "SELECT path, coalesce(blob_sha, '') FROM docs;" 2>/dev/null)
  while IFS= read -r t; do [[ -z "$t" ]] || tabs[$t]=1; done < <(_ixv_sql "SELECT name FROM sqlite_master WHERE type = 'table';" 2>/dev/null)
  # each file of a declared kind: its row, its type's and its kind's
  local missing=0 n=0
  local -A tid=() tread=()
  while IFS=$'\t' read -r p t k id; do
    [[ -n "$p" && -n "$t" ]] || continue
    [[ -n "$k" ]] || k="${dflt[$t]:-}"
    [[ -n "${decl[$t/$k]:-}" ]] || continue
    n=$(( n + 1 ))
    if [[ -z "${rrow[$p]+x}" ]]; then
      anfs_finding "$p" index.records fail "a $k ($t) of the store's schemas with no row in the index's records" file="$FMT_SRC/$p" fix="$fix"
      missing=$(( missing + 1 )); continue
    fi
    key="${rid[$p]}"
    for tbl in "${t}s" "${k}s"; do
      [[ -n "${tabs[$tbl]:-}" ]] || continue
      # the table's ids, read once
      if [[ -z "${tread[$tbl]:-}" ]]; then
        tread[$tbl]=1
        while IFS= read -r v; do [[ -z "$v" ]] || tid[$tbl/$v]=1; done < <(_ixv_sql "SELECT id FROM \"$tbl\";" 2>/dev/null)
      fi
      if [[ -z "${tid[$tbl/$key]:-}" ]]; then
        anfs_finding "$p" index.records fail "its row in records ($key) has none in $tbl" file="$FMT_SRC/$p" fix="$fix"
        missing=$(( missing + 1 ))
      fi
    done
  done < <(cd "$FMT_SRC" && printf '%s\0' "${mds[@]}" | LC_ALL=C xargs -0 awk "$_IXV_AWK" 2>/dev/null)
  (( missing )) || anfs_finding "$thing" index.records ok "$n records of the schemas' kinds, each with its rows"
  # no row without its file; each row's blob its file's
  local orphans=0 stale=0 h
  local -A hash=()
  local -a all=()
  for p in "${!rrow[@]}" "${!drow[@]}"; do [[ -n "${hash[$p]+x}" ]] || { hash[$p]=""; all+=("$p"); }; done
  local -a exist=()
  for p in "${all[@]}"; do
    if [[ -f "$FMT_SRC/$p" ]]; then exist+=("$p")
    else anfs_finding "$p" index.orphans fail "a row of the index's with no file" fix="$fix"; orphans=$(( orphans + 1 ))
    fi
  done
  (( orphans )) || anfs_finding "$thing" index.orphans ok "${#all[@]} rows, each its file"
  if (( ${#exist[@]} )); then
    local -a hs=()
    mapfile -t hs < <(printf '%s\n' "${exist[@]}" | git -C "$FMT_SRC" hash-object --stdin-paths 2>/dev/null)
    local i
    for i in "${!exist[@]}"; do
      p="${exist[$i]}" h="${hs[$i]:-}"
      for v in "${rblob[$p]-}" "${drow[$p]-}"; do
        [[ -n "$v" && "$v" != "$h" ]] || continue
        anfs_finding "$p" index.blobs fail "its row is of blob ${v:0:12}, its file ${h:0:12}" file="$FMT_SRC/$p" fix="$fix"
        stale=$(( stale + 1 )); break
      done
    done
  fi
  (( stale )) || anfs_finding "$thing" index.blobs ok "${#exist[@]} rows, each its file's blob"
  return 0
}
