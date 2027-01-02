#!/usr/bin/env bash
# dsm migrate --to 3.1: a format 3 store's after_ids made blocked_by_ids and its **Blocked by:**
# markers **Waiting on:** (hawk, anfs-2zt2u), by the one name map's 3.1 rows (format/names3.tsv);
# --to 3.2: its documents written before Quire 3 (type: <kind>) made Quire's document (type:
# document, kind: <kind>; okra, anfs-blxeo); --to 4: a 3.2 store's store.yml and records/ (spigot,
# 43zj1tmiuo), its units, documents and decisions given ids of the engine's (what --to 3.3 was,
# thistle, anfs-mdzl4), every reference and link rewritten. -n prints what it would do and changes nothing. Sourced by dsm for its migrate command only,
# after format.sh. (The moves to 2.1, the documents typed by front matter, to 2.6, the items'
# aliases, and to 3, format 3's names, were done by every store: gone, anfs-rp3dk Q7, anfs-gzh5w,
# anfs-89xei. The map's format 3 rows stay: the history indexer reads old commits through them.)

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
  [[ "${CLI_OPT[commit]:-false}" == true || "${CLI_OPT[to]:-}" == 4 || "${CLI_OPT[to]:-}" == 5 ]] || anfs_fail 2 "--item names the commits' item: give --commit too"
  while IFS= read -r t; do
    [[ -z "$t" || "$t" =~ $FMT_ID_RE || "$t" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*#[a-z0-9][a-z0-9-]*$ ]] ||
      anfs_fail 2 "--item $t: not an item id or a catalog row (<unit>#<slug>)"
  done <<< "${CLI_OPT[item]}"
}

# Commit <message> with only <paths> (git add of them; the trailers given)
_mg_commit() {
  local msg="$1" tr=""
  shift
  [[ -n "$(git -C "$FMT_SRC" status --porcelain -- "$@" 2>/dev/null)" ]] || return 0
  git -C "$FMT_SRC" add -A -- "$@" || anfs_fail 1 "git add failed"
  local -a args=(-q -m "$msg")
  tr=$(_mg_trailers)
  [[ -z "$tr" ]] || args+=(-m "$tr")
  git -C "$FMT_SRC" commit "${args[@]}" -- "$@" || anfs_fail 1 "git commit failed: $msg"
  anfs_item "$(git -C "$FMT_SRC" log -1 --format='%h %s' | cut -c1-90)" committed
}

# format: <version> written into the store's settings (its store.yml; a store before format 4, the
# .anfs/store.yml it has: the moves to 3.1 and 3.2 are of such stores), made when it has none
_mgd_set_format() {
  local f="$FMT_SRC/$DSM_STORE_FILE"
  [[ -f "$f" || ! -f "$FMT_SRC/$DSM_OLD_FILE" ]] || f="$FMT_SRC/$DSM_OLD_FILE"
  mkdir -p -- "${f%/*}" || anfs_fail 1 "cannot make $(anfs_display "${f%/*}")"
  [[ -f "$f" ]] || printf '%s\n' "$MGD_HEAD" > "$f"
  V="$1" yq -i '.format = strenv(V)' "$f" || anfs_fail 1 "cannot write $(anfs_display "$f")"
}

# The settings file _mgd_set_format writes, relative to the store, into REPLY
_mgd_store_rel() {
  REPLY="$DSM_STORE_FILE"
  [[ -f "$FMT_SRC/$REPLY" || ! -f "$FMT_SRC/$DSM_OLD_FILE" ]] || REPLY="$DSM_OLD_FILE"
}

MGD_HEAD="# The document store's id and its own settings (dsm, FORMAT.md 2.6): its prefix, its planned
# repos, what each priority means, its glossaries, its format."

# --- The command ------------------------------------------------------------------------------

_mg_cmd() {
  # a store of an earlier format is read to migrate it (_fmt_require_v2), by dsm and by the tools
  # it asks (wim list --kind decision: its dsm)
  export _DSM_MIGRATING=1
  _mg_items_check
  case "${CLI_OPT[to]:-}" in
    3.1) _mg31_cmd "$@" ;;
    3.2) _mg32_cmd "$@" ;;
    4) _mg4_cmd "$@" ;;
    5) _mg5_cmd "$@" ;;
    *) cli_usage_err "--to 3.1 (a format 3 store: blocked_by_ids, Waiting on), 3.2 (a 3.1 store's documents: type: document, kind), 4 (a 3.2 store: store.yml, every record in records/ with an id) or 5 (a 4 store: store.yml's schemas:; FORMAT.md 1, 11)" ;;
  esac
}

# --- To 3.1: blocked by (FORMAT.md 11, format/names3.tsv's 3.1 rows) ----------------------------

# Every file of LIST (<class> <path>) rewritten by the map's 3.1 rows (awk, LC_ALL=C): a key row's
# top-level front-matter key renamed (its value kept), a marker row's **OLD:** made **NEW:** at a
# line's or a list item's start in the body, outside fenced code. For each file it changes, the
# whole new file into OUT/<n> and a line on stdout: <n> TAB <path> TAB <what changed>
# shellcheck disable=SC2016
_MG31_AWK='
FILENAME == MAP {
  if ($0 ~ /^#/ || NF < 5 || $5 != "3.1") next
  if ($1 == "key") REN[$2, $3] = $4
  else if ($1 == "marker") { nm[$2]++; MO[$2, nm[$2]] = "**" $3 ":**"; MN[$2, nm[$2]] = "**" $4 ":**" }
  next
}
FILENAME == LIST { process($1, $2) }
function process(cls, p,   f, line, n, i, fm, fence, k, s, pre, j, ch, what, keys, marks) {
  f = SRC "/" p; n = 0
  while ((getline line < f) > 0) L[++n] = line
  close(f)
  fm = (n > 0 && L[1] ~ /^---[ \t\r]*$/); fence = 0; ch = 0; keys = ""; marks = 0
  for (i = 2 - !fm; i <= n; i++) {
    if (fm) {
      if (L[i] ~ /^(---|\.\.\.)[ \t\r]*$/) { fm = 0; continue }
      if (L[i] ~ /^[A-Za-z_][A-Za-z0-9_.-]*[ \t]*:/) {
        k = L[i]; sub(/[ \t]*:.*$/, "", k)
        if ((cls SUBSEP k) in REN) { sub(/^[^:]*:/, REN[cls, k] ":", L[i]); ch = 1; keys = keys " " REN[cls, k] }
      }
      continue
    }
    if (L[i] ~ /^[ \t]*(```|~~~)/) { fence = !fence; continue }
    if (fence || !index(L[i], "**")) continue
    for (j = 1; j <= nm[cls]; j++) {
      if (!index(L[i], MO[cls, j])) continue
      match(L[i], /^[ \t]*([-*+] |[0-9]+\. )?[ \t]*/); pre = substr(L[i], 1, RLENGTH); s = substr(L[i], RLENGTH + 1)
      if (substr(s, 1, length(MO[cls, j])) != MO[cls, j]) continue
      L[i] = pre MN[cls, j] substr(s, length(MO[cls, j]) + 1); ch = 1; marks++
    }
  }
  if (!ch) return
  NOUT++
  for (i = 1; i <= n; i++) print L[i] > (OUT "/" NOUT)
  close(OUT "/" NOUT)
  what = substr(keys, 2)
  if (marks) what = what (what == "" ? "" : ", ") marks " marker" (marks == 1 ? "" : "s")
  printf "%d\t%s\t%s\n", NOUT, p, what
}
'

# dsm migrate --to 3.1 [dir] [-n] [--commit] [--item id]: a format 3 store's items' after_ids made
# blocked_by_ids, its items' and units' **Blocked by:** markers **Waiting on:** (names3.tsv's 3.1
# rows), format: "3.1"; one commit with --commit. Nothing else changes. A store below 3 is
# refused (its move to 3 is gone: anfs-89xei); again on a store at 3.1: nothing to do
_mg31_cmd() {
  local n=0 rel tmp k what f
  MG_DRY=${CLI_OPT[dry-run]:-false}
  local commit=${CLI_OPT[commit]:-false}
  local -a changed=()
  _fmt_source "${1:-}"
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC"): not a git repository"
  _DSM_MIGRATING=1
  _fmt_require_v2
  _doc_declared
  if [[ -z "$FMT_DECLARED" ]] || _fmt_at_least "$FMT_DECLARED" 3.1; then
    anfs_info "$(anfs_display "$FMT_SRC"): format ${FMT_DECLARED:-$FMT_VERSION} already: nothing to do"
    return 0
  fi
  _fmt_at_least "$FMT_DECLARED" 3 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC") is format $FMT_DECLARED: --to 3.1 moves a format 3 store, and no dsm since anfs-89xei moves a store below 3 (FORMAT.md 11)"
  if $commit && ! $MG_DRY; then
    [[ -z "$(git -C "$FMT_SRC" status --porcelain 2>/dev/null)" ]] ||
      anfs_fail 1 "the source has changes not committed: commit or put them aside first (--commit commits only what it changes)"
  fi
  _fmt_load
  _doc_ready
  _dsm_tmpdir dsm-mg31; tmp="$REPLY"
  mkdir -p "$tmp/out"
  {
    for k in "${ITEMS[@]}"; do printf 'item\t%s\n' "${I_FILE[$k]}"; done
    for k in "${UNITS[@]}"; do printf 'unit\t%s\n' "${U_FILE[$k]}"; done
    for f in "${DOCS[@]}"; do printf 'doc\t%s\n' "$f"; done
  } | awk -F'\t' '!seen[$2]++' > "$tmp/list"
  LC_ALL=C awk -F'\t' -v SRC="$FMT_SRC" -v OUT="$tmp/out" -v MAP="$ANFS_DSM_LIB_HOME/format/names3.tsv" \
    -v LIST="$tmp/list" "$_MG31_AWK" "$ANFS_DSM_LIB_HOME/format/names3.tsv" "$tmp/list" > "$tmp/plan" ||
    { rm -rf -- "$tmp"; anfs_fail 1 "the files of $(anfs_display "$FMT_SRC") could not be read"; }
  while IFS=$'\t' read -r k rel what; do
    [[ -n "$k" ]] || continue
    n=$(( n + 1 )); changed+=("$rel")
    if $MG_DRY; then anfs_item "$rel" "would write" "$what"; continue; fi
    mv -f -- "$tmp/out/$k" "$FMT_SRC/$rel" || { rm -rf -- "$tmp"; anfs_fail 1 "cannot write $(anfs_display "$FMT_SRC/$rel")"; }
  done < "$tmp/plan"
  rm -rf -- "$tmp"
  _mgd_store_rel
  if $MG_DRY; then anfs_item "$REPLY" "would write" 'format: "3.1"'
  else _mgd_set_format 3.1; anfs_item "$REPLY" written 'format: "3.1"'
  fi
  changed+=("$REPLY")
  if $commit && ! $MG_DRY; then
    _mg_commit "dsm migrate --to 3.1: blocked_by_ids and Waiting on ($n files)" "${changed[@]}"
  fi
  anfs_summary "$($MG_DRY && echo "would migrate" || echo migrated) $(anfs_display "$FMT_SRC") to format 3.1: $n files"
  $MG_DRY || anfs_next "dsm index --rebuild $(anfs_display "$FMT_SRC") && dsm validate $(anfs_display "$FMT_SRC") && wim validate"
}

# --- To 3.2: a document is Quire's (FORMAT.md 11; okra, anfs-blxeo) -------------------------------

# dsm migrate --to 3.2 [dir] [-n] [--commit] [--item id]: a format 3.1 store's documents whose front
# matter says type: <kind> (written before Quire 3: D_OLD) written type: document, kind: <kind>, the
# one line made two, nothing else changed; format: "3.2"; one commit with --commit. The units are
# wim's to move (wim migrate). A store below 3.1 is refused (--to 3.1 first); again: nothing to do
_mg32_cmd() {
  local n=0 p tmp commit=${CLI_OPT[commit]:-false}
  local -a todo=() changed=()
  MG_DRY=${CLI_OPT[dry-run]:-false}
  _fmt_source "${1:-}"
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC"): not a git repository"
  _fmt_require_v2
  _doc_declared
  [[ -z "$FMT_DECLARED" ]] || _fmt_at_least "$FMT_DECLARED" 3.1 ||
    anfs_fail_next 1 "dsm migrate --to 3.1 $(anfs_display "$FMT_SRC") --commit" "$(anfs_display "$FMT_SRC") is format $FMT_DECLARED: --to 3.2 moves a 3.1 store"
  _fmt_load
  _doc_ready
  for p in "${DOCS[@]}"; do [[ -z "${D_OLD[$p]}" ]] || todo+=("$p"); done
  if [[ ${#todo[@]} -eq 0 ]] && [[ -n "$FMT_DECLARED" ]] && _fmt_at_least "$FMT_DECLARED" 3.2; then
    anfs_info "$(anfs_display "$FMT_SRC"): format $FMT_DECLARED already, every document Quire's: nothing to do"
    return 0
  fi
  if $commit && ! $MG_DRY; then
    [[ -z "$(git -C "$FMT_SRC" status --porcelain 2>/dev/null)" ]] ||
      anfs_fail 1 "the source has changes not committed: commit or put them aside first (--commit commits only what it changes)"
  fi
  _dsm_tmpdir dsm-mg32; tmp="$REPLY"
  for p in "${todo[@]}"; do
    n=$(( n + 1 )); changed+=("$p")
    if $MG_DRY; then anfs_item "$p" "would write" "type: document, kind: ${D_TYPE[$p]}"; continue; fi
    # the front matter's type: line (its first, outside any nested value) made type: document and
    # kind: <kind>; the rest byte for byte
    LC_ALL=C awk -v K="${D_TYPE[$p]}" 'NR == 1 && /^---[ \t\r]*$/ { fm = 1; print; next }
      fm && /^(---|\.\.\.)[ \t\r]*$/ { fm = 0 }
      fm && !done && /^type[ \t]*:/ { print "type: document"; print "kind: " K; done = 1; next }
      { print }' "$FMT_SRC/$p" > "$tmp/doc" && mv -f -- "$tmp/doc" "$FMT_SRC/$p" ||
      { rm -rf -- "$tmp"; anfs_fail 1 "cannot write $(anfs_display "$FMT_SRC/$p")"; }
    anfs_item "$p" written "type: document, kind: ${D_TYPE[$p]}"
  done
  rm -rf -- "$tmp"
  _mgd_store_rel
  if $MG_DRY; then anfs_item "$REPLY" "would write" 'format: "3.2"'
  else _mgd_set_format 3.2; anfs_item "$REPLY" written 'format: "3.2"'
  fi
  changed+=("$REPLY")
  if $commit && ! $MG_DRY; then
    _mg_commit "dsm migrate --to 3.2: documents are Quire's (type: document, kind) ($n files)" "${changed[@]}"
  fi
  anfs_summary "$($MG_DRY && echo "would migrate" || echo migrated) $(anfs_display "$FMT_SRC") to format 3.2: $n documents"
  $MG_DRY || anfs_next "dsm validate $(anfs_display "$FMT_SRC") && wim migrate -n"
}

# --- To 4: store.yml and records/ (FORMAT.md 1, 11; spigot, 43zj1tmiuo Q5) ----------------------

# (the kinds of a standalone document given a name with its id: docs.sh's DOC_ID_KINDS)

# A fresh id no record, no document and no id given in this run (MG4_TAKEN) has, into REPLY
_mg4_id() {
  local try
  for try in 1 2 3 4 5 6 7 8; do
    _rec_new_id
    [[ -n "${MG4_TAKEN[$REPLY]:-}" ]] || { MG4_TAKEN[$REPLY]=1; return 0; }
    # a test's _DSM_ID_TRY gives its ids in order: the next one
    [[ -z "${_DSM_ID_TRY:-}" ]] || _DSM_ID_TRY="${_DSM_ID_TRY#* }"
  done
  anfs_fail 1 "no fresh id could be given"
}

# A name for a document no record or document of the store has, nor one given in this run, into
# REPLY: <word>, else <alt>, else <word>-2, -3, ...
_mg4_name() {
  local w="$1" alt="$2" n=2 c
  for c in "$w" "$alt"; do
    [[ -n "$c" && -z "${MG4_NAMES[$c]:-}" ]] || continue
    _rec_alias_taken "$c" "" "" || { MG4_NAMES[$c]=1; REPLY="$c"; return 0; }
  done
  while :; do
    c="$w-$n"
    if [[ -z "${MG4_NAMES[$c]:-}" ]] && ! _rec_alias_taken "$c" "" ""; then MG4_NAMES[$c]=1; REPLY="$c"; return 0; fi
    n=$(( n + 1 ))
  done
}

# awk: every .md file given, its references rewritten by the map (MAP: kind TAB old TAB new lines;
# kinds unit, ref, part: an old reference and its id; path: a moved file or directory and its new
# path). In the front matter, a reference field's value (unit_id a unit's; decision_ids,
# superseded_ids, refs, record_id a unit's, a document's path or a decision) made the id; in the
# body, a **Decided:** paragraph's and a bare decision's ref (units/<unit>.md#d<n>) its part's id;
# anywhere, a path of a moved file written from the store's root (a backticked path, prose:
# items/<id>-<slug>.md, an #anchor kept; not in a title, a name) its new path; a Markdown link relative to its file made
# relative again from where the file is now, to where its target is now. Fenced code is kept. A
# reference is a whole token (letters, digits and _ . / # -): no substring of a longer one. Each
# file changed is written to OUT/<n> and said (<n> TAB its path TAB the count) on stdout
# shellcheck disable=SC2016
_MG4_AWK='
function norm(p,   n, i, a, out, k, st) {
  n = split(p, a, "/"); k = 0
  for (i = 1; i <= n; i++) {
    if (a[i] == "" || a[i] == ".") continue
    if (a[i] == ".." && k > 0 && st[k] != "..") { k--; continue }
    st[++k] = a[i]
  }
  out = ""; for (i = 1; i <= k; i++) out = out (i > 1 ? "/" : "") st[i]
  return out
}
# where a path of the store is now: a moved file, else one in a moved directory, else itself
function mapp(p,   pre, suf) {
  if (p in MOVE) return MOVE[p]
  pre = p; suf = ""
  while (match(pre, /\/[^\/]*$/)) {
    suf = substr(pre, RSTART) suf; pre = substr(pre, 1, RSTART - 1)
    if (pre in MOVE) return MOVE[pre] suf
  }
  return p
}
# <to> (from the store root) relative to the directory <from> ("" the root)
function relp(from, to,   nf, nt, a, b, i, k, out) {
  nf = (from == "" ? 0 : split(from, a, "/")); nt = split(to, b, "/")
  k = 0; while (k < nf && k < nt - 1 && a[k + 1] == b[k + 1]) k++
  out = ""; for (i = k + 1; i <= nf; i++) out = out "../"
  for (i = k + 1; i <= nt; i++) out = out b[i] (i < nt ? "/" : "")
  return out
}
# s with each whole token a key of the map of the kinds ks (" unit ref part path ") made its new
# value; a link target (after "](") is links()
function retok(s, ks,   out, rest, pre, t, tr, p, anc, k, m, r, sl) {
  out = ""; rest = s
  while (match(rest, /[A-Za-z0-9_.\/#-]+/)) {
    pre = substr(rest, 1, RSTART - 1); t = substr(rest, RSTART, RLENGTH); rest = substr(rest, RSTART + RLENGTH)
    out = out pre; r = t
    if (substr(out, length(out) - 1) != "](") {
      tr = ""; while (length(t) > 1 && substr(t, length(t), 1) == ".") { tr = "." tr; t = substr(t, 1, length(t) - 1) }
      if ((t in NEW) && index(ks, " " KIND[t] " ")) { r = NEW[t] tr; n++ }
      else if (index(ks, " path ") && index(t, "/")) {
        p = t; anc = ""
        if ((k = index(p, "#")) > 0) { anc = substr(p, k); p = substr(p, 1, k - 1) }
        sl = ""; if (p ~ /.\/$/) { sl = "/"; p = substr(p, 1, length(p) - 1) }
        m = mapp(p)
        if (m != p) { r = m sl anc tr; n++ }
      }
    }
    out = out r
  }
  return out rest
}
# s with each relative Markdown link made relative from the file where it is now (NDIR) to where
# its target is now
function links(s,   out, rest, i, j, t, anc, k, sl, full, m, nt) {
  out = ""; rest = s
  while ((i = index(rest, "](")) > 0) {
    out = out substr(rest, 1, i + 1); rest = substr(rest, i + 2)
    j = index(rest, ")"); if (j == 0) break
    t = substr(rest, 1, j - 1)
    if (t != "" && t !~ /^[a-zA-Z][a-zA-Z0-9+.-]*:/ && t !~ /^[\/#<]/ && t !~ /[ \t]/) {
      anc = ""; if ((k = index(t, "#")) > 0) { anc = substr(t, k); t = substr(t, 1, k - 1) }
      sl = ""; if (t ~ /.\/$/) { sl = "/"; t = substr(t, 1, length(t) - 1) }
      full = norm(ODIR == "" ? t : ODIR "/" t)
      m = mapp(full)
      # a link to a directory of a kind that the move emptied: records/
      if (m == full && (full in DIR)) m = DIR[full]
      if (t != "" && full !~ /^\.\.(\/|$)/ && (m != full || NDIR != ODIR)) {
        nt = relp(NDIR, m)
        if (nt != t) { t = nt; n++ }
      }
      t = t sl anc
    }
    out = out t; rest = substr(rest, j)
  }
  return out rest
}
BEGIN {
  FS = "\t"
  while ((getline l < MAP) > 0) {
    split(l, a, "\t")
    if (a[1] == "path") MOVE[a[2]] = a[3]
    else if (a[1] == "dir") DIR[a[2]] = a[3]
    else { NEW[a[2]] = a[3]; KIND[a[2]] = a[1] }
  }
  FS = " "
}
FNR == 1 {
  if (f != "") done()
  f = FILENAME; rel = substr(f, length(SRC) + 2)
  ODIR = rel; if (!sub(/\/[^\/]*$/, "", ODIR)) ODIR = ""
  NDIR = mapp(rel); if (!sub(/\/[^\/]*$/, "", NDIR)) NDIR = ""
  n = 0; fm = ($0 ~ /^---[ \t]*$/); fence = 0; infield = 0; unitf = 0; dec = 0; gen = 0; out = ""
  if (fm) { out = $0 "\n"; next }
}
fm && /^(---|\.\.\.)[ \t]*$/ { fm = 0; out = out $0 "\n"; next }
fm {
  line = $0
  if (line ~ /^[A-Za-z_]/) { infield = (line ~ /^(decision_ids|superseded_ids|superseded_by|refs)[ \t]*:/); unitf = (line ~ /^unit_id[ \t]*:/) }
  if (unitf) line = retok(line, " unit ")
  else if (infield || line ~ /record_id[ \t]*:/) line = retok(line, " unit ref part path ")
  else if (index(line, "/") && line !~ /^title[ \t]*:/) line = retok(line, " path ")
  out = out line "\n"; next
}
/^[ \t]*(```|~~~)/ { fence = !fence; out = out $0 "\n"; next }
fence { out = out $0 "\n"; next }
{
  line = $0
  if (line ~ /^[ \t]*$/) dec = 0
  if (line ~ /^[ \t]*(- )?\*\*Decided:\*\*/) dec = 1
  # the generated list of items of a unit (wim render): its links moved, its titles kept as the records have them
  if (line ~ /^<!-- dsm:items/) gen = 1
  else if (line ~ /^<!-- \/dsm:items/) gen = 0
  if (index(line, "](")) line = links(line)
  if (!gen && index(line, "/")) line = retok(line, dec ? " ref part path " : " part path ")
  out = out line "\n"
}
function done() {
  if (n > 0) { fn = rel; gsub(/\//, "%", fn); printf "%s", out > (OUT "/" fn); close(OUT "/" fn); print fn "\t" rel "\t" n }
  f = ""
}
END { if (f != "") done() }'

# awk: a file's front matter with id: and name: after its kind: line (else last), an id: it had (a
# unit's, its name) dropped (ID, NAME); created_at: CAT last, when it has none; the decisions' ids
# at the lines given (AT: "<line> <id> <h|l>,..."): a heading's "<!-- id: <id> -->" line under it
# (h), a list's decision (written before format 2) the same at its line's end (l)
# shellcheck disable=SC2016
_MG4_FM_AWK='
BEGIN { na = split(AT, a, ","); for (i = 1; i <= na; i++) if (a[i] != "") { split(a[i], b, " "); ADD[b[1]] = b[2]; HOW[b[1]] = b[3] } }
(NR in ADD) && HOW[NR] == "l" { sub(/[ \t]+$/, ""); print $0 " <!-- id: " ADD[NR] " -->"; next }
NR == 1 && /^---[ \t]*$/ { fm = 1; print; next }
fm && /^(---|\.\.\.)[ \t]*$/ {
  if (ID != "" && !put) { print "id: " ID; if (NAME != "") print "name: " NAME }
  if (CAT != "" && !hascat) print "created_at: \"" CAT "\""
  fm = 0; print; next
}
fm && /^created_at[ \t]*:/ { hascat = 1 }
fm && ID != "" && /^id[ \t]*:/ { next }
fm && ID != "" && NAME != "" && /^name[ \t]*:/ { next }
fm && ID != "" && !put && /^kind[ \t]*:/ { print; print "id: " ID; if (NAME != "") print "name: " NAME; put = 1; next }
{ print }
(NR in ADD) && HOW[NR] == "h" { print ""; print "<!-- id: " ADD[NR] " -->" }'

# awk over git log --reverse -M --name-status (each commit a "\001<date>" line): each path's first
# commit, a rename carrying it to the new path; then each path of the list FILES (a line each)
# that has one, TAB its date
# shellcheck disable=SC2016
_MG4_BORN_AWK='
FILENAME == FILES { want[$0] = 1; next }
/^\001/ { d = substr($0, 2); next }
/^A\t/ { p = substr($0, 3); if (!(p in born)) born[p] = d; next }
/^R[0-9]*\t/ { split($0, a, "\t"); born[a[3]] = (a[2] in born) ? born[a[2]] : d; next }
/^C[0-9]*\t/ { split($0, a, "\t"); if (!(a[3] in born)) born[a[3]] = d; next }
END { for (p in want) if (p in born) print p "\t" born[p] }'

# The front matter's id, name, kind and whether it has created_at of each file <path>... (relative),
# a line each: <path> US <id> US <name> US <kind> US <1 created_at> US <1 front matter>
# shellcheck disable=SC2016
_MG4_FM_READ_AWK='
function val(s) { sub(/^[^:]*:[ \t]*/, "", s); sub(/[ \t]+#.*$/, "", s); gsub(/^["\047]|["\047]$/, "", s); return s }
function out() { if (f != "") print substr(f, length(SRC) + 2) US id US nm US kd US cat US hasfm }
FNR == 1 { out(); f = FILENAME; id = nm = kd = cat = ""; hasfm = ""; fm = ($0 ~ /^---[ \t]*$/); if (fm) hasfm = 1; if (!fm) nextfile; next }
fm && /^(---|\.\.\.)[ \t]*$/ { fm = 0; nextfile }
fm && /^id[ \t]*:/ { id = val($0) }
fm && /^name[ \t]*:/ { nm = val($0) }
fm && /^kind[ \t]*:/ { kd = val($0) }
fm && /^type[ \t]*:/ && kd == "" { tp = val($0); if (tp != "document") kd = tp }
fm && /^created_at[ \t]*:/ { cat = 1 }
END { out() }'

# dsm migrate --to 4 [dir] [-n] [--item id]: a format 3.2 store moved to format 4 in one commit
# (FORMAT.md 1, 11): what --to 3.3 was (thistle, anfs-mdzl4: a unit named before units had ids
# id: <id> and name: <name>; a standalone document id: and name:; a decision its id's line under its
# heading) with the new layout: every record, item or document (items/, units/, reports/,
# releases/, context/, notices/, a document of dsm's wherever it is but the root's glossary,
# roadmaps and deliverable), is records/<id>-<slug>.md (a record with no id given one), its
# attachments (its files and directories named after it) and its questions (<id>.qa.yml) beside
# it; a notice records/<id>.yml. .anfs/id and .anfs/store.yml become store.yml (id: first,
# format: "4"; docs.<kind>.dir gone, every document's home being records/), .anfs/commits-map.tsv
# commits-map.tsv, and .anfs/ goes. Every record that has front matter and no created_at gets its
# first commit's date (else its creation would read as the migration's). Then every reference and
# link, in every .md file of the store, rewritten (the ids, the new paths). Refused below 3.2 (--to
# 3.2 first) and on a store with changes not committed; everything is worked out and read before
# the first write, and a step that fails after it puts the store back as it was (its last commit,
# clean: nothing of the person's is lost); again: nothing to do
_mg4_cmd() {
  local tmp u stem id nm p f b d k ln json kind left=0 rel newstem cat born
  local n_ids=0 n_units=0 n_docs=0 n_parts=0 n_refs=0 n_files=0 n_born=0 n_moved=0
  local -a mains=() all=() changed=()
  local -A fmid=() fmname=() fmcat=() at=() mv=() recid=() oldname=() seen=()
  declare -gA MG4_TAKEN=() MG4_NAMES=()
  MG_DRY=${CLI_OPT[dry-run]:-false}
  _fmt_source "${1:-}"
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC"): not a git repository"
  _doc_declared
  if [[ -f "$FMT_SRC/$DSM_STORE_FILE" ]] && _fmt_at_least "${FMT_DECLARED:-0}" 4; then
    anfs_info "$(anfs_display "$FMT_SRC"): format $FMT_DECLARED already, store.yml and records/: nothing to do"
    return 0
  fi
  [[ -f "$FMT_SRC/$DSM_OLD_FILE" && ! -f "$FMT_SRC/$DSM_STORE_FILE" ]] ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC") has no $DSM_OLD_FILE: not a store dsm migrate --to 4 moves"
  [[ "$FMT_DECLARED" == 3.2 ]] || {
    local to=3.2
    _fmt_at_least "${FMT_DECLARED:-0}" 3.1 || to=3.1
    _fmt_at_least "${FMT_DECLARED:-0}" 3.2 && anfs_fail 1 "$(anfs_display "$FMT_SRC") is format $FMT_DECLARED: --to 4 moves a 3.2 store"
    anfs_fail_next 1 "dsm migrate --to $to $(anfs_display "$FMT_SRC") --commit" "$(anfs_display "$FMT_SRC") is format ${FMT_DECLARED:-unsaid}: --to 4 moves a 3.2 store"
  }
  [[ -f "$FMT_SRC/$DSM_OLD_ID_FILE" ]] && id=$(tr -d ' \t\r\n' < "$FMT_SRC/$DSM_OLD_ID_FILE") && [[ -n "$id" ]] ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC") has no $DSM_OLD_ID_FILE: its id is what names its index and its references from other stores (wsm repo show --new wrote it)"
  local sid="$id"
  [[ -z "$(git -C "$FMT_SRC" status --porcelain 2>/dev/null)" ]] ||
    anfs_fail 1 "the source has changes not committed: commit or put them aside first (the move is one commit of the whole store)"
  [[ ! -e "$FMT_SRC/$DSM_RECORDS_DIR" ]] || anfs_fail 1 "$(anfs_display "$FMT_SRC/$DSM_RECORDS_DIR") is there already: a store before format 4 has none"
  _fmt_load
  _doc_ready
  _index_lib
  _idx_ready
  _rec_scan
  _dsm_tmpdir dsm-mg4; tmp="$REPLY"
  mkdir -p "$tmp/out"
  : > "$tmp/map"
  # what moves: every record of a tool's kind or of dsm's one directory below the root (records.sh
  # reads a store before 4 where its files are), with front matter; every other document of dsm's
  # with its type in its front matter, but an attachment (it moves with its record) and the root's
  # glossary, roadmaps and deliverable; every notice
  for rel in "${_REC_ALL[@]}"; do
    [[ "${_REC_TK[$FMT_SRC/$rel]:-/}" != / ]] || continue
    mains+=("$rel") seen[$rel]=1
  done
  for p in "${DOCS[@]}"; do
    [[ -z "${seen[$p]:-}" && -n "${D_TYPED[$p]}" && -z "${D_ATT[$p]:-}" ]] || continue
    if [[ "$p" != */* ]]; then
      case "${D_TYPE[$p]}" in glossary|roadmap|deliverable) continue ;; esac
      # the old migration's record (chorus's): read by the ids' checks where it is, never rewritten
      [[ "$p" != MIGRATION.md ]] || continue
    fi
    mains+=("$p") seen[$p]=1
  done
  # a document in the directory beside another that moves (notes/dev-speed/ beside
  # notes/dev-speed.md) moves with that directory, not by itself
  local -A isdir=()
  for p in "${mains[@]}"; do [[ ! -d "$FMT_SRC/${p%.md}" ]] || isdir[${p%.md}]=1; done
  local -a keep=()
  for p in "${mains[@]}"; do
    d="${p%/*}" b=""
    while [[ "$d" != "$p" && -n "$d" ]]; do
      [[ -z "${isdir[$d]:-}" ]] || { b=1; break; }
      [[ "$d" == */* ]] || break
      d="${d%/*}"
    done
    [[ -n "$b" ]] || keep+=("$p")
  done
  mains=("${keep[@]}")
  # each one's id, name, kind and created_at, read at once
  local -A fid=() fname=() fkind=() fcat=() fhas=()
  if [[ ${#mains[@]} -gt 0 ]]; then
    while IFS="$US" read -r p id nm kind cat b; do
      fid[$p]="$id" fname[$p]="$nm" fkind[$p]="$kind" fcat[$p]="$cat" fhas[$p]="$b"
    done < <(printf '%s\0' "${mains[@]/#/$FMT_SRC/}" | LC_ALL=C xargs -0 awk -v US="$US" -v SRC="$FMT_SRC" "$_MG4_FM_READ_AWK")
  fi
  # the ids: a unit named before units had ids (its name its id) a new id, its name its old id; a
  # record with none a new one (a standalone document of DOC_ID_KINDS a name too: its file's, else
  # its path's, made unique)
  for p in "${mains[@]}"; do
    stem="${p##*/}" stem="${stem%.md}" id="${fid[$p]}" kind="${fkind[$p]}"
    if [[ "${_REC_KIND[$p]:-}" == "$REC_UTYPE" && ( -z "$id" || "$id" == "$stem" ) ]]; then
      _mg4_id; id="$REPLY"
      MG4_NAMES[$stem]=1
      n_units=$(( n_units + 1 ))
      fmid[$p]="$id" fmname[$p]="$stem" oldname[$p]="$stem"
      printf 'unit\t%s\t%s\n' "$stem" "$id" >> "$tmp/map"
    elif [[ -z "$id" ]]; then
      _mg4_id; id="$REPLY"
      n_docs=$(( n_docs + 1 ))
      fmid[$p]="$id"
      if [[ -z "${_REC_KIND[$p]:-}" ]] && _fmt_in "$kind" "$DOC_ID_KINDS" && [[ -z "${fname[$p]}" ]]; then
        _fmt_slug "$stem"; nm="$REPLY"
        [[ "$kind" != adr ]] || nm="${nm#[0-9][0-9][0-9][0-9]-}"
        _fmt_slug "${p%.md}"; _mg4_name "$nm" "$REPLY"; fmname[$p]="$REPLY"
      fi
    fi
    recid[$p]="$id"
    # a document's path, the reference to it before ids: its id
    [[ -n "${_REC_KIND[$p]:-}" ]] || printf 'ref\t%s\t%s\n' "$p" "$id" >> "$tmp/map"
  done
  # the decisions: the units' tool's (path, line, ref, part_id), one under a ### heading each
  if [[ -n "${_DSM_DECISIONS+x}" ]]; then
    REPLY=""; [[ -z "$_DSM_DECISIONS" || ! -f "$_DSM_DECISIONS" ]] || REPLY=$(< "$_DSM_DECISIONS")
  else
    _fmt_ask ANFS_KIND_DECISIONS decisions
  fi
  _fmt_json_list "$REPLY"; json="$REPLY"
  local -a parts=()
  if [[ -n "$json" ]]; then
    while IFS="$US" read -r p ln k id; do
      [[ -n "$p" && -z "$id" ]] || continue
      p="${p#"$FMT_SRC"/}"
      local how="" lt
      lt=$(sed -n "${ln}p" "$FMT_SRC/$p" 2>/dev/null)
      if [[ "$lt" == "### D"[0-9]* ]]; then how=h
      elif [[ "$lt" =~ ^[0-9]+\.\ \*\* && "$lt" != *"<!-- id: "* ]]; then how=l
      else left=$(( left + 1 )); continue
      fi
      _mg4_id; id="$REPLY"
      n_parts=$(( n_parts + 1 ))
      at[$p]+="$ln $id $how,"
      printf 'part\t%s\t%s\n' "${k,,}" "$id" >> "$tmp/map"
      parts+=("${k,,}"$'\t'"$id")
    done < <(jq -r --arg us "$US" '.[] | [(.path // ""), (.line // "" | tostring), (.ref // ""), (.part_id // "")] | join($us)' <<< "$json")
  fi
  n_ids=$(( n_units + n_docs + n_parts ))
  # the moves: each one to records/<id>-<slug>.md (its file's name when it starts with its id),
  # then what is named after it in its directory (<stem>.<part>.md, <stem>/, <stem>.<part>/, its
  # <id>.qa.yml): beside it, renamed with it
  local -A target=() claimed=()
  _mv_add() {
    [[ -z "${target[$2]:-}" ]] || { rm -rf -- "$tmp"; anfs_fail 1 "$1 and ${target[$2]} would both be $2: nothing written"; }
    target[$2]="$1" mv[$1]="$2" claimed[$1]=1
    printf 'path\t%s\t%s\n' "$1" "$2" >> "$tmp/map"
  }
  local -a tracked=()
  mapfile -t tracked < <(git -C "$FMT_SRC" -c core.quotepath=off ls-files)
  # each directory's entries (a file, or a directory holding files), by the part of the name
  # before its first dot: group[<dir>/<that part>], a line each
  local -A group=() gseen=()
  _mg4_entry() {
    local e="${2%/}"
    local key="$1/${e%%.*}"
    [[ -z "${gseen[$1/$2]:-}" ]] || return 0
    gseen[$1/$2]=1 group[$key]+="$2"$'\n'
  }
  for f in "${tracked[@]}"; do
    d="."; [[ "$f" != */* ]] || d="${f%/*}"
    _mg4_entry "$d" "${f##*/}"
    while [[ "$d" != . ]]; do
      local par="."; [[ "$d" != */* ]] || par="${d%/*}"
      _mg4_entry "$par" "${d##*/}/"
      d="$par"
    done
  done
  for p in "${mains[@]}"; do
    stem="${p##*/}" stem="${stem%.md}" id="${recid[$p]}" d="."
    [[ "$p" != */* ]] || d="${p%/*}"
    if [[ "$stem" == "$id" || "$stem" == "$id"-* ]]; then newstem="$stem"
    else
      _fmt_slug "${fmname[$p]:-$stem}"; newstem="$id-$REPLY"
    fi
    _mv_add "$p" "$DSM_RECORDS_DIR/$newstem.md"
    local e
    while IFS= read -r e; do
      [[ -n "$e" ]] || continue
      e="${e%/}"
      local src="$e"; [[ "$d" == . ]] || src="$d/$e"
      [[ "$src" != "$p" && -z "${claimed[$src]:-}" ]] || continue
      if [[ "$e" == "$stem" || "$e" == "$stem".* ]]; then
        if [[ "$e" == *.qa.yml ]]; then _mv_add "$src" "$DSM_RECORDS_DIR/$id.qa.yml"
        else _mv_add "$src" "$DSM_RECORDS_DIR/$newstem${e#"$stem"}"
        fi
      elif [[ "$e" == "$id".* && "$id" != "$stem" ]]; then
        _mv_add "$src" "$DSM_RECORDS_DIR/$e"
      fi
    done <<< "${group[$d/${stem%%.*}]:-}${group[$d/${id%%.*}]:-}"
  done
  # what else in a moved record's directory starts with its id (<id>-<other slug>.research.md,
  # written before its title changed): its attachment, beside it, its name kept
  local -A recmain=() maindir=()
  for p in "${mains[@]}"; do
    d="."; [[ "$p" != */* ]] || d="${p%/*}"
    recmain[$d/${recid[$p]}]="$p" maindir[$d]=1
  done
  for f in "${tracked[@]}"; do
    d="$f" b=""
    while [[ "$d" == */* ]]; do
      [[ -z "${mv[$d]:-}" ]] || { b=1; break; }
      d="${d%/*}"
    done
    [[ -z "$b" && -z "${mv[$d]:-}" ]] || continue
    # the entry of a directory holding moved records it is in (a file, or a directory below it)
    local D="." e="$f" r
    [[ "$f" != */* ]] || { D="${f%%/*}" e="${f#*/}"; }
    [[ -n "${maindir[$D]:-}" ]] || continue
    e="${e%%/*}"
    [[ "$e" =~ ^($FMT_ID_PAT)[-.] ]] || continue
    r="${recmain[$D/${BASH_REMATCH[1]}]:-}"
    [[ -n "$r" ]] || continue
    [[ "$D" == . ]] && src="$e" || src="$D/$e"
    [[ -z "${claimed[$src]:-}" ]] || continue
    _mv_add "$src" "$DSM_RECORDS_DIR/$e"
  done
  # the notices and their responses: records/<id>.yml, <id>.qa.yml
  for f in "${tracked[@]}"; do
    [[ "$f" == notices/*.yml && "$f" != notices/*/* ]] || continue
    _mv_add "$f" "$DSM_RECORDS_DIR/${f#notices/}"
  done
  # a unit's decisions, by its new path too (a link written after the move); every ref map line
  # written: the reference rewrite reads them
  for e in "${parts[@]}"; do
    k="${e%%$'\t'*}" id="${e#*$'\t'}"
    [[ -z "${mv[${k%%#*}]:-}" ]] || printf 'part\t%s\t%s\n' "${mv[${k%%#*}]}#${k#*#}" "$id" >> "$tmp/map"
  done
  n_moved=${#mv[@]}
  # a kind's directory the moves empty: a link to it (a README's [units/](units/)) is to records/
  local -A dleft=() dall=()
  for f in "${tracked[@]}"; do
    [[ "$f" == */* ]] || continue
    dall[${f%%/*}]=1
    d="$f" b=""
    while [[ -n "$d" ]]; do [[ -z "${mv[$d]:-}" ]] || { b=1; break; }; [[ "$d" == */* ]] || break; d="${d%/*}"; done
    [[ -n "$b" ]] || dleft[${f%%/*}]=1
  done
  for d in "${!dall[@]}"; do
    [[ -z "${dleft[$d]:-}" && "$d" != .anfs ]] || continue
    printf 'dir\t%s\t%s\n' "$d" "$DSM_RECORDS_DIR" >> "$tmp/map"
  done
  # what is left in a kind's old directory that is no record's (a README): said, left where it is
  local -a lefts=()
  for f in "${tracked[@]}"; do
    case "$f" in items/*|units/*|reports/*|releases/*|context/*|notices/*) ;; *) continue ;; esac
    d="$f"; b=""
    while [[ -n "$d" ]]; do [[ -z "${mv[$d]:-}" ]] || { b=1; break; }; [[ "$d" == */* ]] || break; d="${d%/*}"; done
    [[ -n "$b" || "${f##*/}" == .keep || "${f##*/}" == .gitkeep ]] || lefts+=("$f")
  done
  # created_at where none is written: its first commit's date, its history through renames (one
  # pass over the log)
  local -a need=()
  for p in "${mains[@]}"; do
    [[ -n "${fhas[$p]}" && -z "${fcat[$p]}" ]] || continue
    need+=("$p")
  done
  if [[ ${#need[@]} -gt 0 ]]; then
    printf '%s\n' "${need[@]}" > "$tmp/need"
    while IFS=$'\t' read -r p born; do
      [[ -n "$born" ]] || continue
      fmcat[$p]="$born"; n_born=$(( n_born + 1 ))
    done < <(git -C "$FMT_SRC" -c core.quotepath=off log --reverse -M --name-status --format=$'\001%cI' HEAD 2>/dev/null |
      LC_ALL=C awk -v FILES="$tmp/need" "$_MG4_BORN_AWK" "$tmp/need" -)
  fi
  # the references, in every .md file (MIGRATION.md and dot directories left as they are): read
  # now, written below (bytes, never characters, LC_ALL=C: macOS's awk fails a regex on half a
  # character in a UTF-8 locale); an awk that fails stops the migration before anything is written
  while IFS= read -r -d '' f; do all+=("$f"); done < <(find "$FMT_SRC" -path "$FMT_SRC/.*" -prune -o -name '*.md' ! -name MIGRATION.md -type f -print0 2>/dev/null | LC_ALL=C sort -z)
  local -A refn=() refout=()
  if [[ ${#all[@]} -gt 0 && -s "$tmp/map" ]]; then
    if ! printf '%s\0' "${all[@]}" | LC_ALL=C xargs -0 awk -v MAP="$tmp/map" -v SRC="$FMT_SRC" -v OUT="$tmp/out" "$_MG4_AWK" > "$tmp/refs"; then
      rm -rf -- "$tmp"
      anfs_fail 1 "the references of $(anfs_display "$FMT_SRC") could not be read: nothing written"
    fi
    while IFS=$'\t' read -r k p b; do refn[$p]="$b" n_refs=$(( n_refs + b )); done < "$tmp/refs"
  fi
  # the plan: each file that changes, once, and each move
  local -A said=()
  for p in "${mains[@]}" "${!at[@]}" "${!refn[@]}"; do
    [[ -z "${said[$p]:-}" ]] || continue
    said[$p]=1
    local what=""
    [[ -z "${fmid[$p]:-}" ]] || what+="id: ${fmid[$p]}${fmname[$p]:+, name: ${fmname[$p]}}; "
    [[ -z "${fmcat[$p]:-}" ]] || what+="created_at: ${fmcat[$p]}; "
    [[ -z "${at[$p]:-}" ]] || what+="$(tr -cd ',' <<< "${at[$p]}" | wc -c | tr -d ' ') decision id(s); "
    [[ -z "${refn[$p]:-}" ]] || what+="${refn[$p]} reference(s); "
    [[ -z "${mv[$p]:-}" ]] || what+="moved ${mv[$p]}; "
    what="${what%; }"
    [[ -n "$what" ]] || continue
    n_files=$(( n_files + 1 ))
    if $MG_DRY; then anfs_item "$p" "would write" "$what"; else changed+=("$p"$'\t'"$what"); fi
  done
  if $MG_DRY; then
    for p in "${!mv[@]}"; do [[ -n "${said[$p]:-}" ]] || anfs_item "$p" "would move" "${mv[$p]}"; done
    anfs_item "$DSM_STORE_FILE" "would write" "id: $sid, format: \"4\" (from $DSM_OLD_ID_FILE and $DSM_OLD_FILE)"
  fi
  (( ${#lefts[@]} == 0 )) || anfs_note "${#lefts[@]} file(s) no record's left where they are: ${lefts[*]:0:5}"
  (( left == 0 )) || anfs_note "$left decision(s) at no line of theirs the units' tool gave: no id given them"
  if $MG_DRY; then
    rm -rf -- "$tmp"
    _mg4_result
    anfs_summary "would migrate $(anfs_display "$FMT_SRC") to format 4: $n_moved moved to $DSM_RECORDS_DIR/, $n_ids ids given ($n_units units, $n_docs records and documents, $n_parts decisions), created_at given $n_born, $n_refs references rewritten in $n_files files"
    return 0
  fi
  # --- the writes: every one after everything above was read; one that fails puts the store back
  # as its last commit has it (it was clean: nothing else is lost)
  MG4_SRC="$FMT_SRC" MG4_HEAD=$(git -C "$FMT_SRC" rev-parse HEAD)
  _mg4_write "$tmp" || { _mg4_undo; rm -rf -- "$tmp"; anfs_fail 1 "dsm migrate --to 4 failed: $(anfs_display "$FMT_SRC") is as it was (its last commit)"; }
  MG4_SRC=""
  rm -rf -- "$tmp"
  dsm index "$FMT_SRC" >/dev/null 2>&1 </dev/null || true
  _mg4_result
  anfs_summary "migrated $(anfs_display "$FMT_SRC") to format 4: $n_moved moved to $DSM_RECORDS_DIR/, $n_ids ids given ($n_units units, $n_docs records and documents, $n_parts decisions), created_at given $n_born, $n_refs references rewritten in $n_files files"
  # (a unit's generated list is its tool's: its order reads created_at, which records may have now)
  anfs_next "dsm validate $(anfs_display "$FMT_SRC") && wim render && wim validate"
}

_mg4_result() {
  anfs_json_on || return 0
  anfs_result moved# "$n_moved" ids# "$n_ids" units# "$n_units" documents# "$n_docs" decisions# "$n_parts" \
    created_at# "$n_born" references# "$n_refs" files# "$n_files" left# "${#lefts[@]}"
}

# The store put back as its last commit (MG4_HEAD) has it, when a write failed: the migration's
# files gone (the store was clean before it)
_mg4_undo() {
  [[ -n "${MG4_SRC:-}" ]] || return 0
  [[ "$(git -C "$MG4_SRC" rev-parse HEAD 2>/dev/null)" == "$MG4_HEAD" ]] || git -C "$MG4_SRC" reset -q --soft "$MG4_HEAD"
  git -C "$MG4_SRC" reset -q --hard "$MG4_HEAD" && git -C "$MG4_SRC" clean -fdq
  MG4_SRC=""
}

# The writes of _mg4_cmd (its locals read: changed, refn, fmid, fmname, fmcat, at, mv, oldname),
# then one commit; 1 when one fails
_mg4_write() {
  local tmp="$1" e p f k b
  # the references: each file as the awk wrote it
  while IFS=$'\t' read -r k p b; do
    cp -- "$tmp/out/$k" "$FMT_SRC/$p" || return 1
  done < <([[ -f "$tmp/refs" ]] && cat "$tmp/refs")
  # ids, names, decisions' ids, created_at
  for e in "${changed[@]}"; do
    p="${e%%$'\t'*}" f="$FMT_SRC/$p"
    [[ -n "${fmid[$p]:-}${at[$p]:-}${fmcat[$p]:-}" ]] || continue
    LC_ALL=C awk -v ID="${fmid[$p]:-}" -v NAME="${fmname[$p]:-}" -v CAT="${fmcat[$p]:-}" -v AT="${at[$p]:-}" "$_MG4_FM_AWK" "$f" > "$tmp/fm" &&
      cat -- "$tmp/fm" > "$f" || return 1
  done
  # a renamed unit's questions: their record_id its id
  for p in "${!oldname[@]}"; do
    for f in "${!mv[@]}"; do
      [[ "$f" == *.qa.yml && "${mv[$f]}" == "$DSM_RECORDS_DIR/${fmid[$p]}.qa.yml" ]] || continue
      O="${oldname[$p]}" N="${fmid[$p]}" yq -i 'with(select(.record_id == strenv(O)); .record_id = strenv(N))' "$FMT_SRC/$f" || return 1
    done
  done
  # the moves (git mv: each a rename git sees), deepest first so a directory moves after what
  # is in it would (none is: a directory moves whole)
  mkdir -p -- "$FMT_SRC/$DSM_RECORDS_DIR" || return 1
  for p in "${!mv[@]}"; do
    [[ -e "$FMT_SRC/$p" ]] || continue
    git -C "$FMT_SRC" mv -k -- "$p" "${mv[$p]}" 2>/dev/null
    [[ ! -e "$FMT_SRC/$p" ]] || mv -- "$FMT_SRC/$p" "$FMT_SRC/${mv[$p]}" || return 1
  done
  # the kinds' directories the moves emptied: gone
  for p in "${!mv[@]}"; do
    k="${p%/*}"
    while [[ "$k" != "$p" && -n "$k" && -d "$FMT_SRC/$k" ]]; do
      rmdir -- "$FMT_SRC/$k" 2>/dev/null || break
      [[ "$k" == */* ]] || break
      k="${k%/*}"
    done
  done
  # store.yml: its id first, then the settings (format 4; a document's home is records/, so
  # docs.<kind>.dir goes); the commits' map beside it; .anfs/ gone
  # (the header dsm wrote in .anfs/store.yml, which names .anfs/id, made the one it writes now)
  { printf '%s\nid: %s\n' "$MGD_HEAD" "$sid"
    awk 'NR == 1 && /^# The docs store.s own settings \(dsm, FORMAT.md 2.6\)/ { skip = 1 }
         skip && /^#/ { next } { skip = 0; print }' "$FMT_SRC/$DSM_OLD_FILE"
  } > "$FMT_SRC/$DSM_STORE_FILE" || return 1
  yq -i '.format = "4" | del(.docs.[].dir) | del(.docs | select(length == 0))' "$FMT_SRC/$DSM_STORE_FILE" || return 1
  [[ ! -f "$FMT_SRC/$DSM_OLD_MAP_FILE" ]] || git -C "$FMT_SRC" mv -- "$DSM_OLD_MAP_FILE" "$DSM_MAP_FILE" || return 1
  git -C "$FMT_SRC" rm -rqf -- .anfs >/dev/null 2>&1 || return 1
  rm -rf -- "$FMT_SRC/.anfs"
  # one commit: the whole store (it was clean)
  git -C "$FMT_SRC" add -A -- . || return 1
  local -a args=(-q -m "dsm migrate --to 4: store.yml and records/ ($n_moved moved, $n_ids ids, $n_refs references)")
  local tr; tr=$(_mg_trailers)
  [[ -z "$tr" ]] || args+=(-m "$tr")
  git -C "$FMT_SRC" commit "${args[@]}" || return 1
  anfs_item "$(git -C "$FMT_SRC" log -1 --format='%h %s' | cut -c1-90)" committed
}

# --- To 5: the store's schemas (beret, 1z8u88k7lm; FORMAT.md 2.6, 11) ----------------------------

# The kinds the store's records say (records/*.md front matter's kind:), each once, into
# MG5_KINDS: every record's, whichever tool keeps its kind
_mg5_record_kinds() {
  MG5_KINDS=()
  local d="$FMT_SRC/${DSM_RECORDS_DIR:-records}"
  [[ -d "$d" ]] || return 0
  # xargs: a store of thousands of records is past one command line's length
  mapfile -t MG5_KINDS < <(find "$d" -maxdepth 1 -type f -name '*.md' -print0 | xargs -0 awk '
    FNR == 1 { fm = ($0 ~ /^---[ \t]*$/); next }
    fm && /^---[ \t]*$/ { fm = 0; nextfile }
    fm && /^kind:[ \t]*/ { k = $0; sub(/^kind:[ \t]*/, "", k); gsub(/["'\'' \t\r]/, "", k); if (k != "") print k; fm = 0; nextfile }
  ' | LC_ALL=C sort -u)
}

# dsm migrate --to 5 [dir] [-n] [--item id]: a format 4 store moved to format 5 in one commit of
# its store.yml (and its quire.yml, removed): schemas: written from the kinds its records hold
# (each kind's schema, found in the catalog by the kinds it declares; anfs/unit when it holds
# units), a quire.yml's item: and document: moved under schemas:
# anfs/item and anfs/document (one that holds words:, or fields:, is refused: words have no place
# in a schema yet, and a store adds no fields, beret Q13), format: "5". A kind no schema of the catalog declares and the store's docs.types
# do not: said, its records kept (dsm validate warns). The store must be clean. Refused below 4
# (its migration named); again: nothing to do
_mg5_cmd() {
  local p k a f="$DSM_STORE_FILE" q=quire.yml qf rel n=0
  local -a want=() paths=()
  local -A seen=() unknown=()
  MG_DRY=${CLI_OPT[dry-run]:-false}
  _fmt_source "${1:-}"
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 || anfs_fail 1 "$(anfs_display "$FMT_SRC"): not a git repository"
  _fmt_require_v2
  [[ -f "$FMT_SRC/$f" ]] ||
    anfs_fail_next 1 "dsm migrate --to 4 $(anfs_display "$FMT_SRC")" "$(anfs_display "$FMT_SRC") has no $f: a store before format 4"
  _doc_declared
  if [[ -n "$FMT_DECLARED" ]] && ! _fmt_at_least "$FMT_DECLARED" 4; then
    _fmt_next_migration "$FMT_DECLARED"
    anfs_fail_next 1 "dsm migrate --to $REPLY $(anfs_display "$FMT_SRC")" "$(anfs_display "$FMT_SRC") is format $FMT_DECLARED: --to 5 moves a format 4 store"
  fi
  qf="$FMT_SRC/$q"
  _sch_store_list "$FMT_SRC"
  [[ -z "$SCH_LIST_PROB" ]] || anfs_fail 1 "$SCH_LIST_PROB"
  if $SCH_LISTS && [[ ! -e "$qf" ]] && [[ -n "$FMT_DECLARED" ]] && _fmt_at_least "$FMT_DECLARED" 5; then
    anfs_info "$(anfs_display "$FMT_SRC"): format $FMT_DECLARED already, its schemas named: nothing to do"
    return 0
  fi
  if [[ -e "$qf" ]]; then
    yq -e 'type == "!!map"' "$qf" >/dev/null 2>&1 || anfs_fail 1 "$(anfs_display "$qf"): not a YAML map"
    ! yq -e 'has("words")' "$qf" >/dev/null 2>&1 ||
      anfs_fail 1 "$(anfs_display "$qf"): its words: have no place in a store's schemas yet (beret): move them by hand first"
    k=$(yq -r 'keys | map(select(. != "item" and . != "document")) | join(", ")' "$qf")
    [[ -z "$k" ]] || anfs_fail 1 "$(anfs_display "$qf"): $k: not item: or document:, what a store adds to its schemas"
    # a store changes a schema's declarations, never its fields (beret Q13): a field of its own is
    # a schema of its own, made by hand first (dsm schema create --on anfs/item)
    k=$(yq -r '[(.item.fields // {} | keys | map("item.fields." + .)), (.document.fields // {} | keys | map("document.fields." + .))] | flatten | join(", ")' "$qf")
    [[ -z "$k" ]] || anfs_fail_next 1 "dsm schema create <name> --source <org>/<label> --on anfs/item" \
      "$(anfs_display "$qf"): $k: a store adds no fields (a new field is a new schema that depends on the type's): move them into a schema of the store's first"
  fi
  if ! $MG_DRY; then
    [[ -z "$(git -C "$FMT_SRC" status --porcelain 2>/dev/null)" ]] ||
      anfs_fail 1 "the store has changes not committed: commit or put them aside first (--to 5 commits only its store.yml)"
  fi
  # the kinds its records hold: its units (anfs/unit, as every kind, only when it holds one; dsm
  # store create gives it every new store: beret Q5), its documents' (docs.sh), and every kind
  # its records' front matter says, whichever package declares it (a report, a context: a tool's
  # record type is no document of docs.sh's, but its schema is the store's all the same)
  _fmt_load
  _doc_ready
  (( ${#UNITS[@]} == 0 )) || want+=(anfs/unit)
  local -a kinds=()
  for p in "${DOCS[@]}"; do kinds+=("${D_TYPE[$p]}"); done
  _mg5_record_kinds
  kinds+=("${MG5_KINDS[@]}")
  for k in "${kinds[@]}"; do
    [[ -n "$k" && -z "${seen[$k]:-}" ]] || continue
    seen[$k]=1
    if _sch_kind_schema "$k"; then
      a="$REPLY"
      case " ${SCH_CORE[*]} ${want[*]} " in *" $a "*) ;; *) want+=("$a") ;; esac
    elif ! _fmt_in "$k" "${_CFG_TYPES:-}"; then
      unknown[$k]=1
    fi
  done
  for k in "${!unknown[@]}"; do anfs_warn "kind $k: no schema of the catalog declares it: its records stay (dsm validate warns)"; done
  # the schemas named already kept (a store.yml written by hand)
  for a in "${SCH_LISTED[@]}"; do case " ${want[*]} " in *" $a "*) ;; *) want+=("$a") ;; esac; done
  (( ${#want[@]} == 0 )) || mapfile -t want < <(printf "%s\n" "${want[@]}" | LC_ALL=C sort -u)
  if $MG_DRY; then
    anfs_item "$f" "would write" "schemas: ${want[*]}; format: \"5\""
    [[ ! -e "$qf" ]] || anfs_item "$q" "would move" "its item: and document: under schemas: anfs/item, anfs/document; then remove it"
    anfs_summary "would migrate $(anfs_display "$FMT_SRC") to format 5: ${#want[@]} schemas"
    return 0
  fi
  _sch_store_write "$FMT_SRC/$f" "${want[@]}" || anfs_fail 1 "cannot write $(anfs_display "$FMT_SRC/$f")"
  paths=("$f")
  if [[ -e "$qf" ]]; then
    Q="$qf" yq -i 'load(strenv(Q)) as $q
      | (select($q | has("item")) | .schemas["anfs/item"]) = $q.item
      | (select($q | has("document")) | .schemas["anfs/document"]) = $q.document
      | .schemas |= sort_keys(.) | (.schemas[] | select(length == 0)) style="flow"' "$FMT_SRC/$f" ||
      { git -C "$FMT_SRC" checkout -q -- "$f"; anfs_fail 1 "cannot move $(anfs_display "$qf") into $f"; }
    if git -C "$FMT_SRC" ls-files --error-unmatch -- "$q" >/dev/null 2>&1; then paths+=("$q"); fi
    rm -f -- "$qf"
    anfs_item "$q" moved "under $f's schemas: anfs/item, anfs/document; removed"
  fi
  _mgd_set_format 5
  anfs_item "$f" written "schemas: ${want[*]}; format: \"5\""
  _mg_commit "dsm migrate --to 5: store.yml's schemas: (${#want[@]})" "${paths[@]}"
  anfs_summary "migrated $(anfs_display "$FMT_SRC") to format 5: ${want[*]}"
  anfs_next "dsm validate $(anfs_display "$FMT_SRC")"
}
