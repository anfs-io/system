#!/usr/bin/env bash
# dsm migrate --to 3: a store's front matter moved to format 3's names (FORMAT.md 11; acorn,
# anfs-gzh5w), once, by the one name map (format/names3.tsv); --to 3.1, a format 3 store's after_ids
# made blocked_by_ids and its **Blocked by:** markers **Waiting on:** (hawk, anfs-2zt2u), by the
# map's 3.1 rows; -n prints what it would do and changes nothing. Sourced by dsm for its migrate command only, after format.sh. (The moves to 2.1,
# the documents typed by front matter, and to 2.6, the items' aliases, were done by every store:
# gone, anfs-rp3dk Q7, anfs-gzh5w.)

# --- Helpers ----------------------------------------------------------------------------------

# <text> as a double-quoted YAML scalar into REPLY
_mg_q() {
  local s="$1"
  s="${s//\\/\\\\}" s="${s//\"/\\\"}" s="${s//$'\t'/ }" s="${s//$'\n'/ }"
  REPLY="\"$s\""
}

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
    3) _mg3_cmd "$@" ;;
    3.1) _mg31_cmd "$@" ;;
    *) cli_usage_err "--to 3 (a store below 3: format 3's names) or --to 3.1 (a format 3 store: blocked_by_ids, Waiting on; FORMAT.md 11)" ;;
  esac
}

# --- To 3: the names (FORMAT.md 11, format/names3.tsv) ------------------------------------------

# 14:00 local time on day <YYYY-MM-DD>, ISO 8601 with its offset, into REPLY: the time of a record
# whose day git has no commit on (FORMAT.md 11). GNU date, else BSD date (macOS)
_mg3_local14() {
  local d="$1" s
  s=$(date -d "$d 14:00:00" +%Y-%m-%dT%H:%M:%S%z 2>/dev/null) ||
    s=$(date -j -f '%Y-%m-%d %H:%M:%S' "$d 14:00:00" +%Y-%m-%dT%H:%M:%S%z 2>/dev/null) || s=""
  if [[ ${#s} -ne 24 ]]; then REPLY="${d}T14:00:00Z"; return 0; fi
  REPLY="${s:0:22}:${s:22:2}"
}

# The front matter of a list of files rewritten by the map (awk, LC_ALL=C: lengths are bytes).
# Inputs: MAP (names3.tsv), TIMES (oldest first: T <path> <ISO time>, a commit that touched it; R
# <old> <new> <time>, a move, its times the old path's too), CLOSES (<path> <time>: the commits that
# set its state done or dropped), LIST (<class> <path>), each tab-separated. For each
# file it changes, its new front matter (through the closing line) into OUT/<n>.fm and a line on
# stdout: <n> TAB <path> TAB <bytes of the old front matter> TAB <fallbacks> TAB <what changed>.
# A time git has none for on the recorded day is @@FB:<day>@@, the caller's 14:00 local
# shellcheck disable=SC2016
_MG3_AWK='
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
function unq(s) { s = trim(s); if (s ~ /^".*"$/ || s ~ /^\047.*\047$/) s = substr(s, 2, length(s) - 2); return s }
function nocomment(s) { sub(/[ \t]+#.*$/, "", s); return s }
# the values of block <b> (its first line after the colon: a flow list, a scalar; else its "- x"
# lines) into V[1..n]; n returned
function vals(b,   s, n, a, i, k, x) {
  split("", V); n = 0
  s = BL[b, 1]; sub(/^[^:]*:/, "", s); s = trim(nocomment(s))
  if (s ~ /^\[.*\]$/) {
    s = substr(s, 2, length(s) - 2); k = split(s, a, ",")
    for (i = 1; i <= k; i++) { x = unq(a[i]); if (x != "") V[++n] = x }
  } else if (s != "") V[++n] = unq(s)
  else for (i = 2; i <= BN[b]; i++) { x = BL[b, i]; if (x ~ /^[ \t]*-[ \t]/) { sub(/^[ \t]*-[ \t]+/, "", x); x = unq(nocomment(x)); if (x != "") V[++n] = x } }
  return n
}
# the first time in list <ts> (space-separated) whose day is <day>, "" none
function onday(ts, day,   a, n, i) {
  n = split(ts, a, " ")
  for (i = 1; i <= n; i++) if (substr(a[i], 1, 10) == day) return a[i]
  return ""
}
# block <b> as key <nk> with a time: the day written made the time git has on it (closed: the
# commit that set it done or dropped, first), else @@FB:<day>@@; a time written kept, quoted
function when(b, nk, p, closed,   v, t) {
  v = BL[b, 1]; sub(/^[^:]*:/, "", v); v = unq(nocomment(v))
  if (v ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) {
    t = ""
    if (closed) t = onday(CL[p], v)
    if (t == "") t = onday(TM[p], v)
    if (t == "") { t = "@@FB:" v "@@"; FB++ }
    return nk ": \"" t "\""
  }
  if (v ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][T ]/) return nk ": \"" v "\""
  return ""
}
# the entries of a refs: block in format 3: {store_id, record_id}, as a flow map or a block map
function refs(b,   i, x) {
  for (i = 1; i <= BN[b]; i++) {
    x = BL[b, i]
    gsub(/\{[ \t]*store[ \t]*:/, "{store_id:", x); gsub(/,[ \t]*store[ \t]*:/, ", store_id:", x)
    gsub(/\{[ \t]*id[ \t]*:/, "{record_id:", x); gsub(/,[ \t]*id[ \t]*:/, ", record_id:", x)
    if (i > 1 && x ~ /^[ \t]*(-[ \t]+)?store[ \t]*:/) sub(/store[ \t]*:/, "store_id:", x)
    if (i > 1 && x ~ /^[ \t]*(-[ \t]+)?id[ \t]*:/) sub(/id[ \t]*:/, "record_id:", x)
    if (x != BL[b, i]) { BL[b, i] = x; CH = 1; RF = 1 }
  }
}
function process(cls, p,   f, line, n, i, end, bytes, b, k, nk, out, j, w, seen, lst, what, m) {
  f = SRC "/" p; n = 0; end = 0
  while ((getline line < f) > 0) {
    L[++n] = line
    if (n == 1 && line !~ /^---[ \t\r]*$/) break
    if (n > 1 && line ~ /^(---|\.\.\.)[ \t\r]*$/) { end = n; break }
    if (n > 4000) break
  }
  close(f)
  if (end == 0) return
  bytes = 0; for (i = 1; i <= end; i++) bytes += length(L[i]) + 1
  # the blocks: a top-level key and the lines under it
  nb = 0; split("", BK); split("", BN); split("", BL)
  for (i = 2; i < end; i++) {
    if (L[i] ~ /^[A-Za-z_][A-Za-z0-9_.-]*[ \t]*:/ || nb == 0) {
      nb++; k = L[i]; if (k ~ /^[A-Za-z_]/) { sub(/[ \t]*:.*$/, "", k) } else k = ""
      BK[nb] = k; BN[nb] = 0
    }
    BL[nb, ++BN[nb]] = L[i]
  }
  CH = 0; FB = 0; RF = 0; what = ""; out = ""
  for (b = 1; b <= nb; b++) {
    k = BK[b]; nk = (k != "" && ((cls SUBSEP k) in REN)) ? REN[cls, k] : ""
    if (k == "refs") refs(b)
    if (nk == "-") { CH = 1; what = what " -" k; continue }
    if (nk == "created_at" || nk == "closed_at") {
      w = when(b, nk, p, nk == "closed_at")
      if (w != "") { BL[b, 1] = w; BN[b] = 1 }
      else sub(/^[^:]*:/, nk ":", BL[b, 1])
      CH = 1; what = what " " nk
    } else if (nk == "name") {
      m = vals(b); w = ""
      for (j = 1; j <= m; j++) if (V[j] ~ /^[a-z]+$/) { w = V[j]; break }
      CH = 1
      if (w == "") { what = what " -alias"; continue }
      BL[b, 1] = "name: " w; BN[b] = 1; what = what " name"
    } else if (nk == "repo_names") {
      m = vals(b); lst = ""; split("", seen)
      for (j = 1; j <= m; j++) { w = (V[j] in LAB) ? LAB[V[j]] : V[j]; if (!(w in seen)) { seen[w] = 1; lst = lst (lst == "" ? "" : ", ") w } }
      if (m > 0) { BL[b, 1] = "repo_names: [" lst "]"; BN[b] = 1 } else sub(/^[^:]*:/, "repo_names:", BL[b, 1])
      CH = 1; what = what " repo_names"
    } else if (nk != "") {
      sub(/^[^:]*:/, nk ":", BL[b, 1]); CH = 1; what = what " " nk
    }
    for (j = 1; j <= BN[b]; j++) out = out BL[b, j] "\n"
  }
  if (RF) what = what " refs"
  if (!CH) return
  NOUT++
  printf "%s\n%s%s\n", L[1], out, L[end] > (OUT "/" NOUT ".fm")
  close(OUT "/" NOUT ".fm")
  printf "%d\t%s\t%d\t%d\t%s\n", NOUT, p, bytes, FB, substr(what, 2)
}
FILENAME == MAP { if ($0 ~ /^#/ || NF < 4 || (NF > 4 && $5 != "3")) next; if ($1 == "key") REN[$2, $3] = $4; else if ($1 == "label") LAB[$3] = $4; next }
FILENAME == TIMES { if ($1 == "R") TM[$3] = TM[$2] " " $4; else TM[$2] = TM[$2] " " $3; next }
FILENAME == CLOSES { CL[$1] = CL[$1] " " $2; next }
FILENAME == LIST { process($1, $2) }
'

# A Q&A sidecar's JSON (items/<id>.qa.yml, notices/<id>.qa.yml) in format 3's names: item
# record_id, a round's asked_by {harness, session} asked_by and session_id, a question's type
# kind, a response's space space_id
# shellcheck disable=SC2016
_MG3_JQ_QA='
def ren($m): with_entries(.key |= ($m[.] // .));
(to_entries | map(if .key == "item" then .key = "record_id" else . end) | from_entries)
| if (.rounds | type) == "array" then .rounds |= map(
    (to_entries | map(if .key == "asked_by" and (.value | type) == "object" then
        {key: "asked_by", value: .value.harness}, (if .value.session then {key: "session_id", value: .value.session} else empty end)
      else . end) | from_entries)
    | if (.questions | type) == "array" then .questions |= map(if type == "object" then ren({"type": "kind", "space": "space_id"}) else . end) else . end)
  else . end'

# A notice's JSON (notices/<id>.yml) in format 3's names (names3.tsv's notice rows)
# shellcheck disable=SC2016
_MG3_JQ_NOTICE='
to_entries | map(
  if .key == "poster" then .key = "poster_id"
  elif .key == "comment_by" then .key = "comments_due_on"
  elif .key == "supersedes" then .key = "superseded_id"
  elif .key == "expires" then .key = "expires_on"
  elif .key == "raci" and (.value | type) == "object" then
    .value as $r | ("responsible", "accountable", "consulted", "informed") as $k
    | select($r[$k] != null) | {key: ($k + "_ids"), value: $r[$k]}
  elif .key == "withdrawn" and (.value | type) == "object" then
    .value as $w | (["at", "withdrawn_at"], ["by", "withdrawn_by"], ["space", "withdrawn_space_id"], ["reason", "withdrawn_reason"]) as $p
    | select($w[$p[0]] != null) | {key: $p[1], value: $w[$p[0]]}
  elif .key == "document" and (.value | type) == "object" then
    .value |= (to_entries | map(.key |= ({"store": "store_id", "id": "record_id"}[.] // .)) | from_entries)
  else . end) | from_entries'

# <file> (a YAML file dsm wrote: a sidecar, a notice) rewritten by jq program <prog>, its leading
# comment kept; 0 changed (written unless -n), 1 the same
_mg3_yaml() {
  local file="$1" prog="$2" json new head yaml
  json=$(yq -o=json -I=0 '.' "$file" 2>/dev/null) || { anfs_warn "$(anfs_display "$file"): not YAML: left as it is"; return 1; }
  [[ "$json" == "{"* ]] || return 1
  new=$(jq -c "$prog" <<< "$json") || { anfs_warn "$(anfs_display "$file"): could not be read: left as it is"; return 1; }
  [[ "$new" != "$json" ]] || return 1
  $MG_DRY && return 0
  head=$(awk '/^#/ { print; next } { exit }' "$file")
  yaml=$(jq 'walk(if type == "object" then with_entries(select(.value != null)) else . end)' <<< "$new" |
    yq -p json -o yaml -P '.') || anfs_fail 1 "cannot write $(anfs_display "$file"): the YAML did not form"
  anfs_write_atomic "$file" "${head:+$head$'\n'}$yaml"$'\n' || anfs_fail 1 "cannot write $(anfs_display "$file")"
}

# dsm migrate --to 3 [dir] [-n] [--commit] [--item id]: every item's, unit's and document's front
# matter, every Q&A sidecar and notice, in format 3's names (names3.tsv), a root index.md when
# there is none, format: "3"; one commit with --commit. Bodies are never changed; a key the map
# does not name is left as it is. Again on a store at format 3: nothing to do
_mg3_cmd() {
  local p n=0 fb=0 days=0 rel t0 tmp k line bytes fbn what
  MG_DRY=${CLI_OPT[dry-run]:-false}
  local commit=${CLI_OPT[commit]:-false}
  local -a changed=()
  _fmt_source "${1:-}"
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC"): not a git repository"
  _DSM_MIGRATING=1
  _fmt_require_v2
  _doc_declared
  if [[ -z "$FMT_DECLARED" || "$FMT_DECLARED" =~ ^([3-9]|[1-9][0-9]) ]]; then
    anfs_info "$(anfs_display "$FMT_SRC"): format ${FMT_DECLARED:-3} already: nothing to do"
    return 0
  fi
  if $commit && ! $MG_DRY; then
    [[ -z "$(git -C "$FMT_SRC" status --porcelain 2>/dev/null)" ]] ||
      anfs_fail 1 "the source has changes not committed: commit or put them aside first (--commit commits only what it changes)"
  fi
  t0=$EPOCHREALTIME
  _fmt_load
  _doc_ready
  _dsm_tmpdir dsm-mg3; tmp="$REPLY"
  mkdir -p "$tmp/out"
  # what each file is: an item's, a unit's, a document's (an attachment's too)
  {
    for k in "${ITEMS[@]}"; do printf 'item\t%s\n' "${I_FILE[$k]}"; done
    for k in "${UNITS[@]}"; do printf 'unit\t%s\n' "${U_FILE[$k]}"; done
    for p in "${DOCS[@]}"; do printf 'doc\t%s\n' "$p"; done
  } | awk -F'\t' '!seen[$2]++' > "$tmp/list"
  # the times git has: every commit that touched each file, oldest first, in its own offset, a
  # moved file's from before its move too; the commits that set a file's state done or dropped
  git -C "$FMT_SRC" log --reverse -M --format=$'\x01%aI' --name-status 2>/dev/null |
    awk -F'\t' '/^\001/ { t = substr($0, 2); next } NF < 2 { next }
      $1 ~ /^R/ { print "R\t" $2 "\t" $3 "\t" t; next } $1 ~ /^C/ { print "T\t" $3 "\t" t; next } { print "T\t" $2 "\t" t }' > "$tmp/times"
  # (the closed states: their category done or dropped, _fmt_meaning; none when the store has no
  # meaning here)
  _fmt_closed_states
  local closed="${REPLY// /|}"
  : > "$tmp/closes"
  [[ -z "$closed" || -z "$REC_IDIR" ]] ||
  git -C "$FMT_SRC" log --reverse --no-renames -p --unified=0 --format=$'\x01%aI' -G"^state:[[:space:]]*($closed)" -- "$REC_IDIR" 2>/dev/null |
    awk -v C="^[+]state:[ \t]*[\"']?($closed)" '/^\001/ { t = substr($0, 2); next } /^\+\+\+ b\// { f = substr($0, 7); next }
         $0 ~ C { if (f != "") print f "\t" t }' > "$tmp/closes"
  LC_ALL=C awk -F'\t' -v SRC="$FMT_SRC" -v OUT="$tmp/out" -v MAP="$ANFS_DSM_LIB_HOME/format/names3.tsv" \
    -v TIMES="$tmp/times" -v CLOSES="$tmp/closes" -v LIST="$tmp/list" "$_MG3_AWK" \
    "$ANFS_DSM_LIB_HOME/format/names3.tsv" "$tmp/times" "$tmp/closes" "$tmp/list" > "$tmp/plan" ||
    { rm -rf -- "$tmp"; anfs_fail 1 "the front matter of $(anfs_display "$FMT_SRC") could not be read"; }
  # the days git has no time for: 14:00 local each, once
  local -A at14=()
  while IFS= read -r line; do
    [[ -n "$line" && -z "${at14[$line]+x}" ]] || continue
    _mg3_local14 "$line"; at14[$line]="$REPLY"; days=$(( days + 1 ))
  done < <(cat "$tmp"/out/*.fm 2>/dev/null | grep -o '@@FB:[0-9-]*@@' | sed 's/^@@FB:\(.*\)@@$/\1/' | sort -u)
  local fm d
  while IFS=$'\t' read -r k rel bytes fbn what; do
    [[ -n "$k" ]] || continue
    n=$(( n + 1 )) fb=$(( fb + fbn ))
    changed+=("$rel")
    if $MG_DRY; then anfs_item "$rel" "would write" "$what"; continue; fi
    fm=$(< "$tmp/out/$k.fm")
    if [[ "$fm" == *@@FB:* ]]; then
      for d in "${!at14[@]}"; do fm="${fm//@@FB:$d@@/${at14[$d]}}"; done
    fi
    { printf '%s\n' "$fm"; tail -c +"$(( bytes + 1 ))" -- "$FMT_SRC/$rel"; } > "$FMT_SRC/$rel.dsm-mg3" &&
      mv -f -- "$FMT_SRC/$rel.dsm-mg3" "$FMT_SRC/$rel" || { rm -rf -- "$tmp"; anfs_fail 1 "cannot write $(anfs_display "$FMT_SRC/$rel")"; }
  done < "$tmp/plan"
  rm -rf -- "$tmp"
  # the Q&A sidecars and the notices: YAML dsm writes, rewritten whole
  local nq=0 nn=0 f
  shopt -s nullglob
  for f in "$FMT_SRC"/items/*.qa.yml "$FMT_SRC"/notices/*.qa.yml; do
    _mg3_yaml "$f" "$_MG3_JQ_QA" || continue
    rel="${f#"$FMT_SRC"/}"; changed+=("$rel"); nq=$(( nq + 1 ))
    if $MG_DRY; then anfs_item "$rel" "would write" "record_id kind asked_by session_id"; fi
  done
  for f in "$FMT_SRC"/notices/*.yml; do
    [[ "$f" != *.qa.yml ]] || continue
    _mg3_yaml "$f" "$_MG3_JQ_NOTICE" || continue
    rel="${f#"$FMT_SRC"/}"; changed+=("$rel"); nn=$(( nn + 1 ))
    if $MG_DRY; then anfs_item "$rel" "would write" "poster_id *_ids comments_due_on superseded_id expires_on"; fi
  done
  shopt -u nullglob
  # the bundle's root index.md (OKF's: okf_version, title, description), when there is none
  if [[ ! -e "$FMT_SRC/index.md" ]]; then
    local space="${P_SID[${FMT_PI:-x}]:-}" title desc
    space="${space%/docs}"; [[ -n "$space" ]] || space="${FMT_SRC##*/}"
    title="$space: its document store"
    desc="The records (items, units, questions, notices) and documents of $space, as dsm keeps them (FORMAT.md)."
    changed+=(index.md)
    if $MG_DRY; then anfs_item index.md "would write" "okf_version, title, description"
    else
      local qt qd
      _mg_q "$title"; qt="$REPLY"
      _mg_q "$desc"; qd="$REPLY"
      printf -- '---\nokf_version: "0.3"\ntitle: %s\ndescription: %s\n---\n\n# %s\n\n%s Its lists are dsm'"'"'s and wim'"'"'s (`dsm list`, `wim list`).\n' \
        "$qt" "$qd" "$title" "$desc" > "$FMT_SRC/index.md" || anfs_fail 1 "cannot write $(anfs_display "$FMT_SRC/index.md")"
      anfs_item index.md written "okf_version, title, description"
    fi
  fi
  if $MG_DRY; then anfs_item "$DSM_STORE_FILE" "would write" 'format: "3"'
  else _mgd_set_format 3; anfs_item "$DSM_STORE_FILE" written 'format: "3"'
  fi
  changed+=("$DSM_STORE_FILE")
  local ms
  ms=$(( (${EPOCHREALTIME/[.,]/} - ${t0/[.,]/}) / 1000 ))
  if $commit && ! $MG_DRY; then
    _mg_commit "dsm migrate --to 3: front matter in format 3's names ($n files, $fb times at 14:00 local)" "${changed[@]}"
  fi
  anfs_summary "$($MG_DRY && echo "would migrate" || echo migrated) $(anfs_display "$FMT_SRC") to format 3: $n files' front matter, $nq sidecars, $nn notices; $fb times git had none for (14:00 local, $days days); ${ms} ms"
  $MG_DRY || anfs_next "dsm index --rebuild $(anfs_display "$FMT_SRC") && dsm validate $(anfs_display "$FMT_SRC") && wim validate"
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
# rows), format: "3.1"; one commit with --commit. Nothing else changes. A store below 3: --to 3
# first; again on a store at 3.1: nothing to do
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
    anfs_fail_next 1 "dsm migrate --to 3 $(anfs_display "$FMT_SRC") --commit" \
      "$(anfs_display "$FMT_SRC") is format $FMT_DECLARED: --to 3 first, then --to 3.1"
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
