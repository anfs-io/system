#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153,SC2190 # the globals are format.sh's and dsm's (I_*, U_*, R_*, DOC_*, P_*)
# dsm's index of a source (anfs-adru2): one SQLite database per source, in dsm's cache
# ($XDG_CACHE_HOME/anfs/tools/dsm/<store id>.sqlite3), never in the repo. Git stays the single truth: the
# index holds only what can be read again from git (and the event log, through core's events.sh), so deleting it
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
# WHAT IS IN IT. Its names are the naming standard's (Rails conventions: the docs store's
# standards/naming.md; schema 20). Each row is stamped with what it came from: a file's row with
# its blob_sha (git's hash of the file as read) and commit_sha, the last commit that changed the
# file (NULL when it was read from a working tree that differs: a file not yet committed).
#
#   records      a record of a type the store keeps (records.sh): its type, kind, id, title, name,
#                created_at, updated_at, its markers and tasks, its body (FTS5); its fields in
#                the tables Quire's schemas give (schema.sh: items, documents, a kind's, their
#                lists' and maps', x_keys; the view record_fields), no front matter kept whole;
#                record_links its fields' references (what names a record, without reading every
#                record). What the fields mean is the record's tool's (wim's items and units)
#   docs         every other .md of the source: type, title, description, body (FTS5); a record's
#                attachment names its record (record_id); its front matter's unit_id: and
#                item_ids: as written (item_ids space-separated, quotes dropped), whose documents
#                dsm show finds from them
#   attachments  every file of the items' declared directory that is not an item's own: its item,
#                part and type
#                (research, review, findings, log, qa, session, ...)
#   questions    the Q&A sidecars' questions (<id>.qa.yml beside its item, FORMAT.md 2.10), each answer
#                (options and value: JSON; FTS5 over prompt and note): dsm question's rows
#   notices      the register's notices (notices/<id>.yml, FORMAT.md 2.12): id, title, summary
#                (FTS5), poster_id, state as written, when, and the whole notice as read (data:
#                JSON); notice_responses their responses (notices/<id>.qa.yml), each whole (JSON):
#                dsm notice and dsm count read the register from these (notice.sh's _nt_load)
#   repos        the project's code repos (progress counts their commits) and the source itself
#   commits      every commit of their default branches, and of their other branches (merged 0),
#                its subject in FTS5; commit_trailers every trailer of each (key, value, final:
#                in git's last paragraph; trailers.awk reads every trailer paragraph), commit_items
#                its Dsm-Item ones as progress reads them; branches and
#                branch_records the branch names that name an item (FORMAT.md 7)
#   links        the references each file makes (refs.sh's _ref_scan, in its order); bad_refs
#                a refs: entry that is none (lint's [lint: xref], read from here)
#   events       the event log's events of the scopes the project lives in (the spaces of its
#                source and repos; machine for a repo in none), one row per event id, read through
#                core's cursor (lib/anfs/events.sh: anfs_event_from from the positions
#                internal_metadata's event_cursor holds; the log's files are core's, never read
#                here: anfs-860hm)
#   record_changes  a change of a record's field, as a commit made it (elk, anfs-m8uj0 Q16 c):
#                record_id, commit_id (commits.id), field, old_value, new_value, changed_at; the
#                commits before a store's format 3 commit read through format/names3.tsv
#                (acorn Q12)
#
# FRESHNESS. Every read checks first that the index is current, cheaply: one git status of the
# source (its HEAD and what differs from it), one git for-each-ref per repo, core's
# anfs_event_cursor_current (one stat: nothing past the cursor); equal to what the index was built
# from, the rows are read as they are. Else
# only what changed is read again: the source's paths that changed between the commit indexed and
# HEAD, and those that differ from HEAD now or did then; a repo's commits since its default branch
# was indexed (all of them when it moved elsewhere: a rewrite), its other branches again when they
# changed; the event log from the cursor (from the start when the scopes changed). One transaction, guarded: a refresh that
# another finished first is thrown away and done again from what that one wrote. A failed refresh
# fails the read, saying so (dsm index --rebuild).
#
# READERS AND WRITERS (flannel, anfs-c340b). One refresher at a time: the refresh takes
# <index>.lock (anfs_lock) once it finds the index stale, waiting up to ANFS_DSM_INDEX_WAIT
# seconds for another refresher (dsmd's, a write's) to finish, then reads the index's state again
# (often current by then). The index stays in rollback (DELETE) journal mode: dsmd opens it
# read-only, which cannot open a WAL database, so a reader's read delays a refresh's commit
# (every connection busy-waits 10 s), never fails it; an index left in WAL is put back. A full
# build is made aside and copied in through SQLite's backup API (.restore), moved in only when
# that fails.

IDX_SCHEMA=21
# The records' tables, Quire's (spigot Q13)
# shellcheck source=/dev/null
source "${BASH_SOURCE[0]%/*}/schema.sh"
# What a row's field may not hold: a newline, a list's separator
IDX_NLRS=$'\n'$'\x1e'
# A cursor that reads the scopes from their start (lib/anfs/events.sh: no file named, "at" before
# every month)
IDX_EV_CURSOR0='{"v":1,"files":{},"last":"","at":"1970-01-01T00:00:00Z"}'

# --- Where, and whether -----------------------------------------------------------------------

# 0 when FMT_SRC can be indexed: the source is the top of a git work tree. IDX_DB: its database: <store id>.sqlite3 for a docs store's own clone (its
# store.yml's id: anfs-49apq, spigot), <label>.sqlite3 for one with no id yet, else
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
  IDX_DB="$ANFS_DSM_CACHE_HOME/$name.sqlite3"
  # the source is a work tree's top: checked once, when its index is made (internal_metadata's top)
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
# its hash part into IDX_VHASH: source_head, then a hash of what differed from it (source_dirty), of
# the repos' branches the items' progress is derived from and of the record types kept (a tool's
# cache under the version is not kept across a change of the kinds register). From <row> (_IDX_VERSION_SQL's keys,
# head, dirty and refs) when given, else read from the index (brought current first: _idx_ready)
_IDX_VERSION_SQL="SELECT json_object('head', (SELECT value FROM internal_metadata WHERE key = 'source_head'),
  'dirty', (SELECT value FROM internal_metadata WHERE key = 'source_dirty'),
  'types', (SELECT value FROM internal_metadata WHERE key = 'types'),
  'refs', (SELECT coalesce(group_concat(default_branch_sha || ' ' || git_refs, char(10)), '') FROM (SELECT * FROM repos ORDER BY path)));"
_idx_version() {
  local row="${1:-}" head
  [[ -n "$row" ]] || row=$(_idx_sql "$_IDX_VERSION_SQL") || return 1
  IDX_VHASH=$(jq -r '[.dirty, .refs, .types] | map(. // "") | join("\n")' <<< "$row" | git hash-object --stdin) || return 1
  IDX_VHASH="${IDX_VHASH:0:12}"
  head=$(jq -r '.head // ""' <<< "$row")
  REPLY="$head:$IDX_VHASH"
}

# SQL of <column>'s value on one line: its backslashes doubled, its newlines \n (printf %b's)
_idx_nl() { printf '%s' "replace(replace($1, '\\', '\\\\'), char(10), '\\n')"; }

# <text> as an SQL string literal into REPLY
_idx_q() { REPLY="'${1//\'/\'\'}'"; }

# sqlite3 with what every connection of dsm's to an index has (_idx_sqlite <options> <db> [sql]):
# busy waits up to 10 s; a WAL's files kept when it closes (persist_wal, .filectrl's answer
# silenced), for an index left in WAL until its next refresh puts it back
_IDX_SQLITE_CMDS=(-cmd '.timeout 10000' -cmd '.output /dev/null' -cmd '.filectrl persist_wal 1' -cmd '.output')
_idx_sqlite() { sqlite3 "${_IDX_SQLITE_CMDS[@]}" "$@"; }

# The lines that keep an ATTACHed index's WAL files (_idx_sqlite's persist_wal, for schema <s>)
_idx_attach_persist() { printf '.output /dev/null\n.filectrl --schema %s persist_wal 1\n.output\n' "$1"; }

# sqlite3 on the index (or <db>), the script on stdin: busy waits up to 10 s, stops at the first
# error
_idx_sql() { _idx_sqlite -batch -bail "${IDX_TARGET:-$IDX_DB}" "$@"; }

# --- The schema -------------------------------------------------------------------------------

# shellcheck disable=SC2016
IDX_SCHEMA_SQL='
PRAGMA journal_mode=DELETE;
CREATE TABLE internal_metadata(key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE docs(id INTEGER PRIMARY KEY, path TEXT UNIQUE, record_id TEXT, type TEXT, title TEXT,
  description TEXT, body TEXT, blob_sha TEXT, commit_sha TEXT, unit_id TEXT, item_ids TEXT, doc_id TEXT, name TEXT,
  kind TEXT, typed INTEGER, att_id TEXT, att_kind TEXT, d_title TEXT, d_desc TEXT, d_date TEXT, d_status TEXT,
  d_unit TEXT, d_items TEXT, d_decisions TEXT, d_supersedes TEXT, d_supby TEXT, d_gen TEXT, d_verified TEXT,
  d_tags TEXT, d_fm TEXT);
CREATE TABLE doc_links(path TEXT, target TEXT);
CREATE INDEX index_doc_links_on_path ON doc_links(path);
CREATE INDEX index_doc_links_on_target ON doc_links(target);
CREATE INDEX index_docs_on_doc_id ON docs(doc_id);
CREATE INDEX index_docs_on_name ON docs(name);
CREATE TABLE attachments(path TEXT PRIMARY KEY, record_id TEXT, part TEXT, type TEXT, blob_sha TEXT, commit_sha TEXT);
CREATE INDEX index_attachments_on_record_id ON attachments(record_id);
CREATE TABLE questions(id INTEGER PRIMARY KEY, path TEXT, position INTEGER, record_id TEXT, round INTEGER, label TEXT,
  prompt TEXT, kind TEXT, options TEXT, state TEXT, value TEXT, note TEXT, asked_by TEXT, session_id TEXT,
  asked_at TEXT, answered_by TEXT, answered_at TEXT, blob_sha TEXT, commit_sha TEXT, UNIQUE(path, position));
CREATE INDEX index_questions_on_record_id ON questions(record_id);
CREATE TABLE notices(path TEXT UNIQUE, id TEXT, title TEXT, summary TEXT, poster_id TEXT,
  state TEXT, posted_at TEXT, superseded_id TEXT, expires_on TEXT, data TEXT, blob_sha TEXT, commit_sha TEXT);
CREATE INDEX index_notices_on_id ON notices(id);
CREATE TABLE notice_responses(path TEXT PRIMARY KEY, notice_id TEXT, data TEXT, blob_sha TEXT, commit_sha TEXT);
CREATE TABLE repos(path TEXT PRIMARY KEY, position INTEGER, name TEXT, common_dir TEXT, counted INTEGER,
  default_branch TEXT, default_branch_sha TEXT, git_refs TEXT);
CREATE TABLE commits(id INTEGER PRIMARY KEY, repo_path TEXT, sha TEXT, short_sha TEXT, merged INTEGER, position INTEGER,
  committed_at INTEGER, author TEXT, subject TEXT, UNIQUE(repo_path, sha));
CREATE TABLE commit_items(repo_path TEXT, commit_sha TEXT, position INTEGER, record_id TEXT, kind TEXT,
  PRIMARY KEY(repo_path, commit_sha, position));
CREATE INDEX index_commit_items_on_record_id ON commit_items(record_id);
CREATE TABLE commit_trailers(repo_path TEXT, commit_sha TEXT, position INTEGER, key TEXT, value TEXT, final INTEGER,
  PRIMARY KEY(repo_path, commit_sha, position));
CREATE INDEX index_commit_trailers_on_key_and_value ON commit_trailers(key COLLATE NOCASE, value);
CREATE TABLE branches(repo_path TEXT, position INTEGER, name TEXT, sha TEXT, PRIMARY KEY(repo_path, name));
CREATE TABLE branch_records(repo_path TEXT, branch_name TEXT, position INTEGER, record_id TEXT,
  PRIMARY KEY(repo_path, branch_name, position));
CREATE TABLE events(id TEXT PRIMARY KEY, time TEXT, type TEXT, subject TEXT, source TEXT,
  actor TEXT, spacepath TEXT, severity TEXT, data TEXT);
CREATE TABLE links(path TEXT, line INTEGER, via TEXT, store_id TEXT, target_id TEXT);
CREATE TABLE bad_refs(path TEXT, line INTEGER, text TEXT);
CREATE INDEX index_bad_refs_on_path ON bad_refs(path);
CREATE INDEX index_links_on_target_id ON links(target_id);
CREATE INDEX index_links_on_path ON links(path);
CREATE INDEX index_events_on_time ON events(time);
CREATE VIRTUAL TABLE docs_fts USING fts5(title, body, content=docs, content_rowid=id);
CREATE VIRTUAL TABLE questions_fts USING fts5(prompt, note, content=questions, content_rowid=id);
CREATE VIRTUAL TABLE notices_fts USING fts5(title, summary, content=notices, content_rowid=rowid);
CREATE VIRTUAL TABLE commits_fts USING fts5(subject, content=commits, content_rowid=id);
CREATE TABLE records(path TEXT UNIQUE, type TEXT, kind TEXT, id TEXT, title TEXT, name TEXT,
  created_at TEXT, updated_at TEXT, markers TEXT, done_tasks_count INTEGER, tasks_count INTEGER,
  body TEXT, names TEXT, blob_sha TEXT, commit_sha TEXT);
CREATE INDEX index_records_on_kind ON records(kind);
CREATE INDEX index_records_on_id_and_path ON records(id, path);
CREATE INDEX index_records_on_type_and_id ON records(type, id);
CREATE INDEX index_records_on_name ON records(name);
CREATE TABLE record_links(path TEXT, field TEXT, position INTEGER, target_id TEXT);
CREATE INDEX index_record_links_on_path ON record_links(path);
CREATE INDEX index_record_links_on_target_id ON record_links(target_id);
CREATE VIRTUAL TABLE records_fts USING fts5(title, body, names, content=records, content_rowid=rowid);
CREATE TABLE record_changes(id INTEGER PRIMARY KEY, record_id TEXT, commit_id INTEGER, field TEXT,
  old_value TEXT, new_value TEXT, changed_at TEXT);
CREATE INDEX index_record_changes_on_record_id ON record_changes(record_id);
'
# The FTS5 tables follow their tables (rows are deleted and inserted, never updated)
_idx_fts_triggers() {
  local t cols c new old
  local rid
  for t in "records:rowid:title body names" "docs:id:title body" "questions:id:prompt note" "notices:rowid:title summary" "commits:id:subject"; do
    cols="${t#*:}" t="${t%%:*}" rid="${cols%%:*}" cols="${cols#*:}" new="" old=""
    for c in $cols; do new+=", new.$c"; old+=", old.$c"; done
    printf 'CREATE TRIGGER %s_ai AFTER INSERT ON %s BEGIN INSERT INTO %s_fts(rowid, %s) VALUES (new.%s%s); END;\n' \
      "$t" "$t" "$t" "${cols// /, }" "$rid" "$new"
    printf "CREATE TRIGGER %s_ad AFTER DELETE ON %s BEGIN INSERT INTO %s_fts(%s_fts, rowid, %s) VALUES ('delete', old.%s%s); END;\n" \
      "$t" "$t" "$t" "$t" "${cols// /, }" "$rid" "$old"
  done
}

# --- What the index was built from, and what is there now --------------------------------------

# The index's state into IDX_M[key] (internal_metadata) and, per repo path, IDX_RSHA (its default branch's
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
    _idx_sql -separator "$US" "SELECT key, $(_idx_nl value) FROM internal_metadata UNION ALL SELECT 'journal_mode', journal_mode FROM pragma_journal_mode;" 2>/dev/null)
  [[ "${IDX_M[schema_version]:-}" == "$IDX_SCHEMA" ]] || return 0
  # the links (a bare old id is one when its prefix is a store's here): read again when the
  # stores' prefixes changed
  _ref_prefixes
  [[ "${IDX_M[prefixes]:-}" == "$REPLY" ]] || { anfs_debug "index: the stores' prefixes changed"; return 0; }
  # the commits' items: read again when the map of those from before dsm changed
  _idx_map_key
  [[ "${IDX_M[map]:-}" == "$REPLY" ]] || { anfs_debug "index: the commits' map changed"; return 0; }
  # the records: read again when the record types dsm keeps changed (a tool installed or
  # removed that declares one, or its declaration changed: the kinds register)
  _idx_types_key
  [[ "${IDX_M[types]:-}" == "$REPLY" ]] || { anfs_debug "index: the record types changed"; return 0; }
  while IFS="$US" read -r p d r; do
    IDX_RSHA[$p]="$d"
    printf -v "IDX_ROREFS[$p]" '%b' "$r"
  done < <(_idx_sql -separator "$US" "SELECT path, default_branch_sha, $(_idx_nl git_refs) FROM repos;" 2>/dev/null)
  IDX_OK=true
}

# The store's map of commits (DSM_MAP_FILE) as the index keeps it, into REPLY: its blob, "" none
_idx_map_key() {
  REPLY=""
  [[ -f "$FMT_SRC/$DSM_MAP_FILE" ]] || return 0
  REPLY=$(git -C "$FMT_SRC" hash-object -- "$DSM_MAP_FILE" 2>/dev/null) || REPLY=""
}

# The record types dsm keeps (records.sh, from the kinds register) as the index keeps them, into
# REPLY: a line each, its name, directory, glob, place, id rule, links and name fields
_idx_types_key() {
  local t
  _rec_types
  REPLY=""
  for t in "${REC_TYPES[@]}"; do
    REPLY+="$t ${REC_DIR[$t]} ${REC_GLOB[$t]} ${REC_PLACE[$t]} ${REC_IDRULE[$t]} ${REC_LINKS[$t]} ${REC_AFIELDS[$t]} ${REC_QUIRE[$t]:-}"$'\n'
  done
  # and the schemas the records' tables are made from (schema.sh): each one's address, path and
  # content hash, and the tables' key
  local k="$REPLY" a
  _idx_schema_key
  k+="schemas $REPLY"$'\n'
  for a in "${SCH_SET[@]}"; do k+="schema $a ${SCH_DIR[$a]} ${SCH_HASH[$a]}"$'\n'; done
  REPLY="$k"
}

# The records' times, once the commits are in: updated_at the last commit that changed the file,
# a created_at the front matter does not give its first commit's (rc_first: the records read
# now), as ISO 8601 in UTC
_idx_times_script() {
  local iso="strftime('%Y-%m-%dT%H:%M:%SZ', c.committed_at, 'unixepoch')"
  printf 'CREATE TEMP TABLE IF NOT EXISTS rc_first(path, sha);\n'
  printf "UPDATE records SET updated_at = (SELECT %s FROM commits c WHERE c.sha = records.commit_sha LIMIT 1) WHERE updated_at IS NULL AND commit_sha IS NOT NULL;\n" "$iso"
  printf "UPDATE records SET created_at = (SELECT %s FROM rc_first f JOIN commits c ON c.sha = f.sha WHERE f.path = records.path LIMIT 1) WHERE created_at IS NULL AND path IN (SELECT path FROM rc_first);\n" "$iso"
  printf 'DELETE FROM rc_first;\n'
}

# What the index is built from now, into IDX_NOW_*:
#   SRC_HEAD (the source's HEAD, "" before its first commit) and SRC_DIRTY (its paths that differ
#   from HEAD, each "<blob> <path>" (a deleted one's blob "-"), sorted; one git status)
#   the repos: IDX_R (paths, in order), IDX_RLABEL IDX_RCOMMON IDX_RCOUNTS IDX_RDEF (the branch
#   their merged commits are on, or HEAD) IDX_RDEFSHA IDX_RREFS (for-each-ref's lines); the
#   source is the last, counts 0
#   IDX_SCOPES (the event log's scopes)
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
# repos are those (internal_metadata's repos), so a read runs one git per repo: for-each-ref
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
# of each repo, machine for one in no space; IDX_SCOPES (space-separated)
_idx_now_events() {
  local d id
  local -A seen=()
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
  return 0
}

# Core's event log (lib/anfs/events.sh) read from IDX_SCOPES: its scope directories as
# ANFS_EVENT_DIRS (core's, its ANFS_EVENT_HOME)
_idx_ev_scopes() {
  local id
  if ! declare -F anfs_event_cursor_current >/dev/null; then
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/events.sh" || return 1
  fi
  ANFS_EVENT_DIRS=() ANFS_EVENT_EVERY=false
  for id in $IDX_SCOPES; do ANFS_EVENT_DIRS+=("$ANFS_EVENT_HOME/$id"); done
}

# 0 when the event log holds nothing past the index's cursor (core's check: one stat)
_idx_ev_current() {
  [[ -n "${IDX_M[event_cursor]:-}" && "${IDX_M[scopes]-x}" == "$IDX_SCOPES" ]] || return 1
  _idx_ev_scopes || return 1
  anfs_event_cursor_current /dev/stdin <<< "${IDX_M[event_cursor]}"
}

# 0 when the index is what it would be built from now (after _idx_state and _idx_now)
_idx_current() {
  local r
  $IDX_OK || { anfs_debug "index: none of schema $IDX_SCHEMA"; return 1; }
  [[ "${IDX_M[source_head]:-}" == "$IDX_NOW_HEAD" ]] || { anfs_debug "index: the source's HEAD moved"; return 1; }
  # record_changes read up to HEAD (an index made before they were: filled at its next read)
  [[ "${IDX_M[changes_head]-x}" == "$IDX_NOW_HEAD" ]] || { anfs_debug "index: the records' changes not read to HEAD"; return 1; }
  [[ "${IDX_M[source_dirty]:-}" == "$IDX_NOW_DIRTY" ]] || { anfs_debug "index: the source's working tree changed"; return 1; }
  [[ "${IDX_M[repos_key]:-}" == "$IDX_NOW_REPOS_KEY" && "${IDX_M[repo_paths]:-}" == "${IDX_R[*]}" ]] ||
    { anfs_debug "index: the project's repos changed"; return 1; }
  for r in "${IDX_R[@]}"; do
    [[ -n "${IDX_RSHA[$r]+x}" && "${IDX_RSHA[$r]}" == "${IDX_RDEFSHA[$r]}" && "${IDX_ROREFS[$r]}" == "${IDX_RREFS[$r]}" ]] ||
      { anfs_debug "index: $r's branches moved"; return 1; }
  done
  _idx_ev_current || { anfs_debug "index: the event log grew"; return 1; }
}

# --- Bringing it current ------------------------------------------------------------------------

# Bring the index current: nothing when it is; else what changed, in one transaction (a full
# build when there is none, its schema is another, or <full> is given: made aside, then moved in).
# IDX_DID: what was read again ("" nothing), for dsm index; IDX_UNCHANGED=1: nothing was (IDX_M,
# the generation among it, is the index's still). 1 when it could not be (sqlite3 or
# git failed: the reason on stderr)
_idx_refresh() {
  local rc=0 IDX_LOCK=""
  _idx_refresh_locked "$@" || rc=$?
  if [[ -n "$IDX_LOCK" ]]; then
    anfs_unlock "$IDX_LOCK"
    _IDX_HELD="${_IDX_HELD/$'\n'"$IDX_LOCK"/}"
  fi
  return "$rc"
}

# _idx_refresh's work: a stale index is brought current under <index>.lock (one refresher at a
# time: IDX_LOCK, taken once it is found stale; its state read again once taken), so concurrent
# refreshers (dsmd's, a write's, a read's) wait for each other instead of racing the guard
_idx_refresh_locked() {
  local full="${1:-}" _try t0="$EPOCHREALTIME" kind ms wait="${ANFS_DSM_INDEX_WAIT:-120}"
  IDX_DID="" IDX_UNCHANGED=""
  [[ "$wait" =~ ^[0-9]+$ ]] || { anfs_warn "ANFS_DSM_INDEX_WAIT=$wait: a number of seconds"; wait=120; }
  mkdir -p "$ANFS_DSM_CACHE_HOME" || return 1
  for _try in 1 2 3; do
    _idx_state
    [[ -z "$full" ]] || IDX_OK=false
    _idx_now || return 1
    ! _idx_current || { IDX_UNCHANGED=1; return 0; }
    # its tables are the schemas' (spigot Q13): none without them (the catalog's, schema/catalog.sh)
    _idx_schema_spec 2>/dev/null ||
      anfs_fail 69 "the index of $(anfs_display "$FMT_SRC"): its records' tables are the schemas': ${DSM_SCHEMA_WHY:-the schemas could not be read}"
    # (a refresh of the same index within one, this process's: under its lock already)
    if [[ -z "$IDX_LOCK" && "${_IDX_HELD:-}"$'\n' != *$'\n'"$IDX_DB.lock"$'\n'* ]]; then
      anfs_lock "$IDX_DB.lock" $(( wait * 10 + 1 )) || {
        anfs_warn "the index of $(anfs_display "$FMT_SRC") is being brought current by another process (${_ANFS_LOCK_WHY:-locked}, waited ${wait}s)"
        return 1
      }
      IDX_LOCK="$IDX_DB.lock" _IDX_HELD+=$'\n'"$IDX_DB.lock"
      # another refresher may have brought it current meanwhile: its state again
      continue
    fi
    kind=update
    $IDX_OK || kind=full
    if _idx_apply; then
      # how long it took (dsm index show): kept beside what it was built from, which this does
      # not change
      ms=$(( (${EPOCHREALTIME/./} - ${t0/./}) / 1000 ))
      _idx_sql "INSERT OR REPLACE INTO internal_metadata VALUES ('build_ms', '$ms'), ('build_kind', '$kind');" 2>/dev/null || true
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
  # the script is stdout here: a warning as a JSON line (ANFS_JSON, the ui's calls) would be a line
  # of it (sqlite's "unrecognized token: {"); while it is written they are text, on stderr
  local json="${ANFS_JSON-}" json_set="${ANFS_JSON+x}"
  ANFS_JSON=""
  {
    printf '.bail on\n.timeout 10000\n'
    if ! $IDX_OK; then
      IDX_TARGET="$tmp/new.sqlite3"
      printf '%s\n' "$IDX_SCHEMA_SQL"
      _idx_schema_spec || printf '.exit 1\n'
      _idx_schema_ddl
      _idx_fts_triggers
      _idx_q "$IDX_SCHEMA"; printf "INSERT INTO internal_metadata VALUES ('schema_version', %s);\n" "$REPLY"
      _idx_q "$FMT_SRC"; printf "INSERT INTO internal_metadata VALUES ('top', %s);\n" "$REPLY"
      printf 'BEGIN IMMEDIATE;\n'
    else
      printf 'BEGIN IMMEDIATE;\n'
      # the guard: what this was worked out from is still what is there
      _idx_q "${IDX_M[generation]:-}"
      printf "CREATE TEMP TABLE guard(x CHECK (x = 0));\nINSERT INTO guard SELECT 1 WHERE (SELECT value FROM internal_metadata WHERE key = 'generation') IS NOT %s;\n" "$REPLY"
    fi
    _idx_src_script
    _idx_repos_script
    _idx_times_script
    _idx_changes_script
    _idx_events_script
    local k v
    for k in source_head source_dirty repos_key repo_paths repo_list scopes event_cursor prefixes map types changes_head built_at generation; do
      case "$k" in
        prefixes) _ref_prefixes; v="$REPLY" ;;
        map) _idx_map_key; v="$REPLY" ;;
        types) _idx_types_key; v="$REPLY" ;;
        source_head) v="$IDX_NOW_HEAD" ;;
        changes_head) v="${IDX_CHG_HEAD-$IDX_NOW_HEAD}" ;;
        source_dirty) v="$IDX_NOW_DIRTY" ;;
        repos_key) v="$IDX_NOW_REPOS_KEY" ;;
        repo_paths) v="${IDX_R[*]}" ;;
        repo_list) v=$(for r in "${IDX_R[@]}"; do [[ "${IDX_RCOUNTS[$r]}" != 1 ]] || printf '%s\t%s\t%s\n' "$r" "${IDX_RLABEL[$r]}" "${IDX_RCOMMON[$r]}"; done) ;;
        scopes) v="$IDX_SCOPES" ;;
        event_cursor) v="$IDX_EV_CURSOR" ;;
        # built_at: when the index was brought current (every change of it), what a read's version says
        built_at) _iso "${EPOCHSECONDS}"; v="$REPLY" ;;
        generation) v="$gen" ;;
      esac
      _idx_q "$v"; printf "INSERT OR REPLACE INTO internal_metadata VALUES ('%s', %s);\n" "$k" "$REPLY"
    done
    printf 'COMMIT;\n'
  } > "$script" || rc=1
  if [[ -n "$json_set" ]]; then ANFS_JSON="$json"; else unset ANFS_JSON; fi
  if (( rc == 0 )); then
    if ! (cd "$tmp" && _idx_sql < "$script") >"$tmp/out" 2>&1; then
      if grep -q 'CHECK constraint failed' "$tmp/out"; then IDX_RACED=1
      else anfs_warn "dsm index: $(head -3 "$tmp/out")"
      fi
      rc=1
    elif [[ -n "$IDX_TARGET" ]]; then
      _idx_install "$IDX_TARGET" || rc=1
    fi
  fi
  IDX_TARGET_WAS="$IDX_TARGET" IDX_TARGET=""
  rm -rf -- "$tmp"
  # the index in rollback (DELETE) journal mode, never WAL: dsmd's read-only connection cannot
  # open a WAL index (flannel; an index a dsm of 2026-12-31 left in WAL is put back)
  [[ "$rc" != 0 || ( -z "$IDX_TARGET_WAS" && "${IDX_M[journal_mode]:-delete}" == delete ) ]] || _idx_journal
  return "$rc"
}

# The full build <new> made the index: copied into the one there through SQLite's backup API
# (.restore: a reader holding the old one reads on, the WAL's files are its own), else, when there
# is none (or it is no database), moved into its place with no WAL files beside it
_idx_install() {
  local new="$1" out
  if [[ -s "$IDX_DB" ]]; then
    _idx_journal
    _idx_q "$new"
    if out=$(IDX_TARGET="" _idx_sql ".restore $REPLY" 2>&1); then return 0; fi
    anfs_warn "dsm index: the new index could not be copied in ($(head -1 <<< "$out")): it replaces the file"
  fi
  rm -f -- "$IDX_DB-wal" "$IDX_DB-shm" "$IDX_DB-journal"
  mv -f -- "$new" "$IDX_DB"
}

# The index in rollback (DELETE) journal mode: one left in WAL is put back (kept in the file)
_idx_journal() {
  local mode
  mode=$(IDX_TARGET="" _idx_sql "SELECT journal_mode FROM pragma_journal_mode;" 2>/dev/null) || return 0
  [[ "$mode" != delete ]] || return 0
  IDX_TARGET="" _idx_sql "PRAGMA journal_mode=DELETE;" >/dev/null 2>&1 ||
    anfs_debug "index: still in $mode mode (another holds it): the next refresh tries again"
}

# What a path of the source is to the index: item (an item's own file), unit (a unit's), qa (a
# Q&A sidecar), attachment (any other file of the items' declared directory, REC_IDIR), notice (notices/<id>.yml), notice_qa (its
# responses, notices/<id>.qa.yml), doc (any other .md), into REPLY ("" none)
_idx_kind() {
  local p="$1" base="${1##*/}" rd="$DSM_RECORDS_DIR"
  REPLY=""
  if [[ "$p" == "$rd"/* ]]; then
    # records/ (FORMAT.md 1): a record, a notice (<id>.yml) and its responses or a record's
    # questions (<id>.qa.yml: a notice's when <id>.yml is beside it), the rest a record's attachments
    case "${p#"$rd"/}" in
      */*) REPLY=attachment ;;
      *.qa.yml) if [[ -f "$FMT_SRC/$rd/${base%.qa.yml}.yml" ]]; then REPLY=notice_qa; else REPLY=qa; fi ;;
      *.yml) REPLY=notice ;;
      *.md) if [[ "${base%.md}" == *.* ]]; then REPLY=attachment
            elif _rec_type_of "$p"; then REPLY=record
            else REPLY=doc; fi ;;
      *) REPLY=attachment ;;
    esac
    return 0
  fi
  if _rec_old_layout; then
    # a store before format 4 (read for dsm migrate): its records wherever they are, by their front
    # matter; notices/<id>.yml and <id>.qa.yml beside a record or a notice
    case "$p" in
      notices/*.qa.yml) REPLY=notice_qa ;;
      notices/*.yml) REPLY=notice ;;
      */*.qa.yml) REPLY=qa ;;
      */*/*/*) [[ "$p" != *.md ]] || REPLY=doc ;;
      *.md) if [[ "${base%.md}" == *.* ]]; then REPLY=attachment
            elif _rec_type_of "$p"; then REPLY=record
            else REPLY=doc; fi ;;
    esac
    return 0
  fi
  case "$p" in
    *.md) REPLY=doc ;;
  esac
}

# The source's part of the script: the paths read again (all of them in a full build), their
# rows deleted, then those that are files read into their tables
_idx_src_script() {
  local old="${IDX_M[source_head]:-}" p line full=false
  local -a paths=() reread=() docs=() atts=() qas=() notices=() nqas=() recs=()
  local -A seen=()
  $IDX_OK || full=true
  if ! $full && [[ -n "$old" ]] && ! git -C "$FMT_SRC" cat-file -e "$old^{commit}" 2>/dev/null; then full=true; fi
  IDX_FULL="$full"
  if $full; then
    _idx_schema_spec || printf '.exit 1\n'
    _idx_schema_deletes all
    printf 'DELETE FROM records; DELETE FROM record_links;\n'
    printf 'DELETE FROM docs; DELETE FROM doc_links; DELETE FROM attachments; DELETE FROM questions; DELETE FROM notices; DELETE FROM notice_responses; DELETE FROM links; DELETE FROM bad_refs;\n'
    mapfile -d '' -t paths < <(git -C "$FMT_SRC" -c core.quotepath=off ls-files -z --cached --others --exclude-standard 2>/dev/null)
  else
    if [[ -n "$IDX_NOW_HEAD" && "$old" != "$IDX_NOW_HEAD" ]]; then
      if [[ -n "$old" ]]; then
        mapfile -d '' -t paths < <(git -C "$FMT_SRC" -c core.quotepath=off diff --name-only -z --no-renames "$old" "$IDX_NOW_HEAD" 2>/dev/null)
      else
        mapfile -d '' -t paths < <(git -C "$FMT_SRC" -c core.quotepath=off ls-tree -r -z --name-only "$IDX_NOW_HEAD" 2>/dev/null)
      fi
    fi
    while IFS= read -r line; do [[ -z "$line" ]] || paths+=("${line#* }"); done <<< "${IDX_M[source_dirty]:-}"$'\n'"$IDX_NOW_DIRTY"
  fi
  # the records' front matter's type and kind, read at once (records.sh's _rec_classify)
  # (every .md: a kind the store's schemas declare is a record wherever it is, 1o6wghg85q)
  local -a rps=()
  for p in "${paths[@]}"; do [[ -z "$p" || "$p" != *.md ]] || rps+=("$p"); done
  _rec_forget "${rps[@]}"
  [[ ${#rps[@]} -eq 0 ]] || _rec_classify "${rps[@]}"
  for p in "${paths[@]}"; do
    [[ -n "$p" && -z "${seen[$p]:-}" ]] || continue
    seen[$p]=1
    # a record of a type the store keeps (records.sh's _rec_type_of: its declaration's files)
    # or of a kind the store's schemas declare, whichever tool (or none) writes it (_rec_declared:
    # its rows beside its document's, 1o6wghg85q)
    local isrec=false
    if _rec_type_of "$p" || _rec_declared "$p"; then
      isrec=true
      [[ ! -f "$FMT_SRC/$p" ]] || recs+=("$p")
    fi
    _idx_kind "$p"
    if [[ -z "$REPLY" ]]; then $isrec && reread+=("$p"); continue; fi
    reread+=("$p")
    [[ -f "$FMT_SRC/$p" ]] || continue
    case "$REPLY" in
      qa) qas+=("$p") atts+=("$p") ;;
      attachment) atts+=("$p"); [[ "$p" != *.md ]] || docs+=("$p") ;;
      doc) docs+=("$p") ;;
      notice) notices+=("$p") ;;
      notice_qa) nqas+=("$p") ;;
    esac
  done
  [[ ${#reread[@]} -gt 0 ]] || return 0
  declare -gA IDX_BLOB=() IDX_COMMIT=() IDX_KNOWN=() IDX_FIRST=()
  IDX_DID+="${IDX_DID:+, }${#reread[@]} file$( (( ${#reread[@]} == 1 )) || echo s)"
  # the paths read again: their old rows go
  printf '%s\n' "${reread[@]}" > "$IDX_TMP/paths"
  printf "CREATE TEMP TABLE chg(path TEXT PRIMARY KEY);\n.import --ascii '%s' chg\n" "$IDX_TMP/paths" | _idx_ascii_rs $'\n'
  # a record's fields' rows go before its row
  _idx_schema_spec || printf '.exit 1\n'
  _idx_schema_deletes
  printf 'DELETE FROM records WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM record_links WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM docs WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM doc_links WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM attachments WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM questions WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM notices WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM notice_responses WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM links WHERE path IN (SELECT path FROM chg);\n'
  printf 'DELETE FROM bad_refs WHERE path IN (SELECT path FROM chg);\n'
  _idx_stamps "$full" "${recs[@]}" "${docs[@]}" "${atts[@]}" "${notices[@]}" "${nqas[@]}"
  [[ ${#recs[@]} -eq 0 ]] || _idx_records_script "${recs[@]}"
  [[ ${#docs[@]} -eq 0 ]] || _idx_docs_script "${docs[@]}"
  _idx_doc_links_script "${recs[@]}" "${docs[@]}"
  [[ ${#atts[@]} -eq 0 ]] || _idx_atts_script "${atts[@]}"
  [[ ${#qas[@]} -eq 0 ]] || _idx_qa_script "${qas[@]}"
  [[ ${#notices[@]} -eq 0 ]] || _idx_notices_script "${notices[@]}"
  [[ ${#nqas[@]} -eq 0 ]] || _idx_notice_qa_script "${nqas[@]}"
  _idx_links_script -- "${recs[@]}" "${docs[@]}"
}

# The references the files make (refs.sh's _ref_scan: front matter refs:, ids in prose, links to
# records' files), into links: <file>... (absolute) -- <path>... (relative to the source)
_idx_links_script() {
  local p rec file ln via q t
  local -a abs=()
  while [[ $# -gt 0 && "$1" != -- ]]; do abs+=("$1"); shift; done
  [[ "${1:-}" != -- ]] || shift
  # (a document of a declared kind is in both lists, a record and a document: its links once)
  local -A seen=()
  for p in "$@"; do
    [[ "$p" == *.md && -z "${seen[$p]:-}" ]] || continue
    seen[$p]=1 abs+=("$FMT_SRC/$p")
  done
  [[ ${#abs[@]} -gt 0 ]] || return 0
  # a refs: entry that is no reference (store "!"): bad_refs', for lint. Every reference, whatever
  # a caller asked of _ref_scan (lint's REF_SCAN_PFX, _REF_SCAN_NOLINKS). A scan that fails stops
  # the build (its script exits) rather than lose the links
  if ! { unset REF_SCAN_PFX _REF_SCAN_NOLINKS; _ref_scan "${FMT_PI:-}" "$FMT_SRC" "${abs[@]}"; } | while IFS="$US" read -r file ln via q t; do
    rec="${file#"$FMT_SRC"/}$US$ln$US$via$US$q$US$t"
    printf '%s\n' "${rec//[$IDX_NLRS]/ }"
  done > "$IDX_TMP/links"; then
    anfs_warn "dsm index: the references could not be read"
    printf '.exit 1\n'
  fi
  printf "CREATE TEMP TABLE ln_in(path, line, via, store, target);\n.import --ascii '%s' ln_in\n" "$IDX_TMP/links" | _idx_ascii_rs $'\n'
  printf "INSERT INTO links(path, line, via, store_id, target_id) SELECT path, CAST(line AS INTEGER), via, store, target FROM ln_in WHERE store IS NOT '!' ORDER BY rowid;\n"
  printf "INSERT INTO bad_refs(path, line, text) SELECT path, CAST(line AS INTEGER), target FROM ln_in WHERE store = '!' ORDER BY rowid;\nDROP TABLE ln_in;\n"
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
  local full="$1" p line c="" old="${IDX_M[source_head]:-}"
  shift
  local -a files=("$@") hash=()
  [[ ${#files[@]} -gt 0 ]] || return 0
  mapfile -t hash < <(printf '%s\n' "${files[@]}" | git -C "$FMT_SRC" hash-object --stdin-paths 2>/dev/null)
  for p in "${!files[@]}"; do IDX_BLOB[${files[$p]}]="${hash[$p]:-}"; done
  [[ -n "$IDX_NOW_HEAD" ]] || return 0
  local -A dirty=() want=()
  while IFS= read -r line; do [[ -z "$line" ]] || dirty[${line#* }]=1; done <<< "$IDX_NOW_DIRTY"
  local -A firstonly=()
  for p in "${files[@]}"; do
    # a file that differs from HEAD has no last commit, but its first (a created_at none gives)
    [[ -z "${dirty[$p]:-}" ]] || { want[$p]=1 firstonly[$p]=1; continue; }
    [[ -z "${IDX_COMMIT[$p]+x}" ]] || continue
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
      [[ -n "$line" && -n "${want[$line]:-}" ]] || continue
      # the oldest commit naming it (the log is newest first): its first, in a full build
      IDX_FIRST[$line]="$c"
      [[ -z "${IDX_COMMIT[$line]:-}" && -z "${firstonly[$line]:-}" ]] || continue
      IDX_COMMIT[$line]="$c"
    done < <(git -C "$FMT_SRC" -c core.quotepath=off log --format=$'\x01%H' --name-only --no-renames "$range" 2>/dev/null)
  fi
  for p in "${!want[@]}"; do
    [[ -z "${IDX_COMMIT[$p]:-}" && -z "${firstonly[$p]:-}" ]] || continue
    IDX_COMMIT[$p]=$(git -C "$FMT_SRC" log -1 --format=%H "$IDX_NOW_HEAD" -- "$p" 2>/dev/null) || IDX_COMMIT[$p]=""
  done
  # since the commit indexed, a file's first commit is further back: the commit that added it
  # (one log over the files' paths; the oldest one, when it was added again)
  if [[ "$full" != true && -n "$old" ]]; then
    local -a fp=("${!want[@]}")
    IDX_FIRST=()
    while IFS= read -r line; do
      if [[ "$line" == $'\x01'* ]]; then c="${line#$'\x01'}"; continue; fi
      [[ -z "$line" || -z "${want[$line]:-}" ]] || IDX_FIRST[$line]="$c"
    done < <(git -C "$FMT_SRC" -c core.quotepath=off log --format=$'\x01%H' --name-only --no-renames --diff-filter=A "$IDX_NOW_HEAD" -- "${fp[@]}" 2>/dev/null)
  fi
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

# The documents <path>...: type (their kind: the front matter's, else the one an attachment's part
# name gives it), title (the front matter's, else the first # heading), description, body, their
# own id and name (the front matter's: doc_id, name; thistle, anfs-mdzl4); an attachment names its
# item
_idx_docs_script() {
  local i rel base type title desc item
  local -a abs=()
  for rel in "$@"; do abs+=("$FMT_SRC/$rel"); done
  DOC_FILES=() DOC_KEYS=() OPEN_FILES=() DOC_VAL=() DOC_KIND=()
  unset _READ_APPEND
  _read_docs "${abs[@]}"
  local -A ftype=() ftitle=() fdesc=() funit=() fitems=() fid=() fname=()
  for i in "${!DOC_FILES[@]}"; do
    rel="${DOC_FILES[$i]#"$FMT_SRC"/}"
    _val_doc_type "$i"; ftype[$rel]="$REPLY"
    _val "$i" title; ftitle[$rel]="${REPLY//$'\n'/ }"
    _val "$i" description; fdesc[$rel]="${REPLY//$'\n'/ }"
    _val "$i" unit_id; funit[$rel]="${REPLY//$'\n'/ }"
    _val "$i" id; fid[$rel]="${REPLY//$'\n'/ }"
    _val "$i" name; fname[$rel]="${REPLY//$'\n'/ }"
    # as docs.sh's D_ITEMS: the quotes dropped, a word an entry
    v="${DOC_VAL["$i$US"item_ids]:-}"; v="${v//\"/}"; fitems[$rel]="${v//$RS/ }"
  done
  # each one's row as dsm document list gives it (docs.sh's _doc_load, the same code: its kind,
  # its place's, what it is attached to, its written fields, its first heading's), kept so the list
  # reads the index alone (1o6wghg85q); none when the store's document schema cannot be read
  local drow=false
  if DSM_SCHEMA_STORE="$FMT_SRC" dsm_schema_load document 2>/dev/null; then
    # (its settings, its kinds' homes; an attachment's unit is the list's, from the items' table)
    _fmt_config
    declare -p I_UNIT >/dev/null 2>&1 || declare -gA I_UNIT=()
    _doc_schemas
    DOC_LOAD_ONLY=1 DOC_LOAD_PATHS=("$@")
    _doc_load
    unset DOC_LOAD_ONLY
    # and its front matter as written (yq's JSON: dsm document list --front-matter's fields)
    declare -gA DOC_FM=()
    [[ ${#DOCS[@]} -eq 0 ]] || _doc_front_matters "${DOCS[@]}"
    drow=true
  fi
  {
    for rel in "$@"; do
      _idx_attachment_of "$rel"; item="${IDX_ATT_ITEM}"
      type="${ftype[$rel]:-}"
      [[ -n "$type" ]] || type="$IDX_ATT_TYPE"
      title="${ftitle[$rel]:-}" desc="${fdesc[$rel]:-}"
      v="$rel$US$item$US$type$US$title$US$desc$US${IDX_BLOB[$rel]:-}$US${IDX_COMMIT[$rel]:-}$US${funit[$rel]:-}$US${fitems[$rel]:-}$US${fid[$rel]:-}$US${fname[$rel]:-}"
      if $drow && [[ -n "${D_TYPE[$rel]+x}" ]]; then
        v+="$US${D_TYPE[$rel]}$US${D_TYPED[$rel]:+1}$US${D_ATT[$rel]}$US${D_ATTKIND[$rel]}$US${D_TITLE[$rel]}$US${D_DESC[$rel]}"
        v+="$US${D_DATE[$rel]}$US${D_STATUS[$rel]}$US${D_UNIT[$rel]}$US${D_ITEMS[$rel]}$US${D_DECISIONS[$rel]}$US${D_SUPERSEDES[$rel]}"
        v+="$US${D_SUPBY[$rel]}$US${D_GEN[$rel]}$US${D_VERIFIED[$rel]}$US${D_TAGS[$rel]}$US${DOC_FM[$rel]:-\{\}}"
      else
        v+="$US$US$US$US$US$US$US$US$US$US$US$US$US$US$US$US$US"
      fi
      printf '%s\n' "${v//[$IDX_NLRS]/ }"
    done
  } > "$IDX_TMP/docs"
  _idx_bodies "${abs[@]}" > "$IDX_TMP/doc_texts"
  {
    printf 'CREATE TEMP TABLE dc_in(path, record_id, type, title, description, blob_sha, commit_sha, unit_id, item_ids, doc_id, name, kind, typed, att_id, att_kind, d_title, d_desc, d_date, d_status, d_unit, d_items, d_decisions, d_supersedes, d_supby, d_gen, d_verified, d_tags, d_fm);\nCREATE TEMP TABLE dc_txt(file, heading, body);\n'
    printf ".import --ascii '%s' dc_in\n" "$IDX_TMP/docs"
  } | _idx_ascii_rs $'\n'
  printf ".import --ascii '%s' dc_txt\n" "$IDX_TMP/doc_texts" | _idx_ascii_rs "$RS"
  _idx_q "$FMT_SRC/"
  printf "INSERT INTO docs(path, record_id, type, title, description, body, blob_sha, commit_sha, unit_id, item_ids, doc_id, name, kind, typed, att_id, att_kind, d_title, d_desc, d_date, d_status, d_unit, d_items, d_decisions, d_supersedes, d_supby, d_gen, d_verified, d_tags, d_fm) SELECT d.path, NULLIF(d.record_id, ''), NULLIF(d.type, ''), COALESCE(NULLIF(d.title, ''), NULLIF(t.heading, '')), NULLIF(d.description, ''), t.body, d.blob_sha, NULLIF(d.commit_sha, ''), d.unit_id, d.item_ids, NULLIF(d.doc_id, ''), NULLIF(d.name, ''), NULLIF(d.kind, ''), CASE WHEN d.kind <> '' THEN COALESCE(NULLIF(d.typed, ''), 0) END, d.att_id, d.att_kind, d.d_title, d.d_desc, d.d_date, d.d_status, d.d_unit, d.d_items, d.d_decisions, d.d_supersedes, d.d_supby, d.d_gen, d.d_verified, d.d_tags, NULLIF(d.d_fm, '') FROM dc_in d LEFT JOIN dc_txt t ON t.file = %s || d.path;\n" "$REPLY"
  printf 'DROP TABLE dc_in; DROP TABLE dc_txt;\n'
}

# The relative links between the store's Markdown files <path>... (docs.sh's _DOC_AWK_LINKS: a
# Markdown link's target, a backticked path of records/), into doc_links: each pair once, none to
# itself (dsm document list's linked_from, read from here: 1o6wghg85q)
_idx_doc_links_script() {
  local p
  local -a mds=()
  for p in "$@"; do [[ "$p" != *.md || ! -f "$FMT_SRC/$p" ]] || mds+=("$p"); done
  [[ ${#mds[@]} -gt 0 ]] || return 0
  ( cd "$FMT_SRC" && printf '%s\0' "${mds[@]}" | LC_ALL=C xargs -0 awk -v RDIRS="$DSM_RECORDS_DIR" "$_DOC_AWK_LINKS" ) 2>/dev/null |
    awk -F'\t' -v US="$US" '$2 != "" && $1 != $2 && !seen[$0]++ { print $1 US $2 }' > "$IDX_TMP/doc_links"
  printf "CREATE TEMP TABLE dl_in(path, target);\n.import --ascii '%s' dl_in\n" "$IDX_TMP/doc_links" | _idx_ascii_rs $'\n'
  printf 'INSERT INTO doc_links(path, target) SELECT path, target FROM dl_in ORDER BY rowid;\nDROP TABLE dl_in;\n'
}

# What a file of records/ is attached to: IDX_ATT_ITEM (the id its name starts with, else the stem
# of a record file its name starts with; "" none),
# IDX_ATT_PART (what follows the item's own name: research, log, qa, transcripts, ...) and
# IDX_ATT_TYPE (research, review, findings, log: the part name's, docs.sh's; qa; session: a
# transcript; else the part)
_idx_attachment_of() {
  local rel="$1" first part rd="$DSM_RECORDS_DIR"
  IDX_ATT_ITEM="" IDX_ATT_PART="" IDX_ATT_TYPE=""
  # a store before format 4 (dsm migrate's): its records' directories, each kind's
  [[ "$rel" != */* ]] || ! _rec_old_layout || rd="${rel%%/*}"
  [[ "$rel" == "$rd"/* ]] || return 0
  first="${rel#"$rd"/}" first="${first%%/*}"
  if [[ "$first" =~ ^($FMT_ID_PAT)([-.]|$) ]]; then IDX_ATT_ITEM="${BASH_REMATCH[1]}"
  elif [[ "$first" == *.* && -f "$FMT_SRC/$rd/${first%%.*}.md" ]]; then IDX_ATT_ITEM="${first%%.*}"
  else return 0
  fi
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
  printf "CREATE TEMP TABLE at_in(path, record_id, part, type, blob_sha, commit_sha);\n.import --ascii '%s' at_in\n" "$IDX_TMP/atts" | _idx_ascii_rs $'\n'
  printf "INSERT INTO attachments SELECT path, NULLIF(record_id, ''), NULLIF(part, ''), NULLIF(type, ''), blob_sha, NULLIF(commit_sha, '') FROM at_in;\nDROP TABLE at_in;\n"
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
    printf "INSERT INTO questions(path, position, record_id, round, label, prompt, kind, options, state, value, note, asked_by, session_id, asked_at, answered_by, answered_at, blob_sha, commit_sha)
  SELECT %s, row_number() OVER (ORDER BY r.key, q.key), %s, COALESCE(json_extract(r.value, '\$.round'), r.key + 1),
    json_extract(q.value, '\$.id'), json_extract(q.value, '\$.prompt'), json_extract(q.value, '\$.kind'),
    q.value -> '\$.options', COALESCE(json_extract(q.value, '\$.state'), 'open'), q.value -> '\$.value',
    json_extract(q.value, '\$.note'),
    json_extract(r.value, '\$.asked_by'),
    json_extract(r.value, '\$.session_id'), json_extract(r.value, '\$.asked_at'),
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
    printf "INSERT INTO notices(path, id, title, summary, poster_id, state, posted_at, superseded_id, expires_on, data, blob_sha, commit_sha)
  SELECT %s, json_extract(j, '\$.id'), json_extract(j, '\$.title'), json_extract(j, '\$.summary'), json_extract(j, '\$.poster_id'),
    json_extract(j, '\$.state'), json_extract(j, '\$.posted_at'), json_extract(j, '\$.superseded_id'), json_extract(j, '\$.expires_on'), j, %s, NULLIF(%s, '')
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
    printf "INSERT INTO notice_responses(path, notice_id, data, blob_sha, commit_sha) SELECT %s, %s, j, %s, NULLIF(%s, '') FROM (SELECT %s AS j) WHERE json_valid(j);\n" \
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
        printf 'DELETE FROM commit_items WHERE repo_path = %s AND commit_sha IN (SELECT sha FROM commits WHERE repo_path = %s AND merged = 1);\n' "$q" "$q"
        printf 'DELETE FROM commit_trailers WHERE repo_path = %s AND commit_sha IN (SELECT sha FROM commits WHERE repo_path = %s AND merged = 1);\n' "$q" "$q"
        printf 'DELETE FROM commits WHERE repo_path = %s AND merged = 1;\n' "$q"
        range="${IDX_RDEFSHA[$r]}"
      fi
    fi
    if $refs_changed || $def_changed; then
      # what was on other branches: read again below (some of it may be merged now)
      printf 'DELETE FROM commit_items WHERE repo_path = %s AND commit_sha IN (SELECT sha FROM commits WHERE repo_path = %s AND merged = 0);\n' "$q" "$q"
      printf 'DELETE FROM commit_trailers WHERE repo_path = %s AND commit_sha IN (SELECT sha FROM commits WHERE repo_path = %s AND merged = 0);\n' "$q" "$q"
      printf 'DELETE FROM commits WHERE repo_path = %s AND merged = 0;\n' "$q"
      printf 'DELETE FROM branches WHERE repo_path = %s; DELETE FROM branch_records WHERE repo_path = %s;\n' "$q" "$q"
    fi
    if $def_changed && [[ -n "${IDX_RDEFSHA[$r]}" ]]; then
      _idx_commits "$r" "$q" 1 "$range" "$n"; n=$(( n + 1 ))
      did=$(( did + IDX_NC ))
      # their order is git log's of the branch (by date, not by when they were indexed): one
      # log of the shas
      git -C "$r" log --format=%H "${IDX_RDEFSHA[$r]}" 2>/dev/null > "$IDX_TMP/p$n" || true
      printf "CREATE TEMP TABLE p%d(sha);\n.import --ascii '%s' p%d\nCREATE INDEX temp.p%d_sha ON p%d(sha);\n" "$n" "$IDX_TMP/p$n" "$n" "$n" "$n" | _idx_ascii_rs $'\n'
      printf 'UPDATE commits SET position = (SELECT rowid FROM p%d WHERE p%d.sha = commits.sha) WHERE repo_path = %s AND merged = 1;\nDROP TABLE p%d;\n' "$n" "$n" "$q" "$n"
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
    printf 'DELETE FROM repos WHERE path = %s; DELETE FROM commits WHERE repo_path = %s; DELETE FROM commit_items WHERE repo_path = %s; DELETE FROM commit_trailers WHERE repo_path = %s; DELETE FROM branches WHERE repo_path = %s; DELETE FROM branch_records WHERE repo_path = %s;\n' \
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
  printf 'INSERT OR IGNORE INTO commits(repo_path, sha, short_sha, merged, position, committed_at, author, subject) SELECT %s, sha, short, %d, rowid, CAST(time AS INTEGER), author, subject FROM c%d;\n' \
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
  printf 'INSERT OR IGNORE INTO branches SELECT %s, CAST(ord AS INTEGER), name, sha FROM b%d;\nINSERT OR IGNORE INTO branch_records SELECT %s, name, CAST(k AS INTEGER), id FROM i%d;\nDROP TABLE b%d; DROP TABLE i%d;\n' \
    "$q" "$k" "$q" "$k" "$k" "$k"
}

# --- What each commit changed of a record's fields (record_changes) ------------------------------

# The changes' awk. Inputs, in order: MAP (names3.tsv), the blobs (git cat-file --batch: each
# record's and the store files' blob), then the log (git log --raw: C<US>sha<US>time lines, each
# commit's raw lines after it). Per commit, per record (its front matter's id:, else its file
# name's by its type's rule), its front matter before and after, every key's value as written
# (a scalar unquoted, a block list [a, b], a block map {k: v, ...}), a commit before format 3 or
# 3.1 read through MAP's key rows (a key renamed, a dropped one gone); out one row per key whose
# value differs: id US sha US field US old US old-null US new US new-null US time RS. A commit
# that changes the store's declared format (STORE's format:, README's <OLD>-format: before it)
# records nothing. TYPES: <dir> TAB <file regex> TAB <WHERE word of MAP> TAB <id rule>, each type's
# |-joined; ID: the id's ERE
# shellcheck disable=SC2016
_IDX_CHANGES_AWK='
BEGIN { RS = "\n"; nt = split(TYPES, tl, "|"); for (i = 1; i <= nt; i++) { split(tl[i], f, "\t"); tq[f[1]] = i; q = f[1]; sub(/^[^\/]*\//, "", q); if (q != f[1]) tk[q] = i; twh[i] = f[2]; trule[i] = f[3] } }
FILENAME == MAP {
  if ($0 ~ /^#/ || $0 == "") next
  n = split($0, f, "\t")
  if (f[1] != "key" || (f[2] != "item" && f[2] != "unit")) next
  if (n >= 5 && f[5] == "3.1") m31[f[2], f[3]] = f[4]; else m3[f[2], f[3]] = f[4]
  next
}
FILENAME == BLOBS {
  if (inblob) {
    rem -= length($0) + 1; line++
    blobline(cur, $0, line)
    if (rem <= 0) { endkey(cur); inblob = 0; sep = (rem == 0) }
    next
  }
  if (sep) { sep = 0; if ($0 == "") next }
  if (split($0, h, " ") == 3 && h[2] == "blob") {
    cur = h[1]; rem = h[3] + 0; line = 0; infm = 0; key = ""
    if (rem > 0) inblob = 1; else sep = 1
  }
  next
}
function blobline(s, l, n,   k, v) {
  if (!((s, "\001") in fmv) && (index(l, "format:") == 1 || index(l, OLD "-format:") == 1)) {
    v = l; sub(/^[^:]*:[ \t]*["\047]?/, "", v); sub(/["\047]?([ \t].*)?$/, "", v)
    if (v ~ /^[0-9]/) fmv[s, "\001"] = v
  }
  if (n == 1) { if (l == "---") infm = 1; return }
  if (!infm) return
  if (l == "---" || l == "...") { endkey(s); infm = 0; return }
  if (l ~ /^[A-Za-z_][A-Za-z0-9_.-]*:([ \t]|$)/) {
    endkey(s)
    k = l; sub(/:.*/, "", k); v = substr(l, length(k) + 2); sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
    key = k; kv = v; blk = ""; bk = ""
    fmk[s] = fmk[s] SUBSEP k
    return
  }
  if (key == "") return
  v = l; sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
  if (v == "") return
  if (v ~ /^- /) { v = substr(v, 3); bk = (bk == "" ? "list" : bk); v = unq(v) }
  else bk = (bk == "" ? "map" : bk)
  blk = blk (blk == "" ? "" : ", ") v
}
function endkey(s,   v) {
  if (key == "") return
  if (blk != "") v = (bk == "list" ? "[" blk "]" : "{" blk "}")
  else v = unq(kv)
  gsub("[\036\037]", " ", v)
  fmv[s, key] = v
  key = ""
}
function unq(v,   q) {
  if (v ~ /^".*"$/ && length(v) >= 2) { v = substr(v, 2, length(v) - 2); gsub(/\\"/, "\"", v); gsub(/\\\\/, "\\", v) }
  else if (v ~ /^\047.*\047$/ && length(v) >= 2) { v = substr(v, 2, length(v) - 2); gsub(/\047\047/, "\047", v) }
  return v
}
# the log
substr($0, 1, 2) == "C\037" { flush(); split($0, c, "\037"); sha = c[2]; tm = c[3]; nr = 0; fmtchg = 0; delete ro; delete rn; delete rt; delete seenid; next }
/^:/ {
  split($0, a, "\t"); p = a[2]; split(a[1], m, " "); os = m[3]; ns = m[4]
  if (p == STORE || p == OSTORE || p == "README.md") {
    o = ((os, "\001") in fmv) ? fmv[os, "\001"] : ""; nw = ((ns, "\001") in fmv) ? fmv[ns, "\001"] : ""
    if (o != nw) fmtchg = 1
    next
  }
  t = typeof(p, (ns !~ /^0+$/) ? ns : os); if (!t) next
  id = ""
  if (ns !~ /^0+$/ && (ns, "id") in fmv) id = fmv[ns, "id"]
  else if (os !~ /^0+$/ && (os, "id") in fmv) id = fmv[os, "id"]
  if (id == "") id = stem(p, t)
  if (id == "") next
  if (!(id in seenid)) { seenid[id] = 1; ids[++nr] = id; rt[id] = t }
  if (os !~ /^0+$/ && !(id in ro)) ro[id] = os
  if (ns !~ /^0+$/) rn[id] = ns
  next
}
# the kind a record file is of, by its blob'"'"'s front matter: type: and kind: (document/unit), else
# its type (item); a type that is a kind (format 2'"'"'s type: unit) read as that document kind
function typeof(p, s,   b, ty, kd) {
  b = p; sub(/.*\//, "", b)
  if (p ~ /(^|\/)\./ || b !~ /^[^.]+\.md$/) return 0
  ty = ((s, "type") in fmv) ? fmv[s, "type"] : ""; kd = ((s, "kind") in fmv) ? fmv[s, "kind"] : ""
  if ((ty "/" kd) in tq) return tq[ty "/" kd]
  if (ty in tq) return tq[ty]
  if (ty in tk) return tk[ty]
  return 0
}
function stem(p, t,   b) {
  b = p; sub(/.*\//, "", b); sub(/\.[^.]*$/, "", b)
  if (trule[t] == "engine" && match(b, "^" ID "(-|$)")) { b = substr(b, 1, RLENGTH); sub(/-$/, "", b) }
  return b
}
# a key as named now: format 3 (m3), then 3.1 (m31); "-" a key dropped
function now(w, k) {
  if ((w, k) in m3) k = m3[w, k]
  if (k != "-" && (w, k) in m31) k = m31[w, k]
  return k
}
function fields(s, w, out,   n, ks, i, k) {
  delete out
  if (s == "") return
  n = split(fmk[s], ks, SUBSEP)
  for (i = 2; i <= n; i++) { k = now(w, ks[i]); if (k == "-" || (k in out)) continue; out[k] = fmv[s, ks[i]]; ord[++no] = k }
}
function flush(   i, id, w, k) {
  if (sha == "" || fmtchg) { sha = ""; return }
  for (i = 1; i <= nr; i++) {
    id = ids[i]; w = twh[rt[id]]
    no = 0; delete ord
    fields((id in ro) ? ro[id] : "", w, A)
    fields((id in rn) ? rn[id] : "", w, B)
    for (j = 1; j <= no; j++) {
      k = ord[j]; if (k in done) continue; done[k] = 1
      ina = (k in A); inb = (k in B)
      if (ina && inb && A[k] == B[k]) continue
      printf "%s\037%s\037%s\037%s\037%d\037%s\037%d\037%s\036", id, sha, k, (ina ? A[k] : ""), !ina, (inb ? B[k] : ""), !inb, tm
    }
    delete done
  }
  sha = ""
}
END { flush() }
'

# The source's part of record_changes: the commits of HEAD's first-parent line since changes_head
# (internal_metadata's: the last HEAD they were read to), every commit when there is none, it is
# no longer HEAD's ancestor (a rewrite: the rows read again) or this is a full build. Each commit's
# row of commits (the source's, merged) is its commit_id
_idx_changes_script() {
  IDX_CHG_HEAD="$IDX_NOW_HEAD"
  _idx_changes || { IDX_CHG_HEAD="${IDX_M[changes_head]:-}"; anfs_warn "dsm index: the records' changes could not be read: read again at the next refresh"; }
}
# IDX_CHG_HEAD: what changes_head becomes (the old one when this failed: read again next time)
_idx_changes() {
  local old="${IDX_M[changes_head]:-}" range t g re q
  local -a dirs=() rv=()
  [[ -n "$IDX_NOW_HEAD" ]] || { printf 'DELETE FROM record_changes;\n'; return 0; }
  $IDX_OK || old=""
  [[ "$old" != "$IDX_NOW_HEAD" ]] || return 0
  if [[ -n "$old" ]] && git -C "$FMT_SRC" merge-base --is-ancestor "$old" "$IDX_NOW_HEAD" 2>/dev/null; then
    rv=("$old..$IDX_NOW_HEAD")
  else
    printf 'DELETE FROM record_changes;\n'
    rv=("$IDX_NOW_HEAD")
  fi
  _rec_types
  # each kind dsm keeps by its Quire type and kind (what a record's front matter says it is, in
  # records/ now and wherever its file was in the store's history: a record's changes outlive a
  # move of its file, the format 4 one's too)
  local types=""
  for t in "${REC_TYPES[@]}"; do
    [[ -n "${REC_QUIRE[$t]}" ]] || continue
    types+="${types:+|}${REC_QUIRE[$t]}"$'\t'"${REC_NOUN[$t]}"$'\t'"${REC_IDRULE[$t]}"
  done
  [[ -n "$types" ]] || return 0
  git -C "$FMT_SRC" -c core.quotepath=off log --reverse --first-parent --diff-merges=first-parent --no-renames --no-abbrev \
    --raw --format="C$US%H$US%cI" "${rv[@]}" -- '*.md' "$DSM_STORE_FILE" "$DSM_OLD_FILE" 2>/dev/null > "$IDX_TMP/rclog" || return 1
  [[ -s "$IDX_TMP/rclog" ]] || return 0
  # the blobs of the files that may be records (a .md with no dot in its stem, in no hidden
  # directory) and the store files alone; a NUL made a space, the same length (awk would end the
  # line there and lose count)
  LC_ALL=C awk -F'\t' -v STORE="$DSM_STORE_FILE" -v OSTORE="$DSM_OLD_FILE" '
    /^:/ {
      p = $2; k = (p == STORE || p == OSTORE || p == "README.md")
      if (!k) { b = p; sub(/.*\//, "", b); k = (p !~ /(^|\/)\./ && b ~ /^[^.]+\.md$/) }
      if (!k) next
      split($1, m, " "); if (m[3] !~ /^0+$/) print m[3]; if (m[4] !~ /^0+$/) print m[4]
    }' "$IDX_TMP/rclog" |
    LC_ALL=C sort -u > "$IDX_TMP/rcshas" || return 1
  git -C "$FMT_SRC" cat-file --batch < "$IDX_TMP/rcshas" > "$IDX_TMP/rcraw" 2>/dev/null || return 1
  LC_ALL=C tr '\000' ' ' < "$IDX_TMP/rcraw" > "$IDX_TMP/rcblobs" || return 1
  LC_ALL=C awk -v MAP="$ANFS_DSM_LIB_HOME/format/names3.tsv" -v BLOBS="$IDX_TMP/rcblobs" -v TYPES="$types" \
    -v ID="$FMT_ID_PAT" -v STORE="$DSM_STORE_FILE" -v OSTORE="$DSM_OLD_FILE" -v OLD="$DSM_OLD_TOOL" "$_IDX_CHANGES_AWK" \
    "$ANFS_DSM_LIB_HOME/format/names3.tsv" "$IDX_TMP/rcblobs" "$IDX_TMP/rclog" > "$IDX_TMP/rc" || return 1
  [[ -s "$IDX_TMP/rc" ]] || return 0
  _idx_q "$FMT_SRC"; q="$REPLY"
  printf "CREATE TEMP TABLE rc(record_id, sha, field, old, old_null, new, new_null, time);\n.import --ascii '%s' rc\n" "$IDX_TMP/rc" |
    _idx_ascii_rs $'\x1e'
  printf 'INSERT INTO record_changes(record_id, commit_id, field, old_value, new_value, changed_at)
  SELECT r.record_id, (SELECT c.id FROM commits c WHERE c.repo_path = %s AND c.sha = r.sha AND c.merged = 1),
    r.field, CASE r.old_null WHEN '"'1'"' THEN NULL ELSE r.old END, CASE r.new_null WHEN '"'1'"' THEN NULL ELSE r.new END, r.time
  FROM rc r ORDER BY r.rowid;\nDROP TABLE rc;\n' "$q"
}

# The event log's part: core's anfs_event_from from internal_metadata's cursor (from the start when there is
# none, or the scopes changed: the rows read again), each event a row by its id (a line read twice,
# a file shorter than its cursor, is one row); the cursor reached into IDX_EV_CURSOR. A line not yet
# whole (a writer mid-line) waits for the next read
_idx_events_script() {
  local w sev="" verbs="" cur="$IDX_TMP/events.cursor"
  _idx_ev_scopes || return 1
  # an event's severity as core's anfs_event_severity gives it: its own when it is one, else error
  # for a type ending in an error verb, else info
  for w in $_ANFS_EVENT_SEVERITIES; do sev+="${sev:+, }'$w'"; done
  for w in $ANFS_EVENT_ERROR_VERBS; do verbs+="${verbs:+, }'$w'"; done
  if $IDX_OK && [[ -n "${IDX_M[event_cursor]:-}" && "${IDX_M[scopes]-x}" == "$IDX_SCOPES" ]]; then
    printf '%s\n' "${IDX_M[event_cursor]}" > "$cur" || return 1
  else
    printf 'DELETE FROM events;\n'
    printf '%s\n' "$IDX_EV_CURSOR0" > "$cur" || return 1
  fi
  IDX_EV_N=0
  exec {_IDX_EV_FD}>"$IDX_TMP/ev" || return 1
  anfs_event_from "$cur" _idx_ev_line || true
  exec {_IDX_EV_FD}>&-
  anfs_event_cursor_save "$cur" || return 1
  IDX_EV_CURSOR=$(<"$cur")
  (( IDX_EV_N > 0 )) || return 0
  printf "CREATE TEMP TABLE ev(line);\n.import --ascii '%s' ev\n" "$IDX_TMP/ev" | _idx_ascii_rs $'\n'
  printf "INSERT OR IGNORE INTO events SELECT line ->> '\$.id', line ->> '\$.time', line ->> '\$.type', line ->> '\$.subject',
  line ->> '\$.source', line ->> '\$.actor', line ->> '\$.spacepath',
  CASE WHEN line ->> '\$.severity' IN (%s) THEN line ->> '\$.severity'
       WHEN replace(line ->> '\$.type', rtrim(line ->> '\$.type', replace(line ->> '\$.type', '.', '')), '') IN (%s) THEN 'error' ELSE 'info' END,
  line -> '\$.data'
  FROM ev WHERE json_valid(line);\nDROP TABLE ev;\n" "$sev" "$verbs"
  IDX_DID+="${IDX_DID:+, }$IDX_EV_N event$( (( IDX_EV_N == 1 )) || echo s)"
}

# anfs_event_from's <fn>: a line into the import file; never stops
_idx_ev_line() {
  printf '%s\n' "$1" >&"$_IDX_EV_FD"
  IDX_EV_N=$(( IDX_EV_N + 1 ))
  return 1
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
    # a negation (anfs-2fev4) is anfs_table's to apply; a trailing / is everything under it
    [[ "$g" != '!'?* ]] || return 1
    [[ "$g" != */ ]] || g+="*"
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

# --- Reading it: dsm show ------------------------------------------------------------------
#
# dsm show <item> reads the item's own file, and the index for the rest (anfs-lpqdz: a store of
# 20k items is not read whole to show one): what git says of it, what its after: and the store's
# give (blocks, blocked, depth, unblocks: the graph's awk over the index's items, as dsm list's),
# its documents (those the index says are its attachments or name it, read as docs.sh reads
# them).

# The documents of item <id>, as _doc_ready gives them to show: D_* of those the index says may
# be its (an attachment of it, or a document whose unit_id: or item_ids: names it or its name)
# read as _doc_load reads them, DOCS_OF[id] those that are (_doc_relations'), D_UPDATED their last
# commits' dates; _DOC_READY
_idx_show_docs() {
  local id="$1" tab="${2:-items}" q p a u line sha
  local -a cand=() names=()
  local -A nameof=() com=() date=()
  declare -gA LINKS_TO=() LINKED_FROM=() D_SUPBYD=() JUSTIFIES=() D_UPDATED=() DOCS_OF=()
  _idx_q "$id"; q="$REPLY"
  # its name (when it is the last item to have it), and its id where it is another's name
  while IFS="$US" read -r a u; do
    [[ -n "$a" ]] && nameof[$a]="$u"
  done < <(_idx_sql -noheader -list -separator "$US" -nullvalue '' <<SQL 2>/dev/null
CREATE TEMP TABLE me AS SELECT id, path, name FROM $tab WHERE id = $q ORDER BY path LIMIT 1;
CREATE TEMP TABLE names AS SELECT $q AS w UNION SELECT name FROM me WHERE COALESCE(name, '') <> '';
SELECT a.w, (SELECT i.id FROM $tab i WHERE i.name = a.w
    AND i.path = (SELECT min(j.path) FROM $tab j WHERE j.id = i.id) ORDER BY i.path DESC LIMIT 1)
  FROM names a;
SQL
  )
  for a in "${!nameof[@]}"; do [[ "${nameof[$a]}" != "$id" && "$a" != "$id" ]] || names+=("$a"); done
  local cond="d.record_id = $q OR d.unit_id = $q"
  for a in "${names[@]}"; do _idx_q " $a "; cond+=" OR instr(' ' || d.item_ids || ' ', $REPLY) > 0"; done
  while IFS="$US" read -r p sha; do
    # what _doc_load's find reads: no dot directory, no node_modules
    [[ -n "$p" && -f "$FMT_SRC/$p" && "/$p" != */.* && "/$p/" != */node_modules/* ]] || continue
    cand+=("$p") com[$p]="$sha"
  done < <(_idx_sql -noheader -list -separator "$US" -nullvalue '' "SELECT d.path, d.commit_sha FROM docs d WHERE $cond;" 2>/dev/null)
  _fmt_config
  DOC_LOAD_ONLY=1 DOC_LOAD_PATHS=("${cand[@]}")
  _doc_load
  DOC_LOAD_ONLY="" DOC_LOAD_PATHS=()
  _DOC_READY=1
  [[ ${#DOCS[@]} -gt 0 ]] || return 0
  # DOCS_OF[id], as _doc_relations makes it (an entry of item_ids: read through the names)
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
  counts=$(_idx_sql -separator ' ' "SELECT (SELECT count(*) FROM records WHERE type <> 'docs'), (SELECT count(*) FROM docs), (SELECT count(*) FROM questions), (SELECT count(*) FROM commits), (SELECT count(*) FROM events);")
  local ni nd nq nc ne
  read -r ni nd nq nc ne <<< "$counts"
  if anfs_json_on; then
    _idx_version || anfs_fail 1 "the index of $(anfs_display "$FMT_SRC") could not be read"
    local ver="$REPLY" out
    # the store's rules beside its version (records.sh's _rec_rules): what a client applies
    _rec_rules || anfs_fail 1 "the store's rules could not be read"
    out=$(anfs_result db "$IDX_DB" source "$FMT_SRC" version "$ver" read "${IDX_DID:-}" records# "$ni" docs# "$nd" questions# "$nq" commits# "$nc" events# "$ne" ms# "$ms" id_pattern "^$DSM_ID_PAT\$")
    # both on stdin: never a JSON value as an argument (ARG_MAX: a store's rules grow with its kinds)
    printf '%s\n%s\n' "$out" "$REPLY" | jq -cs '.[0] as $o | .[1] as $r | $o | if has("result") then .result.rules = $r else .rules = $r end'
    return 0
  fi
  printf '%s: %s records, %s documents, %s questions, %s commits, %s events\n' "$(anfs_display "$IDX_DB")" "$ni" "$nd" "$nq" "$nc" "$ne"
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
  chain=("${CHAIN[@]}")
  [[ ${#chain[@]} -gt 0 ]] || chain=("${FMT_PI:-}")
  for k in "${!chain[@]}"; do
    j="${chain[$k]}"
    if (( k > 0 )); then
      FMT_SRC="${P_SCANON[$j]}" FMT_PI="$j"
      [[ -d "$FMT_SRC/$DSM_RECORDS_DIR" ]] || continue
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
    built="${IDX_M[built_at]:-}" ms="${IDX_M[build_ms]:-}" kind="${IDX_M[build_kind]:-}" at=""
    [[ -z "$built" ]] || { _idx_q "$built"; at=$(sqlite3 :memory: "SELECT CAST(strftime('%s', $REPLY) AS INTEGER);" 2>/dev/null) || at=""; }
    age=""
    [[ -z "$at" ]] || age=$(( EPOCHSECONDS - at ))
    local counts
    counts=$(IDX_TARGET="$db" _idx_sql -separator ' ' "SELECT (SELECT count(*) FROM records WHERE type <> 'docs'), (SELECT count(*) FROM docs), (SELECT count(*) FROM attachments), (SELECT count(*) FROM questions), (SELECT count(*) FROM notices), (SELECT count(*) FROM commits), (SELECT count(*) FROM events), (SELECT count(*) FROM links);" 2>/dev/null) || counts=""
    local ni nd na nq nn nc ne nl
    read -r ni nd na nq nn nc ne nl <<< "$counts"
    if $json; then
      local -a lit=()
      local v
      for v in "$label" "$sid" "$db" "$built" "$kind"; do _idx_q "$v"; lit+=("$REPLY"); done
      rows+=("$(sqlite3 :memory: "SELECT json_object('store', NULLIF(${lit[0]}, ''), 'store_id', NULLIF(${lit[1]}, ''), 'db', ${lit[2]}, 'exists', json('true'),
        'current', json('$cur'), 'bytes', ${bytes:-0}, 'schema_version', ${IDX_M[schema_version]:-0},
        'rows', json_object('record', ${ni:-0}, 'doc', ${nd:-0}, 'attachment', ${na:-0}, 'qa', ${nq:-0}, 'notice', ${nn:-0}, 'commit', ${nc:-0}, 'event', ${ne:-0}, 'link', ${nl:-0}),
        'built_at', NULLIF(${lit[3]}, ''), 'age_s', ${age:-NULL}, 'build_ms', ${ms:-NULL}, 'build_kind', NULLIF(${lit[4]}, ''));")")
      continue
    fi
    local state=stale
    ! $cur || state=current
    printf '%s  %s  %s\n' "${label:-$(anfs_display "$FMT_SRC")}" "$(anfs_display "$db")" "$state"
    printf '  rows: %s records, %s documents, %s attachments, %s questions, %s notices, %s commits, %s events, %s links\n' \
      "${ni:-?}" "${nd:-?}" "${na:-?}" "${nq:-?}" "${nn:-?}" "${nc:-?}" "${ne:-?}" "${nl:-?}"
    local size
    if (( bytes >= 1048576 )); then size="$(( bytes / 1048576 )).$(( bytes % 1048576 * 10 / 1048576 )) MB"
    else size="$(( bytes / 1024 )) KB"
    fi
    local when="built ${built:-?}"
    if [[ -n "$at" ]]; then
      if ! declare -F anfs_ago >/dev/null; then
        # shellcheck source=/dev/null
        source "$_ANFS_LIB_DIR/repo.sh"
      fi
      anfs_ago "$at" "$EPOCHSECONDS"; when+=" ($REPLY)"
    fi
    [[ -z "$ms" ]] || when+=", in $ms ms (${kind:-update})"
    printf '  %s, schema %s; %s\n' "$size" "${IDX_M[schema_version]:-?}" "$when"
  done
  if $json; then
    local IFS=,
    printf '[%s]\n' "${rows[*]}"
  fi
  return 0
}
