#!/usr/bin/env bash
# dsm migrate: a store onto dsm's own files (the default), or its documents to 2.1 (--to 2.1)
# (FORMAT.md).
# Sourced by dsm for its migrate command only, after format.sh.
#
# Onto dsm's files (_mgd_cmd; idempotent, and run again it adds to the map what came since):
#   0. refused while the old settings file's repos: names one not in the store's tree (its
#      commits would not be mapped: the space names it first)
#   1. .anfs/store.yml (prefix:, docs:, planned:, priorities:, format:) from the old settings file
#      (DSM_OLD_FILE), its old name:, level: and repos: gone, its other keys (another tool's) kept;
#      the file goes when none is left
#   2. the README's old format line (DSM_OLD_TOOL-format:) into store.yml's format:
#   3. the units' generated lists' markers made dsm's
#   4. .anfs/commits-map.tsv: each commit of the store's repos (its tree and the store itself;
#      every branch and remote branch here) whose old trailer (DSM_OLD_TOOL's -Item:) names an
#      item, "<sha> TAB <ref>" a line; from then dsm reads only DSM_TRAILER and the map
#
# To 2.1 (_mg21_cmd): its documents typed by front matter (FORMAT.md 2.9). -n prints what it would
# do and changes nothing.

# --- Helpers ----------------------------------------------------------------------------------

# <text> as a double-quoted YAML scalar into REPLY
_mg_q() {
  local s="$1"
  s="${s//\\/\\\\}" s="${s//\"/\\\"}" s="${s//$'\t'/ }" s="${s//$'\n'/ }"
  REPLY="\"$s\""
}

# Move <old> to <new> (both relative to the source): git mv when git tracks it, else mv. Records
# it in MG_MOVED (old → new). Nothing under -n
_mg_mv() {
  local old="$1" new="$2"
  MG_MOVED[$old]="$new"
  MG_MOVES+=("$old$US$new")
  $MG_DRY && return 0
  mkdir -p -- "$FMT_SRC/$(dirname "$new")"
  if git -C "$FMT_SRC" ls-files --error-unmatch -- "$old" >/dev/null 2>&1; then
    git -C "$FMT_SRC" mv -- "$old" "$new" || anfs_fail 1 "git mv $old $new failed"
  else
    mv -- "$FMT_SRC/$old" "$FMT_SRC/$new" || anfs_fail 1 "mv $old $new failed"
  fi
}

# --- Step 1: plans ----------------------------------------------------------------------------

# --- Step 2: the backlog ----------------------------------------------------------------------

# --- Step 3: units ----------------------------------------------------------------------------

# --- Step 4: links ----------------------------------------------------------------------------

# Rewrite the paths in one document: <current file> <its old path> <its new path> (relative);
# the text on stdout, the count of paths changed appended to MG_LINKS_FILE
# shellcheck disable=SC2016
_MG_AWK_LINKS='
function norm(p,   n, a, i, o, k) {
  n = split(p, a, "/"); k = 0
  for (i = 1; i <= n; i++) {
    if (a[i] == "" || a[i] == ".") continue
    if (a[i] == "..") { if (k == 0) return ""; k--; continue }
    o[++k] = a[i]
  }
  p = ""; for (i = 1; i <= k; i++) p = p (i > 1 ? "/" : "") o[i]
  return p
}
function dirof(p) { if (index(p, "/") == 0) return ""; sub(/\/[^\/]*$/, "", p); return p }
function rel(from, to,   fa, ta, nf, nt, i, j, o) {
  nf = (from == "") ? 0 : split(from, fa, "/"); nt = split(to, ta, "/")
  i = 1; while (i <= nf && i <= nt && fa[i] == ta[i]) i++
  o = ""; for (j = i; j <= nf; j++) o = o "../"
  for (j = i; j <= nt; j++) o = o ta[j] (j < nt ? "/" : "")
  return o
}
# where an old path went: a moved file or directory, or a path inside a moved directory
function moved(p,   q, rest) {
  if (p in MV) return MV[p]
  q = p; rest = ""
  while (index(q, "/")) {
    rest = substr(q, length(dirof(q)) + 1) rest; q = dirof(q)
    if ((q in MV) && (q in MVDIR)) return MV[q] rest
  }
  return ""
}
BEGIN {
  while ((getline l < MAP) > 0) { split(l, f, "\t"); MV[f[1]] = f[2]; if (f[3] == "d") MVDIR[f[1]] = 1 }
  while ((getline l < EXISTS) > 0) EX[l] = 1
  od = dirof(OLD); nd = dirof(NEW); n = 0
}
NR == 1 && /^---[ \t]*$/ { fm = 1; print; next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; print; next }
/^<!-- [a-z]+:items/ { gen = 1; print; next }
/^<!-- \/[a-z]+:items/ { gen = 0; print; next }
gen { print; next }
{
  line = $0; out = ""
  while (match(line, /[A-Za-z0-9_.\/-]+/)) {
    pre = substr(line, 1, RSTART - 1); t = substr(line, RSTART, RLENGTH); line = substr(line, RSTART + RLENGTH)
    prev = (RSTART > 1) ? substr(pre, length(pre), 1) : ""
    tail = ""
    while (t ~ /[.,:;-]$/ && t !~ /\.md$/) { tail = substr(t, length(t)) tail; t = substr(t, 1, length(t) - 1) }
    slash = (t ~ /\/$/)
    r = ""
    if ((index(t, "/") || t ~ /\.md$/) && t !~ /^\// && prev != "~" && prev != ":" && prev != "@" && prev != "$" && t !~ /^https?/) {
      p = norm((od == "" ? "" : od "/") t)
      if (p != "" && (m = moved(p)) != "") r = rel(nd, m)
      else if (p != "" && OLD != NEW && (p in EX)) r = rel(nd, p)
      else {
        p = norm(t)
        if (p != "" && (m = moved(p)) != "") r = m
        else { p = norm("units/" t); if (p != "" && (m = moved(p)) != "") r = m }
        # the target of a Markdown link is relative to the document
        if (r != "" && prev == "(") r = rel(nd, r)
      }
      if (r != "") {
        if (slash && r !~ /\.md$/) r = r "/"
        if (r != t) { t = r; n++ }
      }
    }
    out = out pre t tail
  }
  print out line
}
END { print n >> COUNT }
'

_mg_links() {
  local f rel old new tmp n=0 changed=0
  local -a files=()
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/dsm-migrate.XXXXXX")
  : > "$tmp/map"
  local k
  for k in "${!MG_MOVED[@]}"; do
    printf '%s\t%s\t%s\n' "$k" "${MG_MOVED[$k]}" "$([[ -d "$FMT_SRC/${MG_MOVED[$k]}" || -d "$FMT_SRC/$k" ]] && echo d || echo f)" >> "$tmp/map"
  done
  for k in "${!MG_DIRS[@]}"; do printf '%s\t%s\tf\n' "$k" "${MG_DIRS[$k]}" >> "$tmp/map"; done
  printf '%s\n' "${MG_EXISTS[@]}" > "$tmp/exists"
  : > "$tmp/count"
  # every document but reports/ and MIGRATION.md; a moved one by its old path too
  local -A back=()
  for k in "${!MG_MOVED[@]}"; do back[${MG_MOVED[$k]}]="$k"; done
  for k in "${!MG_ORIGIN[@]}"; do back[$k]="${MG_ORIGIN[$k]}"; done
  while IFS= read -r -d '' f; do
    rel="${f#"$FMT_SRC"/}"
    files+=("$rel")
  done < <(find "$FMT_SRC" \( -name '.*' -o -name node_modules -o -path "$FMT_SRC/reports" \) -prune -o \
             -type f -name '*.md' ! -path "$FMT_SRC/MIGRATION.md" -print0 2>/dev/null)
  for rel in "${files[@]}"; do
    old="${back[$rel]:-$rel}" new="$rel"
    if $MG_DRY && [[ -n "${MG_MOVED[$rel]:-}" ]]; then old="$rel" new="${MG_MOVED[$rel]}"; fi
    awk -v MAP="$tmp/map" -v EXISTS="$tmp/exists" -v OLD="$old" -v NEW="$new" -v COUNT="$tmp/count" \
      "$_MG_AWK_LINKS" "$FMT_SRC/$rel" > "$tmp/out"
    if ! cmp -s "$tmp/out" "$FMT_SRC/$rel"; then
      changed=$(( changed + 1 ))
      MG_LINKED+=("$rel")
      $MG_DRY || cat "$tmp/out" > "$FMT_SRC/$rel"
    fi
  done
  while read -r k; do n=$(( n + k )); done < "$tmp/count"
  MG_COUNT_LINKS=$n MG_COUNT_LINKED=$changed
  rm -rf -- "$tmp"
}

# --- Step 5: MIGRATION.md, README ---------------------------------------------------------------

# --- Commits ----------------------------------------------------------------------------------

# A commit's trailers: each --item's as `Dsm-Item: <id>` (the item the migration is done for, so
# its progress counts the commits), then each --trailer as given; one a line, none: nothing
_mg_trailers() {
  local t
  while IFS= read -r t; do [[ -z "$t" ]] || printf '%s: %s\n' "$DSM_TRAILER" "$t"; done <<< "${CLI_OPT[item]:-}"
  while IFS= read -r t; do [[ -z "$t" ]] || printf '%s\n' "$t"; done <<< "${CLI_OPT[trailer]:-}"
}

# --item's ids: each an item id (or a catalog row's <unit>#<slug>), and only with --commit
_mg_items_check() {
  local t
  [[ -n "${CLI_OPT[item]:-}" ]] || return 0
  [[ "${CLI_OPT[commit]:-false}" == true ]] || anfs_fail 2 "--item names the commits' item: give --commit too"
  while IFS= read -r t; do
    [[ -z "$t" || "$t" =~ ^[a-z][a-z0-9]*-[a-z0-9]{4,}$ || "$t" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*#[a-z0-9][a-z0-9-]*$ ]] ||
      anfs_fail 2 "--item $t: not an item id (<prefix>-<id>) or a catalog row (<unit>#<slug>)"
  done <<< "${CLI_OPT[item]}"
}

# --- The command ------------------------------------------------------------------------------

_mg_cmd() {
  _mg_items_check
  case "${CLI_OPT[to]:-dsm}" in
    dsm) _mgd_cmd "$@" ;;
    2.1) _mg21_cmd "$@" ;;
    2.6) _mg26_cmd "$@" ;;
    *) cli_usage_err "--to: 2.1 (documents), 2.6 (items' aliases); none: onto dsm's files" ;;
  esac
}

# --- To 2.6: every active item an alias (FORMAT.md 2.4) ----------------------------------------

# dsm migrate --to 2.6 [dir] [-n] [--commit], a store at 2.1: each item's aka: made alias: (its
# names as written, the key renamed in place), every active item with no word among its names
# given one (_fmt_new_alias: first in its list); format: 2.6 in .anfs/store.yml. Run again, it
# gives a word to an active item made without one since. --commit: one commit of what it wrote
_mg26_cmd() {
  local id rel i f v n=0 given=0 k
  local dry=${CLI_OPT[dry-run]:-false} commit=${CLI_OPT[commit]:-false}
  local -a changed=() what=()
  local -A aka=() word=()
  _fmt_source "${1:-}"
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC"): not a git repository"
  _fmt_require_v2
  _doc_declared
  $FMT_V21 || anfs_fail_next 1 "dsm migrate --to 2.1 $(anfs_display "$FMT_SRC")" \
    "$(anfs_display "$FMT_SRC") is at format ${FMT_DECLARED:-2.0}: --to 2.6 is from 2.1"
  _fmt_load
  # aka: (no field dsm reads now): its names an item's aliases, claimed before a word is given
  for id in ${ITEMS[@]+"${ITEMS[@]}"}; do
    i="${I_DOC[$id]}"
    [[ -n "${DOC_KIND["$i${US}aka"]+x}" ]] || continue
    [[ -z "${DOC_KIND["$i${US}alias"]+x}" ]] ||
      anfs_fail 1 "${I_FILE[$id]}: both aka: and alias:: put its names in alias: by hand, then run it again"
    v="${DOC_VAL["$i${US}aka"]:-}"; v="${v//$RS/ }"
    aka[$id]=1
    I_ALIAS[$id]="$v${I_ALIAS[$id]:+ ${I_ALIAS[$id]}}"
    for k in $v; do _fmt_alias_claim "$k" "$id"; done
  done
  for id in ${ITEMS[@]+"${ITEMS[@]}"}; do
    # shellcheck disable=SC2086 # a list of words
    if _fmt_active "$id" && ! _fmt_alias_word ${I_ALIAS[$id]}; then
      _fmt_new_alias
      word[$id]="$REPLY"
      I_ALIAS[$id]="$REPLY${I_ALIAS[$id]:+ ${I_ALIAS[$id]}}"
      _fmt_alias_claim "$REPLY" "$id"
    fi
  done
  # what it writes must be as committed: an item with changes of its own is not rewritten
  for id in ${ITEMS[@]+"${ITEMS[@]}"}; do
    [[ -n "${aka[$id]:-}${word[$id]:-}" ]] || continue
    rel="${I_FILE[$id]}"
    if $commit && ! $dry && [[ -n "$(git -C "$FMT_SRC" status --porcelain -- "$rel" 2>/dev/null)" ]]; then
      anfs_fail 1 "$rel has changes not committed: commit or put them aside first (--commit commits only what it writes)"
    fi
  done
  _write_lib
  for id in ${ITEMS[@]+"${ITEMS[@]}"}; do
    [[ -n "${aka[$id]:-}${word[$id]:-}" ]] || continue
    rel="${I_FILE[$id]}" f="$FMT_SRC/$rel" what=()
    [[ -z "${aka[$id]:-}" ]] || what+=("aka: made alias:")
    [[ -z "${word[$id]:-}" ]] || { what+=("alias ${word[$id]}"); given=$(( given + 1 )); }
    n=$(( n + 1 ))
    changed+=("$rel")
    v=$(IFS=,; printf '%s' "${what[*]}"); v="${v//,/, }"
    if $dry; then anfs_item "$rel" "would write" "$v"; continue; fi
    _fmt_lines "$f" || anfs_fail 1 "$rel: its front matter does not close"
    _mg26_alias_lines "${word[$id]:-}"
    anfs_write_atomic "$f" "$(printf '%s\n' "${FL[@]}")"$'\n' || anfs_fail 1 "cannot write $rel"
    anfs_item "$rel" written "$v"
  done
  if ! $FMT_V26; then
    if $dry; then anfs_item "$DSM_STORE_FILE" "would write" "format: 2.6"
    else
      _mgd_set_format 2.6
      anfs_item "$DSM_STORE_FILE" written "format: 2.6"
    fi
    changed+=("$DSM_STORE_FILE")
  fi
  if $commit && ! $dry && [[ ${#changed[@]} -gt 0 ]]; then
    _mg21_commit "format 2.6: every active item an alias ($given given a word), aka: made alias:" "${changed[@]}"
  fi
  if anfs_json_on; then
    anfs_result dry_run "$dry" items# "${#ITEMS[@]}" written# "$n" given# "$given"
    return 0
  fi
  if (( n == 0 && ${#changed[@]} == 0 )); then
    anfs_info "$(anfs_display "$FMT_SRC"): every active item has its alias (format 2.6)"
    return 0
  fi
  anfs_summary "$($dry && echo "would migrate" || echo migrated) $(anfs_display "$FMT_SRC") to format 2.6: $n of ${#ITEMS[@]} items written, $given given a word"
  $dry || anfs_next "dsm validate $(anfs_display "$FMT_SRC")"
}

# FL (an item's lines, FL_END its front matter's end) with its aka: key made alias: in place, and
# <word> (when given) first among its aliases: in the flow list ([a, b]), the block list (- a) or
# the scalar it has, else a line alias: [<word>] added
_mg26_alias_lines() {
  local w="$1" j at=-1 rest ind
  for (( j = 1; j < FL_END; j++ )); do
    if [[ "${FL[$j]}" =~ ^aka([[:space:]]*:.*)$ ]]; then FL[$j]="alias${BASH_REMATCH[1]}"; fi
    [[ ! "${FL[$j]}" =~ ^alias[[:space:]]*: ]] || at=$j
  done
  [[ -n "$w" ]] || return 0
  if (( at < 0 )); then _fmt_fm_set alias "alias: [$w]"; return 0; fi
  rest="${FL[$at]#*:}"
  rest="${rest#"${rest%%[![:space:]]*}"}"
  if [[ "$rest" =~ ^\[[[:space:]]*\]$ || -z "$rest" && ! "${FL[$(( at + 1 ))]:-}" =~ ^[[:space:]]+-[[:space:]] ]]; then
    FL[$at]="alias: [$w]"
  elif [[ "$rest" == "["* ]]; then
    FL[$at]="alias: [$w, ${rest#[}"
  elif [[ -z "$rest" ]]; then
    ind="${FL[$(( at + 1 ))]%%-*}"
    FL=("${FL[@]:0:$(( at + 1 ))}" "$ind- $w" "${FL[@]:$(( at + 1 ))}")
    FL_END=$(( FL_END + 1 ))
  else
    FL[$at]="alias: [$w, $rest]"
  fi
}

# --- To 2.1: documents typed by front matter (FORMAT.md 2.9) -------------------------------------

# A legacy status word of a living document (a note's, a guide's) as OKF's into REPLY: proposed, in
# progress and the like are draft; "" when it is one already, or says nothing dsm maps
_mg21_status_living() {
  local s="${1,,}"
  case "$s" in
    draft|stable|deprecated) REPLY="$s" ;;
    superseded*|deprecated*|obsolete*|historical*|replaced*|dropped*) REPLY=deprecated ;;
    done*|accepted*|adopted*|final*|current*) REPLY=stable ;;
    *) REPLY=draft ;;
  esac
}

# An ADR's status as MADR's into REPLY ("" none it could read)
_mg21_status_adr() {
  local s="${1,,}"
  s="${s#"${s%%[![:space:]]*}"}"
  case "$s" in
    accepted*|adopted*|decided*) REPLY=accepted ;;
    proposed*|draft*) REPLY=proposed ;;
    rejected*|declined*) REPLY=rejected ;;
    deprecated*) REPLY=deprecated ;;
    superseded*|replaced*) REPLY=superseded ;;
    *) REPLY="" ;;
  esac
}

# The date of <path>'s first commit (YYYY-MM-DD) into REPLY ("" none)
_mg21_first_date() {
  REPLY=$(git -C "$FMT_SRC" log --follow --diff-filter=A --format=%cs -- "$1" 2>/dev/null | tail -1)
}

# <file>'s text with its front matter made: ADD's lines (newline-separated, "key: value") first
# (after the --- of the front matter it has, or a new one), each key in DROP (space-separated)
# taken out, objective renamed description when RENAME=1; on stdout
_mg21_rewrite() {
  MG_ADD="$2" awk -v DROP=" $3 " -v RENAME="$4" '
    BEGIN { add = ENVIRON["MG_ADD"] }
    NR == 1 && /^---[ \t]*$/ { fm = 1; print; if (add != "") print add; next }
    NR == 1 { print "---"; if (add != "") print add; print "---"; print ""; print; next }
    fm && /^(---|\.\.\.)[ \t]*$/ { fm = 0; print; next }
    fm {
      if ($0 ~ /^[A-Za-z0-9_][A-Za-z0-9_.-]*[ \t]*:/) {
        k = $0; sub(/[ \t]*:.*$/, "", k); skip = (index(DROP, " " k " ") > 0)
        if (!skip && RENAME == 1 && k == "objective") { sub(/^objective/, "description") }
      }
      if (!skip) print
      next
    }
    { print }' "$1"
}

# dsm migrate --to 2.1 [dir] [-n] [--commit] [--move]
_mg21_cmd() {
  local p t i add drop rename v d st q n=0 moved=0 key mk sup date
  local dry=${CLI_OPT[dry-run]:-false} commit=${CLI_OPT[commit]:-false} move=${CLI_OPT[move]:-false}
  local -a changed=() rows=()
  _fmt_source "${1:-}"
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC"): not a git repository"
  _fmt_require_v2
  _fmt_load
  _doc_ready
  if $commit && ! $dry; then
    [[ -z "$(git -C "$FMT_SRC" status --porcelain 2>/dev/null)" ]] ||
      anfs_fail 1 "the source has changes not committed: commit or put them aside first (--commit commits only what it changes)"
  fi
  for p in ${DOCS[@]+"${DOCS[@]}"}; do
    t="${D_TYPE[$p]}" i="${D_DOC[$p]}"
    case "$t" in log|transcript) continue ;; esac
    add="" drop="" rename=0
    local -a what=()
    IFS="$US" read -r v st d mk sup <<< "${D_HEAD[$p]}"
    if [[ -z "${D_TYPED[$p]}" ]]; then add+="type: $t"$'\n'; what+=("type $t"); fi
    if [[ -z "${D_ATTKIND[$p]}" && -z "$(_doc_title_written "$p")" && -n "${D_H1[$p]}" ]]; then
      _mg_q "${D_H1[$p]}"; add+="title: $REPLY"$'\n'; what+=(title)
    fi
    if _fmt_in "$t" "$FMT_DOC_DATED" && [[ -z "${i:+$(_val "$i" date; printf '%s' "$REPLY")}" ]]; then
      if [[ "$t" == adr && -n "$d" ]]; then date="$d"
      elif [[ -n "$d" ]]; then date="$d"
      elif [[ -n "$v" ]]; then date="$v"
      else _mg21_first_date "$p"; date="$REPLY"
      fi
      if [[ -n "$date" ]]; then add+="date: $date"$'\n'; what+=("date $date"); fi
    fi
    # status: an ADR's from its lines; a living document's legacy words mapped; a snapshot's dropped
    local cur=""
    [[ -z "$i" ]] || { _val "$i" status; cur="$REPLY"; }
    if [[ "$t" == adr ]]; then
      if [[ -n "$cur" ]]; then _mg21_status_adr "$cur"; else _mg21_status_adr "$st"; fi
      if [[ -n "$REPLY" && "$REPLY" != "$cur" ]]; then
        [[ -z "$cur" ]] || drop+=" status"
        add+="status: $REPLY"$'\n'; what+=("status $REPLY")
      fi
      if [[ -n "$mk" && -z "${D_MAKERS[$p]}" ]]; then _mg_q "$mk"; add+="decision-makers: [$REPLY]"$'\n'; what+=(decision-makers); fi
      if [[ -n "$sup" && -z "${D_SUPERSEDES[$p]}" && "$sup" =~ \]\(([^\)#]+) ]]; then
        local s="${BASH_REMATCH[1]}" dir="${p%/*}"
        [[ "$s" == */* ]] || s="$dir/$s"
        if [[ -f "$FMT_SRC/$s" ]]; then add+="supersedes: [$s]"$'\n'; what+=(supersedes); fi
      fi
    elif [[ -n "$cur" ]]; then
      if _fmt_in "$t" "$FMT_DOC_SNAPSHOTS report"; then
        drop+=" status"; what+=("status dropped (was: $cur)")
      else
        _mg21_status_living "$cur"
        if [[ "$REPLY" != "$cur" ]]; then drop+=" status"; add+="status: $REPLY"$'\n'; what+=("status $REPLY (was: $cur)"); fi
      fi
    fi
    if [[ -n "$i" && -n "${DOC_VAL["$i$US"objective]+x}" ]]; then
      if [[ -z "${D_DESC[$p]}" ]]; then rename=1; what+=("objective made description"); else drop+=" objective"; what+=("objective dropped"); fi
    fi
    [[ ${#what[@]} -gt 0 ]] || continue
    n=$(( n + 1 ))
    changed+=("$p")
    local said
    said=$(IFS=,; printf '%s' "${what[*]}"); said="${said//,/, }"
    if $dry; then anfs_item "$p" "would write" "$said"; continue; fi
    _mg21_rewrite "$FMT_SRC/$p" "${add%$'\n'}" "$drop" "$rename" > "$FMT_SRC/$p.dsm-tmp" &&
      mv -- "$FMT_SRC/$p.dsm-tmp" "$FMT_SRC/$p" || anfs_fail 1 "cannot write $p"
    anfs_item "$p" written "$said"
  done
  # the store declares 2.1: format: in its .anfs/store.yml
  _doc_declared
  if ! $FMT_V21; then
    if $dry; then anfs_item "$DSM_STORE_FILE" "would write" "format: 2.1"
    else
      _mgd_set_format 2.1
      anfs_item "$DSM_STORE_FILE" written "format: 2.1"
    fi
    changed+=("$DSM_STORE_FILE")
  fi
  if $commit && ! $dry && [[ ${#changed[@]} -gt 0 ]]; then
    _mg21_commit "format 2.1: documents typed by front matter" "${changed[@]}"
  fi
  # --move: a document whose type has a home, moved there (git mv), links to it rewritten
  if $move; then
    local home
    declare -gA MG_MOVED=() MG_DIRS=() MG_ORIGIN=()
    MG_MOVES=() MG_LINKED=() MG_EXISTS=() MG_DRY=$dry
    mapfile -t MG_EXISTS < <(cd "$FMT_SRC" && find . \( -name .git -o -path ./reports \) -prune -o -print | sed 's|^\./||' | grep -v '^\.$')
    for p in ${DOCS[@]+"${DOCS[@]}"}; do
      case "${D_TYPE[$p]}" in adr) home="$DOC_ADR_DIR" ;; standard) home="$DOC_STD_DIR" ;; *) continue ;; esac
      [[ "${p%/*}" != "$home" && -z "${D_ATTKIND[$p]}" ]] || continue
      [[ ! -e "$FMT_SRC/$home/${p##*/}" ]] || { anfs_warn "$p: $home/${p##*/} exists: not moved"; continue; }
      _mg_mv "$p" "$home/${p##*/}"
      moved=$(( moved + 1 ))
      anfs_item "$p" "$($dry && echo "would move" || echo moved)" "$home/${p##*/}"
    done
    if (( moved > 0 )); then
      _mg_links
      local l
      $dry || for l in ${MG_LINKED[@]+"${MG_LINKED[@]}"}; do anfs_item "$l" "links rewritten"; done
      if $commit && ! $dry; then
        local -a paths=()
        local row
        for row in "${MG_MOVES[@]}"; do paths+=("${row%%"$US"*}" "${row#*"$US"}"); done
        _mg21_commit "format 2.1: documents moved to their type's home, links rewritten" "${paths[@]}" ${MG_LINKED[@]+"${MG_LINKED[@]}"}
      fi
    fi
  fi
  if anfs_json_on; then
    anfs_result dry_run "$dry" documents# "${#DOCS[@]}" written# "$n" moved# "$moved"
    return 0
  fi
  if (( n == 0 && moved == 0 )); then
    anfs_info "$(anfs_display "$FMT_SRC"): every document has its front matter (format 2.1)"
    return 0
  fi
  anfs_summary "$($dry && echo "would migrate" || echo migrated) $(anfs_display "$FMT_SRC") to format 2.1: $n of ${#DOCS[@]} documents given front matter$($move && printf ', %s moved' "$moved")"
  $dry || anfs_next "dsm validate $(anfs_display "$FMT_SRC"); a description (one sentence, what it concluded) on each over time"
}

# Commit <message> with only <paths> (git add -A of them; the trailers given)
_mg21_commit() {
  local msg="$1" t tr=""
  shift
  [[ -n "$(git -C "$FMT_SRC" status --porcelain -- "$@" 2>/dev/null)" ]] || return 0
  # a path moved away (git mv staged it) is not added again
  local -a here=()
  for t in "$@"; do [[ ! -e "$FMT_SRC/$t" ]] || here+=("$t"); done
  [[ ${#here[@]} -eq 0 ]] || git -C "$FMT_SRC" add -A -- "${here[@]}" || anfs_fail 1 "git add failed"
  local -a args=(-q -m "$msg")
  tr=$(_mg_trailers)
  [[ -z "$tr" ]] || args+=(-m "$tr")
  git -C "$FMT_SRC" commit "${args[@]}" -- "$@" || anfs_fail 1 "git commit failed: $msg"
  anfs_item "$(git -C "$FMT_SRC" log -1 --format='%h %s' | cut -c1-90)" committed
}

# --- Onto dsm's files (the default) ---------------------------------------------------------------

# format: <version> written into the store's .anfs/store.yml (made when it has none)
_mgd_set_format() {
  local f="$FMT_SRC/$DSM_STORE_FILE"
  mkdir -p -- "${f%/*}" || anfs_fail 1 "cannot make $(anfs_display "${f%/*}")"
  [[ -f "$f" ]] || printf '%s\n' "$MGD_HEAD" > "$f"
  V="$1" yq -i '.format = strenv(V)' "$f" || anfs_fail 1 "cannot write $(anfs_display "$f")"
}

MGD_HEAD="# The docs store's own settings (dsm, FORMAT.md 2.6), beside its .anfs/id: its items' id
# prefix, its documents' homes and types, its planned repos, what each priority means, its format."

# The old trailer's commits of repo <r>, every branch and remote branch here: "<sha> TAB <ref>" a
# line, each ref an item's id or a catalog row's <unit>#<slug>
_mgd_old_commits() {
  local r="$1" key="${DSM_OLD_TOOL^}-Item" sha vals v
  local -a vl=()
  while IFS=$'\x1f' read -r sha vals; do
    [[ -n "$sha" ]] || continue
    IFS=$'\x1e' read -ra vl <<< "$vals" || true
    for v in ${vl[@]+"${vl[@]}"}; do
      v="${v//[[:space:]]/}"
      [[ "$v" =~ $FMT_ID_RE || "$v" =~ ^[a-z0-9][a-z0-9._-]*#[a-z0-9][a-z0-9._-]*$ ]] || continue
      printf '%s\t%s\n' "$sha" "$v"
    done
  done < <(git -C "$r" log --branches --remotes --grep="^$key: " \
    --format="%H%x1f%(trailers:key=$key,valueonly,separator=%x1e)" 2>/dev/null)
}

# dsm migrate [dir] [-n] [--commit]: the store onto dsm's files (the header's steps)
_mgd_cmd() {
  local dry=${CLI_OPT[dry-run]:-false} commit=${CLI_OPT[commit]:-false}
  local old sf mf r id added=0 total=0
  local -a changed=() repos=()
  _fmt_source "${1:-}"
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC"): not a git repository"
  _fmt_require_v2
  [[ -n "$FMT_PI" ]] ||
    anfs_fail_next 1 "dsm store list" "$(anfs_display "$FMT_SRC") is no store dsm finds here (a space's dsm.stores names it)"
  if $commit && ! $dry; then
    [[ -z "$(git -C "$FMT_SRC" status --porcelain -- .anfs README.md units "$DSM_OLD_FILE" 2>/dev/null)" ]] ||
      anfs_fail 1 ".anfs/, README.md, units/ or $DSM_OLD_FILE have changes not committed: commit or put them aside first"
  fi
  old="$FMT_SRC/$DSM_OLD_FILE" sf="$FMT_SRC/$DSM_STORE_FILE" mf="$FMT_SRC/$DSM_MAP_FILE"
  # 0. the old file's repos: (whose commits counted for its items) all in the store's tree, or
  # their progress would be lost: refused, naming them, until the space has them
  if [[ -f "$old" ]]; then
    local -a outside=()
    local -A tree=()
    IFS="$RS" read -ra repos <<< "${P_RCANON[$FMT_PI]}"
    for r in "${repos[@]}" "${P_SCANON[$FMT_PI]}"; do [[ -z "$r" ]] || tree[$r]=1; done
    _project_lib; _pj_lists
    while IFS= read -r id; do
      [[ -n "$id" ]] || continue
      if _pj_resolve "$id"; then anfs_canon_reply "$REPLY"; [[ -z "${tree[$REPLY]:-}" ]] || continue; fi
      outside+=("$id")
    done < <(yq -r '.repos // [] | select(tag == "!!seq") | .[] | select(tag == "!!str")' "$old" 2>/dev/null)
    if [[ ${#outside[@]} -gt 0 ]]; then
      printf -v id '%s, ' "${outside[@]}"
      anfs_fail 1 "$DSM_OLD_FILE's repos: names ${id%, }, not in the store's tree: their commits would not be mapped (make them its space's repositories, a source as {source: <org>/<label>}, then dsm migrate again)"
    fi
    repos=()
  fi
  # 1. store.yml, from the old settings file: the records' keys move, the old ones (name, level,
  # repos) go, another tool's stay
  if [[ ! -f "$sf" ]]; then
    local keys="" json='{}' ours=false
    if [[ -f "$old" ]]; then
      json=$(yq -o=json -I=0 '.' "$old" 2>/dev/null) || anfs_fail 1 "$(anfs_display "$old"): not YAML"
      [[ "$json" != null ]] || json='{}'
      keys=$(jq -r 'if type == "object" then [keys[] | select(. == "prefix" or . == "docs" or . == "adr" or . == "planned" or . == "priorities")] | join(" ") else "" end' <<< "$json")
      ! jq -e 'type == "object" and (has("name") or has("level") or has("repos"))' >/dev/null <<< "$json" || ours=true
    fi
    [[ -z "$keys" ]] || ours=true
    if $dry; then
      anfs_item "$DSM_STORE_FILE" "would write" "${keys:-prefix}${keys:+ (from $DSM_OLD_FILE)}"
    else
      mkdir -p -- "${sf%/*}"
      {
        printf '%s\n' "$MGD_HEAD"
        if [[ -n "$keys" ]]; then
          yq '... comments = "" | pick(["prefix", "docs", "adr", "planned", "priorities"])' "$old"
        else
          _fmt_load; FMT_PREFIX=""; _fmt_prefix
          printf 'prefix: %s\n' "$FMT_PREFIX"
        fi
      } > "$sf.tmp" && mv -- "$sf.tmp" "$sf" || anfs_fail 1 "cannot write $(anfs_display "$sf")"
      anfs_item "$DSM_STORE_FILE" written "${keys:-prefix}${keys:+ (from $DSM_OLD_FILE)}"
      if $ours; then
        yq -i 'del(.prefix) | del(.docs) | del(.adr) | del(.planned) | del(.priorities) | del(.name) | del(.level) | del(.repos)' "$old"
        if [[ "$(yq 'length' "$old" 2>/dev/null)" == 0 ]]; then
          git -C "$FMT_SRC" rm -q --cached -- "$DSM_OLD_FILE" 2>/dev/null || true
          rm -f -- "$old"
          anfs_item "$DSM_OLD_FILE" removed "nothing of another tool's in it"
        else
          anfs_item "$DSM_OLD_FILE" kept "its other keys ($(yq -r 'keys | join(", ")' "$old" 2>/dev/null)): another tool's"
        fi
        changed+=("$DSM_OLD_FILE")
      fi
    fi
    changed+=("$DSM_STORE_FILE")
  fi
  # 2. the README's old format line into store.yml's format:
  if [[ -f "$FMT_SRC/README.md" ]] && grep -q "^$DSM_OLD_TOOL-format:" "$FMT_SRC/README.md"; then
    local v
    v=$(awk -v P="^$DSM_OLD_TOOL-format:" '$0 ~ P { sub(P "[ \t]*", ""); sub(/[ \t].*$/, ""); print; exit }' "$FMT_SRC/README.md")
    if $dry; then anfs_item README.md "would move" "its format line ($v) into $DSM_STORE_FILE"
    else
      [[ -z "$v" ]] || _mgd_set_format "$v"
      awk -v P="^$DSM_OLD_TOOL-format:" '$0 ~ P { drop = 1; next } { print }' "$FMT_SRC/README.md" > "$FMT_SRC/README.md.dsm-tmp" &&
        mv -- "$FMT_SRC/README.md.dsm-tmp" "$FMT_SRC/README.md"
      # a blank line left at the end by the line's going
      printf '%s\n' "$(< "$FMT_SRC/README.md")" > "$FMT_SRC/README.md.dsm-tmp" && mv -- "$FMT_SRC/README.md.dsm-tmp" "$FMT_SRC/README.md"
      anfs_item README.md moved "its format line ($v) into $DSM_STORE_FILE"
    fi
    changed+=(README.md "$DSM_STORE_FILE")
  fi
  # 3. the units' markers
  local u n=0
  for u in "$FMT_SRC"/units/*.md; do
    [[ -f "$u" ]] && grep -qF -- "$FMT_ITEMS_OLD_B" "$u" || continue
    n=$(( n + 1 ))
    changed+=("units/${u##*/}")
    $dry && continue
    awk -v OB="$FMT_ITEMS_OLD_B" -v OE="$FMT_ITEMS_OLD_E" -v B="$FMT_ITEMS_BEGIN" -v E="$FMT_ITEMS_END" \
      '$0 == OB { print B; next } $0 == OE { print E; next } { print }' "$u" > "$u.dsm-tmp" && mv -- "$u.dsm-tmp" "$u"
  done
  (( n == 0 )) || anfs_item units "$($dry && echo "would mark" || echo marked)" "$n units' generated lists, dsm's markers"
  # 4. the map: the old trailer's commits of the store's repos, the source too
  IFS="$RS" read -ra repos <<< "${P_RCANON[$FMT_PI]}"
  repos+=("$FMT_SRC")
  local tmp
  tmp=$(mktemp "${TMPDIR:-/tmp}/dsm-map.XXXXXX") || anfs_fail 1 "no temporary file"
  local -A seen=()
  for r in "${repos[@]}"; do
    [[ -n "$r" && -d "$r" ]] || continue
    _common_of "$r" || continue
    [[ -z "${seen[$REPLY]:-}" ]] || continue
    seen[$REPLY]=1
    _mgd_old_commits "$r" >> "$tmp"
  done
  local have=0 want
  [[ ! -f "$mf" ]] || have=$(grep -vc '^#' "$mf" || true)
  {
    [[ ! -f "$mf" ]] || grep -v '^#' "$mf" || true
    cat -- "$tmp"
  } | LC_ALL=C sort -u > "$tmp.all"
  want=$(grep -c . "$tmp.all" || true)
  added=$(( want - have ))
  total=$(cut -f1 "$tmp.all" | LC_ALL=C sort -u | grep -c . || true)
  if (( added > 0 )); then
    if $dry; then anfs_item "$DSM_MAP_FILE" "would map" "$added more trailers ($total commits)"
    else
      mkdir -p -- "${mf%/*}"
      {
        printf '# The commits for this store'\''s items from before dsm (dsm migrate; FORMAT.md 7): <sha> TAB <ref>\n'
        printf '# a line, from their old trailer. dsm reads these and the %s: trailer; never edited by hand.\n' "$DSM_TRAILER"
        cat -- "$tmp.all"
      } > "$mf" || anfs_fail 1 "cannot write $(anfs_display "$mf")"
      anfs_item "$DSM_MAP_FILE" written "$added more trailers ($total commits)"
    fi
    changed+=("$DSM_MAP_FILE")
  fi
  rm -f -- "$tmp" "$tmp.all"
  # the finder reads the store again
  $dry || rm -f -- "$STORES_CACHE"
  if $commit && ! $dry && [[ ${#changed[@]} -gt 0 ]]; then
    local -a uniq=() p
    local -A u2=()
    for p in "${changed[@]}"; do [[ -n "${u2[$p]:-}" ]] || { u2[$p]=1; uniq+=("$p"); }; done
    _mg21_commit "dsm migrate: the store's own files (.anfs/store.yml, the commits' map)" "${uniq[@]}"
  fi
  if anfs_json_on; then
    anfs_result dry_run "$dry" changed# "${#changed[@]}" mapped# "$added" commits# "$total"
    return 0
  fi
  if [[ ${#changed[@]} -eq 0 ]]; then
    anfs_info "$(anfs_display "$FMT_SRC"): on dsm's files already ($total commits mapped)"
    return 0
  fi
  anfs_summary "$($dry && echo "would migrate" || echo migrated) $(anfs_display "$FMT_SRC") onto dsm's files"
  $dry || $commit || anfs_next "commit them (git commit --only -- ${changed[*]}), then dsm validate"
}
