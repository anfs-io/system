#!/usr/bin/env bash
# dsm migrate --to 3.1: a format 3 store's after_ids made blocked_by_ids and its **Blocked by:**
# markers **Waiting on:** (hawk, anfs-2zt2u), by the one name map's 3.1 rows (format/names3.tsv);
# --to 3.2: its documents written before Quire 3 (type: <kind>) made Quire's document (type:
# document, kind: <kind>; okra, anfs-blxeo); --to 3.3: its units, documents and decisions given
# ids of the engine's, every reference to them the id (thistle, anfs-mdzl4). -n prints what it would do and changes nothing. Sourced by dsm for its migrate command only,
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
  [[ "${CLI_OPT[commit]:-false}" == true ]] || anfs_fail 2 "--item names the commits' item: give --commit too"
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
  _mg_items_check
  case "${CLI_OPT[to]:-}" in
    3.1) _mg31_cmd "$@" ;;
    3.2) _mg32_cmd "$@" ;;
    3.3) _mg33_cmd "$@" ;;
    *) cli_usage_err "--to 3.1 (a format 3 store: blocked_by_ids, Waiting on), 3.2 (a 3.1 store's documents: type: document, kind) or 3.3 (a 3.2 store's units, documents and decisions given ids; FORMAT.md 11)" ;;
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

# --- To 3.3: every record has an id of the engine's (FORMAT.md 11; thistle, anfs-mdzl4) ------------

# (the kinds of a standalone document given an id, and those renamed: docs.sh's DOC_ID_KINDS,
# DOC_ID_RENAMED)

# A fresh id no record, no document and no id given in this run (MG33_TAKEN) has, into REPLY
_mg33_id() {
  local try
  for try in 1 2 3 4 5 6 7 8; do
    _rec_new_id
    [[ -n "${MG33_TAKEN[$REPLY]:-}" ]] || { MG33_TAKEN[$REPLY]=1; return 0; }
    # a test's _DSM_ID_TRY gives its ids in order: the next one
    [[ -z "${_DSM_ID_TRY:-}" ]] || _DSM_ID_TRY="${_DSM_ID_TRY#* }"
  done
  anfs_fail 1 "no fresh id could be given"
}

# A name for a document no record or document of the store has, nor one given in this run, into
# REPLY: <word>, else <alt>, else <word>-2, -3, ...
_mg33_name() {
  local w="$1" alt="$2" n=2 c
  for c in "$w" "$alt"; do
    [[ -n "$c" && -z "${MG33_NAMES[$c]:-}" ]] || continue
    _rec_alias_taken "$c" "" "" || { MG33_NAMES[$c]=1; REPLY="$c"; return 0; }
  done
  while :; do
    c="$w-$n"
    if [[ -z "${MG33_NAMES[$c]:-}" ]] && ! _rec_alias_taken "$c" "" ""; then MG33_NAMES[$c]=1; REPLY="$c"; return 0; fi
    n=$(( n + 1 ))
  done
}

# awk: every .md file given, its references rewritten by the map (MAP, a file of kind TAB old TAB
# new lines): in the front matter, a reference field's value (unit_id, decision_ids,
# superseded_ids, refs, record_id) that is an old ref made the new id; in the body, a **Decided:**
# paragraph's and a bare unit decision's ref (units/<unit>.md#d<n>) its part's id, and a
# Markdown link to a moved file (path kind) its new path (the directory kept: a move renames
# within it). Fenced code is kept. Each file changed is written to <file>.mg33 and said (its path
# and the count) on stdout
# shellcheck disable=SC2016
_MG33_AWK='
function norm(p,   n, i, a, out, k) {
  n = split(p, a, "/"); k = 0
  for (i = 1; i <= n; i++) {
    if (a[i] == "" || a[i] == ".") continue
    if (a[i] == ".." && k > 0 && st[k] != "..") { k--; continue }
    st[++k] = a[i]
  }
  out = ""; for (i = 1; i <= k; i++) out = out (i > 1 ? "/" : "") st[i]
  return out
}
function isb(c) { return c == "" || c !~ /[A-Za-z0-9_.\/#-]/ }
# s with each whole token equal to a key of the kinds ks (" unit ref part ") made its new value; a
# link target is never one (links: its path)
function subst(s, ks,   key, i, j, out, rest, L, hit) {
  for (key in NEW) {
    if (index(ks, " " KIND[key] " ") == 0) continue
    L = length(key); out = ""; rest = s; hit = 0
    while ((i = index(rest, key)) > 0) {
      if (isb(substr(rest, i - 1, 1)) && isb(substr(rest, i + L, 1)) && substr(out substr(rest, 1, i - 1), length(out) + i - 2, 2) != "](") {
        out = out substr(rest, 1, i - 1) NEW[key]; hit = 1
      } else out = out substr(rest, 1, i - 1 + L)
      rest = substr(rest, i + L)
    }
    if (hit) { s = out rest; n++ }
  }
  return s
}
# s with each path of a moved file written bare (a backticked path, prose: units/<unit>.md, an
# #anchor after it kept) made its new path; a link target is links()
function substp(s,   key, i, out, rest, L, hit, c) {
  for (key in MOVE) {
    L = length(key); out = ""; rest = s; hit = 0
    while ((i = index(rest, key)) > 0) {
      c = substr(rest, i + L, 1)
      if (isb(substr(rest, i - 1, 1)) && (isb(c) || c == "#") && substr(out substr(rest, 1, i - 1), length(out) + i - 2, 2) != "](") {
        out = out substr(rest, 1, i - 1) MOVE[key]; hit = 1
      } else out = out substr(rest, 1, i - 1 + L)
      rest = substr(rest, i + L)
    }
    if (hit) { s = out rest; n++ }
  }
  return s
}
# s with each Markdown link to a moved file (a path key, its new path) made its new one
function links(s, dir,   out, rest, i, j, t, anc, full, nb, ob, pre, k, suf, sl) {
  out = ""; rest = s
  while ((i = index(rest, "](")) > 0) {
    out = out substr(rest, 1, i + 1); rest = substr(rest, i + 2)
    j = index(rest, ")"); if (j == 0) break
    t = substr(rest, 1, j - 1); anc = ""
    if (t !~ /^[a-z]+:/ && t !~ /^\//) {
      if ((k = index(t, "#")) > 0) { anc = substr(t, k); t = substr(t, 1, k - 1) }
      # a link to a directory (`archive/adrs/`): its slash kept aside, put back
      sl = ""; if (t ~ /.\/$/) { sl = "/"; t = substr(t, 1, length(t) - 1) }
      full = norm(dir "/" t)
      # the file moved, or a directory it is in (the one beside a note): that part renamed
      pre = full; suf = ""
      while (pre != "" && !(pre in MOVE)) {
        if (!match(pre, /\/[^\/]*$/)) { pre = ""; break }
        suf = substr(pre, RSTART) suf; pre = substr(pre, 1, RSTART - 1)
      }
      if (t != "" && pre != "") {
        ob = pre; sub(/.*\//, "", ob); nb = MOVE[pre]; sub(/.*\//, "", nb)
        if (substr(t, length(t) - length(ob suf) + 1) == ob suf) { t = substr(t, 1, length(t) - length(ob suf)) nb suf; n++ }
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
    else { NEW[a[2]] = a[3]; KIND[a[2]] = a[1] }
  }
  FS = " "
}
FNR == 1 {
  if (f != "") done()
  f = FILENAME; rel = substr(f, length(SRC) + 2); dir = rel; if (!sub(/\/[^\/]*$/, "", dir)) dir = ""
  n = 0; fm = ($0 ~ /^---[ \t]*$/); fence = 0; infield = 0; dec = 0; out = ""
  if (fm) { out = $0 "\n"; next }
}
fm && /^(---|\.\.\.)[ \t]*$/ { fm = 0; out = out $0 "\n"; next }
fm {
  line = $0
  if (line ~ /^[A-Za-z_]/) { infield = (line ~ /^(decision_ids|superseded_ids|refs)[ \t]*:/); unitf = (line ~ /^unit_id[ \t]*:/) }
  if (unitf) line = subst(line, " unit ")
  else if (infield || line ~ /record_id[ \t]*:/) line = subst(line, " unit ref part ")
  out = out line "\n"; next
}
/^[ \t]*(```|~~~)/ { fence = !fence; out = out $0 "\n"; next }
fence { out = out $0 "\n"; next }
{
  line = $0
  if (line ~ /^[ \t]*$/) dec = 0
  if (line ~ /^[ \t]*(- )?\*\*Decided:\*\*/) dec = 1
  line = links(line, dir)
  if (dec) line = subst(line, " ref part ")
  else line = subst(line, " part ")
  line = substp(line)
  out = out line "\n"
}
function done() {
  if (n > 0) { printf "%s", out > (f ".mg33"); close(f ".mg33"); print rel "\t" n }
  f = ""
}
END { if (f != "") done() }'

# awk: a file's front matter with id: and name: after its kind: line (else last), an id: it had (a
# unit's, its name) dropped (ID, NAME); the decisions' ids at the lines given (AT: "<line> <id> <h|l>,..."): a heading's
# "<!-- id: <id> -->" line under it (h), a list's decision (written before format 2) the same at its
# line's end (l)
# shellcheck disable=SC2016
_MG33_FM_AWK='
BEGIN { na = split(AT, a, ","); for (i = 1; i <= na; i++) if (a[i] != "") { split(a[i], b, " "); ADD[b[1]] = b[2]; HOW[b[1]] = b[3] } }
(NR in ADD) && HOW[NR] == "l" { sub(/[ \t]+$/, ""); print $0 " <!-- id: " ADD[NR] " -->"; next }
NR == 1 && /^---[ \t]*$/ { fm = 1; print; next }
fm && /^(---|\.\.\.)[ \t]*$/ {
  if (ID != "" && !put) { print "id: " ID; if (NAME != "") print "name: " NAME }
  fm = 0; print; next
}
fm && ID != "" && /^id[ \t]*:/ { next }
fm && ID != "" && !put && /^kind[ \t]*:/ { print; print "id: " ID; if (NAME != "") print "name: " NAME; put = 1; next }
{ print }
(NR in ADD) && HOW[NR] == "h" { print ""; print "<!-- id: " ADD[NR] " -->" }'

# dsm migrate --to 3.3 [dir] [-n] [--commit] [--item id]: a format 3.2 store's units, standalone
# documents and units' decisions given ids of the engine's (thistle, anfs-mdzl4): a unit named
# before units had ids (units/<name>.md, its name its id) id: <id> and name: <name>, its file
# units/<id>-<name>.md and its attachments beside it renamed with it; a standalone document (an
# ADR, a standard, a guide, a note, the glossary, a roadmap, a deliverable) id: and name: (its
# file's name, else its path's, made unique), a standard's, a guide's and a note's file
# <id>-<name>.md; a decision (### D<n>. under a unit's ## Decisions, as the units' tool gives
# them: decisions:) its id's line under its heading. Then every reference to them, in every .md
# file of the store, rewritten to the id (a front matter's reference fields, **Decided:**, a bare
# unit decision's ref; a Markdown link its new path); format: "3.3"; one commit with --commit. A
# decision written as a list before format 2 gets its id at its line's end. Refused below 3.2
# (--to 3.2 first); again: nothing to do
_mg33_cmd() {
  local commit=${CLI_OPT[commit]:-false} tmp u stem id nm p f b d k ln json kind left=0
  local n_units=0 n_docs=0 n_parts=0 n_refs=0 n_files=0
  local -a changed=() moved=() all=()
  local -A fmid=() fmname=() at=() mv=()
  declare -gA MG33_TAKEN=() MG33_NAMES=()
  MG_DRY=${CLI_OPT[dry-run]:-false}
  _fmt_source "${1:-}"
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC"): not a git repository"
  _fmt_require_v2
  _doc_declared
  [[ -n "$FMT_DECLARED" ]] && _fmt_at_least "$FMT_DECLARED" 3.2 ||
    anfs_fail_next 1 "dsm migrate --to 3.2 $(anfs_display "$FMT_SRC") --commit" "$(anfs_display "$FMT_SRC") is format ${FMT_DECLARED:-unsaid}: --to 3.3 moves a 3.2 store"
  if _fmt_at_least "$FMT_DECLARED" 3.3; then
    anfs_info "$(anfs_display "$FMT_SRC"): format $FMT_DECLARED already, every record with an id: nothing to do"
    return 0
  fi
  if $commit && ! $MG_DRY; then
    [[ -z "$(git -C "$FMT_SRC" status --porcelain 2>/dev/null)" ]] ||
      anfs_fail 1 "the source has changes not committed: commit or put them aside first (--commit commits only what it changes)"
  fi
  _fmt_load
  _doc_ready
  _index_lib
  _idx_ready
  _dsm_tmpdir dsm-mg33; tmp="$REPLY"
  : > "$tmp/map"
  # the units: an id each, its name its old id; its file and attachments renamed (where the unit's
  # file is: a store before format 4 is read where its files are)
  local ud
  local -A udirs=()
  for u in "${UNITS[@]}"; do udirs[${U_FILE[$u]%/*}]=1; done
  for u in "${UNITS[@]}"; do
    stem="${U_FILE[$u]##*/}" stem="${stem%.md}" ud="${U_FILE[$u]%/*}"
    # one named before units had ids: its file units/<its id>.md (a unit given one is
    # units/<id>-<slug>.md), whatever its name looks like (foundation: ten letters)
    [[ "$u" == "$stem" ]] || continue
    _mg33_id; id="$REPLY"
    MG33_NAMES[$stem]=1
    n_units=$(( n_units + 1 ))
    fmid[${U_FILE[$u]}]="$id" fmname[${U_FILE[$u]}]="$stem"
    printf 'unit\t%s\t%s\n' "$stem" "$id" >> "$tmp/map"
    shopt -s nullglob
    for f in "$FMT_SRC/$ud/$stem.md" "$FMT_SRC/$ud/$stem".*.md "$FMT_SRC/$ud/$stem"; do
      [[ -e "$f" ]] || continue
      p="${f#"$FMT_SRC"/}" b="${f##*/}"
      mv[$p]="$ud/$id-$stem${b#"$stem"}"
      printf 'path\t%s\t%s\n' "$p" "${mv[$p]}" >> "$tmp/map"
    done
    shopt -u nullglob
  done
  # the decisions: the units' tool's (path, line, ref, part_id), one under a ### heading each
  if [[ -n "${_DSM_DECISIONS+x}" ]]; then
    REPLY=""; [[ -z "$_DSM_DECISIONS" || ! -f "$_DSM_DECISIONS" ]] || REPLY=$(< "$_DSM_DECISIONS")
  else
    _fmt_ask ANFS_KIND_DECISIONS decisions
  fi
  _fmt_json_list "$REPLY"; json="$REPLY"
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
      _mg33_id; id="$REPLY"
      n_parts=$(( n_parts + 1 ))
      at[$p]+="$ln $id $how,"
      k="${k,,}"
      printf 'part\t%s\t%s\n' "$k" "$id" >> "$tmp/map"
      # its ref by the unit's new path too (a link written after the move)
      [[ -z "${mv[${k%%#*}]:-}" ]] || printf 'part\t%s\t%s\n' "${mv[${k%%#*}]}#${k#*#}" "$id" >> "$tmp/map"
    done < <(jq -r --arg us "$US" '.[] | [(.path // ""), (.line // "" | tostring), (.ref // ""), (.part_id // "")] | join($us)' <<< "$json")
  fi
  # the standalone documents: an id and a name each; a standard's, a guide's, a note's file renamed
  for p in "${DOCS[@]}"; do
    kind="${D_TYPE[$p]}"
    _fmt_in "$kind" "$DOC_ID_KINDS" || continue
    [[ -z "${D_ATT[$p]:-}" ]] || continue
    [[ -z "${udirs[${p%/*}]:-}" && -z "${udirs[${p%/*/*}]:-}" ]] || continue
    grep -q '^id:' <(awk 'NR == 1 && !/^---/ { exit } NR > 1 && /^(---|\.\.\.)/ { exit } NR > 1' "$FMT_SRC/$p") && continue
    stem="${p##*/}" stem="${stem%.md}"
    _fmt_slug "$stem"; nm="$REPLY"
    [[ "$kind" != adr ]] || { nm="${nm#[0-9][0-9][0-9][0-9]-}"; }
    _fmt_slug "${p%.md}"; _mg33_name "$nm" "$REPLY"; nm="$REPLY"
    _mg33_id; id="$REPLY"
    n_docs=$(( n_docs + 1 ))
    fmid[$p]="$id" fmname[$p]="$nm"
    printf 'ref\t%s\t%s\n' "$p" "$id" >> "$tmp/map"
    if _fmt_in "$kind" "$DOC_ID_RENAMED" && [[ "$stem" != index && "$stem" != *[A-Z]* ]]; then
      d="${p%/*}"; [[ "$d" != "$p" ]] || d=""
      mv[$p]="${d:+$d/}$id-$stem.md"
      printf 'path\t%s\t%s\n' "$p" "${mv[$p]}" >> "$tmp/map"
      if [[ -d "$FMT_SRC/${p%.md}" ]]; then
        mv[${p%.md}]="${d:+$d/}$id-$stem"
        printf 'path\t%s\t%s\n' "${p%.md}" "${mv[${p%.md}]}" >> "$tmp/map"
      fi
    fi
  done
  if [[ $(( n_units + n_docs + n_parts )) -eq 0 ]]; then
    anfs_info "$(anfs_display "$FMT_SRC"): every unit, document and decision has an id"
  fi
  # the references, in every .md file (MIGRATION.md and dot directories left as they are)
  while IFS= read -r -d '' f; do all+=("$f"); done < <(find "$FMT_SRC" -path "$FMT_SRC/.*" -prune -o -name '*.md' ! -name MIGRATION.md -type f -print0 2>/dev/null)
  local -A refn=()
  if [[ ${#all[@]} -gt 0 && -s "$tmp/map" ]]; then
    # bytes, never characters (LC_ALL=C): a reference's neighbours are one byte each, and macOS's
    # awk fails a regex on half a character in a UTF-8 locale (towc: §, ×). An awk that fails
    # stops the migration before anything is written
    if ! printf '%s\0' "${all[@]}" | LC_ALL=C xargs -0 awk -v MAP="$tmp/map" -v SRC="$FMT_SRC" "$_MG33_AWK" > "$tmp/refs"; then
      for f in "${all[@]}"; do rm -f -- "$f.mg33"; done
      rm -rf -- "$tmp"
      anfs_fail 1 "the references of $(anfs_display "$FMT_SRC") could not be read: nothing written"
    fi
    while IFS=$'\t' read -r p k; do refn[$p]="$k" n_refs=$(( n_refs + k )); done < "$tmp/refs"
  fi
  # the plan: each file that changes, once
  local -A seen=()
  for p in "${!fmid[@]}" "${!at[@]}" "${!refn[@]}"; do
    [[ -z "${seen[$p]:-}" ]] || continue
    seen[$p]=1
    n_files=$(( n_files + 1 ))
    local what=""
    [[ -z "${fmid[$p]:-}" ]] || what+="id: ${fmid[$p]}, name: ${fmname[$p]}; "
    [[ -z "${at[$p]:-}" ]] || what+="$(tr -cd ',' <<< "${at[$p]}" | wc -c | tr -d ' ') decision id(s); "
    [[ -z "${refn[$p]:-}" ]] || what+="${refn[$p]} reference(s); "
    [[ -z "${mv[$p]:-}" ]] || what+="renamed ${mv[$p]}; "
    what="${what%; }"
    if $MG_DRY; then anfs_item "$p" "would write" "$what"; continue; fi
    f="$FMT_SRC/$p"
    [[ ! -f "$f.mg33" ]] || mv -f -- "$f.mg33" "$f" || anfs_fail 1 "cannot write $(anfs_display "$f")"
    if [[ -n "${fmid[$p]:-}" || -n "${at[$p]:-}" ]]; then
      LC_ALL=C awk -v ID="${fmid[$p]:-}" -v NAME="${fmname[$p]:-}" -v AT="${at[$p]:-}" "$_MG33_FM_AWK" "$f" > "$tmp/fm" &&
        mv -f -- "$tmp/fm" "$f" || anfs_fail 1 "cannot write $(anfs_display "$f")"
    fi
    changed+=("$p")
    anfs_item "$p" written "$what"
  done
  # the moves, after the writes (git mv: the history follows)
  for p in "${!mv[@]}"; do
    [[ -z "${seen[$p]:-}" ]] && $MG_DRY && anfs_item "$p" "would write" "renamed ${mv[$p]}"
    $MG_DRY && continue
    [[ -e "$FMT_SRC/$p" ]] || continue
    if git -C "$FMT_SRC" ls-files --error-unmatch -- "$p" >/dev/null 2>&1 || [[ -d "$FMT_SRC/$p" ]]; then
      git -C "$FMT_SRC" mv -- "$p" "${mv[$p]}" 2>/dev/null || mv -- "$FMT_SRC/$p" "$FMT_SRC/${mv[$p]}" || anfs_fail 1 "cannot rename $p"
    else
      mv -- "$FMT_SRC/$p" "$FMT_SRC/${mv[$p]}" || anfs_fail 1 "cannot rename $p"
    fi
    moved+=("$p" "${mv[$p]}")
  done
  # what the awk wrote and the plan did not take (a dry run): gone
  for f in "${all[@]}"; do rm -f -- "$f.mg33"; done
  rm -rf -- "$tmp"
  (( left == 0 )) || anfs_note "$left decision(s) at no line of theirs the units' tool gave: no id given them"
  _mgd_store_rel
  if $MG_DRY; then anfs_item "$REPLY" "would write" 'format: "3.3"'
  else _mgd_set_format 3.3; anfs_item "$REPLY" written 'format: "3.3"'
  fi
  changed+=("$REPLY")
  if $commit && ! $MG_DRY; then
    # the moves are staged (git mv); the rest added where it is now (a moved path is gone), then
    # the commit of what is staged (the source was clean)
    local -a now=()
    for p in "${changed[@]}" "${moved[@]}"; do [[ ! -e "$FMT_SRC/$p" ]] || now+=("$p"); done
    git -C "$FMT_SRC" add -A -- "${now[@]}" || anfs_fail 1 "git add failed"
    local -a args=(-q -m "dsm migrate --to 3.3: every record has an id ($n_units units, $n_docs documents, $n_parts decisions)")
    local tr; tr=$(_mg_trailers)
    [[ -z "$tr" ]] || args+=(-m "$tr")
    git -C "$FMT_SRC" commit "${args[@]}" || anfs_fail 1 "git commit failed"
    anfs_item "$(git -C "$FMT_SRC" log -1 --format='%h %s' | cut -c1-90)" committed
  fi
  $MG_DRY || dsm index "$FMT_SRC" >/dev/null 2>&1 </dev/null || true
  if anfs_json_on; then
    anfs_result units# "$n_units" documents# "$n_docs" decisions# "$n_parts" references# "$n_refs" files# "$n_files" renamed# "${#mv[@]}" left# "$left"
  fi
  anfs_summary "$($MG_DRY && echo "would migrate" || echo migrated) $(anfs_display "$FMT_SRC") to format 3.3: $n_units units, $n_docs documents, $n_parts decisions given ids; $n_refs references rewritten in $n_files files; ${#mv[@]} renamed"
  $MG_DRY || anfs_next "dsm validate $(anfs_display "$FMT_SRC") && wim validate $(anfs_display "$FMT_SRC")"
}
