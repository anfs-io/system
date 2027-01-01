#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are dsm's, format.sh's and index.sh's (P_*, FMT_*, IDX_*)
# References across stores (anfs-ivt4w; anfs-ici0c "References across stores"; FORMAT.md 2.11): a
# reference is a store and an id, `{store_id: <store id>, record_id: <item id or doc path>}`, as a foreign
# key across databases. Front matter names them in `refs:` (or any key, in that shape); prose names
# a record by its id alone (`vl3fvukzbv`, `lgat-x1y2`), found through the stores' indexes (the
# docs stores wsm's roles give: dsm store list; thistle, anfs-mdzl4: an id says nothing of its
# store), or qualified (`<store id>:<id>`); a Markdown link to an item's file is a reference too.
# Nothing is written on the other side: backlinks are computed from the index (index.sh's links
# table), each store's own, ATTACHed. Sourced by format.sh.
#
#   _ref_stores                 REF_BYID[store id or wsm id] (its index), REF_PFX (the prefixes here)
#   _ref_prefixes               those prefixes, sorted, one line (the index's links depend on them)
#   _ref_ids <i>                the ids store <i> holds, once: REF_AT[<i> US <id>]
#   _ref_entry <text>           one written reference into RE_Q (its store, "" bare) and RE_T
#   _ref_resolve <q> <t> [home] where it is: RR_I (the store), RR_PATH, RR_TYPE, RR_STATUS, RR_AMBIG
#   _ref_scan <home> <file>...  every reference the files make (front matter and bodies), as records
#   _ref_lint                   [lint: xref] over the source
#   _ref_show <id> <file>       dsm show's refs (out) and backlinks (in)

# What a body's references are, one record a line: <kind>, <file>, <line>, <store>,
# <target>, US-separated. kind B a bare id (a reference when a store has it): a word that can only
# be an id, never an English one: the engine's shape with a digit and a letter in it
# (`vl3fvukzbv`, never `background`), or <prefix>-<hash> with one of PFX's prefixes, the stores'
# here (`anfs-mdzl4`, never `self-hosted`; a store's old ids, anfs-mdzl4 point 6). Every such word
# was once a row (35,000 of anfs's prose), Q a qualified one (<store id>:<id>), L a relative link to what may be an item's file (_ref_scan checks it is one; store "b"
# when it is backticked from the source's root, as lint's link check reads it). Front matter and
# fenced code are skipped
# shellcheck disable=SC2016
_REFS_AWK='
BEGIN { IDRE = "^(" IDS ")$"; TOKRE = "[a-z0-9]+:(" IDS ")|" IDS
        n = split(PFX, a, " "); for (i = 1; i <= n; i++) pfx[a[i]] = 1 }
# the id grammar (dsm.sh, its lengths apart): LEN of base36, or <prefix>-<hash> (a prefix never LEN)
function idok(t,   p, h) {
  if (t !~ IDRE) return 0
  if (t !~ /-/) return length(t) == LEN
  p = t; sub(/-.*$/, "", p); h = t; sub(/^[^-]*-/, "", h)
  return length(p) <= PMAX && length(p) != LEN && length(h) >= HMIN && length(h) <= HMAX
}
# an id written bare in prose: never a word of English (above)
function bare(t,   p) {
  if (!idok(t)) return 0
  if (t !~ /-/) return t ~ /[0-9]/ && t ~ /[a-z]/
  p = t; sub(/-.*$/, "", p)
  return p in pfx
}
function out(k, s, t) { printf "%s%s%s%s%s%s%s%s%s\n", k, US, FILENAME, US, FNR, US, s, US, t }
function link(target, b,   base, id) {
  sub(/#.*$/, "", target); sub(/^<|>$/, "", target)
  if (target !~ /\.md$/) return
  base = target; sub(/^.*\//, "", base); sub(/\.md$/, "", base)
  if (base ~ /\./) return
  id = base
  while (id != "" && !idok(id)) { if (id !~ /-[^-]*$/) { id = ""; break } sub(/-[^-]*$/, "", id) }
  if (id != "") out("L", b, target US id)
}
FNR == 1 { fm = ($0 ~ /^---[ \t]*$/); fence = 0; if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
/^[ \t]*(```|~~~)/ { fence = !fence; next }
fence { next }
{
  line = $0
  t = line
  while (match(t, /\]\([^) \t]+\)/)) {
    target = substr(t, RSTART + 2, RLENGTH - 3); t = substr(t, RSTART + RLENGTH)
    if (target ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:/ || target ~ /^#/ || target ~ /^\//) continue
    link(target, "")
  }
  t = line
  while (IDIR != "" && match(t, "`" IDIR "/[A-Za-z0-9_./#-]+`")) {
    target = substr(t, RSTART + 1, RLENGTH - 2); t = substr(t, RSTART + RLENGTH)
    link(target, "b")
  }
  # ids: a token that is a whole word (not a path, not part of a longer word)
  t = line; off = 0
  while (match(t, TOKRE)) {
    tok = substr(t, RSTART, RLENGTH)
    st = off + RSTART; en = st + RLENGTH
    pre = (st > 1) ? substr(line, st - 1, 1) : ""
    post = substr(line, en, 1); post2 = substr(line, en + 1, 1)
    off = en - 1; t = substr(line, en)
    if (pre ~ /[A-Za-z0-9_\/.:@-]/ || post ~ /[A-Za-z0-9_\/-]/) continue
    if (post == "." && post2 ~ /[A-Za-z0-9]/) continue
    if (tok ~ /:/) {
      q = tok; sub(/:.*$/, "", q); id = tok; sub(/^[^:]*:/, "", id)
      if (idok(id) && length(q) == LEN) out("Q", q, id)
      else if (bare(id)) out("B", "", id)
      continue
    }
    if (bare(tok)) out("B", "", tok)
  }
}
'

# Every store on the machine by id, once: REF_BYID[<store id>] and REF_BYID[<wsm repository id>]
# (its index), REF_ORDER (every store's index, in dsm store list's order), REF_PFX[<prefix>] (a
# store has it: what a bare old id in prose is read by, never what finds its store)
_ref_stores() {
  local i
  [[ -z "${_REF_STORES_DONE:-}" ]] || return 0
  _stores_load
  declare -gA REF_BYID=() REF_PFX=()
  REF_ORDER=()
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok ]] || continue
    REF_ORDER+=("$i")
    REF_PFX[${P_PREFIX[$i]:-${P_NAME[$i]}}]=1
    [[ -z "${P_STORE[$i]}" ]] || REF_BYID[${P_STORE[$i]}]="$i"
    [[ -z "${P_SID[$i]}" ]] || REF_BYID[${P_SID[$i]}]="$i"
  done
  _REF_STORES_DONE=1
}

# The prefixes known here, sorted, one line (the index's links depend on them: meta's prefixes)
_ref_prefixes() {
  _ref_stores
  REPLY=$(printf '%s\n' "${!REF_PFX[@]}" | LC_ALL=C sort | tr '\n' ' ')
  REPLY="${REPLY% }"
}

# The ids store <i> holds, from its index (brought current once a run; the one dsm show read from
# a moment ago as it is): every record's of every kind, every document's own (docs.doc_id),
# every notice's, into REF_AT[<i> US <id>]=<path> US <noun> (item, unit, report, ..., doc,
# notice); and its names, REF_NM[<i> US <name>]=<id> (a record's, a document's: what validate
# says a reference holding a name should hold). A store whose index cannot be read holds none here
# (its items' files are still found: _ref_exists). FMT_SRC, FMT_PI and IDX_DB are put back
declare -gA REF_AT=() REF_IDS_READ=() REF_NM=()
_ref_ids() {
  local i="$1" src0="${FMT_SRC:-}" pi0="${FMT_PI:-}" db0="${IDX_DB:-}" rows id path ty nsql
  [[ -z "${REF_IDS_READ[$i]:-}" ]] || return 0
  REF_IDS_READ[$i]=1
  [[ -n "$i" && -n "${P_SCANON[$i]:-}" ]] || return 0
  _index_lib
  FMT_SRC="${P_SCANON[$i]}" FMT_PI="$i"
  if _idx_usable && { [[ "$IDX_DB" == "${_IDX_SHOW_DB:-}" || "$IDX_DB" == "$db0" ]] || _idx_refresh 2>/dev/null; }; then
    _rec_noun_sql type; nsql="$REPLY"
    rows=$(_idx_sql -noheader -list -separator "$US" -nullvalue '' "
      SELECT id, path, $nsql, coalesce(name, '') FROM records WHERE id <> ''
      UNION ALL SELECT doc_id, path, 'doc', coalesce(name, '') FROM docs WHERE coalesce(doc_id, '') <> ''
      UNION ALL SELECT id, path, 'notice', '' FROM notices WHERE coalesce(id, '') <> '';" 2>/dev/null) || rows=""
    local nm
    while IFS="$US" read -r id path ty nm; do
      [[ -n "$id" ]] || continue
      [[ -n "${REF_AT[$i$US$id]+x}" ]] || REF_AT[$i$US$id]="$path$US${ty:-doc}"
      [[ -z "$nm" || "$nm" == "$id" || -n "${REF_NM[$i$US$nm]+x}" ]] || REF_NM[$i$US$nm]="$id"
    done <<< "$rows"
  fi
  FMT_SRC="$src0" FMT_PI="$pi0" IDX_DB="$db0"
}

# A store's label (its prefix, as dsm store list names it) and its key (its id, else its space's id)
_ref_label() { REPLY="${P_NAME[$1]}"; }
_ref_key() { REPLY="${P_STORE[$1]:-${P_SID[$1]}}"; }

# One written reference into RE_Q (its store as written: a store id, a wsm repository id; "" bare)
# and RE_T (an item id, a unit, a document's path): `{store_id: S, record_id: X}`, `S:X` or `X`. 1 when it is
# none of them
_ref_entry() {
  local s="$1" part k v
  local -a parts=()
  RE_Q="" RE_T=""
  s="${s#"${s%%[![:space:]]*}"}" s="${s%"${s##*[![:space:]]}"}"
  [[ -n "$s" ]] || return 1
  if [[ "$s" == \{*\} ]]; then
    s="${s:1:${#s}-2}"
    IFS=, read -ra parts <<< "$s"
    for part in "${parts[@]}"; do
      [[ "$part" == *:* ]] || return 1
      k="${part%%:*}" v="${part#*:}"
      k="${k//[[:space:]]/}"
      v="${v#"${v%%[![:space:]]*}"}" v="${v%"${v##*[![:space:]]}"}"
      v="${v#[\"\']}" v="${v%[\"\']}"
      case "$k" in
        store_id) RE_Q="$v" ;;
        record_id) RE_T="$v" ;;
        *) return 1 ;;
      esac
    done
    [[ -n "$RE_Q" && -n "$RE_T" ]]
    return
  fi
  [[ "$s" != *[[:space:]]* ]] || return 1
  if [[ "$s" == *:* ]]; then
    RE_Q="${s%:*}" RE_T="${s##*:}"
    [[ -n "$RE_Q" && -n "$RE_T" ]]
    return
  fi
  RE_T="$s"
}

# Whether store <i> has <target>: a record by its id (an item's own file, <dir>/<id>[-<slug>].md,
# its type's declared directory, REC_IDIR; a notice of its register, notices/<id>.yml, FORMAT.md
# 2.12; else any record or document its index holds by that id: _ref_ids), a unit (units/<id>.md,
# a unit named before it had an id) or a document's path. REPLY its path (relative), RR_TYPE
# item, notice, unit, doc, or another record kind's noun
_ref_exists() {
  local src="${P_SCANON[$1]}" t="$2" f b
  REPLY="" RR_TYPE=""
  [[ -n "$src" && -n "$t" ]] || return 1
  _rec_types
  if [[ "$t" =~ $FMT_ID_RE ]]; then
    for f in "$src/$REC_IDIR/$t.md" "$src/$REC_IDIR/$t"-*.md; do
      [[ -n "$REC_IDIR" && -f "$f" ]] || continue
      b="${f##*/}"
      [[ "${b%.md}" != *.* ]] || continue
      REPLY="$REC_IDIR/$b" RR_TYPE=item
      return 0
    done
    if [[ -f "$src/notices/$t.yml" ]]; then REPLY="notices/$t.yml" RR_TYPE=notice; return 0; fi
    _ref_ids "$1"
    if [[ -n "${REF_AT[$1$US$t]+x}" ]]; then
      REPLY="${REF_AT[$1$US$t]%%"$US"*}" RR_TYPE="${REF_AT[$1$US$t]#*"$US"}"
      [[ -f "$src/$REPLY" ]] && return 0
      REPLY="" RR_TYPE=""
    fi
    # a unit's part (a decision) by its id: the units' tool's answer, the store read's
    if [[ "$src" == "${FMT_SRC:-}" && "$t" =~ ^[0-9a-z]{$DSM_ID_LEN}$ ]]; then
      _doc_unit_decisions
      if [[ -n "${UNIT_DEC_ID[$t]:-}" ]]; then REPLY="${UNIT_DEC_ID[$t]}" RR_TYPE=decision; return 0; fi
    fi
    # a unit named before units had ids (its name its id): units/<name>.md
    [[ -n "$REC_UDIR" && -f "$src/$REC_UDIR/$t.md" ]] || return 1
    REPLY="$REC_UDIR/$t.md" RR_TYPE=unit
    return 0
  fi
  if [[ "$t" == */* || "$t" == *.md ]]; then
    [[ "$t" != *..* && -f "$src/$t" ]] || return 1
    REPLY="$t" RR_TYPE=doc
    # an item's or a unit's own file, by its kind's declared place (the store's rules)
    _rec_place_re "$REC_ITYPE"
    [[ -z "$REPLY" || ! "$t" =~ $REPLY ]] || RR_TYPE=item
    _rec_place_re "$REC_UTYPE"
    [[ -z "$REPLY" || ! "$t" =~ $REPLY ]] || RR_TYPE=unit
    # a unit named before units had ids: units/<name>.md (dsm migrate gives it one)
    [[ -z "$REC_UDIR" || "$t" != "$REC_UDIR"/* || "${t#"$REC_UDIR"/}" == */* || "${t#"$REC_UDIR"/}" == *.*.md ]] || RR_TYPE=unit
    REPLY="$t"
    return 0
  fi
  [[ -n "$REC_UDIR" && -f "$src/$REC_UDIR/$t.md" ]] || return 1
  REPLY="$REC_UDIR/$t.md" RR_TYPE=unit
}

# Where reference <q> <t> is, from store <home> ("" none): RR_I (the store's index), RR_PATH,
# RR_TYPE, RR_STATUS (ok; missing: the store has no such id, RR_I "" when no store here has a bare
# id; nostore: <q> names no store here), RR_AMBIG (true: a bare id two stores have, one given
# before ids were the engine's alone), RR_ALSO (the other stores that have it). A bare id is
# found through the stores' indexes, never from the id (thistle, anfs-mdzl4): the home store
# first, then those above it, nearest first, then every other; a bare path or unit: the home
# store's. <q> "." is the home store. 1 when it is not ok
_ref_resolve() {
  local q="$1" t="$2" home="${3:-}" c ty=""
  local -a order=()
  RR_I="" RR_PATH="" RR_TYPE="" RR_STATUS="" RR_AMBIG=false RR_ALSO=""
  _ref_stores
  if [[ -n "$q" ]]; then
    if [[ "$q" == . ]]; then RR_I="$home"; else RR_I="${REF_BYID[$q]:-}"; fi
    [[ -n "$RR_I" ]] || { RR_STATUS=nostore; return 1; }
    if _ref_exists "$RR_I" "$t"; then RR_PATH="$REPLY" RR_STATUS=ok; return 0; fi
    RR_STATUS=missing
    return 1
  fi
  if [[ ! "$t" =~ $FMT_ID_RE ]]; then
    [[ -n "$home" ]] || { RR_STATUS=nostore; return 1; }
    RR_I="$home"
    if _ref_exists "$RR_I" "$t"; then RR_PATH="$REPLY" RR_STATUS=ok; return 0; fi
    RR_STATUS=missing
    return 1
  fi
  if [[ -n "$home" ]]; then _store_chain "$home"; order=("${CHAIN[@]}"); fi
  for c in "${REF_ORDER[@]}"; do _fmt_in "$c" "${order[*]:-}" || order+=("$c"); done
  for c in "${order[@]}"; do
    _ref_exists "$c" "$t" || continue
    if [[ -z "$RR_I" ]]; then RR_I="$c" RR_PATH="$REPLY" ty="$RR_TYPE"
    else RR_ALSO+="${RR_ALSO:+ }$c" RR_AMBIG=true
    fi
  done
  if [[ -n "$RR_I" ]]; then RR_TYPE="${ty:-item}" RR_STATUS=ok; return 0; fi
  RR_STATUS=missing
  return 1
}

# <path> made absolute (against <dir>) with its . and .. segments folded, into REPLY
_ref_norm() {
  local p="$1" dir="$2" seg
  local -a out=() segs=()
  [[ "$p" == /* ]] || p="$dir/$p"
  IFS=/ read -ra segs <<< "$p"
  for seg in "${segs[@]}"; do
    case "$seg" in
      ""|.) ;;
      ..) [[ ${#out[@]} -eq 0 ]] || unset 'out[${#out[@]}-1]' ;;
      *) out+=("$seg") ;;
    esac
  done
  REPLY="/$(IFS=/; printf '%s' "${out[*]}")"
}

# The store a file at <abs> is in, into REPLY (its index; "" none): the longest source it is under
_ref_store_at() {
  local abs="$1" i best=""
  REPLY=""
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok && -n "${P_SCANON[$i]}" ]] || continue
    [[ "$abs" == "${P_SCANON[$i]}"/* ]] || continue
    [[ -n "$best" && ${#P_SCANON[$best]} -ge ${#P_SCANON[$i]} ]] || best="$i"
  done
  REPLY="$best"
}

# Every reference <file>... make (absolute paths, of the source <src>, store <home>; "" none), one
# record a line: <file> US <line> US <via> US <store> US <target>. via refs (a front matter `refs:`
# entry; its store as written, "" bare; a malformed one: store "!" and the text as target), prose
# (an id in the body: a bare one's store "", a qualified one's as written), link (a link to an
# item's file: store "." when it is the source's own, else that store's key). Status 1 when the
# bodies' awk fails (a batch of xargs's: one call's arguments are limited, ~8k paths on macOS), its
# records cut short
_ref_scan() {
  local home="$1" src="$2" file key kind val e ln k s t rest dir fd pid
  shift 2
  [[ $# -gt 0 ]] || return 0
  _ref_stores
  local -a es=()
  while IFS="$US" read -r file key kind val; do
    [[ "$key" == refs ]] || continue
    es=()
    if [[ "$kind" == l ]]; then IFS="$RS" read -ra es <<< "$val"; elif [[ "$kind" == s ]]; then es=("$val"); fi
    for e in "${es[@]}"; do
      ln=$(grep -n -m1 -F -- "$e" "$file" 2>/dev/null) && ln="${ln%%:*}" || ln=1
      if _ref_entry "$e"; then printf '%s\n' "$file$US$ln${US}refs$US$RE_Q$US$RE_T"
      else printf '%s\n' "$file$US$ln${US}refs$US!$US${e//$GS/ }"
      fi
    done
  done < <(_frontmatter "$@" | grep -F -- "${US}refs$US" || true)
  _rec_types
  _ref_prefixes
  # bytes, never characters (LC_ALL=C): the scan takes one byte either side of a word, and macOS's
  # awk fails a regex on half a character in a UTF-8 locale (towc: ×10, §1)
  exec {fd}< <(printf '%s\0' "$@" | LC_ALL=C xargs -0 awk -v PFX="$REPLY" -v US="$US" -v IDIR="$REC_IDIR" -v IDS="$DSM_ID_SHAPE" -v LEN="$DSM_ID_LEN" -v PMAX="$DSM_ID_PREFIX_MAX" -v HMIN="$DSM_ID_HASH_MIN" -v HMAX="$DSM_ID_HASH_MAX" "$_REFS_AWK")
  pid=$!
  while IFS="$US" read -r -u "$fd" k file ln s t rest; do
    case "$k" in
      B) [[ -n "${_REF_SCAN_NOBARE:-}" ]] || printf '%s\n' "$file$US$ln${US}prose$US$US$t" ;;
      Q) printf '%s\n' "$file$US$ln${US}prose$US$s$US$t" ;;
      L)
        [[ -z "${_REF_SCAN_NOLINKS:-}" ]] || continue
        if [[ "$s" == b ]]; then dir="$src"; else dir="${file%/*}"; fi
        _ref_norm "$t" "$dir"
        # an item's own file: <a store>/<dir>/<id>[-<slug>].md (its type's declared directory)
        local abs="$REPLY"
        [[ -n "$REC_IDIR" ]] || continue
        if [[ "$abs" == "$src/$REC_IDIR"/* ]]; then s=.
        else
          _ref_store_at "$abs"
          [[ -n "$REPLY" && "$abs" == "${P_SCANON[$REPLY]}/$REC_IDIR"/* ]] || continue
          _ref_key "$REPLY"; s="$REPLY"
        fi
        [[ "${abs##*/"$REC_IDIR"/}" != */* ]] || continue
        printf '%s\n' "$file$US$ln${US}link$US$s$US$rest"
        ;;
    esac
  done
  exec {fd}<&-
  wait "$pid"
}

# [lint: xref] (FORMAT.md 2.11): every `refs:` entry is a reference and resolves (a store not on
# this machine: a warning); a qualified id in prose resolves; a bare id in prose is a reference
# when a store has it, a word when none does: nothing to say of it. An entry two stores have (an
# id given before ids were the engine's alone) is a warning (qualify it). References that could
# not be read stop it
_ref_lint() {
  local file ln via q t rel key home="${FMT_PI:-}" what fd pid
  local -A seen=() said=()
  _ref_stores
  exec {fd}< <(_ref_lint_records "$home")
  pid=$!
  while IFS="$US" read -r -u "$fd" file ln via q t; do
    rel="${file#"$FMT_SRC"/}"
    [[ "$via" != link ]] || continue
    if [[ "$q" == "!" ]]; then
      _lint "$rel" "$ln" xref error "refs: $t is no reference: {store_id: <store id>, record_id: <item id or path>}, <store id>:<id>, or an id"
      continue
    fi
    # a bare id in prose: a reference when a store has it, else a word (nothing to say of it)
    [[ "$via" != prose || -n "$q" ]] || continue
    key="$q$US$t"
    if [[ -z "${seen[$key]+x}" ]]; then
      _ref_resolve "$q" "$t" "$home" || true
      seen[$key]="$RR_STATUS|$RR_AMBIG|$RR_I|$RR_ALSO"
    fi
    IFS='|' read -r RR_STATUS RR_AMBIG RR_I RR_ALSO <<< "${seen[$key]}"
    what="$via"; [[ "$via" != refs ]] || what="refs:"
    case "$RR_STATUS" in
      nostore) _lint "$rel" "$ln" xref warning "$what $q:$t: store $q is not on this machine (dsm store list)" ;;
      missing)
        if [[ "$via" == refs || -n "$q" ]]; then
          if [[ -n "$RR_I" ]]; then
            _ref_label "$RR_I"
            _ref_ids "$RR_I"
            # a reference holds an id (thistle, anfs-mdzl4): never a name, never an address
            if [[ -n "${REF_NM[$RR_I$US$t]:-}" ]]; then
              _lint "$rel" "$ln" xref error "$what $t is a name: a reference holds the id (${REF_NM[$RR_I$US$t]})"
            elif _fmt_address "$t"; then
              _lint "$rel" "$ln" xref error "$what $t is an address: a reference holds the record's id (dsm show $t)"
            else
              _lint "$rel" "$ln" xref error "$what $t is no item, unit or document of store $REPLY"
            fi
          else
            _lint "$rel" "$ln" xref error "$what $t: no store on this machine has a record with that id"
          fi
        fi ;;
    esac
    if [[ -z "$q" && "$RR_AMBIG" == true && -z "${said[$rel$US$t]:-}" ]]; then
      said[$rel$US$t]=1
      local c names=""
      for c in $RR_I $RR_ALSO; do names+="${names:+, }${P_NAME[$c]} (${P_STORE[$c]:-${P_SID[$c]}})"; done
      _lint "$rel" "$ln" xref warning "$t: several stores have it ($names): qualify it, <store id>:$t or {store_id: <store id>, record_id: $t}"
    fi
  done
  exec {fd}<&-
  wait "$pid" || anfs_fail 1 "the references of $(anfs_display "$FMT_SRC") could not be read"
}

# The references _ref_lint reads, _ref_scan's records (<file> US <line> US <via> US <store> US
# <target>): every .md file's of the source (none in a dot directory, node_modules, reports/, nor
# MIGRATION.md), their links to items' files and their bare ids left out (a bare id in prose is
# said nothing of: a reference, or a word). A file the index read (an item's, a unit's, a
# document's) from its links, each file's in the order _ref_scan made them (a refs: entry that is
# no reference: bad_refs', after them); the others (an attachment, a file the index does not
# hold) from the files
_ref_lint_records() {
  local home="$1" f rel out
  local -a files=() rest=()
  local -A held=()
  local _REF_SCAN_NOBARE=1 _REF_SCAN_NOLINKS=1 d notin=""
  # the record kinds' directories whose files are no documents (a report's): pruned, as declared
  _fmt_prune_args
  for d in "${FMT_PRUNE[@]}"; do
    [[ "$d" == "$FMT_SRC"/* ]] || continue
    d="${d#"$FMT_SRC"/}/*"; notin+="path NOT GLOB '${d//\'/\'\'}' AND "
  done
  while IFS= read -r -d '' f; do files+=("$f"); done < <(
    find "$FMT_SRC" \( -name '.*' -o -name node_modules "${FMT_PRUNE[@]}" \) -prune -o \
      -type f -name '*.md' ! -path "$FMT_SRC/MIGRATION.md" -print0 2>/dev/null)
  [[ ${#files[@]} -gt 0 ]] || return 0
  _index_lib
  _idx_ready
  while IFS= read -r rel; do [[ -z "$rel" ]] || held[$rel]=1; done < <(
    _idx_sql -noheader -list <<< "SELECT path FROM records UNION SELECT path FROM docs;" 2>/dev/null)
  if [[ ${#held[@]} -gt 0 ]]; then
    for f in "${files[@]}"; do [[ -n "${held[${f#"$FMT_SRC"/}]:-}" ]] || rest+=("$f"); done
    _idx_q "$FMT_SRC/"
    out=$(_idx_sql -noheader -list -separator "$US" -nullvalue '' <<SQL
SELECT $REPLY || path, line, via, store_id, target_id FROM (
  SELECT path, line, via, store_id, target_id, 0 AS bad, rowid AS r FROM links
    WHERE via <> 'link' AND (via = 'refs' OR store_id <> '')
  UNION ALL SELECT path, line, 'refs', '!', text, 1, rowid FROM bad_refs)
WHERE ${notin}path <> 'MIGRATION.md' AND '/' || path NOT GLOB '*/.*' AND '/' || path || '/' NOT GLOB '*/node_modules/*'
ORDER BY path, bad, r;
SQL
    ) || anfs_fail 1 "the index of $(anfs_display "$FMT_SRC") could not be read (dsm index --rebuild)"
    [[ -z "$out" ]] || printf '%s\n' "$out"
    [[ ${#rest[@]} -eq 0 ]] || _ref_scan "$home" "$FMT_SRC" "${rest[@]}"
    return 0
  fi
  _ref_scan "$home" "$FMT_SRC" "${files[@]}"
}

# One reference's record for dsm show: <id> US <type> US <store> US <store key> US <repo> US
# <path> US <title> US <state> US <via> US <resolved> US <ambiguous> US <url>, of store <i>
_ref_record() {
  local i="$1" id="$2" type="$3" path="$4" via="$5" ok="$6" amb="$7" asked="${8:-}" title="" state="" url=""
  local file key kind val
  if [[ -n "$i" && -n "$path" && "$ok" == true ]]; then
    if [[ "$type" == notice ]]; then
      # a notice is YAML dsm writes: its title and its state as written (FORMAT.md 2.12)
      IFS=$'\t' read -r title state < <(yq -r '[.title // "", .state // ""] | @tsv' "${P_SCANON[$i]}/$path" 2>/dev/null) || true
    elif [[ -n "${REF_FM_TITLE["${P_SCANON[$i]}/$path"]+x}" ]]; then
      title="${REF_FM_TITLE["${P_SCANON[$i]}/$path"]}" state="${REF_FM_STATE["${P_SCANON[$i]}/$path"]}"
    else
      _ref_fm_read "${P_SCANON[$i]}/$path"
      title="${REF_FM_TITLE["${P_SCANON[$i]}/$path"]}" state="${REF_FM_STATE["${P_SCANON[$i]}/$path"]}"
    fi
    local pidx="${FMT_PI:-}"
    FMT_PI="$i"
    case "$type" in
      item) _fmt_url item "$id" ;;
      notice) _fmt_url notice "$id" ;;
      unit) _fmt_url unit "$id" ;;
      *) _fmt_url doc "$path" ;;
    esac
    url="$REPLY" FMT_PI="$pidx"
  fi
  local label="" skey="$asked" repo=""
  if [[ -n "$i" ]]; then label="${P_NAME[$i]}" skey="${P_STORE[$i]}" repo="${P_SID[$i]}"; fi
  [[ -z "$i" || -z "$path" ]] || path="${P_SCANON[$i]}/$path"
  printf '%s\n' "$id$US$type$US$label$US$skey$US$repo$US$path$US$title$US$state$US$via$US$ok$US$amb$US$url"
}

# The title and state _ref_record shows of each file <abs>... (its front matter's title, else its
# objective; its state, the field a record kind's roles: name, else a document's status), into
# REF_FM_TITLE[abs] and REF_FM_STATE[abs]: one awk for them all (a record by the hundred: an item
# many name)
_ref_fm_read() {
  local file key kind val f r sf=" status "
  local -A t=() st=()
  [[ $# -gt 0 ]] || return 0
  _rec_types
  for r in "${!REC_ROLE[@]}"; do [[ "$r" != *:state ]] || sf+="${REC_ROLE[$r]} "; done
  while IFS="$US" read -r file key kind val; do
    case "$key" in
      title) t[$file]="${val//$GS/ }" ;;
      objective) [[ -n "${t[$file]:-}" ]] || t[$file]="${val//$GS/ }" ;;
      *) [[ "$sf" == *" $key "* && -z "${st[$file]:-}" ]] && st[$file]="$val" ;;
    esac
  done < <(_frontmatter "$@")
  for f in "$@"; do
    REF_FM_TITLE[$f]="${t[$f]:-}" REF_FM_STATE[$f]="${st[$f]:-}"
  done
}

declare -gA REF_FM_TITLE=() REF_FM_STATE=()

# dsm show's references of item <id> (its file <file>, absolute), one record each
# (_ref_record's), "O" before those it makes, "I" before those that make it: the backlinks, from
# every store's index ATTACHed (index.sh's links), each source file once. Run in a subshell: it
# reads other stores' files and indexes (DOC_*, FMT_* are left as they were found only there)
_ref_show() {
  local id="$1" file="$2" home="${FMT_PI:-}" ln via q t key type
  local -A seen=()
  _ref_stores
  # out: what it names, each once (the first way it names it), itself left out
  while IFS="$US" read -r _ ln via q t; do
    [[ "$q" != "!" ]] || continue
    _ref_resolve "$q" "$t" "$home" || true
    if [[ "$RR_STATUS" != ok ]]; then
      # a bare id in prose that names nothing is a word, not a reference
      [[ "$via" == refs || -n "$q" ]] || continue
      [[ "$RR_STATUS" != nostore ]] || RR_I=""
    fi
    key="${RR_I}$US$t"
    [[ -z "${seen[$key]:-}" ]] || continue
    seen[$key]=1
    [[ ! ( "$RR_I" == "$home" && "$t" == "$id" ) ]] || continue
    type="$RR_TYPE"
    [[ -n "$type" ]] || { if [[ "$t" =~ $FMT_ID_RE ]]; then type=item; elif [[ "$t" == */* || "$t" == *.md ]]; then type=doc; else type=unit; fi; }
    if [[ "$type" == item && "$t" == */* ]]; then t="${RR_PATH##*/}"; [[ "$t" =~ ^($FMT_ID_PAT) ]] && t="${BASH_REMATCH[1]}"; fi
    printf 'O%s' "$US"
    _ref_record "$RR_I" "$t" "$type" "$RR_PATH" "$via" "$([[ "$RR_STATUS" == ok ]] && echo true || echo false)" "$RR_AMBIG" "$( [[ "$q" == . ]] || printf '%s' "$q")"
  done < <(_ref_scan "$home" "$FMT_SRC" "$file")
  # in: the backlinks
  _ref_backlinks "$home" "${file#"$FMT_SRC"/}" "$id" | while IFS= read -r rec; do printf 'I%s%s\n' "$US" "${rec#*"$US"}"; done
}

# What names <target>... (ids, units or paths of store <home>), from every store's index ATTACHed
# (index.sh's links, each refreshed; up to 10 stores, <home> first), each source file once a
# target: one record a line, <target> US _ref_record's. <exclude> is a path of <home> left out
# ("" none: a record does not name itself). Sets FMT_SRC and FMT_PI as it goes, and puts them back
_ref_backlinks() {
  local home="$1" rel0="$2" d n=0 sql="" out cond tc t s ts tk tsid tq
  shift 2
  [[ -n "$home" && $# -gt 0 ]] || return 0
  _index_lib
  local src0="$FMT_SRC" pi0="${FMT_PI:-}"
  local -a dbs=() ord=() targets=("$@")
  ord=("$home")
  for d in "${!P_NAME[@]}"; do [[ "$d" == "$home" || "${P_STATUS[$d]}" != ok ]] || ord+=("$d"); done
  _rec_noun_sql r.type; local nsql="$REPLY"
  _idx_q "${P_STORE[$home]}"; tk="$REPLY"
  _idx_q "${P_SID[$home]}"; tsid="$REPLY"
  for d in "${ord[@]}"; do
    (( ${#dbs[@]} < 10 )) || break
    FMT_SRC="${P_SCANON[$d]}" FMT_PI="$d"
    _rec_in_store "$FMT_SRC" || continue
    _idx_usable || continue
    # the index dsm show read its item from was brought current a moment ago (_IDX_SHOW_DB)
    [[ "$IDX_DB" == "${_IDX_SHOW_DB:-}" ]] || _idx_refresh 2>/dev/null || continue
    # each target: written with <home>'s id, or its own store's way (".", bare) in <home>, or an
    # id bare elsewhere (an id names one record wherever it is written: thistle, anfs-mdzl4; a unit
    # by its name, or a path, is <home>'s only in <home>)
    cond=""
    for t in "${targets[@]}"; do
      tc="l.store_id IN ($tk, $tsid)"
      if [[ "$d" == "$home" ]]; then
        tc+=" OR l.store_id = '.' OR l.store_id = ''"
      elif [[ "$t" =~ $FMT_ID_RE ]]; then
        tc+=" OR l.store_id = ''"
      fi
      _idx_q "$t"; tq="$REPLY"
      cond+="${cond:+ OR }(l.target_id = $tq AND ($tc))"
    done
    s="main"
    (( ${#dbs[@]} == 0 )) || s="s${#dbs[@]}"
    _idx_q "$d"; ts="$REPLY"
    sql+="${sql:+$'\nUNION ALL\n'}SELECT $ts AS d, l.target_id AS target, l.path AS path, group_concat(DISTINCT l.via) AS via, COALESCE(r.id, '') AS rid, CASE WHEN r.id IS NOT NULL THEN $nsql ELSE 'doc' END AS type FROM $s.links l LEFT JOIN $s.records r ON r.path = l.path WHERE ($cond)"
    if [[ "$d" == "$home" && -n "$rel0" ]]; then _idx_q "$rel0"; sql+=" AND l.path IS NOT $REPLY"; fi
    sql+=" GROUP BY l.target_id, l.path"
    dbs+=("$IDX_DB")
  done
  FMT_SRC="$src0" FMT_PI="$pi0"
  [[ ${#dbs[@]} -gt 0 ]] || return 0
  out=$({
    for n in "${!dbs[@]}"; do
      (( n > 0 )) || continue
      _idx_q "${dbs[$n]}"; printf 'ATTACH %s AS s%d;\n' "$REPLY" "$n"
      _idx_attach_persist "s$n"
    done
    printf 'SELECT * FROM (\n%s\n) ORDER BY d = %s DESC, d, path, target;\n' "$sql" "'$home'"
  } | _idx_sqlite -batch -noheader -list -separator "$US" "${dbs[0]}" 2>/dev/null) || return 0
  local path vias rid rtype target
  local -a fm=()
  while IFS="$US" read -r d target path vias rid rtype; do
    [[ -z "$path" || "$rtype" == notice ]] || fm+=("${P_SCANON[$d]}/$path")
  done <<< "$out"
  _ref_fm_read "${fm[@]}"
  while IFS="$US" read -r d target path vias rid rtype; do
    [[ -n "$path" ]] || continue
    if [[ "$rtype" == doc ]]; then rid="$path"; fi
    [[ "$rtype" != unit ]] || [[ -n "$rid" ]] || rid="${path##*/}"
    printf '%s%s' "$target" "$US"
    _ref_record "$d" "$rid" "$rtype" "$path" "$vias" true false
  done <<< "$out"
}
