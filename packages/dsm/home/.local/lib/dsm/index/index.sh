#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153,SC2190 # the globals are format.sh's and dsm's (I_*, U_*, R_*, DOC_*, P_*)
# dsm's index of a source (anfs-adru2): one SQLite database per source, in dsm's cache
# ($XDG_CACHE_HOME/dsm/<store id>.sqlite3), never in the repo. Git stays the single truth: the
# index holds only what can be read again from git (and the event log's files), so deleting it
# loses nothing (dsm index --rebuild, or any read, builds it again). Sourced by dsm after
# format.sh, for dsm index and every reader: the index is the only one (anfs-2qwi5); dsm show
# reads only the item's own file beside it.
#
#   _idx_usable           whether the source can be indexed: IDX_DB, its database
#   _idx_ready            the index brought current, or a failure saying why
#   _idx_refresh [full]   bring the index current (only what changed), or build it from nothing
#   _idx_list             dsm list's rows (or its --json) from the index; 1 when it cannot
#   _idx_cmd              dsm index
#
# WHAT IS IN IT. Each row is stamped with what it came from: a file's row with its blob (git's
# hash of the file as read) and the last commit that changed the file (NULL when it was read from
# a working tree that differs: a file not yet committed).
#
#   items        an item's front matter as dsm list reads it (_fmt_load's I_*; the list keys
#                also as JSON arrays), what its body says (needs_line, tasks), its body (FTS5); afters
#                its after: entries, one a row (what names an item, without reading every item)
#   units        a unit's front matter and body (FTS5); features: the rows of its catalog
#                (_fmt_rows_load's) that a trailer may name (<unit>#<slug>)
#   docs         every other .md of the source: type, title, description, body (FTS5); an item's
#                attachment names its item; its front matter's unit: and items: as written
#                (fm_unit, fm_items: space-separated, quotes dropped), whose documents dsm show
#                finds from them
#   attachments  every file of items/ that is not an item's own: its item, part and type
#                (research, review, findings, log, qa, session, ...)
#   questions    the Q&A sidecars' questions (items/<id>.qa.yml, FORMAT.md 2.10), each answer
#                (options and value: JSON; FTS5 over prompt and note): dsm question's rows
#   notices      the register's notices (notices/<id>.yml, FORMAT.md 2.12): id, title, summary
#                (FTS5), poster, state as written, when, and the whole notice as read (doc: JSON);
#                notice_qa their responses (notices/<id>.qa.yml), each sidecar whole (JSON):
#                dsm notice and dsm count read the register from these (notice.sh's _nt_load)
#   repos        the project's code repos (progress counts their commits) and the source itself
#   commits      every commit of their default branches, and of their other branches (merged 0),
#                its subject in FTS5; commit_trailers every trailer of each (key, value, final:
#                in git's last paragraph; trailers.awk reads every trailer paragraph), commit_items
#                its Dsm-Item ones as progress reads them; branches and
#                branch_ids the branch names that name an item (FORMAT.md 7)
#   links        the references each file makes (refs.sh's _ref_scan, in its order); ref_bad
#                a refs: entry that is none (lint's [lint: xref], read from here)
#   events       the event log's lines of the scopes the project lives in (the spaces of its
#                source and repos; machine for a repo in none), from $ANFS_STATE_HOME/events
#
# FRESHNESS. Every read checks first that the index is current, cheaply: one git status of the
# source (its HEAD and what differs from it), one git for-each-ref per repo, one stat of the event
# log's month files; equal to what the index was built from, the rows are read as they are. Else
# only what changed is read again: the source's paths that changed between the commit indexed and
# HEAD, and those that differ from HEAD now or did then; a repo's commits since its default branch
# was indexed (all of them when it moved elsewhere: a rewrite), its other branches again when they
# changed; each month file from the offset reached. One transaction, guarded: a refresh that
# another finished first is thrown away and done again from what that one wrote. A failed refresh
# fails the read, saying so (dsm index --rebuild).

IDX_SCHEMA=15
# What a row's field may not hold: a newline, a list's separator
IDX_NLRS=$'\n'$'\x1e'
# The event log's month files (lib/anfs/events.sh): <scope>/<YYYY-MM>[.bus].jsonl
IDX_MONTH_RE='^[0-9]{4}-[0-9]{2}(\.bus)?\.jsonl$'

# --- Where, and whether -----------------------------------------------------------------------

# 0 when FMT_SRC can be indexed: the source is the top of a git work tree. IDX_DB: its database: <store id>.sqlite3 for a docs store's own clone (its
# repository's id, .anfs/id: anfs-49apq), <label>.sqlite3 for one with no id yet, else
# <directory>-<hash of its path>.sqlite3 (a worktree of it, a source no store has)
_idx_usable() {
  local name top base
  IDX_DB=""
  if [[ -n "${FMT_PI:-}" && "$FMT_SRC" == "${P_SCANON[$FMT_PI]}" ]]; then
    name="${P_STORE[$FMT_PI]:-${P_NAME[$FMT_PI]}}"
  else
    base="${FMT_SRC##*/}"
    name="$base-$(printf '%s' "$FMT_SRC" | git hash-object --stdin)"
    name="${name:0:$(( ${#base} + 9 ))}"
  fi
  IDX_DB="$DSM_CACHE_HOME/$name.sqlite3"
  # the source is a work tree's top: checked once, when its index is made (meta's top)
  [[ ! -f "$IDX_DB" ]] || return 0
  top=$(git -C "$FMT_SRC" rev-parse --show-toplevel 2>/dev/null) || return 1
  anfs_canon_reply "$top"
  [[ "$REPLY" == "$FMT_SRC" ]]
}

# The source's index, brought current: a failure saying why when it cannot be (no git work
# tree's top, a refresh that failed)
_idx_ready() {
  _idx_usable || anfs_fail 1 "$(anfs_display "$FMT_SRC") is not the top of a git work tree: it has no index"
  _idx_refresh || anfs_fail_next 1 "dsm index --rebuild $(anfs_display "$FMT_SRC")" "the index of $(anfs_display "$FMT_SRC") could not be brought current"
}

# The source's version (THE VERSION, counts.sh: dsm count's and dsm index --json's) into REPLY,
# its hash part into IDX_VHASH: src_head, then a hash of what differed from it (src_dirty) and of
# the repos' branches the items' progress is derived from. From <row> (_IDX_VERSION_SQL's keys,
# head, dirty and refs) when given, else read from the index (brought current first: _idx_ready)
_IDX_VERSION_SQL="SELECT json_object('head', (SELECT value FROM meta WHERE key = 'src_head'),
  'dirty', (SELECT value FROM meta WHERE key = 'src_dirty'),
  'refs', (SELECT coalesce(group_concat(def_sha || ' ' || refs, char(10)), '') FROM (SELECT * FROM repos ORDER BY path)));"
_idx_version() {
  local row="${1:-}" head
  [[ -n "$row" ]] || row=$(_idx_sql "$_IDX_VERSION_SQL") || return 1
  IDX_VHASH=$(jq -r '[.dirty, .refs] | map(. // "") | join("\n")' <<< "$row" | git hash-object --stdin) || return 1
  IDX_VHASH="${IDX_VHASH:0:12}"
  head=$(jq -r '.head // ""' <<< "$row")
  REPLY="$head:$IDX_VHASH"
}

# SQL of <column>'s value on one line: its backslashes doubled, its newlines \n (printf %b's)
_idx_nl() { printf '%s' "replace(replace($1, '\\', '\\\\'), char(10), '\\n')"; }

# <text> as an SQL string literal into REPLY
_idx_q() { REPLY="'${1//\'/\'\'}'"; }

# sqlite3 on the index (or <db>), the script on stdin: busy waits up to 10 s, stops at the first
# error
_idx_sql() { sqlite3 -batch -bail -cmd '.timeout 10000' "${IDX_TARGET:-$IDX_DB}" "$@"; }

# --- The schema -------------------------------------------------------------------------------

# shellcheck disable=SC2016
IDX_SCHEMA_SQL='
PRAGMA journal_mode=DELETE;
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE items(n INTEGER PRIMARY KEY, path TEXT UNIQUE, id TEXT, title TEXT, kind TEXT, state TEXT,
  unit TEXT, after TEXT, needs TEXT, alias TEXT, aliases TEXT, created TEXT, closed TEXT, priority TEXT, assignee TEXT,
  tags TEXT, repos TEXT, after_json TEXT, aliases_json TEXT, tags_json TEXT, repos_json TEXT,
  needs_line TEXT, tasks_done TEXT, tasks_total TEXT, needs_at TEXT, body TEXT, ids TEXT, blob TEXT, "commit" TEXT);
CREATE INDEX items_id ON items(id);
CREATE INDEX items_graph ON items(id, path, state, after, after_json, aliases, aliases_json, repos);
CREATE TABLE afters(path TEXT, k INTEGER, entry TEXT);
CREATE INDEX afters_entry ON afters(entry);
CREATE INDEX afters_path ON afters(path);
CREATE TABLE units(n INTEGER PRIMARY KEY, path TEXT UNIQUE, id TEXT, state TEXT, objective TEXT,
  tags TEXT, body TEXT, blob TEXT, "commit" TEXT);
CREATE TABLE features(unit TEXT, n INTEGER, uord INTEGER, ref TEXT, item TEXT, priority TEXT,
  feature TEXT, path TEXT, line INTEGER, PRIMARY KEY(unit, n));
CREATE INDEX features_ref ON features(ref);
CREATE TABLE docs(n INTEGER PRIMARY KEY, path TEXT UNIQUE, item TEXT, type TEXT, title TEXT,
  description TEXT, body TEXT, blob TEXT, "commit" TEXT, fm_unit TEXT, fm_items TEXT);
CREATE TABLE attachments(path TEXT PRIMARY KEY, item TEXT, part TEXT, type TEXT, blob TEXT, "commit" TEXT);
CREATE INDEX attachments_item ON attachments(item);
CREATE TABLE questions(n INTEGER PRIMARY KEY, path TEXT, k INTEGER, item TEXT, round INTEGER, qid TEXT,
  prompt TEXT, type TEXT, options TEXT, state TEXT, value TEXT, note TEXT, asked_by TEXT, session TEXT,
  asked_at TEXT, answered_by TEXT, answered_at TEXT, blob TEXT, "commit" TEXT, UNIQUE(path, k));
CREATE INDEX questions_item ON questions(item);
CREATE TABLE notices(n INTEGER PRIMARY KEY, path TEXT UNIQUE, id TEXT, title TEXT, summary TEXT, poster TEXT,
  state TEXT, posted_at TEXT, supersedes TEXT, expires TEXT, doc TEXT, blob TEXT, "commit" TEXT);
CREATE INDEX notices_id ON notices(id);
CREATE TABLE notice_qa(path TEXT PRIMARY KEY, id TEXT, doc TEXT, blob TEXT, "commit" TEXT);
CREATE TABLE repos(path TEXT PRIMARY KEY, ord INTEGER, label TEXT, common TEXT, counts INTEGER,
  def TEXT, def_sha TEXT, refs TEXT);
CREATE TABLE commits(n INTEGER PRIMARY KEY, repo TEXT, sha TEXT, short TEXT, merged INTEGER, pos INTEGER,
  time INTEGER, author TEXT, subject TEXT, UNIQUE(repo, sha));
CREATE TABLE commit_items(repo TEXT, sha TEXT, k INTEGER, ref TEXT, kind TEXT, PRIMARY KEY(repo, sha, k));
CREATE INDEX commit_items_ref ON commit_items(ref);
CREATE TABLE commit_trailers(repo TEXT, sha TEXT, k INTEGER, key TEXT, value TEXT, final INTEGER,
  PRIMARY KEY(repo, sha, k));
CREATE INDEX commit_trailers_key ON commit_trailers(key COLLATE NOCASE, value);
CREATE TABLE branches(repo TEXT, ord INTEGER, name TEXT, sha TEXT, PRIMARY KEY(repo, name));
CREATE TABLE branch_ids(repo TEXT, name TEXT, k INTEGER, id TEXT, PRIMARY KEY(repo, name, k));
CREATE TABLE event_files(file TEXT PRIMARY KEY, scope TEXT, size INTEGER, off INTEGER);
CREATE TABLE events(file TEXT, off INTEGER, id TEXT, time TEXT, type TEXT, subject TEXT, source TEXT,
  actor TEXT, spacepath TEXT, severity TEXT, data TEXT, PRIMARY KEY(file, off));
CREATE TABLE links(path TEXT, line INTEGER, via TEXT, store TEXT, target TEXT);
CREATE TABLE ref_bad(path TEXT, line INTEGER, text TEXT);
CREATE INDEX ref_bad_path ON ref_bad(path);
CREATE INDEX links_target ON links(target);
CREATE INDEX links_path ON links(path);
CREATE INDEX events_id ON events(id);
CREATE INDEX events_time ON events(time);
CREATE VIRTUAL TABLE items_fts USING fts5(title, body, ids, content=items, content_rowid=n);
CREATE VIRTUAL TABLE units_fts USING fts5(objective, body, content=units, content_rowid=n);
CREATE VIRTUAL TABLE docs_fts USING fts5(title, body, content=docs, content_rowid=n);
CREATE VIRTUAL TABLE questions_fts USING fts5(prompt, note, content=questions, content_rowid=n);
CREATE VIRTUAL TABLE notices_fts USING fts5(title, summary, content=notices, content_rowid=n);
CREATE VIRTUAL TABLE commits_fts USING fts5(subject, content=commits, content_rowid=n);
CREATE TABLE records(n INTEGER PRIMARY KEY, path TEXT UNIQUE, type TEXT, id TEXT, title TEXT, word TEXT,
  aliases TEXT, aliases_json TEXT, fields TEXT, markers TEXT, tasks_done INTEGER, tasks_total INTEGER,
  body TEXT, ids TEXT, blob TEXT, "commit" TEXT);
CREATE INDEX records_id ON records(id, path);
CREATE INDEX records_type ON records(type, id);
CREATE TABLE record_links(path TEXT, field TEXT, k INTEGER, target TEXT);
CREATE INDEX record_links_path ON record_links(path);
CREATE INDEX record_links_target ON record_links(target);
CREATE VIRTUAL TABLE records_fts USING fts5(title, body, ids, content=records, content_rowid=n);
'
# The FTS5 tables follow their tables (rows are deleted and inserted, never updated)
_idx_fts_triggers() {
  local t cols c new old
  for t in "records:title body ids" "items:title body ids" "units:objective body" "docs:title body" "questions:prompt note" "notices:title summary" "commits:subject"; do
    cols="${t#*:}" t="${t%%:*}" new="" old=""
    for c in $cols; do new+=", new.$c"; old+=", old.$c"; done
    printf 'CREATE TRIGGER %s_ai AFTER INSERT ON %s BEGIN INSERT INTO %s_fts(rowid, %s) VALUES (new.n%s); END;\n' \
      "$t" "$t" "$t" "${cols// /, }" "$new"
    printf "CREATE TRIGGER %s_ad AFTER DELETE ON %s BEGIN INSERT INTO %s_fts(%s_fts, rowid, %s) VALUES ('delete', old.n%s); END;\n" \
      "$t" "$t" "$t" "$t" "${cols// /, }" "$old"
  done
}

# --- What the index was built from, and what is there now --------------------------------------

# The index's state into IDX_M[key] (meta) and, per repo path, IDX_RSHA (its default branch's
# commit indexed) and IDX_ROREFS (its for-each-ref then); IDX_OK false when there is no index of
# this schema
_idx_state() {
  local k v p d r
  declare -gA IDX_M=() IDX_RSHA=() IDX_ROREFS=()
  IDX_OK=false
  [[ -f "$IDX_DB" ]] || return 0
  # a value's newlines come through as \n (its backslashes doubled): sqlite3 shows a control
  # character in a value as ^X
  while IFS="$US" read -r k v; do printf -v "IDX_M[$k]" '%b' "$v"; done < <(
    _idx_sql -separator "$US" "SELECT key, $(_idx_nl value) FROM meta;" 2>/dev/null)
  [[ "${IDX_M[schema]:-}" == "$IDX_SCHEMA" ]] || return 0
  # the links (a bare id is one when its prefix is a store's here): read again when the stores'
  # prefixes changed
  _ref_prefixes
  [[ "${IDX_M[prefixes]:-}" == "$REPLY" ]] || { anfs_debug "index: the stores' prefixes changed"; return 0; }
  # the commits' items: read again when the map of those from before dsm changed
  _idx_map_key
  [[ "${IDX_M[map]:-}" == "$REPLY" ]] || { anfs_debug "index: the commits' map changed"; return 0; }
  while IFS="$US" read -r p d r; do
    IDX_RSHA[$p]="$d"
    printf -v "IDX_ROREFS[$p]" '%b' "$r"
  done < <(_idx_sql -separator "$US" "SELECT path, def_sha, $(_idx_nl refs) FROM repos;" 2>/dev/null)
  IDX_OK=true
}

# The store's map of commits (DSM_MAP_FILE) as the index keeps it, into REPLY: its blob, "" none
_idx_map_key() {
  REPLY=""
  [[ -f "$FMT_SRC/$DSM_MAP_FILE" ]] || return 0
  REPLY=$(git -C "$FMT_SRC" hash-object -- "$DSM_MAP_FILE" 2>/dev/null) || REPLY=""
}

# What the index is built from now, into IDX_NOW_*:
#   SRC_HEAD (the source's HEAD, "" before its first commit) and SRC_DIRTY (its paths that differ
#   from HEAD, each "<blob> <path>" (a deleted one's blob "-"), sorted; one git status)
#   the repos: IDX_R (paths, in order), IDX_RLABEL IDX_RCOMMON IDX_RCOUNTS IDX_RDEF (the branch
#   their merged commits are on, or HEAD) IDX_RDEFSHA IDX_RREFS (for-each-ref's lines); the
#   source is the last, counts 0
#   IDX_SCOPES (the event log's scopes) and IDX_EV[file]=size (their month files)
_idx_now() {
  local rec path line i ok=false
  local -a dirty=() hash=()
  IDX_NOW_HEAD="" IDX_NOW_DIRTY=""
  # status always says branch.oid: none, and it failed (not a work tree)
  while IFS= read -r -d '' rec; do
    case "$rec" in
      "# branch.oid "*) ok=true line="${rec#\# branch.oid }"; [[ "$line" == "(initial)" ]] || IDX_NOW_HEAD="$line" ;;
      "#"*) ;;
      "1 "*) path="${rec#* * * * * * * * }"; dirty+=("$path") ;;
      "u "*) path="${rec#* * * * * * * * * * }"; dirty+=("$path") ;;
      "? "*) dirty+=("${rec#? }") ;;
    esac
  done < <(git -C "$FMT_SRC" -c core.quotepath=off status --porcelain=v2 --branch -z --untracked-files=all --no-renames 2>/dev/null)
  $ok || return 1
  if [[ ${#dirty[@]} -gt 0 ]]; then
    # each one's blob as it is now (a deleted file: -), so an edit of a file already dirty is seen
    local -a present=()
    for path in "${dirty[@]}"; do [[ ! -f "$FMT_SRC/$path" ]] || present+=("$path"); done
    if [[ ${#present[@]} -gt 0 ]]; then
      mapfile -t hash < <(printf '%s\n' "${present[@]}" | git -C "$FMT_SRC" hash-object --stdin-paths 2>/dev/null)
    fi
    local -A blob=()
    for i in "${!present[@]}"; do blob[${present[$i]}]="${hash[$i]:--}"; done
    IDX_NOW_DIRTY=$(for path in "${dirty[@]}"; do printf '%s %s\n' "${blob[$path]:--}" "$path"; done | LC_ALL=C sort -u -k2)
  fi
  _idx_now_repos
  _idx_now_events
}

# The project's repos (FORMAT.md 7, _fmt_progress's): its repos, but the source and any worktree
# of it, each clone once; label its directory's name. Then the source itself (its commits are
# indexed, never counted). What _locate finds of each is kept in the index while the project's
# repos are those (meta's repos), so a read runs one git per repo: for-each-ref
_idx_now_repos() {
  local r i label def sha refs line key="" common
  local -a repos=() stored=()
  IDX_R=()
  declare -gA IDX_RLABEL=() IDX_RCOMMON=() IDX_RCOUNTS=() IDX_RDEF=() IDX_RDEFSHA=() IDX_RREFS=()
  if [[ -n "${FMT_PI:-}" ]]; then
    # the project's repos, and which of them are here (a clone made later is found)
    key="${P_RCANON[$FMT_PI]}$GS${P_SCOMMON[$FMT_PI]}$GS"
    IFS="$RS" read -ra repos <<< "${P_RCANON[$FMT_PI]}"
    for r in "${repos[@]}"; do if [[ -d "$r" ]]; then key+="1"; else key+="0"; fi; done
  fi
  key="${key//[$'\x1d\x1e']/|}"
  IDX_NOW_REPOS_KEY="$key"
  if $IDX_OK && [[ "${IDX_M[repos_key]:-}" == "$key" && -n "${IDX_M[repo_list]:-}" ]]; then
    mapfile -t stored <<< "${IDX_M[repo_list]}"
    for line in "${stored[@]}"; do
      IFS=$'\t' read -r r label common <<< "$line"
      IDX_R+=("$r") IDX_RLABEL[$r]="$label" IDX_RCOMMON[$r]="$common" IDX_RCOUNTS[$r]=1
    done
  elif [[ -n "${FMT_PI:-}" ]]; then
    IFS="$RS" read -ra repos <<< "${P_RCANON[$FMT_PI]}"
    local seen=" ${P_SCOMMON[$FMT_PI]} "
    for r in "${repos[@]}"; do
      [[ -n "$r" && -d "$r" ]] || continue
      _locate "$r" || continue
      [[ "$seen" != *" $L_COMMON "* ]] || continue
      seen+="$L_COMMON "
      IDX_R+=("$r") IDX_RLABEL[$r]="${r##*/}" IDX_RCOMMON[$r]="$L_COMMON" IDX_RCOUNTS[$r]=1
    done
  fi
  for r in "${IDX_R[@]}"; do
    [[ -d "$r" ]] || continue
    refs=$(git -C "$r" for-each-ref refs/heads --format='%(objectname) %(refname:short)' 2>/dev/null) || refs=""
    # the default branch, as _locate finds it (files read, no git but in a reftable repo)
    L_COMMON="${IDX_RCOMMON[$r]}" L_DIR="$r"
    _default_branch
    def="$L_DEFAULT" sha=""
    local oid name
    while IFS=' ' read -r oid name; do [[ "$name" != "$def" ]] || sha="$oid"; done <<< "$refs"
    if [[ -z "$sha" ]]; then def=HEAD sha=$(git -C "$r" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null) || sha=""; fi
    IDX_RDEF[$r]="$def" IDX_RDEFSHA[$r]="$sha" IDX_RREFS[$r]="$refs"
  done
  # the source: its HEAD's commits (status said which)
  r="$FMT_SRC"
  IDX_R+=("$r") IDX_RLABEL[$r]="${r##*/}" IDX_RCOMMON[$r]="" IDX_RCOUNTS[$r]=0
  IDX_RDEF[$r]=HEAD IDX_RDEFSHA[$r]="$IDX_NOW_HEAD" IDX_RREFS[$r]=""
}

# The event log's scopes the project lives in: the space (its space.yml's id) of the source and
# of each repo, machine for one in no space; IDX_SCOPES (space-separated). Its month files' sizes
# into IDX_EV[<scope>/<file>] (one stat)
_idx_now_events() {
  local d id out size f
  local -a files=()
  local -A seen=()
  declare -gA IDX_EV=()
  IDX_EVHOME="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/events"
  if $IDX_OK && [[ "${IDX_M[repos_key]:-}" == "$IDX_NOW_REPOS_KEY" && -n "${IDX_M[scopes]+x}" ]]; then
    IDX_SCOPES="${IDX_M[scopes]}"
  else
    IDX_SCOPES=""
    # each space's directory and id: (wsm ls --json's; dsm reads no space.yml, anfs-860hm)
    local -A sid=()
    local sd
    _dsm_ls
    while IFS=$'\t' read -r sd id; do
      [[ -n "$sd" && -d "$sd" ]] || continue
      anfs_canon_reply "$sd"; sid[$REPLY]="$id"
    done < <(jq -r '.[]? | select((.dir // "") != "") | [.dir, (.id // "")] | @tsv' <<< "$REPLY" 2>/dev/null)
    for d in "$FMT_SRC" "${IDX_R[@]}"; do
      id=machine
      anfs_canon_reply "$d"; d="$REPLY"
      while [[ -n "$d" ]]; do
        if [[ -n "${sid[$d]+x}" ]]; then
          id="${sid[$d]}"
          [[ "$id" =~ ^[a-z0-9]{10}$ ]] || id=machine
          break
        fi
        d="${d%/*}"
      done
      [[ -n "${seen[$id]:-}" ]] || { seen[$id]=1; IDX_SCOPES+="${IDX_SCOPES:+ }$id"; }
    done
  fi
  for id in $IDX_SCOPES; do
    for f in "$IDX_EVHOME/$id"/*.jsonl; do
      [[ -f "$f" && "${f##*/}" =~ $IDX_MONTH_RE ]] && files+=("$f")
    done
  done
  [[ ${#files[@]} -gt 0 ]] || return 0
  if [[ -z "${_IDX_STAT:-}" ]]; then
    if stat -c %s / >/dev/null 2>&1; then _IDX_STAT=gnu; else _IDX_STAT=bsd; fi
  fi
  if [[ "$_IDX_STAT" == gnu ]]; then out=$(stat -c '%s %n' -- "${files[@]}" 2>/dev/null) || out=""
  else out=$(stat -f '%z %N' -- "${files[@]}" 2>/dev/null) || out=""
  fi
  while IFS=' ' read -r size f; do
    [[ -n "$f" ]] && IDX_EV[${f#"$IDX_EVHOME"/}]="$size"
  done <<< "$out"
}

# 0 when the index is what it would be built from now (after _idx_state and _idx_now)
_idx_current() {
  local r
  $IDX_OK || { anfs_debug "index: none of schema $IDX_SCHEMA"; return 1; }
  [[ "${IDX_M[src_head]:-}" == "$IDX_NOW_HEAD" ]] || { anfs_debug "index: the source's HEAD moved"; return 1; }
  [[ "${IDX_M[src_dirty]:-}" == "$IDX_NOW_DIRTY" ]] || { anfs_debug "index: the source's working tree changed"; return 1; }
  [[ "${IDX_M[repos_key]:-}" == "$IDX_NOW_REPOS_KEY" && "${IDX_M[repo_paths]:-}" == "${IDX_R[*]}" ]] ||
    { anfs_debug "index: the project's repos changed"; return 1; }
  for r in "${IDX_R[@]}"; do
    [[ -n "${IDX_RSHA[$r]+x}" && "${IDX_RSHA[$r]}" == "${IDX_RDEFSHA[$r]}" && "${IDX_ROREFS[$r]}" == "${IDX_RREFS[$r]}" ]] ||
      { anfs_debug "index: $r's branches moved"; return 1; }
  done
  [[ "${IDX_M[event_files]:-}" == "$(_idx_ev_list)" ]] || { anfs_debug "index: the event log grew"; return 1; }
}

# The month files and their sizes, one "<size> <file>" a line, sorted: what meta keeps
_idx_ev_list() {
  local f
  for f in "${!IDX_EV[@]}"; do printf '%s %s\n' "${IDX_EV[$f]}" "$f"; done | LC_ALL=C sort -k2
}

# --- Bringing it current ------------------------------------------------------------------------

# Bring the index current: nothing when it is; else what changed, in one transaction (a full
# build when there is none, its schema is another, or <full> is given: made aside, then moved in).
# IDX_DID: what was read again ("" nothing), for dsm index. 1 when it could not be (sqlite3 or
# git failed: the reason on stderr)
_idx_refresh() {
  local full="${1:-}" _try t0="$EPOCHREALTIME" kind ms
  IDX_DID=""
  mkdir -p "$DSM_CACHE_HOME" || return 1
  for _try in 1 2; do
    _idx_state
    [[ -z "$full" ]] || IDX_OK=false
    _idx_now || return 1
    ! _idx_current || return 0
    kind=update
    $IDX_OK || kind=full
    if _idx_apply; then
      # how long it took (dsm index show): kept beside what it was built from, which this does
      # not change
      ms=$(( (${EPOCHREALTIME/./} - ${t0/./}) / 1000 ))
      _idx_sql "INSERT OR REPLACE INTO meta VALUES ('build_ms', '$ms'), ('build_kind', '$kind'), ('build_at', '$EPOCHSECONDS');" 2>/dev/null || true
      return 0
    fi
    # another refresh finished first (the guard): again, from what it wrote
    [[ "${IDX_RACED:-}" == 1 ]] || return 1
  done
  return 1
}

# Write the script of what changed and run it; IDX_RACED=1 when the guard stopped it
_idx_apply() {
  local tmp script gen rc=0
  IDX_RACED=""
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/dsm-index.XXXXXX") || return 1
  IDX_TMP="$tmp" script="$tmp/script.sql"
  gen="$EPOCHREALTIME.$$.$SRANDOM"
  IDX_TARGET=""
  {
    printf '.bail on\n.timeout 10000\n'
    if ! $IDX_OK; then
      IDX_TARGET="$tmp/new.sqlite3"
      printf '%s\n' "$IDX_SCHEMA_SQL"
      _idx_fts_triggers
      _idx_q "$IDX_SCHEMA"; printf "INSERT INTO meta VALUES ('schema', %s);\n" "$REPLY"
      _idx_q "$FMT_SRC"; printf "INSERT INTO meta VALUES ('top', %s);\n" "$REPLY"
      printf 'BEGIN IMMEDIATE;\n'
    else
      printf 'BEGIN IMMEDIATE;\n'
      # the guard: what this was worked out from is still what is there
      _idx_q "${IDX_M[gen]:-}"
      printf "CREATE TEMP TABLE guard(x CHECK (x = 0));\nINSERT INTO guard SELECT 1 WHERE (SELECT value FROM meta WHERE key = 'gen') IS NOT %s;\n" "$REPLY"
    fi
    _idx_src_script
    _idx_repos_script
    _idx_events_script
    local k v
    for k in src_head src_dirty repos_key repo_paths repo_list scopes event_files prefixes map built indexed_at gen; do
      case "$k" in
        prefixes) _ref_prefixes; v="$REPLY" ;;
        map) _idx_map_key; v="$REPLY" ;;
        src_head) v="$IDX_NOW_HEAD" ;;
        src_dirty) v="$IDX_NOW_DIRTY" ;;
        repos_key) v="$IDX_NOW_REPOS_KEY" ;;
        repo_paths) v="${IDX_R[*]}" ;;
        repo_list) v=$(for r in "${IDX_R[@]}"; do [[ "${IDX_RCOUNTS[$r]}" != 1 ]] || printf '%s\t%s\t%s\n' "$r" "${IDX_RLABEL[$r]}" "${IDX_RCOMMON[$r]}"; done) ;;
        scopes) v="$IDX_SCOPES" ;;
        event_files) v=$(_idx_ev_list) ;;
        # indexed_at: when the index was brought current (every change of it), what a read's version says
        built|indexed_at) _iso "${EPOCHSECONDS}"; v="$REPLY" ;;
        gen) v="$gen" ;;
      esac
      _idx_q "$v"; printf "INSERT OR REPLACE INTO meta VALUES ('%s', %s);\n" "$k" "$REPLY"
    done
    printf 'COMMIT;\n'
  } > "$script" || rc=1
  if (( rc == 0 )); then
    if ! (cd "$tmp" && _idx_sql < "$script") >"$tmp/out" 2>&1; then
      if grep -q 'CHECK constraint failed' "$tmp/out"; then IDX_RACED=1
      else anfs_warn "dsm index: $(head -3 "$tmp/out")"
      fi
      rc=1
    elif [[ -n "$IDX_TARGET" ]]; then
      mv -f "$IDX_TARGET" "$IDX_DB" || rc=1
      rm -f "$IDX_DB-journal"
    fi
  fi
  IDX_TARGET=""
  rm -rf -- "$tmp"
  return "$rc"
}

# What a path of the source is to the index: item (an item's own file), unit (a unit's), qa (a
# Q&A sidecar), attachment (any other file of items/), notice (notices/<id>.yml), notice_qa (its
# responses, notices/<id>.qa.yml), doc (any other .md), into REPLY ("" none)
_idx_kind() {
  local p="$1" base="${1##*/}" t
  REPLY=""
  # a record's questions (any type dsm keeps): <its directory>/<id>.qa.yml
  if [[ "$base" == *.qa.yml && "$p" == */* ]]; then
    _rec_types
    for t in ${REC_TYPES[@]+"${REC_TYPES[@]}"}; do [[ "${p%/*}" != "${REC_DIR[$t]}" ]] || { REPLY=qa; return 0; }; done
  fi
  case "$p" in
    items/*/*) REPLY=attachment ;;
    items/*.qa.yml) REPLY=qa ;;
    items/*.md) if [[ "${base%.md}" != *.* ]]; then REPLY=item; else REPLY=attachment; fi ;;
    items/*) REPLY=attachment ;;
    units/*/*) [[ "$p" != *.md ]] || REPLY=doc ;;
    units/*.md) if [[ "${base%.md}" != *.* ]]; then REPLY=unit; else REPLY=doc; fi ;;
    notices/*/*) ;;
    notices/*.qa.yml) REPLY=notice_qa ;;
    notices/*.yml) REPLY=notice ;;
    *.md) REPLY=doc ;;
  esac
}

# The source's part of the script: the paths read again (all of them in a full build), their
# rows deleted, then those that are files read into their tables; the units (and their
# catalogs) all read again when any of units/ changed
_idx_src_script() {
  local old="${IDX_M[src_head]:-}" p line full=false units=false f
  local -a paths=() reread=() items=() docs=() atts=() qas=() notices=() nqas=() recs=()
  local -A seen=()
  $IDX_OK || full=true
  if ! $full && [[ -n "$old" ]] && ! git -C "$FMT_SRC" cat-file -e "$old^{commit}" 2>/dev/null; then full=true; fi
  IDX_FULL="$full"
  if $full; then
    printf 'DELETE FROM records; DELETE FROM record_links;\n'
    printf 'DELETE FROM items; DELETE FROM afters; DELETE FROM units; DELETE FROM features; DELETE FROM docs; DELETE FROM attachments; DELETE FROM questions; DELETE FROM notices; DELETE FROM notice_qa; DELETE FROM links; DELETE FROM ref_bad;\n'
    mapfile -d '' -t paths < <(git -C "$FMT_SRC" -c core.quotepath=off ls-files -z --cached --others --exclude-standard 2>/dev/null)
  else
    if [[ -n "$IDX_NOW_HEAD" && "$old" != "$IDX_NOW_HEAD" ]]; then
      if [[ -n "$old" ]]; then
        mapfile -d '' -t paths < <(git -C "$FMT_SRC" -c core.quotepath=off diff --name-only -z --no-renames "$old" "$IDX_NOW_HEAD" 2>/dev/null)
      else
        mapfile -d '' -t paths < <(git -C "$FMT_SRC" -c core.quotepath=off ls-tree -r -z --name-only "$IDX_NOW_HEAD" 2>/dev/null)
      fi
    fi
    while IFS= read -r line; do [[ -z "$line" ]] || paths+=("${line#* }"); done <<< "${IDX_M[src_dirty]:-}"$'\n'"$IDX_NOW_DIRTY"
  fi
  for p in "${paths[@]}"; do
    [[ -n "$p" && -z "${seen[$p]:-}" ]] || continue
    seen[$p]=1
    # a record of a type the store keeps (records.sh's _rec_type_of: its declaration's files)
    local isrec=false
    if _rec_type_of "$p"; then
      isrec=true
      [[ ! -f "$FMT_SRC/$p" ]] || recs+=("$p")
    fi
    _idx_kind "$p"
    if [[ -z "$REPLY" ]]; then $isrec && reread+=("$p"); continue; fi
    [[ "$REPLY" != unit && "$p" != units/* ]] || units=true
    reread+=("$p")
    [[ -f "$FMT_SRC/$p" ]] || continue
    case "$REPLY" in
      item) items+=("$p") ;;
      qa) qas+=("$p") atts+=("$p") ;;
      attachment) atts+=("$p"); [[ "$p" != *.md ]] || docs+=("$p") ;;
      doc) docs+=("$p") ;;
      notice) notices+=("$p") ;;
      notice_qa) nqas+=("$p") ;;
    esac
  done
  [[ ${#reread[@]} -gt 0 ]] || return 0
  declare -gA IDX_BLOB=() IDX_COMMIT=() IDX_KNOWN=()
  IDX_DID+="${IDX_DID:+, }${#reread[@]} file$( (( ${#reread[@]} == 1 )) || echo s)"
  # the paths read again: their old rows go
  printf '%s\n' "${reread[@]}" > "$IDX_TMP/paths"
  printf "CREATE TEMP TABLE chg(path TEXT PRIMARY KEY);\n.import --ascii '%s' chg\n" "$IDX_TMP/paths" | _idx_ascii_rs $'\n'
  printf 'DELETE FROM records WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM record_links WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM items WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM afters WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM docs WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM attachments WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM questions WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM notices WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM notice_qa WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM links WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM ref_bad WHERE path IN (SELECT path FROM chg);\n'
  _idx_stamps "$full" "${recs[@]}" "${items[@]}" "${docs[@]}" "${atts[@]}" "${notices[@]}" "${nqas[@]}"
  local -a ufiles=()
  if $units; then
    printf 'DELETE FROM links WHERE path IN (SELECT path FROM units); DELETE FROM ref_bad WHERE path IN (SELECT path FROM units); DELETE FROM units; DELETE FROM features;\n'
    _idx_units_script
    shopt -s nullglob
    for f in "$FMT_SRC"/units/*.md; do
      p="${f##*/}"
      [[ "${p%.md}" != *.* ]] || continue
      ufiles+=("$f")
    done
    shopt -u nullglob
  fi
  [[ ${#recs[@]} -eq 0 ]] || _idx_records_script "${recs[@]}"
  [[ ${#items[@]} -eq 0 ]] || _idx_items_script "${items[@]}"
  [[ ${#docs[@]} -eq 0 ]] || _idx_docs_script "${docs[@]}"
  [[ ${#atts[@]} -eq 0 ]] || _idx_atts_script "${atts[@]}"
  [[ ${#qas[@]} -eq 0 ]] || _idx_qa_script "${qas[@]}"
  [[ ${#notices[@]} -eq 0 ]] || _idx_notices_script "${notices[@]}"
  [[ ${#nqas[@]} -eq 0 ]] || _idx_notice_qa_script "${nqas[@]}"
  _idx_links_script ${ufiles[@]+"${ufiles[@]}"} -- ${items[@]+"${items[@]}"} ${docs[@]+"${docs[@]}"}
}

# The references the files make (refs.sh's _ref_scan: front matter refs:, ids in prose, links to
# items' files), into links: <unit file>... (absolute) -- <path>... (relative to the source). A
# unit's file not deleted with chg (all of units/ read again) is deleted with its unit's rows
_idx_links_script() {
  local p rec file ln via q t
  local -a abs=()
  while [[ $# -gt 0 && "$1" != -- ]]; do abs+=("$1"); shift; done
  [[ "${1:-}" != -- ]] || shift
  for p in "$@"; do [[ "$p" != *.md ]] || abs+=("$FMT_SRC/$p"); done
  [[ ${#abs[@]} -gt 0 ]] || return 0
  # a refs: entry that is no reference (store "!"): ref_bad's, for lint. Every reference, whatever
  # a caller asked of _ref_scan (lint's REF_SCAN_PFX, REF_SCAN_NOLINKS). A scan that fails stops
  # the build (its script exits) rather than lose the links
  if ! { unset REF_SCAN_PFX REF_SCAN_NOLINKS; _ref_scan "${FMT_PI:-}" "$FMT_SRC" "${abs[@]}"; } | while IFS="$US" read -r file ln via q t; do
    rec="${file#"$FMT_SRC"/}$US$ln$US$via$US$q$US$t"
    printf '%s\n' "${rec//[$IDX_NLRS]/ }"
  done > "$IDX_TMP/links"; then
    anfs_warn "dsm index: the references could not be read"
    printf '.exit 1\n'
  fi
  printf "CREATE TEMP TABLE ln_in(path, line, via, store, target);\n.import --ascii '%s' ln_in\n" "$IDX_TMP/links" | _idx_ascii_rs $'\n'
  printf "INSERT INTO links(path, line, via, store, target) SELECT path, CAST(line AS INTEGER), via, store, target FROM ln_in WHERE store IS NOT '!' ORDER BY rowid;\n"
  printf "INSERT INTO ref_bad(path, line, text) SELECT path, CAST(line AS INTEGER), target FROM ln_in WHERE store = '!' ORDER BY rowid;\nDROP TABLE ln_in;\n"
}

# The .import lines of a script, made to split records on <rs> (the next .import's)
_idx_ascii_rs() {
  local rs="$1" line
  while IFS= read -r line; do
    if [[ "$line" == ".import --ascii "* ]]; then
      if [[ "$rs" == $'\n' ]]; then printf '.mode ascii\n.separator "\\037" "\\n"\n'
      else printf '.mode ascii\n.separator "\\037" "\\036"\n'
      fi
      printf '%s\n' ".import ${line#.import --ascii }"
      printf '.mode list\n'
    else
      printf '%s\n' "$line"
    fi
  done
}

# Each file's stamp, added to IDX_BLOB[path] (git's hash of it as it is) and IDX_COMMIT[path]
# (the last commit that changed it; "" when it differs from HEAD): one hash-object; a stamp the
# index has for the same blob (IDX_KNOWN[path]="<blob> <commit>") is kept; else one log (the whole
# history in a full build, else since the commit indexed), and a log of its own for a file that
# changed back
_idx_stamps() {
  local full="$1" p line c="" old="${IDX_M[src_head]:-}"
  shift
  local -a files=("$@") hash=()
  [[ ${#files[@]} -gt 0 ]] || return 0
  mapfile -t hash < <(printf '%s\n' "${files[@]}" | git -C "$FMT_SRC" hash-object --stdin-paths 2>/dev/null)
  for p in "${!files[@]}"; do IDX_BLOB[${files[$p]}]="${hash[$p]:-}"; done
  [[ -n "$IDX_NOW_HEAD" ]] || return 0
  local -A dirty=() want=()
  while IFS= read -r line; do [[ -z "$line" ]] || dirty[${line#* }]=1; done <<< "$IDX_NOW_DIRTY"
  for p in "${files[@]}"; do
    [[ -z "${dirty[$p]:-}" && -z "${IDX_COMMIT[$p]+x}" ]] || continue
    line="${IDX_KNOWN[$p]:-}"
    if [[ -n "$line" && "${line%% *}" == "${IDX_BLOB[$p]}" && -n "${line#* }" ]]; then IDX_COMMIT[$p]="${line#* }"; continue; fi
    want[$p]=1
  done
  [[ ${#want[@]} -gt 0 ]] || return 0
  local range="$IDX_NOW_HEAD"
  [[ "$full" == true || -z "$old" ]] || range="$old..$IDX_NOW_HEAD"
  if [[ "$full" == true || -z "$old" || "$old" != "$IDX_NOW_HEAD" ]]; then
    while IFS= read -r line; do
      if [[ "$line" == $'\x01'* ]]; then c="${line#$'\x01'}"; continue; fi
      [[ -n "$line" && -n "${want[$line]:-}" && -z "${IDX_COMMIT[$line]:-}" ]] || continue
      IDX_COMMIT[$line]="$c"
    done < <(git -C "$FMT_SRC" -c core.quotepath=off log --format=$'\x01%H' --name-only --no-renames "$range" 2>/dev/null)
  fi
  for p in "${!want[@]}"; do
    [[ -z "${IDX_COMMIT[$p]:-}" ]] || continue
    IDX_COMMIT[$p]=$(git -C "$FMT_SRC" log -1 --format=%H "$IDX_NOW_HEAD" -- "$p" 2>/dev/null) || IDX_COMMIT[$p]=""
  done
}

# A word list ("a b c") as a JSON array into REPLY
_idx_json_words() {
  local w out=""
  local -a ws=()
  read -ra ws <<< "$1"
  for w in "${ws[@]}"; do _anfs_jstr "$w"; out+="${out:+,}$REPLY"; done
  REPLY="[$out]"
}

# The bodies of <file>... (absolute), below their front matter, each "<file> US <first # heading>
# US <body> RS" (_fmt_body_of's: \r dropped, leading blank space trimmed)
# shellcheck disable=SC2016
_IDX_AWK_BODY='
function flush() { if (f != "") { sub(/^[ \t\n]+/, "", b); printf "%s%s%s%s%s%s", f, US, h, US, b, RSEP } }
FNR == 1 { flush(); f = FILENAME; b = ""; h = ""; fm = ($0 ~ /^---[ \t]*$/); if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
{ sub(/\r$/, ""); gsub(/[\036\037]/, " "); b = b $0 "\n"; if (h == "" && $0 ~ /^# /) { h = $0; sub(/^#[ \t]+/, "", h) } }
END { flush() }
'
_idx_bodies() {
  [[ $# -gt 0 ]] || return 0
  printf '%s\0' "$@" | xargs -0 awk -v US="$US" -v RSEP="$RS" "$_IDX_AWK_BODY"
}

# The items <path>... (relative): their front matter as _fmt_load reads it (I_*), what their
# bodies say (_fmt_bodies: needs_line, tasks), their bodies
_idx_items_script() {
  local i rel base stem id v f title kind state unit created closed prio assignee tags repos after needs aliases word
  local aj tj rj fj
  local -a abs=()
  for rel in "$@"; do abs+=("$FMT_SRC/$rel"); done
  DOC_FILES=() DOC_KEYS=() OPEN_FILES=() DOC_VAL=() DOC_KIND=()
  unset _READ_APPEND
  _read_docs "${abs[@]}"
  {
    for i in "${!DOC_FILES[@]}"; do
      rel="${DOC_FILES[$i]#"$FMT_SRC"/}" base="${rel##*/}" stem="${base%.md}"
      _val "$i" id; id="$REPLY"
      if [[ -z "$id" ]]; then [[ "$stem" =~ ^($FMT_ID_PAT)(-|$) ]] && id="${BASH_REMATCH[1]}" || id="$stem"; fi
      _val "$i" title; title="${REPLY//$'\n'/ }"
      _val "$i" kind; kind="$REPLY"
      _val "$i" state; state="$REPLY"
      _val "$i" unit; unit="$REPLY"
      _val "$i" created; created="$REPLY"
      _val "$i" closed; closed="$REPLY"
      _val "$i" priority; prio="$REPLY"
      _val "$i" assignee; assignee="${REPLY//$'\n'/ }"
      v="${DOC_VAL["$i$US"tags]:-}"; tags="${v//$RS/ }"
      v="${DOC_VAL["$i$US"repos]:-}"; repos="${v//$RS/ }"
      v="${DOC_VAL["$i$US"after]:-}"; after="${v//$RS/ }"
      v="${DOC_VAL["$i$US"needs]:-}"; needs="${v//$RS/ }"
      v="${DOC_VAL["$i$US"alias]:-}"; aliases="${v//$RS/ }"
      v="${DOC_VAL["$i$US"report]:-}"; [[ -z "$v" || " $aliases " == *" $v "* ]] || aliases+="${aliases:+ }$v"
      # shellcheck disable=SC2086 # a list of words
      _fmt_alias_word $aliases || true; word="$REPLY"
      _idx_json_words "$after"; aj="$REPLY"
      _idx_json_words "$aliases"; fj="$REPLY"
      _idx_json_words "$tags"; tj="$REPLY"
      _idx_json_words "$repos"; rj="$REPLY"
      v="$rel$US$id$US$title$US$kind$US$state$US$unit$US$after$US$needs$US$word$US$aliases$US$created$US$closed$US$prio"
      v+="$US$assignee$US$tags$US$repos$US$aj$US$fj$US$tj$US$rj$US${IDX_BLOB[$rel]:-}$US${IDX_COMMIT[$rel]:-}"
      printf '%s\n' "${v//[$IDX_NLRS]/ }"
    done
  } > "$IDX_TMP/items"
  # the paths in batches (xargs: one awk's arguments are limited, ~8k paths on macOS); a batch that
  # fails stops the build (its script exits) rather than lose the items' bodies
  if ! printf '%s\0' "${abs[@]}" | xargs -0 awk -v US="$US" "$_FMT_AWK_ITEMBODY" > "$IDX_TMP/item_bodies"; then
    anfs_warn "dsm index: the items' bodies could not be read"
    printf '.exit 1\n'
  fi
  _idx_bodies "${abs[@]}" > "$IDX_TMP/item_texts"
  {
    printf 'CREATE TEMP TABLE it_in(path, id, title, kind, state, unit, after, needs, alias, aliases, created, closed, priority, assignee, tags, repos, after_json, aliases_json, tags_json, repos_json, blob, "commit");\n'
    printf "CREATE TEMP TABLE ib_in(file, needs_line, tasks_done, tasks_total, needs_at);\nCREATE TEMP TABLE it_txt(file, heading, body);\n"
    printf ".import --ascii '%s' it_in\n" "$IDX_TMP/items"
    printf ".import --ascii '%s' ib_in\n" "$IDX_TMP/item_bodies"
  } | _idx_ascii_rs $'\n'
  printf ".import --ascii '%s' it_txt\n" "$IDX_TMP/item_texts" | _idx_ascii_rs "$RS"
  _idx_q "$FMT_SRC/"
  printf 'INSERT INTO items(path, id, title, kind, state, unit, after, needs, alias, aliases, created, closed, priority, assignee, tags, repos, after_json, aliases_json, tags_json, repos_json, needs_line, tasks_done, tasks_total, needs_at, body, ids, blob, "commit")
  SELECT i.path, i.id, i.title, i.kind, i.state, i.unit, i.after, i.needs, i.alias, i.aliases, i.created, i.closed, i.priority, i.assignee, i.tags, i.repos,
    i.after_json, i.aliases_json, i.tags_json, i.repos_json, b.needs_line, b.tasks_done, b.tasks_total, b.needs_at, t.body, trim(i.id || char(32) || COALESCE(i.aliases, %s)), i.blob, NULLIF(i."commit", %s)
  FROM it_in i LEFT JOIN ib_in b ON b.file = %s || i.path LEFT JOIN it_txt t ON t.file = %s || i.path;\n' "''" "''" "$REPLY" "$REPLY"
  printf 'INSERT INTO afters SELECT i.path, e.key, e.value FROM it_in i, json_each(i.after_json) e;\n'
  printf 'DROP TABLE it_in; DROP TABLE ib_in; DROP TABLE it_txt;\n'
}

# Every unit (units/*.md, a dot in none's name) as _fmt_load reads them (the first file of an id
# wins), and their catalogs' rows (_fmt_rows_load's: what a trailer <unit>#<slug> names)
_idx_units_script() {
  local f base stem i rel id v r
  local -a files=() abs=()
  shopt -s nullglob
  for f in "$FMT_SRC"/units/*.md; do
    base="${f##*/}" stem="${base%.md}"
    [[ "$stem" != *.* && -f "$f" ]] || continue
    files+=("units/$base") abs+=("$f")
  done
  shopt -u nullglob
  [[ ${#files[@]} -gt 0 ]] || return 0
  # a unit that did not change keeps its stamp
  local kp kb kc
  if $IDX_OK; then
    while IFS="$US" read -r kp kb kc; do [[ -z "$kp" ]] || IDX_KNOWN[$kp]="$kb $kc"; done < <(
      _idx_sql -separator "$US" 'SELECT path, blob, "commit" FROM units;' 2>/dev/null)
  fi
  _idx_stamps "$IDX_FULL" "${files[@]}"
  DOC_FILES=() DOC_KEYS=() OPEN_FILES=() DOC_VAL=() DOC_KIND=()
  unset _READ_APPEND
  _read_docs "${abs[@]}"
  UNITS=()
  declare -gA U_FILE=() U_DOC=() U_STATE=() U_OBJ=() U_TAGS=()
  {
    for i in "${!DOC_FILES[@]}"; do
      rel="${DOC_FILES[$i]#"$FMT_SRC"/}" base="${rel##*/}" stem="${base%.md}"
      _val "$i" id; id="${REPLY:-$stem}"
      [[ -z "${U_FILE[$id]:-}" ]] || continue
      UNITS+=("$id") U_FILE[$id]="$rel"
      _val "$i" state; U_STATE[$id]="$REPLY"
      _val "$i" objective; U_OBJ[$id]="${REPLY//$'\n'/ }"
      v="${DOC_VAL["$i$US"tags]:-}"; U_TAGS[$id]="${v//$RS/ }"
      v="$rel$US$id$US${U_STATE[$id]}$US${U_OBJ[$id]}$US${U_TAGS[$id]}$US${IDX_BLOB[$rel]:-}$US${IDX_COMMIT[$rel]:-}"
      printf '%s\n' "${v//[$IDX_NLRS]/ }"
    done
  } > "$IDX_TMP/units"
  unset FMT_ROWS_DONE
  _fmt_rows_load
  local -A uord=()
  for i in "${!UNITS[@]}"; do uord[${UNITS[$i]}]="$i"; done
  {
    for r in "${ROWS[@]}"; do
      v="${R_UNIT[$r]}$US${R_N[$r]}$US${uord[${R_UNIT[$r]}]:-0}$US${R_SLUG[$r]}$US${R_ITEM[$r]}$US${R_PRIO[$r]}$US${R_FEATURE[$r]}$US${R_FILE[$r]}$US${R_LINE[$r]}"
      printf '%s\n' "${v//[$IDX_NLRS]/ }"
    done
  } > "$IDX_TMP/features"
  _idx_bodies "${abs[@]}" > "$IDX_TMP/unit_texts"
  {
    printf 'CREATE TEMP TABLE un_in(path, id, state, objective, tags, blob, "commit");\nCREATE TEMP TABLE un_txt(file, heading, body);\n'
    printf ".import --ascii '%s' un_in\n.import --ascii '%s' features\n" "$IDX_TMP/units" "$IDX_TMP/features"
  } | _idx_ascii_rs $'\n'
  printf ".import --ascii '%s' un_txt\n" "$IDX_TMP/unit_texts" | _idx_ascii_rs "$RS"
  _idx_q "$FMT_SRC/"
  printf 'INSERT INTO units(path, id, state, objective, tags, body, blob, "commit") SELECT u.path, u.id, u.state, u.objective, u.tags, t.body, u.blob, NULLIF(u."commit", %s) FROM un_in u LEFT JOIN un_txt t ON t.file = %s || u.path;\n' "''" "$REPLY"
  printf "UPDATE features SET item = NULLIF(item, ''), priority = NULLIF(priority, '');\n"
  printf 'DROP TABLE un_in; DROP TABLE un_txt;\n'
}

# The documents <path>...: type (the front matter's, else the one an attachment's part name gives
# it), title (the front matter's, else the first # heading), description, body; an attachment
# names its item
_idx_docs_script() {
  local i rel base type title desc item
  local -a abs=()
  for rel in "$@"; do abs+=("$FMT_SRC/$rel"); done
  DOC_FILES=() DOC_KEYS=() OPEN_FILES=() DOC_VAL=() DOC_KIND=()
  unset _READ_APPEND
  _read_docs "${abs[@]}"
  local -A ftype=() ftitle=() fdesc=() funit=() fitems=()
  for i in "${!DOC_FILES[@]}"; do
    rel="${DOC_FILES[$i]#"$FMT_SRC"/}"
    _val "$i" type; ftype[$rel]="$REPLY"
    _val "$i" title; ftitle[$rel]="${REPLY//$'\n'/ }"
    _val "$i" description; fdesc[$rel]="${REPLY//$'\n'/ }"
    _val "$i" unit; funit[$rel]="${REPLY//$'\n'/ }"
    # as docs.sh's D_ITEMS: the quotes dropped, a word an entry
    v="${DOC_VAL["$i$US"items]:-}"; v="${v//\"/}"; fitems[$rel]="${v//$RS/ }"
  done
  {
    for rel in "$@"; do
      _idx_attachment_of "$rel"; item="${IDX_ATT_ITEM}"
      type="${ftype[$rel]:-}"
      [[ -n "$type" ]] || type="$IDX_ATT_TYPE"
      title="${ftitle[$rel]:-}" desc="${fdesc[$rel]:-}"
      v="$rel$US$item$US$type$US$title$US$desc$US${IDX_BLOB[$rel]:-}$US${IDX_COMMIT[$rel]:-}$US${funit[$rel]:-}$US${fitems[$rel]:-}"
      printf '%s\n' "${v//[$IDX_NLRS]/ }"
    done
  } > "$IDX_TMP/docs"
  _idx_bodies "${abs[@]}" > "$IDX_TMP/doc_texts"
  {
    printf 'CREATE TEMP TABLE dc_in(path, item, type, title, description, blob, "commit", fm_unit, fm_items);\nCREATE TEMP TABLE dc_txt(file, heading, body);\n'
    printf ".import --ascii '%s' dc_in\n" "$IDX_TMP/docs"
  } | _idx_ascii_rs $'\n'
  printf ".import --ascii '%s' dc_txt\n" "$IDX_TMP/doc_texts" | _idx_ascii_rs "$RS"
  _idx_q "$FMT_SRC/"
  printf "INSERT INTO docs(path, item, type, title, description, body, blob, \"commit\", fm_unit, fm_items) SELECT d.path, NULLIF(d.item, ''), NULLIF(d.type, ''), COALESCE(NULLIF(d.title, ''), NULLIF(t.heading, '')), NULLIF(d.description, ''), t.body, d.blob, NULLIF(d.\"commit\", ''), d.fm_unit, d.fm_items FROM dc_in d LEFT JOIN dc_txt t ON t.file = %s || d.path;\n" "$REPLY"
  printf 'DROP TABLE dc_in; DROP TABLE dc_txt;\n'
}

# What a file of items/ is attached to: IDX_ATT_ITEM (the id its name starts with; "" none),
# IDX_ATT_PART (what follows the item's own name: research, log, qa, transcripts, ...) and
# IDX_ATT_TYPE (research, review, findings, log: the part name's, docs.sh's; qa; session: a
# transcript; else the part)
_idx_attachment_of() {
  local rel="$1" first part
  IDX_ATT_ITEM="" IDX_ATT_PART="" IDX_ATT_TYPE=""
  [[ "$rel" == items/* ]] || return 0
  first="${rel#items/}" first="${first%%/*}"
  [[ "$first" =~ ^($FMT_ID_PAT)([-.]|$) ]] || return 0
  IDX_ATT_ITEM="${BASH_REMATCH[1]}"
  part="${first#"$IDX_ATT_ITEM"}" part="${part#[-.]}"
  case "$part" in
    *.qa.yml|qa.yml) IDX_ATT_PART=qa IDX_ATT_TYPE=qa; return 0 ;;
    *.transcripts|transcripts) IDX_ATT_PART=transcripts IDX_ATT_TYPE=session; return 0 ;;
  esac
  part="${part%.md}" part="${part##*.}"
  IDX_ATT_PART="$part"
  _doc_part_type "$part"
  IDX_ATT_TYPE="${REPLY:-$part}"
}

# The attachments <path>...
_idx_atts_script() {
  local rel v
  {
    for rel in "$@"; do
      _idx_attachment_of "$rel"
      v="$rel$US$IDX_ATT_ITEM$US$IDX_ATT_PART$US$IDX_ATT_TYPE$US${IDX_BLOB[$rel]:-}$US${IDX_COMMIT[$rel]:-}"
      printf '%s\n' "${v//[$IDX_NLRS]/ }"
    done
  } > "$IDX_TMP/atts"
  printf "CREATE TEMP TABLE at_in(path, item, part, type, blob, \"commit\");\n.import --ascii '%s' at_in\n" "$IDX_TMP/atts" | _idx_ascii_rs $'\n'
  printf "INSERT INTO attachments SELECT path, NULLIF(item, ''), NULLIF(part, ''), NULLIF(type, ''), blob, NULLIF(\"commit\", '') FROM at_in;\nDROP TABLE at_in;\n"
}

# The Q&A sidecars <path>... (FORMAT.md 2.10: rounds[], each its asker and questions[]): a row a
# question, its options and answer as JSON (the sidecar's, as written). A sidecar that is not YAML is
# left out (dsm validate names it)
_idx_qa_script() {
  local rel json id
  command -v yq >/dev/null 2>&1 || return 0
  for rel in "$@"; do
    json=$(yq -o=json -I=0 '.' "$FMT_SRC/$rel" 2>/dev/null) || continue
    [[ -n "$json" && "$json" != null ]] || continue
    id="${rel##*/}" id="${id%.qa.yml}"
    _idx_q "$rel"; local qrel="$REPLY"
    _idx_q "$id"; local qid="$REPLY"
    _idx_q "${IDX_BLOB[$rel]:-}"; local qblob="$REPLY"
    _idx_q "${IDX_COMMIT[$rel]:-}"; local qcommit="$REPLY"
    _idx_q "$json"
    printf "INSERT INTO questions(path, k, item, round, qid, prompt, type, options, state, value, note, asked_by, session, asked_at, answered_by, answered_at, blob, \"commit\")
  SELECT %s, row_number() OVER (ORDER BY r.key, q.key), %s, COALESCE(json_extract(r.value, '\$.round'), r.key + 1),
    json_extract(q.value, '\$.id'), json_extract(q.value, '\$.prompt'), json_extract(q.value, '\$.type'),
    q.value -> '\$.options', COALESCE(json_extract(q.value, '\$.state'), 'open'), q.value -> '\$.value',
    json_extract(q.value, '\$.note'),
    COALESCE(json_extract(r.value, '\$.asked_by.harness'), json_extract(r.value, '\$.asked_by')),
    json_extract(r.value, '\$.asked_by.session'), json_extract(r.value, '\$.asked_at'),
    json_extract(q.value, '\$.answered_by'), json_extract(q.value, '\$.answered_at'), %s, NULLIF(%s, '')
  FROM json_each(%s, '\$.rounds') r, json_each(r.value, '\$.questions') q
  WHERE json_type(%s, '\$.rounds') = 'array' AND json_type(r.value, '\$.questions') = 'array';\n" \
      "$qrel" "$qid" "$qblob" "$qcommit" "$REPLY" "$REPLY"
  done
}

# The register's notices <path>... (FORMAT.md 2.12): a row each, as written, the notice whole in
# doc (yq's JSON of it, as _nt_load reads it). One that is not YAML is left out (dsm validate names
# it)
_idx_notices_script() {
  local rel json
  command -v yq >/dev/null 2>&1 || return 0
  for rel in "$@"; do
    json=$(yq -o=json -I=0 '.' "$FMT_SRC/$rel" 2>/dev/null) || continue
    [[ "$json" == "{"* ]] || continue
    _idx_q "$rel"; local nrel="$REPLY"
    _idx_q "${IDX_BLOB[$rel]:-}"; local nblob="$REPLY"
    _idx_q "${IDX_COMMIT[$rel]:-}"; local ncommit="$REPLY"
    _idx_q "$json"
    printf "INSERT INTO notices(path, id, title, summary, poster, state, posted_at, supersedes, expires, doc, blob, \"commit\")
  SELECT %s, json_extract(j, '\$.id'), json_extract(j, '\$.title'), json_extract(j, '\$.summary'), json_extract(j, '\$.poster'),
    json_extract(j, '\$.state'), json_extract(j, '\$.posted_at'), json_extract(j, '\$.supersedes'), json_extract(j, '\$.expires'), j, %s, NULLIF(%s, '')
  FROM (SELECT %s AS j) WHERE json_valid(j) AND json_type(j, '\$.id') = 'text';\n" "$nrel" "$nblob" "$ncommit" "$REPLY"
  done
}

# The notices' responses <path>... (notices/<id>.qa.yml, FORMAT.md 2.12, 2.10's shape): a row a
# sidecar, whole (yq's JSON of it). One that is not a YAML mapping is left out (dsm validate names it)
_idx_notice_qa_script() {
  local rel json id
  command -v yq >/dev/null 2>&1 || return 0
  for rel in "$@"; do
    json=$(yq -o=json -I=0 '.' "$FMT_SRC/$rel" 2>/dev/null) || continue
    [[ "$json" == "{"* && "$json" != *$'\n'* ]] || continue
    id="${rel##*/}" id="${id%.qa.yml}"
    _idx_q "$rel"; local qrel="$REPLY"
    _idx_q "$id"; local qid="$REPLY"
    _idx_q "${IDX_BLOB[$rel]:-}"; local qblob="$REPLY"
    _idx_q "${IDX_COMMIT[$rel]:-}"; local qcommit="$REPLY"
    _idx_q "$json"
    printf "INSERT INTO notice_qa(path, id, doc, blob, \"commit\") SELECT %s, %s, j, %s, NULLIF(%s, '') FROM (SELECT %s AS j) WHERE json_valid(j);\n" \
      "$qrel" "$qid" "$qblob" "$qcommit" "$REPLY"
  done
}

# The repos' part of the script: each repo's commits since its default branch was indexed (all
# again when that is no descendant: a rewrite), its other branches' again when they changed;
# a repo no longer the project's, gone
_idx_repos_script() {
  local r q oldsha oldrefs range n=0 ord=0 did=0
  local -A keep=()
  for r in "${IDX_R[@]}"; do
    keep[$r]=1
    _idx_q "$r"; q="$REPLY"
    oldsha="${IDX_RSHA[$r]:-}" oldrefs="${IDX_ROREFS[$r]:-}"
    $IDX_OK && [[ -n "${IDX_RSHA[$r]+x}" ]] || { oldsha="" oldrefs=""; }
    # the row: where it sits, what counts
    local lab com def sha
    _idx_q "${IDX_RLABEL[$r]}"; lab="$REPLY"
    _idx_q "${IDX_RCOMMON[$r]}"; com="$REPLY"
    _idx_q "${IDX_RDEF[$r]}"; def="$REPLY"
    _idx_q "${IDX_RDEFSHA[$r]}"; sha="$REPLY"
    local refs_changed=false def_changed=false
    [[ "$oldsha" == "${IDX_RDEFSHA[$r]}" ]] || def_changed=true
    [[ "$oldrefs" == "${IDX_RREFS[$r]}" ]] || refs_changed=true
    $IDX_OK && [[ -n "${IDX_RSHA[$r]+x}" ]] || { def_changed=true refs_changed=true; }
    if $def_changed; then
      if [[ -n "$oldsha" && -n "${IDX_RDEFSHA[$r]}" ]] && git -C "$r" merge-base --is-ancestor "$oldsha" "${IDX_RDEFSHA[$r]}" 2>/dev/null; then
        range="$oldsha..${IDX_RDEFSHA[$r]}"
      else
        printf 'DELETE FROM commit_items WHERE repo = %s AND sha IN (SELECT sha FROM commits WHERE repo = %s AND merged = 1);\n' "$q" "$q"
        printf 'DELETE FROM commit_trailers WHERE repo = %s AND sha IN (SELECT sha FROM commits WHERE repo = %s AND merged = 1);\n' "$q" "$q"
        printf 'DELETE FROM commits WHERE repo = %s AND merged = 1;\n' "$q"
        range="${IDX_RDEFSHA[$r]}"
      fi
    fi
    if $refs_changed || $def_changed; then
      # what was on other branches: read again below (some of it may be merged now)
      printf 'DELETE FROM commit_items WHERE repo = %s AND sha IN (SELECT sha FROM commits WHERE repo = %s AND merged = 0);\n' "$q" "$q"
      printf 'DELETE FROM commit_trailers WHERE repo = %s AND sha IN (SELECT sha FROM commits WHERE repo = %s AND merged = 0);\n' "$q" "$q"
      printf 'DELETE FROM commits WHERE repo = %s AND merged = 0;\n' "$q"
      printf 'DELETE FROM branches WHERE repo = %s; DELETE FROM branch_ids WHERE repo = %s;\n' "$q" "$q"
    fi
    if $def_changed && [[ -n "${IDX_RDEFSHA[$r]}" ]]; then
      _idx_commits "$r" "$q" 1 "$range" "$n"; n=$(( n + 1 ))
      did=$(( did + IDX_NC ))
      # their order is git log's of the branch (by date, not by when they were indexed): one
      # log of the shas
      git -C "$r" log --format=%H "${IDX_RDEFSHA[$r]}" 2>/dev/null > "$IDX_TMP/p$n" || true
      printf "CREATE TEMP TABLE p%d(sha);\n.import --ascii '%s' p%d\nCREATE INDEX temp.p%d_sha ON p%d(sha);\n" "$n" "$IDX_TMP/p$n" "$n" "$n" "$n" | _idx_ascii_rs $'\n'
      printf 'UPDATE commits SET pos = (SELECT rowid FROM p%d WHERE p%d.sha = commits.sha) WHERE repo = %s AND merged = 1;\nDROP TABLE p%d;\n' "$n" "$n" "$q" "$n"
      n=$(( n + 1 ))
    fi
    if [[ "${IDX_RCOUNTS[$r]}" == 1 ]] && { $refs_changed || $def_changed; }; then
      [[ -z "${IDX_RDEFSHA[$r]}" ]] || { _idx_commits "$r" "$q" 0 "--branches --not ${IDX_RDEF[$r]}" "$n"; n=$(( n + 1 )); did=$(( did + IDX_NC )); }
      _idx_branches "$r" "$q" "$n"; n=$(( n + 1 ))
    fi
    local refs
    _idx_q "${IDX_RREFS[$r]}"; refs="$REPLY"
    printf 'INSERT OR REPLACE INTO repos VALUES (%s, %d, %s, %s, %d, %s, %s, %s);\n' \
      "$q" "$ord" "$lab" "$com" "${IDX_RCOUNTS[$r]}" "$def" "$sha" "$refs"
    ord=$(( ord + 1 ))
  done
  # repos no longer the project's
  local p
  for p in "${!IDX_RSHA[@]}"; do
    [[ -z "${keep[$p]:-}" ]] || continue
    _idx_q "$p"
    printf 'DELETE FROM repos WHERE path = %s; DELETE FROM commits WHERE repo = %s; DELETE FROM commit_items WHERE repo = %s; DELETE FROM commit_trailers WHERE repo = %s; DELETE FROM branches WHERE repo = %s; DELETE FROM branch_ids WHERE repo = %s;\n' \
      "$REPLY" "$REPLY" "$REPLY" "$REPLY" "$REPLY" "$REPLY"
  done
  (( did == 0 )) || IDX_DID+="${IDX_DID:+, }$did commit$( (( did == 1 )) || echo s)"
}

# The commits of <range> in repo <r> (<q> quoted) as <merged> (1, 0), in git log's order (a merged
# one's place is set after, from the branch's whole log), with every trailer of each (trailers.awk:
# commit_trailers), their items (DSM_TRAILER's: each value, its spaces dropped: an item's id, or a
# catalog row's <unit>#<slug>) and what the store's map (DSM_MAP_FILE) says of those from before
# dsm. IDX_NC: how many
_idx_commits() {
  local r="$1" q="$2" merged="$3" range="$4" k="$5" sha vals v i kind
  local -a rv=() vl=()
  read -ra rv <<< "$range"
  git -C "$r" log "${rv[@]}" --format="%H$US%h$US%ct$US%an$US%s" 2>/dev/null > "$IDX_TMP/c$k" || true
  IDX_NC=$(wc -l < "$IDX_TMP/c$k") IDX_NC="${IDX_NC//[[:space:]]/}"
  {
    while IFS="$US" read -r sha vals; do
      IFS="$RS" read -ra vl <<< "$vals" || true
      i=0
      for v in "${vl[@]}"; do
        v="${v//[[:space:]]/}"
        i=$(( i + 1 ))
        if [[ "$v" =~ $FMT_ID_RE ]]; then kind=id
        elif [[ "$v" == *#* ]]; then kind=row
        else continue
        fi
        printf '%s\n' "$sha$US$i$US$v$US$kind"
      done
    done < <(git -C "$r" log "${rv[@]}" --format="%x1e%H$US%B" 2>/dev/null |
      _dsm_trailers -v mode=index -v out="$IDX_TMP/tr$k")
    # the commits from before dsm, by the store's map (dsm migrate): their refs after the trailer's
    if [[ -f "$FMT_SRC/$DSM_MAP_FILE" ]]; then
      awk -v US="$US" '
        NR == FNR { if ($0 !~ /^#/ && split($0, a, "\t") >= 2 && a[2] != "") m[a[1]] = m[a[1]] (a[1] in m ? "\t" : "") a[2]; next }
        { split($0, f, US); if (f[1] in m) { n = split(m[f[1]], rs, "\t"); for (i = 1; i <= n; i++) print f[1] US (100 + i) US rs[i] US (rs[i] ~ /#/ ? "row" : "id") } }
      ' "$FMT_SRC/$DSM_MAP_FILE" "$IDX_TMP/c$k"
    fi
  } > "$IDX_TMP/t$k"
  [[ -f "$IDX_TMP/tr$k" ]] || : > "$IDX_TMP/tr$k"
  printf "CREATE TEMP TABLE c%d(sha, short, time, author, subject);\nCREATE TEMP TABLE t%d(sha, k, ref, kind);\nCREATE TEMP TABLE tr%d(sha, k, key, value, final);\n.import --ascii '%s' c%d\n.import --ascii '%s' t%d\n.import --ascii '%s' tr%d\n" \
    "$k" "$k" "$k" "$IDX_TMP/c$k" "$k" "$IDX_TMP/t$k" "$k" "$IDX_TMP/tr$k" "$k" | _idx_ascii_rs $'\n'
  printf 'INSERT OR IGNORE INTO commits(repo, sha, short, merged, pos, time, author, subject) SELECT %s, sha, short, %d, rowid, CAST(time AS INTEGER), author, subject FROM c%d;\n' \
    "$q" "$merged" "$k"
  printf 'INSERT OR IGNORE INTO commit_items SELECT %s, sha, CAST(k AS INTEGER), ref, kind FROM t%d;\n' "$q" "$k"
  printf 'INSERT OR IGNORE INTO commit_trailers SELECT %s, sha, CAST(k AS INTEGER), key, value, CAST(final AS INTEGER) FROM tr%d;\nDROP TABLE c%d; DROP TABLE t%d; DROP TABLE tr%d;\n' "$q" "$k" "$k" "$k" "$k"
}

# The branches of repo <r> but its default one, in for-each-ref's order, and the items' ids their
# names may hold: each word of the name (split on / _ -) with the next (FORMAT.md 7)
_idx_branches() {
  local r="$1" q="$2" k="$3" sha b j o=0
  local -a ws=()
  : > "$IDX_TMP/b$k" && : > "$IDX_TMP/i$k"
  while IFS=' ' read -r sha b; do
    [[ -n "$b" && "$b" != "${IDX_RDEF[$r]}" ]] || continue
    printf '%s\n' "$o$US$b$US$sha" >> "$IDX_TMP/b$k"
    IFS='/_-' read -ra ws <<< "$b"
    for (( j = 0; j + 1 < ${#ws[@]}; j++ )); do printf '%s\n' "$b$US$j$US${ws[$j]}-${ws[$((j + 1))]}" >> "$IDX_TMP/i$k"; done
    o=$(( o + 1 ))
  done <<< "${IDX_RREFS[$r]}"
  printf "CREATE TEMP TABLE b%d(ord, name, sha);\nCREATE TEMP TABLE i%d(name, k, id);\n.import --ascii '%s' b%d\n.import --ascii '%s' i%d\n" \
    "$k" "$k" "$IDX_TMP/b$k" "$k" "$IDX_TMP/i$k" "$k" | _idx_ascii_rs $'\n'
  printf 'INSERT OR IGNORE INTO branches SELECT %s, CAST(ord AS INTEGER), name, sha FROM b%d;\nINSERT OR IGNORE INTO branch_ids SELECT %s, name, CAST(k AS INTEGER), id FROM i%d;\nDROP TABLE b%d; DROP TABLE i%d;\n' \
    "$q" "$k" "$q" "$k" "$k" "$k"
}

# The event log's part: each month file of the scopes from the offset indexed (from its start
# when it is new or shorter than that: rewritten); a file gone, its events gone. A line not yet
# whole (a writer mid-line) waits for the next read
_idx_events_script() {
  local f size off k=0 n=0 q w sev="" verbs=""
  local -A old_size=() old_off=()
  # an event's severity as core's anfs_event_severity gives it: its own when it is one, else error
  # for a type ending in an error verb, else info
  if [[ -z "${ANFS_EVENT_SEVERITIES:-}" ]]; then
    # shellcheck source=/dev/null
    source "$ANFS_LIB_DIR/events.sh"
  fi
  for w in $ANFS_EVENT_SEVERITIES; do sev+="${sev:+, }'$w'"; done
  for w in $ANFS_EVENT_ERROR_VERBS; do verbs+="${verbs:+, }'$w'"; done
  if $IDX_OK; then
    while IFS="$US" read -r f size off; do
      [[ -n "$f" ]] || continue
      old_size[$f]="$size" old_off[$f]="$off"
    done < <(_idx_sql -separator "$US" "SELECT file, size, off FROM event_files;" 2>/dev/null)
  else
    printf 'DELETE FROM events; DELETE FROM event_files;\n'
  fi
  for f in "${!old_off[@]}"; do
    [[ -z "${IDX_EV[$f]+x}" ]] || continue
    _idx_q "$f"
    printf 'DELETE FROM events WHERE file = %s; DELETE FROM event_files WHERE file = %s;\n' "$REPLY" "$REPLY"
  done
  for f in "${!IDX_EV[@]}"; do
    size="${IDX_EV[$f]}" off="${old_off[$f]:-0}"
    _idx_q "$f"; q="$REPLY"
    if [[ -n "${old_off[$f]:-}" && "${old_size[$f]:-}" == "$size" ]]; then continue; fi
    if (( size < off )); then
      off=0
      printf 'DELETE FROM events WHERE file = %s;\n' "$q"
    fi
    k=$(( k + 1 ))
    # the bytes from off to size, whole lines only, each with its offset
    tail -c +"$(( off + 1 ))" -- "$IDX_EVHOME/$f" 2>/dev/null | head -c "$(( size - off ))" |
      LC_ALL=C awk -v US="$US" -v base="$off" '{ printf "%d%s%s\n", base, US, $0; base += length($0) + 1 }' > "$IDX_TMP/e$k"
    # a last line with no newline is a writer's, mid-line: left for the next read
    local end="$size"
    if (( size > off )) && [[ "$(tail -c +"$size" -- "$IDX_EVHOME/$f" 2>/dev/null | head -c 1 | od -An -c | tr -d ' ')" != '\n' ]]; then
      end=$(tail -n 1 "$IDX_TMP/e$k" | cut -d"$US" -f1)
      sed '$d' "$IDX_TMP/e$k" > "$IDX_TMP/e$k.whole" && mv -f "$IDX_TMP/e$k.whole" "$IDX_TMP/e$k"
    fi
    printf "CREATE TEMP TABLE e%d(off, line);\n.import --ascii '%s' e%d\n" "$k" "$IDX_TMP/e$k" "$k" | _idx_ascii_rs $'\n'
    printf "INSERT OR IGNORE INTO events SELECT %s, CAST(off AS INTEGER), line ->> '\$.id', line ->> '\$.time', line ->> '\$.type', line ->> '\$.subject',
  line ->> '\$.source', line ->> '\$.actor', line ->> '\$.spacepath',
  CASE WHEN line ->> '\$.severity' IN (%s) THEN line ->> '\$.severity'
       WHEN replace(line ->> '\$.type', rtrim(line ->> '\$.type', replace(line ->> '\$.type', '.', '')), '') IN (%s) THEN 'error' ELSE 'info' END,
  line -> '\$.data'
  FROM e%d WHERE json_valid(line);\nDROP TABLE e%d;\n" "$q" "$sev" "$verbs" "$k" "$k"
    _idx_q "${f%%/*}"
    printf 'INSERT OR REPLACE INTO event_files VALUES (%s, %s, %d, %d);\n' "$q" "$REPLY" "$size" "$end"
    n=$(( n + $(wc -l < "$IDX_TMP/e$k") ))
  done
  (( n == 0 )) || IDX_DID+="${IDX_DID:+, }$n event$( (( n == 1 )) || echo s)"
}

# --- A list's filters and page, as SQL (anfs-2osq0) ------------------------------------------
#
# dsm list's and dsm search's --<key> filters and patterns are the WHERE of their query, not a
# loop in bash over every row: table.sh's rules (a comma list of globs, any of them, no NOT;
# flags AND; case-insensitive; a field's value or its cell, - for empty and ~ for HOME; a
# list key's items each; a glob with no / a <org>/<name> value's name too) said in SQL. Every value
# is bound (sqlite3's parameters, @b1 ...: IDX_BIND, loaded from a file), never in the SQL's text.
# A filter SQL cannot say (a glob with \, a [:class:], an extglob, a non-ASCII one: case folds
# differently; a value with a US or RS) is left to anfs_table's, over what the WHERE kept.

# <value> bound: its parameter's name into REPLY (@b<n>); 1 when it cannot be (a US or an RS, the
# file's separators)
_idx_bind() {
  [[ "$1" != *["$US$RS"]* ]] || return 1
  IDX_BIND+=("$1")
  REPLY="@b${#IDX_BIND[@]}"
}

# The lines that load IDX_BIND as the script's parameters into REPLY ("" when none), from a temp
# file (IDX_BIND_FILE: _idx_bind_end removes it)
_idx_bind_pre() {
  local i out=""
  REPLY="" IDX_BIND_FILE=""
  [[ ${#IDX_BIND[@]} -gt 0 ]] || return 0
  for i in "${!IDX_BIND[@]}"; do out+="@b$(( i + 1 ))$US${IDX_BIND[$i]}$RS"; done
  _dsm_tmp dsm-bind; IDX_BIND_FILE="$REPLY"
  printf '%s' "$out" > "$IDX_BIND_FILE"
  REPLY=".parameter init
.import --ascii --schema temp '${IDX_BIND_FILE//\'/\'\'}' sqlite_parameters
"
}
_idx_bind_end() { [[ -z "${IDX_BIND_FILE:-}" ]] || rm -f -- "$IDX_BIND_FILE"; IDX_BIND_FILE=""; }

# _idx_sql with IDX_BIND's parameters: the script on stdin
_idx_bsql() {
  local pre rc=0
  _idx_bind_pre; pre="$REPLY"
  { printf '%s' "$pre"; cat; } | _idx_sql "$@" || rc=$?
  _idx_bind_end
  return "$rc"
}

# A bash glob as SQLite's GLOB, lowered (the match is of lower(value)), into REPLY; 1 when SQL
# cannot say it as bash does
_idx_glob() {
  local g="$1"
  [[ "$g" =~ ^[\ -~]*$ && "$g" != *\\* && "$g" != *'[:'* && "$g" != *'[='* && "$g" != *'[.'* ]] || return 1
  [[ "$g" != *[\?\*+@!]\(* ]] || return 1
  g="${g,,}"
  REPLY="${g//\[!/[^}"
}

# The condition that one item <x> (SQL, a string) matches any of the globs <globs> (US-separated,
# as table.sh's anfs_list_filters gives them) into REPLY; 1 when one cannot be said
_idx_glob_cond() {
  local x="$1" g p out="" home
  local -a gs=()
  # none (an empty flag) matches nothing, as table.sh's
  IFS="$US" read -ra gs <<< "$2"
  [[ ${#gs[@]} -gt 0 ]] || { REPLY="0"; return 0; }
  _idx_bind "$HOME" || return 1
  home="$REPLY"
  for g in "${gs[@]}"; do
    _idx_glob "$g" || return 1
    _idx_bind "$REPLY" || return 1
    p="$REPLY"
    out+="${out:+ OR }lower($x) GLOB $p OR ($x = '' AND '-' GLOB $p)"
    out+=" OR (substr($x, 1, length($home) + 1) = $home || '/' AND lower('~' || substr($x, length($home) + 1)) GLOB $p) OR ($x = $home AND '~' GLOB $p)"
    [[ "$g" == */* ]] ||
      out+=" OR (instr($x, '/') > 1 AND substr($x, 1, 1) <> '~' AND lower(substr($x, instr($x, '/') + 1)) GLOB $p)"
  done
  REPLY="$out"
}

# The condition that field <e> (SQL; a list key's when <list> is true: its items space-separated)
# matches the globs <globs> (US-separated) into REPLY; 1 when it cannot be said
_idx_field_cond() {
  local e="COALESCE(CAST(($1) AS TEXT), '')" list="$2"
  if ! $list; then
    _idx_glob_cond "$e" "$3" || return 1
    REPLY="($REPLY)"
    return 0
  fi
  # the items, split as bash's read splits them (blanks), as a JSON array; none: one empty item
  local items="json_each('[\"' || replace(replace(replace(replace(replace(replace($e, '\\', '\\\\'), '\"', '\\\"'), char(13), '\\r'), char(9), ' '), char(10), ' '), ' ', '\",\"') || '\"]')"
  local any none
  _idx_glob_cond "j.value" "$3" || return 1
  any="$REPLY"
  _idx_glob_cond "''" "$3" || return 1
  none="$REPLY"
  REPLY="(CASE WHEN trim($e, ' ' || char(9) || char(10)) = '' THEN ($none) ELSE EXISTS (SELECT 1 FROM $items j WHERE j.value <> '' AND ($any)) END)"
}

# The running list's patterns and filters, as table.sh parsed them (anfs_list_filters: key, column,
# list or not, values), as a condition over <cols> (the name of an array: each column's field as
# SQL, in the declaration's order; "" a column it has not) into IDX_WHERE ("1": none);
# IDX_WHERE_ALL false when one is left to anfs_table's
_idx_where() {
  local -n _iw_cols="$1"
  local i
  IDX_WHERE="1" IDX_WHERE_ALL=true
  anfs_list_filters
  for i in "${!ANFS_LF_KEY[@]}"; do
    if [[ -n "${_iw_cols[${ANFS_LF_IDX[$i]}]:-}" ]] &&
      _idx_field_cond "${_iw_cols[${ANFS_LF_IDX[$i]}]}" "${ANFS_LF_LIST[$i]}" "${ANFS_LF_VALUES[$i]}"; then
      IDX_WHERE+=" AND $REPLY"
    else
      IDX_WHERE_ALL=false
    fi
  done
}

# --- Reading it: dsm list ------------------------------------------------------------------

# The list's rows (_fmt_cmd_list's, FORMAT.md 7's progress), as SQL over the index: the CTE every
# form selects from. An item's id is its first file's (by path, as the files are globbed); a
# trailer's value counts for an item's id, an alias (the last item that has it), or a
# catalog's row (its item, else the slug), in the repos the item names (else all of them); a
# branch counts when a pair of its words is an item's id. <src> and the link's parts quoted
_idx_list_cte() {
  local src="$1" base="$2" q="$3"
  cat <<SQL
CREATE TEMP TABLE it AS SELECT * FROM items i WHERE i.path = (SELECT min(j.path) FROM items j WHERE j.id = i.id);
CREATE INDEX temp.it_id ON it(id);
CREATE TEMP TABLE rp AS SELECT path, ord, label FROM repos WHERE counts = 1;
CREATE TEMP TABLE named AS SELECT e.value AS name, max(it.path) AS path FROM it, json_each(it.aliases_json) e GROUP BY e.value;
CREATE INDEX temp.named_name ON named(name);
CREATE TEMP TABLE ci AS
  SELECT rp.ord AS rord, rp.label, c.short, c.merged, c.pos, x.k,
    CASE x.kind WHEN 'id' THEN x.ref ELSE COALESCE(
      (SELECT it.id FROM named JOIN it ON it.path = named.path WHERE named.name = x.ref),
      (SELECT COALESCE(f.item, f.ref) FROM features f WHERE f.ref = x.ref ORDER BY f.uord, f.n LIMIT 1)) END AS key
  FROM commit_items x JOIN commits c ON c.repo = x.repo AND c.sha = x.sha JOIN rp ON rp.path = x.repo;
CREATE TEMP TABLE cnt AS
  SELECT ci.* FROM ci LEFT JOIN it ON it.id = ci.key
  WHERE ci.key IS NOT NULL AND (it.repos IS NULL OR it.repos = '' OR instr(' ' || it.repos || ' ', ' ' || ci.label || ' ') > 0);
CREATE INDEX temp.cnt_key ON cnt(key, rord, merged DESC, pos, k);
CREATE TEMP TABLE br AS
  SELECT b.id, min(rp.ord * 1000000 + br0.ord) AS o, rp.label || ':' || b.name AS word
  FROM branch_ids b JOIN branches br0 ON br0.repo = b.repo AND br0.name = b.name JOIN rp ON rp.path = b.repo
    JOIN it ON it.id = b.id
  WHERE it.repos = '' OR instr(' ' || it.repos || ' ', ' ' || rp.label || ' ') > 0
  GROUP BY b.id, word;
CREATE INDEX temp.br_id ON br(id, o);
CREATE TEMP TABLE blk AS SELECT e.value AS id, it.path, it.id AS blocker FROM it, json_each(it.after_json) e;
CREATE INDEX temp.blk_id ON blk(id, path);
CREATE TEMP TABLE out AS
  SELECT it.*, COALESCE(m.m, 0) AS m, COALESCE(m.u, 0) AS u,
    CASE WHEN EXISTS (SELECT 1 FROM br WHERE br.id = it.id) OR m.u > 0 THEN 'active' WHEN m.m > 0 THEN 'merged' ELSE '' END AS progress,
    $src || it.path AS abs, $base || '/items/' || it.id || $q AS url
  FROM it LEFT JOIN (SELECT key, sum(merged = 1) AS m, sum(merged = 0) AS u FROM cnt GROUP BY key) m ON m.key = it.id;
SQL
  printf '%s\n' "${IDX_DRV_SQL:-CREATE TEMP TABLE drv(id TEXT PRIMARY KEY, blocked TEXT, bys TEXT, depth TEXT, unblocks TEXT); CREATE TEMP TABLE drv_by(id TEXT, k INTEGER, word TEXT);}"
}

# What the graph derives of each item (graph.sh: blocked, blocked_by, depth, unblocks), read from
# the index's items, as the SQL of temp tables for the list's query: IDX_DRV_SQL. drv: an item's
# blocked, blocked_by (space-separated), depth and unblocks; drv_by: its blocked_by, word by word.
# Never stored: another store's item an after: names changes without this index knowing. The
# items go from SQLite to graph.sh's awk (_GR_AWK, as _gr_derive feeds it) and its answer to SQL
# by awk; bash only resolves the after: entries that are no item of the store (_gr_ext: another
# store's, or this one's qualified)
_idx_derived() {
  IDX_DRV_SQL=""
  _idx_graph_ext || return 0
  IDX_DRV_SQL=$(_idx_graph | LC_ALL=C awk -v US="$US" "$_IDX_AWK_DRV") || IDX_DRV_SQL=""
}

# The index's first file of each id, as the graph reads the items (SQL)
IDX_GIT_SQL="CREATE TEMP TABLE git AS SELECT id, state, after, after_json, path FROM items i WHERE i.path = (SELECT min(j.path) FROM items j WHERE j.id = i.id);"

# The after: entries that are no item of the store, each resolved once (_gr_ext: another store's
# item, satisfied or not, or this store's qualified), into GR_WHY and GR_EXT, and IDX_GR_XR: the
# graph awk's X lines (satisfied) and R lines (rewritten to this store's id). 1 when SQLite fails
_idx_graph_ext() {
  local e unk
  local -A said=()
  declare -gA GR_WHY=() GR_EXT=()
  IDX_GR_XR=""
  unk=$(_idx_sql -noheader -list <<< "$IDX_GIT_SQL
SELECT DISTINCT e.value FROM git, json_each(git.after_json) e WHERE e.value NOT IN (SELECT id FROM git);" 2>/dev/null) || return 1
  while IFS= read -r e; do
    [[ -n "$e" && -z "${said[$e]:-}" ]] || continue
    said[$e]=1
    if _gr_ext "$e"; then IDX_GR_XR+="X$US$e"$'\n'
    elif [[ -n "$GX_OWN" ]]; then IDX_GR_XR+="R$US$e$US$GX_OWN"$'\n'
    fi
  done <<< "$unk"
}

# What graph.sh's awk (_GR_AWK) says of the index's items, on stdout (its D and C lines), after
# _idx_graph_ext: the items from SQLite to the awk as _gr_derive feeds it
_idx_graph() {
  {
    printf '%s' "$IDX_GR_XR"
    _idx_sql -noheader -list -separator "$US" -nullvalue '' <<< "$IDX_GIT_SQL
SELECT 'I', id, state, after FROM git WHERE id <> '' ORDER BY path;"
  } | LC_ALL=C awk -v US="$US" "$_GR_AWK"
}

# _GR_AWK's D lines as the SQL of drv and drv_by (_idx_derived)
# shellcheck disable=SC2016
_IDX_AWK_DRV='
BEGIN { FS = US; print "CREATE TEMP TABLE drv(id TEXT PRIMARY KEY, blocked TEXT, bys TEXT, depth TEXT, unblocks TEXT);"
        print "CREATE TEMP TABLE drv_by(id TEXT, k INTEGER, word TEXT);" }
function q(s) { gsub(/'"'"'/, "'"'"''"'"'", s); return "'"'"'" s "'"'"'" }
$1 == "D" {
  d = d (d == "" ? "" : ",") "(" q($2) ", " q($3) ", " q($4) ", " q($5) ", " q($6) ")"
  m = split($4, w, " ")
  for (k = 1; k <= m; k++) b = b (b == "" ? "" : ",") "(" q($2) ", " k ", " q(w[k]) ")"
}
END {
  if (d != "") print "INSERT OR IGNORE INTO drv VALUES " d ";"
  if (b != "") print "INSERT INTO drv_by VALUES " b ";"
}
'

# What the graph derives (blocked, blocked_by, depth, unblocks) is worked out for the page's rows
# only (anfs-2osq0: _idx_graph_for, as dsm show does for one item; 20k items no longer derived to
# show 50) when <sqlpage> is true (the query pages: every filter in the WHERE, no --sort) with a
# --limit, and no filter or --sort names a derived key. Else for every item, before the query
# (_idx_derived): a filter on one (--unblocked: blocked false) is then right for every candidate,
# and the page is made after it. 0 for the page's rows only
_idx_drv_page() {
  local k
  [[ "$1" == true && -n "${CLI_LIMIT:-}" ]] || return 1
  for k in blocked blocked_by depth unblocks; do
    [[ -z "${CLI_FILTER[$k]+x}" && ",${CLI_SORT:-}," != *",$k,"* && ",${CLI_SORT:-}," != *",-$k,"* ]] || return 1
  done
  return 0
}

# The list query's drv and drv_by (IDX_DRV_SQL): none when <page> is true (_idx_drv_page: the
# page's rows get theirs after the query, _idx_drv_json and _idx_drv_row), else every item's
# (_idx_derived), worked out once a store
_idx_drv_ready() {
  IDX_DRV_SQL=""
  [[ "$1" != true ]] || return 0
  if [[ "${IDX_DRV_FOR:-}" != "$FMT_SRC" ]]; then
    anfs_debug "list: the graph derived for every item"
    _idx_derived
    IDX_DRV_ALL="$IDX_DRV_SQL" IDX_DRV_FOR="$FMT_SRC"
  fi
  IDX_DRV_SQL="$IDX_DRV_ALL"
}

# Item <id>'s derived keys as the end of its JSON object (after _idx_graph_for), into REPLY:
# ,"blocked":..,"blocked_by":[..],"depth":..,"unblocks":.. as the query's drv gives them
_idx_drv_json() {
  local id="$1" w by=""
  local -a ws=()
  read -ra ws <<< "${DV_BY[$id]:-}"
  for w in ${ws[@]+"${ws[@]}"}; do _anfs_json_q "$w"; by+="${by:+,}$REPLY"; done
  REPLY=",\"blocked\":${DV_BLOCKED[$id]:-false},\"blocked_by\":[$by],\"depth\":${DV_DEPTH[$id]:-null},\"unblocks\":${DV_UNBLOCKS[$id]:-null}"
}

# A list row (_idx_row_cols' fields, US-separated) with its last four, the derived keys, item
# <id>'s (after _idx_graph_for), into REPLY
_idx_drv_row() {
  local r="$2"
  r="${r%"$US"*}" r="${r%"$US"*}" r="${r%"$US"*}" r="${r%"$US"*}"
  REPLY="$r$US${DV_BLOCKED[$1]:-false}$US${DV_BY[$1]:-}$US${DV_DEPTH[$1]:-}$US${DV_UNBLOCKS[$1]:-}"
}

# dsm list from the index: brought current first. The list's filters are the query's WHERE
# (_idx_where; one SQL cannot say is anfs_table's, over what the WHERE kept), its page the query's
# too (--after and --limit: the rows after the cursor's path and id, ORDER BY path, LIMIT) when
# every filter is in the WHERE and there is no --sort; else anfs_table pages (ANFS_LIST_ORDER:
# path, the rows' order). With --json (and no --sort or --columns) the JSON is SQLite's, as
# anfs_table writes it; else the rows go through anfs_table (its sort, columns and forms). A
# failure when the index cannot be read
_idx_list() {
  local sqlpage=false
  _idx_list_ready
  ANFS_LIST_ORDER=path
  if _idx_json_form; then
    local -a objs=()
    _idx_list_where
    if $IDX_WHERE_ALL || ! anfs_list_paging; then
      $IDX_WHERE_ALL && anfs_list_paging && sqlpage=true
      if _idx_json_lines "$sqlpage"; then
        if [[ -n "$IDX_JL_ANY" ]]; then
          ! $sqlpage || anfs_list_paged "$IDX_NEXT" "$IDX_TOTAL"
          _idx_json_array
        fi
        return 0
      fi
    fi
    # a value the JSON cannot hold as the table types it: anfs_table says which
  fi
  _idx_rows true || exit
  [[ -n "$IDX_ANY" ]] || return 0
  if $IDX_PAGED; then anfs_list_paged "$IDX_NEXT" "$IDX_TOTAL"
  elif $IDX_WHERE_ALL; then anfs_list_filtered
  fi
  if [[ -n "$IDX_OUT" ]]; then printf '%s\n' "$IDX_OUT"; else printf ''; fi | anfs_table
}

# 0 when the list is JSON made by SQLite: --json, no other form, no --sort or --columns
_idx_json_form() {
  anfs_json_on && [[ -z "${ANFS_TABLE:-}" || "$ANFS_TABLE" == json ]] && [[ -z "${CLI_SORT:-}" && -z "${CLI_COLUMNS:-}" ]]
}

# The list's filters as the WHERE of its query over out (the row's fields, _idx_row_cols): IDX_WHERE,
# IDX_WHERE_ALL, their values bound (IDX_BIND, a new set)
_idx_list_where() {
  _idx_row_cols
  IDX_BIND=()
  _idx_where IDX_ROW_COLS
}

# The list's page as SQL (after _idx_list_where; ANFS_LIST_ORDER path): IDX_PAGE (the rows after
# --after's cursor: its path and id), IDX_LIM (--limit's, and one more: whether there are more) and
# IDX_OFF (--offset's: the rows before the page), their values bound; IDX_COUNT the query of the
# page's total (every row the WHERE keeps)
_idx_list_page() {
  IDX_PAGE="" IDX_LIM="" IDX_OFF=""
  IDX_COUNT="SELECT count(*) FROM out WHERE $IDX_WHERE;"
  if [[ -n "${CLI_AFTER:-}" ]]; then
    anfs_list_cursor_read
    [[ ${#ANFS_CURSOR[@]} -eq 2 ]] || cli_usage_err "--after: not a cursor of this list in this order (a page's next_cursor, given with the same --sort)"
    local a b
    _idx_bind "${ANFS_CURSOR[0]}" || cli_usage_err "--after: not a cursor of this list"
    a="$REPLY"
    _idx_bind "${ANFS_CURSOR[1]}" || cli_usage_err "--after: not a cursor of this list"
    b="$REPLY"
    IDX_PAGE=" AND (abs, id) > ($a, $b)"
  fi
  if [[ -n "${CLI_LIMIT:-}" ]]; then
    _idx_bind "$CLI_LIMIT"
    IDX_LIM=" LIMIT CAST($REPLY AS INTEGER) + 1"
  fi
  if [[ -n "${CLI_OFFSET:-}" ]]; then
    _idx_bind "$CLI_OFFSET"
    IDX_OFF=" OFFSET CAST($REPLY AS INTEGER)"
    [[ -n "$IDX_LIM" ]] || IDX_OFF=" LIMIT -1$IDX_OFF"
  fi
}

# The list's rows as JSON, one object a row, appended to objs (the caller's array), those the
# list's filters keep (all with none); IDX_JL_ANY non-empty when the store has any row (filtered
# out or not). After _idx_list_ready. <page> true: the page too (_idx_list_page; every filter in
# the WHERE), IDX_NEXT the next page's cursor ("" none). 1 when SQLite failed. A filter the WHERE
# cannot say is anfs_list_match's, on the row's fields as anfs_table has them, asked once per
# distinct value of the fields it reads (the filtered keys', the first's for a pattern; the others
# left empty), over the rows the WHERE kept
_idx_json_lines() {
  local page="${1:-false}" sql rows line p k i r n o
  local -a keys=() cols=() lines=()
  local -A want=() kept=()
  IDX_JL_ANY="" IDX_NEXT="" IDX_TOTAL=""
  _idx_list_where
  IDX_PAGE="" IDX_LIM="" IDX_OFF="" IDX_COUNT=""
  ! $page || _idx_list_page
  if _idx_drv_page "$page"; then IDX_DRV_PG=true; else IDX_DRV_PG=false; fi
  _idx_drv_ready "$IDX_DRV_PG"
  if anfs_list_filtering && ! $IDX_WHERE_ALL; then
    read -ra keys <<< "${CLI_TABLE_KEYS[${CLI_COMMAND:-}]:-}"
    for k in "${!CLI_FILTER[@]}"; do want[$k]=1; done
    [[ ${#CLI_PATTERNS[@]} -eq 0 || ${#keys[@]} -eq 0 ]] || want[${keys[0]%\[\]}]=1
    for i in "${!IDX_ROW_COLS[@]}"; do
      k="${keys[$i]:-}" k="${k%\[\]}"
      if [[ -n "$k" && -n "${want[$k]:-}" ]]; then cols+=("${IDX_ROW_COLS[$i]}"); unset 'want[$k]'
      else cols+=("''")
      fi
    done
    # a key that is no column of the row (the declaration and the row disagree): every field
    [[ ${#want[@]} -eq 0 && ${#keys[@]} -eq ${#IDX_ROW_COLS[@]} ]] || cols=("${IDX_ROW_COLS[@]}")
    printf -v p '%s, ' "${cols[@]}"
    sql="$(_idx_list_cte "$IDX_LSRC" "$IDX_LBASE" "$IDX_LQ")
SELECT EXISTS (SELECT 1 FROM out);
SELECT $(_idx_json_obj), ${p%, } FROM out WHERE $IDX_WHERE ORDER BY path;"
    rows=$(_idx_bsql -noheader -list -separator "$US" -nullvalue '' <<< "$sql" 2>/dev/null) || return 1
    [[ "${rows%%$'\n'*}" == 1 ]] || return 0
    IDX_JL_ANY=1
    [[ "$rows" == *$'\n'* ]] || return 0
    rows="${rows#*$'\n'}"
    # each line: the JSON (which holds no US), then the fields, US-separated
    while IFS="$US" read -r line p; do
      p="x$p"
      r="${kept[$p]:-}"
      if [[ -z "$r" ]]; then
        if anfs_list_match "${p#x}"; then r=1; else r=0; fi
        kept[$p]="$r"
      fi
      [[ "$r" == 0 ]] || objs+=("$line")
    done <<< "$rows"
    return 0
  fi
  # paged with a limit: each row's path and id too (the last one's cursor); the derived keys the
  # page's own (IDX_DRV_PG: _idx_drv_page), added after
  p="" o=""
  [[ -z "$IDX_LIM" ]] || p=", abs, id"
  ! $IDX_DRV_PG || o=base
  sql="$(_idx_list_cte "$IDX_LSRC" "$IDX_LBASE" "$IDX_LQ")
SELECT EXISTS (SELECT 1 FROM out);
$IDX_COUNT
SELECT $(_idx_json_obj $o)$p FROM out WHERE $IDX_WHERE$IDX_PAGE ORDER BY path$IDX_LIM$IDX_OFF;"
  rows=$(_idx_bsql -noheader -list -separator "$US" -nullvalue '' <<< "$sql" 2>/dev/null) || return 1
  [[ "${rows%%$'\n'*}" == 1 ]] || return 0
  IDX_JL_ANY=1
  [[ "$rows" == *$'\n'* ]] || return 0
  rows="${rows#*$'\n'}"
  if [[ -n "$IDX_COUNT" ]]; then
    # the page's total, then its rows
    IDX_TOTAL="${rows%%$'\n'*}"
    [[ "$rows" == *$'\n'* ]] || return 0
    rows="${rows#*$'\n'}"
  fi
  if [[ -z "$IDX_LIM" ]]; then
    mapfile -t -O "${#objs[@]}" objs <<< "$rows"
    return 0
  fi
  mapfile -t lines <<< "$rows"
  n=${#lines[@]}
  if (( n > CLI_LIMIT )); then
    n=$CLI_LIMIT
    IFS="$US" read -r _ p r <<< "${lines[n-1]}"
    anfs_list_cursor "$p" "$r"
    IDX_NEXT="$REPLY"
  fi
  if [[ -z "$o" ]]; then
    for (( i = 0; i < n; i++ )); do objs+=("${lines[$i]%%"$US"*}"); done
    return 0
  fi
  local -a ids=()
  for (( i = 0; i < n; i++ )); do ids+=("${lines[$i]##*"$US"}"); done
  anfs_debug "list: the graph derived for the page's $n rows"
  _idx_graph_for ${ids[@]+"${ids[@]}"} || return 1
  for (( i = 0; i < n; i++ )); do
    p="${lines[$i]%%"$US"*}"
    _idx_drv_json "${ids[$i]}"
    objs+=("${p%\}}$REPLY}")
  done
}

# objs (the caller's) as one JSON array, on one line; paged, the page's object (table.sh's)
_idx_json_array() {
  local IFS=,
  anfs_list_page_json "[${objs[*]}]"
}

# The list's row (anfs_table's fields, in its declared order), as SQL over _idx_list_cte's out, one
# column a field: IDX_ROW_COLS
_idx_row_cols() {
  IDX_ROW_COLS=(id alias kind state progress unit title abs needs needs_line needs_at after
    "(SELECT group_concat(blocker, ' ') FROM (SELECT blocker FROM blk WHERE blk.id = out.id ORDER BY blk.path))"
    aliases created closed priority assignee tags repos m u
    "(SELECT group_concat(word, ' ') FROM (SELECT word FROM br WHERE br.id = out.id ORDER BY o))"
    "(SELECT group_concat(w, ' ') FROM (SELECT label || '@' || short AS w FROM cnt WHERE cnt.key = out.id ORDER BY rord, merged DESC, pos, k))"
    tasks_done tasks_total url "$IDX_LSTORE"
    "COALESCE((SELECT blocked FROM drv WHERE drv.id = out.id), 'false')" "(SELECT bys FROM drv WHERE drv.id = out.id)"
    "(SELECT depth FROM drv WHERE drv.id = out.id)" "(SELECT unblocks FROM drv WHERE drv.id = out.id)")
}

# The list's row as the JSON object anfs_table writes of it (its keys' types: dsm's cli_cmd list
# declaration), as SQL over _idx_list_cte's out. A priority that is not a number fails the query
# (json()), so anfs_table names it. <base>: without the derived keys, its last four (the page's,
# _idx_drv_json, added after)
_idx_json_obj() {
  local drv=",
  'blocked', json(COALESCE((SELECT blocked FROM drv WHERE drv.id = out.id), 'false')),
  'blocked_by', (SELECT json_group_array(word) FROM (SELECT word FROM drv_by WHERE drv_by.id = out.id ORDER BY k)),
  'depth', (SELECT CASE WHEN depth = '' THEN NULL ELSE json(depth) END FROM drv WHERE drv.id = out.id),
  'unblocks', (SELECT CASE WHEN unblocks = '' THEN NULL ELSE json(unblocks) END FROM drv WHERE drv.id = out.id)"
  [[ "${1:-}" != base ]] || drv=""
  cat <<SQL
json_object('id', id, 'alias', NULLIF(alias, ''), 'kind', NULLIF(kind, ''), 'state', NULLIF(state, ''), 'progress', NULLIF(progress, ''),
  'unit', NULLIF(unit, ''), 'title', NULLIF(title, ''), 'path', abs, 'needs', NULLIF(needs, ''),
  'needs_line', NULLIF(needs_line, ''),
  'needs_at', CASE WHEN COALESCE(needs_at, '') = '' THEN NULL ELSE json(needs_at) END, 'after', json(after_json),
  'blocks', (SELECT json_group_array(blocker) FROM (SELECT blocker FROM blk WHERE blk.id = out.id ORDER BY blk.path)),
  'aliases', json(aliases_json), 'created', NULLIF(created, ''), 'closed', NULLIF(closed, ''),
  'priority', CASE WHEN priority = '' THEN NULL WHEN priority NOT GLOB '*[^0-9.-]*' AND priority NOT GLOB '0[0-9]*' AND priority NOT GLOB '-0[0-9]*' THEN json(priority) ELSE json('not a number') END,
  'assignee', NULLIF(assignee, ''), 'tags', json(tags_json), 'repos', json(repos_json), 'merged', m, 'unmerged', u,
  'branches', (SELECT json_group_array(word) FROM (SELECT word FROM br WHERE br.id = out.id ORDER BY o)),
  'commits', (SELECT json_group_array(w) FROM (SELECT label || '@' || short AS w FROM cnt WHERE cnt.key = out.id ORDER BY rord, merged DESC, pos, k)),
  'tasks_done', CASE WHEN tasks_done = '' THEN NULL ELSE json(tasks_done) END,
  'tasks_total', CASE WHEN tasks_total = '' THEN NULL ELSE json(tasks_total) END,
  'url', NULLIF(url, ''), 'store', NULLIF($IDX_LSTORE, '')$drv)
SQL
}

# The index brought current for a list read, and the parts of its rows' SQL: IDX_LSRC (the source's
# directory), IDX_LBASE and IDX_LQ (an item's link: the ui's address, ?repo=), IDX_LSTORE (the
# store's label), each an SQL literal; what the graph derives is not worked out yet
# (_idx_drv_ready). A failure when the index cannot be read
_idx_list_ready() {
  local base="" q="" store=""
  IDX_LREADY="$FMT_SRC"
  _idx_ready
  _idx_q "$FMT_SRC/"; IDX_LSRC="$REPLY"
  if [[ -n "${DSM_UI_URL:-}" ]]; then
    _fmt_ui_base "${FMT_PI:-}"; base="$REPLY"
  fi
  _idx_q "$base"; IDX_LBASE="$REPLY"
  _idx_q "$q"; IDX_LQ="$REPLY"
  # no link without a ui address: url empty
  [[ -n "${DSM_UI_URL:-}" ]] || IDX_LBASE="NULL"
  [[ -z "${FMT_PI:-}" ]] || store="${P_NAME[$FMT_PI]}"
  _idx_q "$store"; IDX_LSTORE="$REPLY"
  IDX_DRV_FOR="" IDX_DRV_ALL=""
}

# dsm list's rows from the index into IDX_OUT, those its WHERE keeps (_idx_list_where: IDX_WHERE_ALL
# says whether that is every filter), IDX_ANY non-empty when the store has any row; <page> true:
# paged too (_idx_list_page) when every filter is in the WHERE and there is no --sort: IDX_PAGED
# true, IDX_NEXT the next page's cursor. 1 when SQLite fails
_idx_rows() {
  local page="${1:-false}" sql cols out n i id
  local -a lines=() f=() ids=()
  IDX_OUT="" IDX_ANY="" IDX_PAGED=false IDX_NEXT="" IDX_TOTAL=""
  # once a store (_idx_list's read it for its JSON first)
  [[ "${IDX_LREADY:-}" == "$FMT_SRC" ]] || _idx_list_ready
  _idx_list_where
  IDX_PAGE="" IDX_LIM="" IDX_OFF="" IDX_COUNT=""
  if $page && $IDX_WHERE_ALL && [[ -z "${CLI_SORT:-}" ]] && anfs_list_paging; then
    _idx_list_page
    IDX_PAGED=true
  fi
  if _idx_drv_page "$IDX_PAGED"; then IDX_DRV_PG=true; else IDX_DRV_PG=false; fi
  _idx_drv_ready "$IDX_DRV_PG"
  printf -v cols '%s, ' "${IDX_ROW_COLS[@]}"
  sql="$(_idx_list_cte "$IDX_LSRC" "$IDX_LBASE" "$IDX_LQ")
SELECT EXISTS (SELECT 1 FROM out);
$IDX_COUNT
SELECT ${cols%, } FROM out WHERE $IDX_WHERE$IDX_PAGE ORDER BY path$IDX_LIM$IDX_OFF;"
  out=$(_idx_bsql -noheader -list -separator "$US" -nullvalue '' <<< "$sql") || return 1
  [[ "${out%%$'\n'*}" == 1 ]] || return 0
  IDX_ANY=1
  [[ "$out" == *$'\n'* ]] || return 0
  IDX_OUT="${out#*$'\n'}"
  if [[ -n "$IDX_COUNT" ]]; then
    # the page's total, then its rows
    IDX_TOTAL="${IDX_OUT%%$'\n'*}"
    [[ "$IDX_OUT" == *$'\n'* ]] && IDX_OUT="${IDX_OUT#*$'\n'}" || IDX_OUT=""
  fi
  [[ -n "$IDX_LIM" ]] || return 0
  mapfile -t lines <<< "$IDX_OUT"
  n=${#lines[@]}
  if (( n > CLI_LIMIT )); then
    # the row after the page: there are more; the page's last row's cursor (its path, its id)
    n=$CLI_LIMIT
    IFS="$US" read -ra f <<< "${lines[n-1]}$US" || true
    anfs_list_cursor "${f[7]:-}" "${f[0]:-}"
    IDX_NEXT="$REPLY"
  fi
  lines=("${lines[@]:0:n}")
  if $IDX_DRV_PG; then
    # the page's derived keys (_idx_drv_page)
    for (( i = 0; i < n; i++ )); do ids+=("${lines[$i]%%"$US"*}"); done
    anfs_debug "list: the graph derived for the page's $n rows"
    _idx_graph_for ${ids[@]+"${ids[@]}"} || return 1
    for (( i = 0; i < n; i++ )); do _idx_drv_row "${ids[$i]}" "${lines[$i]}"; lines[i]="$REPLY"; done
  fi
  IDX_OUT=$(printf '%s\n' "${lines[@]}")
}

# What dsm validate says of done items (_fmt_lint_git's unmerged): each item's count of commits not
# merged that count for it (dsm list's unmerged, from the same SQL), into IDX_UNMERGED[id] (those
# with any). 1 when SQLite fails
_idx_unmerged() {
  local out id u
  declare -gA IDX_UNMERGED=()
  out=$(_idx_sql -noheader -list -separator "$US" -nullvalue '' <<< "$(IDX_DRV_SQL="-- none" _idx_list_cte "''" "NULL" "''")
SELECT id, u FROM out WHERE u > 0 ORDER BY path;" 2>/dev/null) || return 1
  while IFS="$US" read -r id u; do
    [[ -n "$id" ]] && IDX_UNMERGED[$id]="$u"
  done <<< "$out"
  return 0
}

# --- Reading it: dsm show ------------------------------------------------------------------
#
# dsm show <item> reads the item's own file, and the index for the rest (anfs-lpqdz: a store of
# 20k items is not read whole to show one): what git says of it, what its after: and the store's
# give (blocks, blocked, depth, unblocks: the graph's awk over the index's items, as dsm list's),
# its documents (those the index says are its attachments or name it, read as docs.sh reads
# them).

# Whether dsm show reads <ref> from the source's index (brought current): 0 when it is an item of
# the source (its id, else an alias: an active item's, else the most recently closed one's), REPLY its id and IDX_SHOW_PATH its file; 1 when the
# source has none (an id that is no item, alias or unit of it); 2 when the files must say (a
# unit, a catalog's row, a path, anything else). A failure when the index cannot be read
_idx_show_find() {
  local ref="$1" out kind id path unit=""
  REPLY="" IDX_SHOW_PATH=""
  [[ -n "$ref" && "$ref" != */* && "$ref" != *.md && "$ref" != *#* ]] || return 2
  _idx_ready
  IDX_SHOW_DB="$IDX_DB"
  _idx_q "$ref"
  out=$(_idx_sql -noheader -list -separator "$US" 2>/dev/null <<SQL
SELECT 'i', id, path FROM items WHERE id = $REPLY ORDER BY path LIMIT 1;
SELECT 'a', i.id, i.path, i.state, i.closed FROM items i, json_each(i.aliases_json) e
  WHERE e.value = $REPLY AND i.path = (SELECT min(j.path) FROM items j WHERE j.id = i.id)
  ORDER BY i.state IN ('done', 'dropped'), COALESCE(i.closed, '') DESC, i.path DESC LIMIT 1;
SELECT 'u', id, path FROM units WHERE id = $REPLY LIMIT 1;
SQL
  ) || return 2
  local st closed
  while IFS="$US" read -r kind id path st closed; do
    case "$kind" in
      i|a) [[ -n "$IDX_SHOW_PATH" ]] || { REPLY="$id" IDX_SHOW_PATH="$path"; } ;;
      u) unit=1 ;;
    esac
    # an alias no active item has: the most recently closed one's, said
    [[ "$kind" != a || "$REPLY" != "$id" || ( "$st" != done && "$st" != dropped ) ]] ||
      anfs_note "$ref: $id, $st${closed:+ on $closed} (no active item has it)"
  done <<< "$out"
  [[ -z "$IDX_SHOW_PATH" ]] || return 0
  REPLY=""
  [[ -z "$unit" && "$ref" =~ $FMT_ID_RE ]] && return 1
  return 2
}

# Item <id> (its file <path>, relative) as dsm show reads it, into what the files' reading gives
# it (format.sh's _fmt_cmd_show): its front matter (_fmt_load_these: ITEMS is it alone), what its
# body says (_fmt_bodies), what git says of it (_idx_show_progress), what names it in after:
# (_idx_show_blocks), what the graph derives (_idx_show_graph) and its documents
# (_idx_show_docs). 1 when its file cannot be read
_idx_show_item() {
  local id="$1" path="$2"
  _fmt_load_these "$path"
  [[ "${I_FILE[$id]:-}" == "$path" ]] || return 1
  _fmt_bodies
  _idx_show_progress "$id" || return 1
  _idx_show_graph "$id" || return 1
  _idx_show_docs "$id" || return 1
}

# What git says of item <id>, as _fmt_progress says it, from the index's commits: PG_MERGED,
# PG_OPEN, PG_BRANCH, PG_COMMITS (its records in _fmt_progress's order: each repo's trailered
# commits on its default branch, then on other branches, then the store's map's, each in git
# log's), FMT_PG_DONE; and BLOCKS[id] (_fmt_blocks': the items whose after: names it, by file).
# A trailer counts for it when it names its id, or a catalog's row (<unit>#<slug>) it is the item
# of: an old name it is the last to have, else the row's Item (as dsm list's)
_idx_show_progress() {
  local id="$1" q out t a b c d
  declare -gA PG_MERGED=() PG_OPEN=() PG_BRANCH=() PG_COMMITS=() BLOCKS=()
  FMT_PG_DONE=1
  _idx_q "$id"; q="$REPLY"
  out=$(_idx_sql -noheader -list -separator "$US" -nullvalue '' 2>/dev/null <<SQL
CREATE TEMP TABLE me AS SELECT id, path, COALESCE(repos, '') AS repos FROM items WHERE id = $q ORDER BY path LIMIT 1;
CREATE TEMP TABLE rp AS SELECT path, ord, label FROM repos WHERE counts = 1;
CREATE TEMP TABLE rowref AS SELECT DISTINCT ref FROM commit_items WHERE kind = 'row';
CREATE TEMP TABLE named AS SELECT e.value AS name, max(i.path) AS path FROM items i, json_each(i.aliases_json) e
  WHERE i.aliases <> '' AND e.value IN (SELECT ref FROM rowref) AND i.path = (SELECT min(j.path) FROM items j WHERE j.id = i.id) GROUP BY e.value;
CREATE TEMP TABLE mine AS SELECT ref FROM rowref r
  WHERE COALESCE((SELECT i.id FROM named JOIN items i ON i.path = named.path WHERE named.name = r.ref),
    (SELECT COALESCE(f.item, f.ref) FROM features f WHERE f.ref = r.ref ORDER BY f.uord, f.n LIMIT 1)) = $q;
CREATE TEMP TABLE ci AS
  SELECT rp.ord AS rord, rp.label, c.short, c.merged, c.pos, x.k, c.subject
  FROM commit_items x JOIN commits c ON c.repo = x.repo AND c.sha = x.sha JOIN rp ON rp.path = x.repo, me
  WHERE ((x.kind = 'id' AND x.ref = $q) OR (x.kind = 'row' AND x.ref IN (SELECT ref FROM mine)))
    AND (me.repos = '' OR instr(' ' || me.repos || ' ', ' ' || rp.label || ' ') > 0);
SELECT 'C', label, short, CASE merged WHEN 1 THEN 'merged' ELSE 'open' END, subject FROM ci ORDER BY rord, k >= 100, merged DESC, pos, k;
SELECT 'R', word FROM (
  SELECT min(rp.ord * 1000000 + br0.ord) AS o, rp.label || ':' || b.name AS word
  FROM branch_ids b JOIN branches br0 ON br0.repo = b.repo AND br0.name = b.name JOIN rp ON rp.path = b.repo, me
  WHERE b.id = me.id AND (me.repos = '' OR instr(' ' || me.repos || ' ', ' ' || rp.label || ' ') > 0)
  GROUP BY word) ORDER BY o;
SELECT 'B', i.id FROM items i, json_each(i.after_json) e
  WHERE instr(i.after, $q) > 0 AND e.value = $q AND i.path = (SELECT min(j.path) FROM items j WHERE j.id = i.id) ORDER BY i.path, e.key;
SQL
  ) || return 1
  [[ -n "$out" ]] || return 0
  while IFS="$US" read -r t a b c d; do
    case "$t" in
      C) if [[ "$c" == merged ]]; then PG_MERGED[$id]=$(( ${PG_MERGED[$id]:-0} + 1 ))
         else PG_OPEN[$id]=$(( ${PG_OPEN[$id]:-0} + 1 ))
         fi
         PG_COMMITS[$id]+="$a$US$b$US$c$US${d//$GS/ }$GS" ;;
      R) PG_BRANCH[$id]="${PG_BRANCH[$id]:+${PG_BRANCH[$id]} }$a" ;;
      B) BLOCKS[$id]="${BLOCKS[$id]:+${BLOCKS[$id]} }$a" ;;
    esac
  done <<< "$out"
}

# What the graph derives of item <id>, as _gr_derive says it: DV_BLOCKED, DV_BY, DV_DEPTH,
# DV_UNBLOCKS, DV_CYCLE (false: not read) of it (_idx_graph_for), and GR_WHY (GR_EXT) of each
# entry it is blocked by
_idx_show_graph() {
  local id="$1" e t list=""
  _idx_graph_for "$id" || return 1
  # why each entry of the store's own blocks it: its state
  for e in ${DV_BY[$id]}; do _idx_q "$e"; list+="${list:+, }$REPLY"; done
  [[ -n "$list" ]] || return 0
  while IFS="$US" read -r e t; do
    [[ -n "$e" ]] && GR_WHY[$e]="open: ${t:-no state}"
  done < <(_idx_sql -noheader -list -separator "$US" -nullvalue '' \
    "SELECT id, state FROM items i WHERE id IN ($list) AND i.path = (SELECT min(j.path) FROM items j WHERE j.id = i.id);" 2>/dev/null)
}

# What the graph derives of items <id>... (dsm show's one, dsm list's page: anfs-2osq0), as
# _gr_derive says it: DV_BLOCKED, DV_BY, DV_DEPTH, DV_UNBLOCKS, DV_CYCLE (false: not read) of
# each, GR_EXT of the entries resolved. Graph.sh's awk over their chains alone, not the store:
# what each is after, through open items, and what each of those names (its depth, blocked_by),
# and the open items after it, through open items (its unblocks), from the index's afters. An
# entry this store's id qualifies is read as its id (_gr_ext's rewriting); an entry that names no
# item of the store is resolved by _gr_ext only when one of those it reads names it. 1 when
# SQLite fails
_idx_graph_for() {
  local home="${FMT_PI:-}" t x blocked by depth unblocks cycle e out rows="" xr="" seed="" only="" id
  declare -gA DV_BLOCKED=() DV_BY=() DV_DEPTH=() DV_UNBLOCKS=() DV_CYCLE=() GR_WHY=() GR_EXT=()
  for id in "$@"; do
    [[ -n "$id" && -z "${DV_BLOCKED[$id]+x}" ]] || continue
    DV_BLOCKED[$id]=false DV_BY[$id]="" DV_DEPTH[$id]="" DV_UNBLOCKS[$id]="" DV_CYCLE[$id]=false
    _idx_q "$id"; seed+="${seed:+, }($REPLY)"
    only+="O$US$id"$'\n'
  done
  [[ -n "$seed" ]] || return 0
  # the qualified entries this store's id names (_gr_ext's GX_OWN: rewritten, never resolved)
  if [[ -n "$home" ]]; then
    while IFS= read -r e; do
      [[ -n "$e" ]] || continue
      _ref_entry "$e" || continue
      [[ -n "$RE_Q" ]] && [[ "$RE_Q" == "${P_STORE[$home]:-}" || "$RE_Q" == "${P_SID[$home]:-}" ]] || continue
      _idx_q "$e"; rows+="${rows:+, }($REPLY, "; _idx_q "$RE_T"; rows+="$REPLY)"
      xr+="R$US$e$US$RE_T"$'\n'
    done < <(_idx_sql -noheader -list "SELECT DISTINCT entry FROM afters WHERE (instr(entry, ':') > 0 OR substr(entry, 1, 1) = '{') AND entry NOT IN (SELECT id FROM items);" 2>/dev/null)
  fi
  out=$(_idx_sql -noheader -list -separator "$US" -nullvalue '' 2>/dev/null <<SQL
CREATE TEMP TABLE rew(entry TEXT PRIMARY KEY, id TEXT);
${rows:+INSERT INTO rew VALUES $rows;}
CREATE TEMP TABLE pg(id TEXT PRIMARY KEY);
INSERT OR IGNORE INTO pg VALUES $seed;
CREATE TEMP TABLE anc AS WITH RECURSIVE anc(id) AS (
  SELECT id FROM pg
  UNION
  SELECT COALESCE(r.id, a.entry) FROM anc JOIN items n ON n.id = anc.id JOIN afters a ON a.path = n.path LEFT JOIN rew r ON r.entry = a.entry
  WHERE n.path = (SELECT min(j.path) FROM items j WHERE j.id = n.id) AND (n.id IN (SELECT id FROM pg) OR COALESCE(n.state, '') NOT IN ('done', 'dropped'))
) SELECT id FROM anc;
CREATE TEMP TABLE des AS WITH RECURSIVE des(id) AS (
  SELECT id FROM pg
  UNION
  SELECT y.id FROM des JOIN items e ON e.id = des.id JOIN afters a ON a.entry = des.id JOIN items y ON y.path = a.path
  WHERE e.path = (SELECT min(j.path) FROM items j WHERE j.id = e.id) AND COALESCE(e.state, '') NOT IN ('done', 'dropped')
    AND y.path = (SELECT min(j.path) FROM items j WHERE j.id = y.id)
  UNION
  SELECT y.id FROM des JOIN items e ON e.id = des.id JOIN rew r ON r.id = des.id JOIN afters a ON a.entry = r.entry JOIN items y ON y.path = a.path
  WHERE e.path = (SELECT min(j.path) FROM items j WHERE j.id = e.id) AND COALESCE(e.state, '') NOT IN ('done', 'dropped')
    AND y.path = (SELECT min(j.path) FROM items j WHERE j.id = y.id)
) SELECT id FROM des;
SELECT 'U', a.entry FROM anc JOIN items n ON n.id = anc.id JOIN afters a ON a.path = n.path
  WHERE n.path = (SELECT min(j.path) FROM items j WHERE j.id = n.id) AND (n.id IN (SELECT id FROM pg) OR COALESCE(n.state, '') NOT IN ('done', 'dropped'))
    AND a.entry NOT IN (SELECT entry FROM rew) AND a.entry NOT IN (SELECT id FROM items)
  GROUP BY a.entry;
SELECT 'I', i.id, i.state, i.after FROM items i
  WHERE i.id IN (SELECT id FROM anc UNION SELECT id FROM des) AND i.id <> '' AND i.path = (SELECT min(j.path) FROM items j WHERE j.id = i.id)
  ORDER BY i.path;
SQL
  ) || return 1
  # the entries it reads that are no item of the store: another store's item (X: satisfied)
  local -A said=()
  while IFS="$US" read -r t e; do
    [[ "$t" == U && -n "$e" && -z "${said[$e]:-}" ]] || continue
    said[$e]=1
    ! _gr_ext "$e" || xr+="X$US$e"$'\n'
  done <<< "$out"
  while IFS="$US" read -r t x blocked by depth unblocks cycle; do
    [[ "$t" == D && -n "${DV_BLOCKED[$x]+x}" ]] || continue
    DV_BLOCKED[$x]="$blocked" DV_BY[$x]="$by" DV_DEPTH[$x]="$depth" DV_UNBLOCKS[$x]="$unblocks" DV_CYCLE[$x]="$cycle"
  done < <({ printf '%s%s' "$xr" "$only"; grep "^I$US" <<< "$out" || true; } | LC_ALL=C awk -v US="$US" "$_GR_AWK")
  return 0
}

# The documents of item <id>, as _doc_ready gives them to show: D_* of those the index says may
# be its (an attachment of it, or a document whose unit: or items: names it or an old name of it)
# read as _doc_load reads them, DOCS_OF[id] those that are (_doc_relations'), D_UPDATED their last
# commits' dates; _DOC_READY
_idx_show_docs() {
  local id="$1" tab="${2:-items}" q p a u line sha
  local -a cand=() names=()
  local -A nameof=() com=() date=()
  declare -gA LINKS_TO=() LINKED_FROM=() D_SUPBYD=() JUSTIFIES=() D_UPDATED=() DOCS_OF=()
  _idx_q "$id"; q="$REPLY"
  # its old names (each one it is the last item to have), and its id where it is another's old name
  while IFS="$US" read -r a u; do
    [[ -n "$a" ]] && nameof[$a]="$u"
  done < <(_idx_sql -noheader -list -separator "$US" -nullvalue '' <<SQL 2>/dev/null
CREATE TEMP TABLE me AS SELECT id, path, aliases_json FROM $tab WHERE id = $q ORDER BY path LIMIT 1;
CREATE TEMP TABLE names AS SELECT $q AS w UNION SELECT e.value FROM me, json_each(me.aliases_json) e;
SELECT a.w, (SELECT i.id FROM $tab i, json_each(i.aliases_json) e WHERE e.value = a.w
    AND i.path = (SELECT min(j.path) FROM $tab j WHERE j.id = i.id) ORDER BY i.path DESC LIMIT 1)
  FROM names a;
SQL
  )
  for a in "${!nameof[@]}"; do [[ "${nameof[$a]}" != "$id" && "$a" != "$id" ]] || names+=("$a"); done
  local cond="d.item = $q OR d.fm_unit = $q"
  for a in ${names[@]+"${names[@]}"}; do _idx_q " $a "; cond+=" OR instr(' ' || d.fm_items || ' ', $REPLY) > 0"; done
  while IFS="$US" read -r p sha; do
    # what _doc_load's find reads: no dot directory, no node_modules
    [[ -n "$p" && -f "$FMT_SRC/$p" && "/$p" != */.* && "/$p/" != */node_modules/* ]] || continue
    cand+=("$p") com[$p]="$sha"
  done < <(_idx_sql -noheader -list -separator "$US" -nullvalue '' "SELECT d.path, d.\"commit\" FROM docs d WHERE $cond;" 2>/dev/null)
  _fmt_config
  DOC_LOAD_ONLY=1 DOC_LOAD_PATHS=(${cand[@]+"${cand[@]}"})
  _doc_load
  DOC_LOAD_ONLY="" DOC_LOAD_PATHS=()
  _DOC_READY=1
  [[ ${#DOCS[@]} -gt 0 ]] || return 0
  # DOCS_OF[id], as _doc_relations makes it (an entry of items: read through the old names)
  for p in "${DOCS[@]}"; do
    if [[ "${D_UNIT[$p]}" == "$id" || "${D_ATT[$p]}" == "$id" ]]; then _doc_add DOCS_OF "$id" "$p"; continue; fi
    for a in ${D_ITEMS[$p]}; do
      u="$a"
      [[ -z "${nameof[$a]:-}" ]] || u="${nameof[$a]}"
      [[ "$u" != "$id" ]] || { _doc_add DOCS_OF "$id" "$p"; break; }
    done
  done
  # their last commits' dates (the index's stamps; a file that differs from HEAD, git log's)
  local -a shas=()
  for p in "${DOCS[@]}"; do [[ -z "${com[$p]:-}" ]] || shas+=("${com[$p]}"); done
  if [[ ${#shas[@]} -gt 0 ]]; then
    while IFS=' ' read -r sha line; do [[ -z "$sha" ]] || date[$sha]="$line"; done < <(
      git -C "$FMT_SRC" log --no-walk=unsorted --format='%H %cs' "${shas[@]}" 2>/dev/null)
  fi
  for p in "${DOCS[@]}"; do
    if [[ -n "${com[$p]:-}" ]]; then line="${date[${com[$p]}]:-}"
    else line=$(git -C "$FMT_SRC" log -1 --format=%cs --no-renames -- "$p" 2>/dev/null) || line=""
    fi
    [[ -z "$line" ]] || D_UPDATED[$p]="$line"
  done
}

# --- dsm index -----------------------------------------------------------------------------

# dsm index [dir] [--rebuild] [--check] [--path]: bring the source's index current, and say what
# was read again; --rebuild from nothing; --check only says whether it is current (exit 1 when
# not); --path prints its database
_idx_cmd() {
  local t0="$EPOCHREALTIME" ms counts
  anfs_require sqlite3 "ppm install anfs/dsm: its system packages"
  _idx_usable || anfs_fail 1 "$(anfs_display "$FMT_SRC") is not the top of a git work tree: it has no index"
  if [[ "${CLI_OPT[path]:-false}" == true ]]; then printf '%s\n' "$IDX_DB"; return 0; fi
  if [[ "${CLI_OPT[check]:-false}" == true ]]; then
    _idx_state
    _idx_now || anfs_fail 1 "git status failed in $(anfs_display "$FMT_SRC")"
    if _idx_current; then
      anfs_json_on && anfs_result current? true db "$IDX_DB"
      anfs_json_on || printf '%s: current\n' "$(anfs_display "$IDX_DB")"
      return 0
    fi
    anfs_json_on && anfs_result current? false db "$IDX_DB"
    anfs_json_on || printf '%s: stale\n' "$(anfs_display "$IDX_DB")"
    return 1
  fi
  local full=""
  [[ "${CLI_OPT[rebuild]:-false}" != true ]] || full=full
  _idx_refresh "$full" || anfs_fail 1 "the index of $(anfs_display "$FMT_SRC") could not be brought current (above)"
  ms=$(( (${EPOCHREALTIME/./} - ${t0/./}) / 1000 ))
  counts=$(_idx_sql -separator ' ' "SELECT (SELECT count(*) FROM items), (SELECT count(*) FROM docs), (SELECT count(*) FROM questions), (SELECT count(*) FROM commits), (SELECT count(*) FROM events);")
  local ni nd nq nc ne
  read -r ni nd nq nc ne <<< "$counts"
  if anfs_json_on; then
    _idx_version || anfs_fail 1 "the index of $(anfs_display "$FMT_SRC") could not be read"
    anfs_result db "$IDX_DB" source "$FMT_SRC" version "$REPLY" read "${IDX_DID:-}" items# "$ni" docs# "$nd" questions# "$nq" commits# "$nc" events# "$ne" ms# "$ms"
    return 0
  fi
  printf '%s: %s items, %s documents, %s questions, %s commits, %s events\n' "$(anfs_display "$IDX_DB")" "$ni" "$nd" "$nq" "$nc" "$ne"
  if [[ -n "$IDX_DID" ]]; then printf '  read again: %s (%d ms)\n' "$IDX_DID" "$ms"
  else printf '  current (%d ms)\n' "$ms"
  fi
}

# --- dsm index show ------------------------------------------------------------------------

# dsm index show [dir] [--here]: per store (the source's, then each above it, as search reads
# them; --here its own), the index's state, read and never changed: where it is, whether it is
# current, its schema, size and rows by type, its last build's time, kind and how long it took;
# --json an array of those
_idx_show_state() {
  local -a chain=() rows=()
  local k j db cur bytes built ms kind at age json=false
  ! anfs_json_on || json=true
  if [[ "${CLI_OPT[here]:-false}" == true ]]; then CHAIN=(); else _store_chain "${FMT_PI:-}"; fi
  chain=(${CHAIN[@]+"${CHAIN[@]}"})
  [[ ${#chain[@]} -gt 0 ]] || chain=("${FMT_PI:-}")
  for k in "${!chain[@]}"; do
    j="${chain[$k]}"
    if (( k > 0 )); then
      FMT_SRC="${P_SCANON[$j]}" FMT_PI="$j"
      [[ -d "$FMT_SRC/items" ]] || continue
    fi
    local label="" sid=""
    [[ -z "$j" ]] || label="${P_NAME[$j]}" sid="${P_STORE[$j]}"
    if ! _idx_usable; then
      (( k > 0 )) && continue
      anfs_fail 1 "$(anfs_display "$FMT_SRC") is not the top of a git work tree: it has no index"
    fi
    db="$IDX_DB"
    if [[ ! -f "$db" ]]; then
      if $json; then
        _idx_q "$label"; local ql="$REPLY"; _idx_q "$sid"; local qs="$REPLY"; _idx_q "$db"
        rows+=("$(sqlite3 :memory: "SELECT json_object('store', $ql, 'store_id', $qs, 'db', $REPLY, 'exists', json('false'));")")
      else
        printf '%s  %s  no index yet (dsm index builds it)\n' "${label:-$(anfs_display "$FMT_SRC")}" "$(anfs_display "$db")"
      fi
      continue
    fi
    _idx_state
    cur=false
    if _idx_now && _idx_current; then cur=true; fi
    bytes=$(wc -c < "$db"); bytes="${bytes// /}"
    built="${IDX_M[built]:-}" ms="${IDX_M[build_ms]:-}" kind="${IDX_M[build_kind]:-}" at="${IDX_M[build_at]:-}"
    age=""
    [[ -z "$at" ]] || age=$(( EPOCHSECONDS - at ))
    local counts
    counts=$(IDX_TARGET="$db" _idx_sql -separator ' ' "SELECT (SELECT count(*) FROM items), (SELECT count(*) FROM units), (SELECT count(*) FROM docs), (SELECT count(*) FROM attachments), (SELECT count(*) FROM questions), (SELECT count(*) FROM notices), (SELECT count(*) FROM commits), (SELECT count(*) FROM events), (SELECT count(*) FROM links);" 2>/dev/null) || counts=""
    local ni nu nd na nq nn nc ne nl
    read -r ni nu nd na nq nn nc ne nl <<< "$counts"
    if $json; then
      local -a lit=()
      local v
      for v in "$label" "$sid" "$db" "$built" "$kind"; do _idx_q "$v"; lit+=("$REPLY"); done
      rows+=("$(sqlite3 :memory: "SELECT json_object('store', NULLIF(${lit[0]}, ''), 'store_id', NULLIF(${lit[1]}, ''), 'db', ${lit[2]}, 'exists', json('true'),
        'current', json('$cur'), 'bytes', ${bytes:-0}, 'schema', ${IDX_M[schema]:-0},
        'rows', json_object('item', ${ni:-0}, 'unit', ${nu:-0}, 'doc', ${nd:-0}, 'attachment', ${na:-0}, 'qa', ${nq:-0}, 'notice', ${nn:-0}, 'commit', ${nc:-0}, 'event', ${ne:-0}, 'link', ${nl:-0}),
        'built', NULLIF(${lit[3]}, ''), 'age_s', ${age:-NULL}, 'build_ms', ${ms:-NULL}, 'build_kind', NULLIF(${lit[4]}, ''));")")
      continue
    fi
    local state=stale
    ! $cur || state=current
    printf '%s  %s  %s\n' "${label:-$(anfs_display "$FMT_SRC")}" "$(anfs_display "$db")" "$state"
    printf '  rows: %s items, %s units, %s documents, %s attachments, %s questions, %s notices, %s commits, %s events, %s links\n' \
      "${ni:-?}" "${nu:-?}" "${nd:-?}" "${na:-?}" "${nq:-?}" "${nn:-?}" "${nc:-?}" "${ne:-?}" "${nl:-?}"
    local size
    if (( bytes >= 1048576 )); then size="$(( bytes / 1048576 )).$(( bytes % 1048576 * 10 / 1048576 )) MB"
    else size="$(( bytes / 1024 )) KB"
    fi
    local when="built ${built:-?}"
    if [[ -n "$at" ]]; then
      if ! declare -F anfs_ago >/dev/null; then
        # shellcheck source=/dev/null
        source "$ANFS_LIB_DIR/repo.sh"
      fi
      anfs_ago "$at" "$EPOCHSECONDS"; when+=" ($REPLY)"
    fi
    [[ -z "$ms" ]] || when+=", in $ms ms (${kind:-update})"
    printf '  %s, schema %s; %s\n' "$size" "${IDX_M[schema]:-?}" "$when"
  done
  if $json; then
    local IFS=,
    printf '[%s]\n' "${rows[*]}"
  fi
  return 0
}
