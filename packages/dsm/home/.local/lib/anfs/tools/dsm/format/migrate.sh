#!/usr/bin/env bash
# dsm migrate --to 3.1: a format 3 store's after_ids made blocked_by_ids and its **Blocked by:**
# markers **Waiting on:** (hawk, anfs-2zt2u), by the one name map's 3.1 rows (format/names3.tsv);
# --to 3.2: its documents written before Quire 3 (type: <kind>) made Quire's document (type:
# document, kind: <kind>; okra, anfs-blxeo). -n prints what it would do and changes nothing. Sourced by dsm for its migrate command only,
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
      anfs_fail 2 "--item $t: not an item id (<prefix>-<id>) or a catalog row (<unit>#<slug>)"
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

# format: <version> written into the store's .anfs/store.yml (made when it has none)
_mgd_set_format() {
  local f="$FMT_SRC/$DSM_STORE_FILE"
  mkdir -p -- "${f%/*}" || anfs_fail 1 "cannot make $(anfs_display "${f%/*}")"
  [[ -f "$f" ]] || printf '%s\n' "$MGD_HEAD" > "$f"
  V="$1" yq -i '.format = strenv(V)' "$f" || anfs_fail 1 "cannot write $(anfs_display "$f")"
}

MGD_HEAD="# The document store's own settings (dsm, FORMAT.md 2.6), beside its .anfs/id: its items' id
# prefix, its documents' homes and types, its planned repos, what each priority means, its format."

# --- The command ------------------------------------------------------------------------------

_mg_cmd() {
  _mg_items_check
  case "${CLI_OPT[to]:-}" in
    3.1) _mg31_cmd "$@" ;;
    3.2) _mg32_cmd "$@" ;;
    *) cli_usage_err "--to 3.1 (a format 3 store: blocked_by_ids, Waiting on) or 3.2 (a 3.1 store's documents: type: document, kind; FORMAT.md 11)" ;;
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
  if $MG_DRY; then anfs_item "$DSM_STORE_FILE" "would write" 'format: "3.1"'
  else _mgd_set_format 3.1; anfs_item "$DSM_STORE_FILE" written 'format: "3.1"'
  fi
  changed+=("$DSM_STORE_FILE")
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
  if $MG_DRY; then anfs_item "$DSM_STORE_FILE" "would write" 'format: "3.2"'
  else _mgd_set_format 3.2; anfs_item "$DSM_STORE_FILE" written 'format: "3.2"'
  fi
  changed+=("$DSM_STORE_FILE")
  if $commit && ! $MG_DRY; then
    _mg_commit "dsm migrate --to 3.2: documents are Quire's (type: document, kind) ($n files)" "${changed[@]}"
  fi
  anfs_summary "$($MG_DRY && echo "would migrate" || echo migrated) $(anfs_display "$FMT_SRC") to format 3.2: $n documents"
  $MG_DRY || anfs_next "dsm validate $(anfs_display "$FMT_SRC") && wim migrate -n"
}
