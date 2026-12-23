#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are dsm's, format.sh's, project.sh's and qa.sh's (P_*, PJ_*, FMT_*, QA_*)
# The register (anfs-zil8n; anfs-ici0c "Announcements instead of promotion", "The register", "Where
# the register lives"; FORMAT.md 2.12): notices to an organisation, posted in one place, in
# order, and what of them is in force. Sourced by dsm for dsm notice only (and by lint for
# its check), after format.sh and qa.sh.
#
# WHERE. A space posts to, and reads from, the register its space.yml's `register` role
# resolves to (its space.yml's stores.register: a space without one asks its parent, up to the top; the top's, when
# not declared, is its docs store). The register is a docs store dsm reads (dsm store list);
# its notices are notices/<id>.yml, ids with its prefix, written only by dsm notice. A notice is
# self-contained (what, a summary, who owes what, by when), plus a pointer to the canonical
# document ({store, id}, FORMAT.md 2.11) for those who can read that store.
#
# WHO. The asking space (--space; --repo's store's space; else the space the current directory is
# in) posts, responds, withdraws, and is the one a list is read for (its role, its status,
# what it may see). Informing is cheap, demanding is governed: any space may post to the whole
# organisation; naming a space Responsible or Consulted needs authority over it: the poster is
# that space or above it, or a space on its way up grants the poster (space.yml
# `notices.demand: [<space>...]` (the old shape's policy.notices.demand, read for a while), or `[all]`). Enforcement is honest: the asking space is
# what the command is told, and the register's repository access is what guards it.
#
# WHAT IS COMPUTED, NEVER WRITTEN. A notice's state as written is proposed, final or withdrawn; it
# is superseded once a final notice supersedes it, expired the day after its expires date. Each
# addressed space's status is read from the responses (notices/<id>.qa.yml: a Q&A sidecar,
# FORMAT.md 2.10's shape, a question per Responsible and Consulted space) and the links (an item
# whose refs: names the notice, in the space's docs store: index.sh's links, every store's index
# ATTACHed): Responsible pending, acknowledged, commented, acting (an item open), done (an item
# done); Consulted pending, acknowledged, commented; Informed and Accountable owe nothing.
# In force: final (not withdrawn, superseded or expired) and visible to the asking space: the
# audience is all, it is the poster, or it, a space above it or a space below it is named in
# the audience or RACI.
#
#   _nt_cmd_post <title>...   dsm notice post
#   _nt_cmd_list                 dsm notice list (the register, chronological; --in-force)
#   _nt_cmd_show <id>            dsm notice show
#   _nt_cmd_respond <id>         dsm notice respond
#   _nt_cmd_final <id>           dsm notice final
#   _nt_cmd_withdraw <id>        dsm notice withdraw
#   _fmt_lint_notices            [lint: notice]

NT_WRITTEN="proposed final withdrawn"
NT_STATES="proposed final withdrawn superseded expired"
NT_ROLES="responsible consulted informed"
NT_HEAD="# A notice of the register (FORMAT.md 2.12). Written by dsm notice (post, final,
# withdraw): not by hand."
NT_QA_HEAD="# The responses to notice %s (FORMAT.md 2.12, 2.10's shape). Written by dsm notice
# post and respond (the ui's panel is dsm notice respond): not by hand."
NT_DATE_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
NT_SPACE_RE='^[A-Za-z0-9_][A-Za-z0-9_.-]*(/[A-Za-z0-9_][A-Za-z0-9_.-]*)*$'

# What every reading of a notice shares, jq: the tree, visibility, the state in effect, the
# statuses. $t: {space: parent}; $as: the asking space; $all: every notice of the register;
# $today: YYYY-MM-DD; $qa: {id: [questions]}; $up: the backlinks (target, id, type, state, via,
# spaces, ...); $base, $q: the ui's address (its space's path) and a query (none: anfs-r569a)
# shellcheck disable=SC2016
NT_JQ_DEFS='
def chain($t): [limit(64; recurse(if ($t[.] // null) != null then $t[.] else empty end))];
def lst: if type == "array" then map(select(type == "string")) elif type == "string" then [.] else [] end;
def aud: if .audience == null or .audience == "all" then ["all"] else (.audience | lst) end;
def named: ((aud | map(select(. != "all"))) + ((.raci // {}) | [.responsible, .consulted, .informed] | map(lst) | add)) | map(select(type == "string")) | unique;
def visible($as; $t):
  if (aud | index("all")) != null or .poster == $as then true
  else ($as | chain($t)) as $mine
    | any(named[]; . as $x | ($mine | index($x)) != null or (($x | chain($t)) | index($as)) != null) end;
def eff($all; $today):
  .id as $i
  | if .state == "withdrawn" then "withdrawn"
    elif any($all[]; .supersedes == $i and .state == "final") then "superseded"
    elif ((.expires // "") | tostring) as $e | $e != "" and $e < $today then "expired"
    else .state end;
def entries:
  (.raci // {}) as $r
  | [ ($r.responsible | lst | .[] | {space: ., role: "responsible"}),
      ($r.consulted | lst | .[] | {space: ., role: "consulted"}),
      ($r.informed | lst | .[] | {space: ., role: "informed"}),
      {space: .poster, role: "accountable"} ];
def acted: .type == "item" and ((.via // "") | split(",") | index("refs")) != null;
def statuses($qs; $up):
  . as $n
  | entries
  | map(. as $e
      | ([$qs[]? | select(.space == $e.space and .role == $e.role)] | first) as $qq
      | [$up[]? | select(.target == $n.id and acted and ((.spaces // []) | index($e.space)) != null)] as $items
      | ($qq != null and $qq.state != "open") as $said
      | (($qq.note // "") != "") as $noted
      | . + {question: ($qq.id // null),
             response: (if $said then {state: $qq.state, value: $qq.value, note: ($qq.note // null), by: ($qq.answered_by // null), at: ($qq.answered_at // null)} else null end),
             items: [$items[] | {id, state, title, store, repo, url}],
             status: (if $e.role == "responsible" then
                        (if any($items[]; .state == "done") then "done"
                         elif any($items[]; .state == "draft" or .state == "ready") then "acting"
                         elif $said and ($noted or $qq.state == "discuss") then "commented"
                         elif $said and $qq.value == true then "acknowledged"
                         else "pending" end)
                      elif $e.role == "consulted" then
                        (if $said and ($noted or $qq.state == "discuss") then "commented"
                         elif $said and $qq.value == true then "acknowledged"
                         else "pending" end)
                      else null end)});
def roleof($as): ([entries[] | select(.space == $as) | .role] | if index("responsible") then "responsible" elif index("consulted") then "consulted" elif index("informed") then "informed" elif index("accountable") then "accountable" else null end);
def row($all; $as; $t; $today; $qa; $up; $base; $q):
  . as $n
  | eff($all; $today) as $st
  | visible($as; $t) as $vis
  | ($qa[.id] // []) as $qs
  | statuses($qs; $up) as $ss
  | roleof($as) as $role
  | ([$ss[] | select(.space == $as and .role == $role)] | first | .status // null) as $mine
  | {id, state: $st, date: ((.posted_at // "") | tostring | .[0:10]), poster, role: $role, status: $mine,
     title, summary, posted_at, posted_by: (.posted_by // null), audience: aud,
     responsible: (.raci.responsible | lst), consulted: (.raci.consulted | lst), informed: (.raci.informed | lst),
     comment_by: (.comment_by // null), comment_open: ((.comment_by // "") != "" and $st == "proposed" and ((.comment_by | tostring) >= $today)),
     expires: (.expires // null), supersedes: (.supersedes // null),
     superseded_by: [$all[] | select(.supersedes == $n.id) | .id],
     document: (if (.document | type) == "object" then "\(.document.store):\(.document.id)" else null end),
     written: .state, final_at: (.final_at // null), withdrawn: (.withdrawn // null),
     visible: $vis, in_force: ($st == "final" and $vis),
     owed: (($role == "responsible" or $role == "consulted") and $mine == "pending" and ($st == "proposed" or $st == "final")),
     pending: ([$ss[] | select(.status == "pending")] | length),
     statuses: $ss, questions: $qs,
     uptake: [$up[]? | select(.target == $n.id) | del(.target)],
     path: .file, url: (if $base == "" then null else "\($base)/register/\(.id)\($q)" end)};
'

_nt_need() {
  anfs_require jq "ppm install anfs/core"
  anfs_require yq "ppm install anfs/core"
}

_nt_today() { _now; printf -v REPLY '%(%Y-%m-%d)T' "$REPLY"; }

# --- The tree -----------------------------------------------------------------------------------

# The spaces here, once: NT_PARENT[space] (its parent; "" at the top), NT_DOCS[space] (the docs
# store it resolves to, a wsm repository id), NT_DIR[space] (its directory, installed), NT_REG and
# NT_REGFROM[space] (its register, and where that comes from), NT_TREE (a JSON map space ->
# parent), NT_DOCSMAP (space -> docs). From the store finder's cache (its #t lines: found again
# when a space.yml, a space or a source changes, as every read's stores are), else (a store finder
# that wrote none) from the store finder itself (the spaces' stores:) and wsm ls
_nt_tree() {
  local out s d k
  [[ -z "${_NT_TREE_DONE:-}" ]] || return 0
  _NT_TREE_DONE=1
  declare -gA NT_PARENT=() NT_DOCS=() NT_DIR=() NT_REG=() NT_REGFROM=()
  _stores_load
  if (( ${#P_TSPACE[@]} )); then
    for k in "${!P_TSPACE[@]}"; do
      s="${P_TSPACE[$k]}"
      NT_PARENT[$s]="${P_TPARENT[$k]}"
      [[ -z "${P_TDOCS[$k]}" ]] || NT_DOCS[$s]="${P_TDOCS[$k]}"
      [[ -z "${P_TREG[$k]}" ]] || NT_REG[$s]="${P_TREG[$k]}" NT_REGFROM[$s]="${P_TFROM[$k]}"
      [[ -z "${P_TDIR[$k]}" ]] || NT_DIR[$s]="${P_TDIR[$k]}"
    done
  else
    _project_lib
    _pj_lists
    _pj_roles
    for s in "${!PJ_PARENT[@]}"; do NT_PARENT[$s]="${PJ_PARENT[$s]}"; done
    for s in "${!PJ_DOCS_OF[@]}"; do NT_DOCS[$s]="${PJ_DOCS_OF[$s]}"; [[ -n "${NT_PARENT[$s]+x}" ]] || NT_PARENT[$s]=""; done
    for s in "${!PJ_REG_OF[@]}"; do NT_REG[$s]="${PJ_REG_OF[$s]}" NT_REGFROM[$s]="${PJ_REG_FROM[$s]:-}"; done
    for s in "${!PJ_SPDIR[@]}"; do NT_DIR[$s]="${PJ_SPDIR[$s]}"; [[ -n "${NT_PARENT[$s]+x}" ]] || NT_PARENT[$s]=""; done
    if out=$(wsm ls --json </dev/null 2>/dev/null); then
      while IFS=$'\t' read -r s d; do
        [[ -n "$s" ]] || continue
        [[ -n "${NT_PARENT[$s]+x}" ]] || NT_PARENT[$s]=""
        [[ -z "$d" || ! -d "$d" ]] || NT_DIR[$s]="$d"
      done < <(jq -r '.[]? | [.space // "", .dir // ""] | @tsv' <<< "$out" 2>/dev/null)
    fi
  fi
  # in the spaces' order: a notice's uptake names its spaces in it
  NT_TREE=$(for s in "${!NT_PARENT[@]}"; do printf '%s\t%s\n' "$s" "${NT_PARENT[$s]}"; done | LC_ALL=C sort |
    jq -Rsc 'split("\n") | map(select(length > 0) | split("\t") | {(.[0]): (if (.[1] // "") == "" then null else .[1] end)}) | add // {}')
  NT_DOCSMAP=$(for s in "${!NT_DOCS[@]}"; do printf '%s\t%s\n' "$s" "${NT_DOCS[$s]}"; done | LC_ALL=C sort |
    jq -Rsc 'split("\n") | map(select(length > 0) | split("\t") | {(.[0]): .[1]}) | add // {}')
}

# 0 when space <a> is space <b> or below it
_nt_under() {
  local a="$1" b="$2" n=0
  while [[ -n "$a" ]] && (( n++ < 64 )); do
    [[ "$a" != "$b" ]] || return 0
    a="${NT_PARENT[$a]:-}"
  done
  return 1
}

# The spaces space <s>'s space.yml grants authority to name it (and the spaces below it)
# Responsible or Consulted, space-separated into REPLY: its notices.demand (the old shape's
# policy.notices.demand, read for a while)
_nt_grants() {
  local d="${NT_DIR[$1]:-}"
  REPLY=""
  [[ -n "$d" && -f "$d/space.yml" ]] || return 0
  REPLY=$(yq ea -o=json -I=0 '. as $d ireduce ({}; . * ($d // {})) | .notices.demand // .policy.notices.demand // []' "$d/space.yml" 2>/dev/null |
    jq -r 'if type == "array" then map(select(type == "string")) | join(" ") elif type == "string" then . else "" end' 2>/dev/null) || REPLY=""
}

# 0 when space <p> may name space <t> Responsible or Consulted (see the header); NT_GRANT: the
# space whose policy granted it ("" by the tree)
_nt_authority() {
  local p="$1" t="$2" c g n=0
  NT_GRANT=""
  _nt_under "$t" "$p" && return 0
  c="$t"
  while [[ -n "$c" ]] && (( n++ < 64 )); do
    _nt_grants "$c"
    for g in $REPLY; do
      if [[ "$g" == all ]] || _nt_under "$p" "$g"; then NT_GRANT="$c"; return 0; fi
    done
    c="${NT_PARENT[$c]:-}"
  done
  return 1
}

# --- Who asks, and where the register is ----------------------------------------------------------

# The asking space into NT_AS: --space, else --repo's store's space, else the space the current
# directory is in (the deepest installed space holding it), else the current directory's store's
_nt_asker() {
  local here s best="" d
  NT_AS=""
  _nt_tree
  _stores_load
  if [[ -n "${CLI_OPT[space]:-}" ]]; then
    NT_AS="${CLI_OPT[space]}"
  elif [[ -n "${CLI_OPT[repo]:-}" ]]; then
    _wsm_source
    _project_of_source "$REPLY" && NT_AS="${P_SPACE[$REPLY]}"
    # a repository that is no store: its space, as wsm lists it
    if [[ -z "$NT_AS" ]]; then _project_lib; _pj_lists; NT_AS="${PJ_SPACE[${CLI_OPT[repo]}]:-}"; fi
  else
    _canon "$PWD"; here="$REPLY"
    for s in "${!NT_DIR[@]}"; do
      _canon "${NT_DIR[$s]}"; d="$REPLY"
      [[ "$here" == "$d" || "$here" == "$d"/* ]] || continue
      [[ -n "$best" && ${#best} -ge ${#d} ]] || { best="$d" NT_AS="$s"; }
    done
    if [[ -z "$NT_AS" ]] && _project_here; then NT_AS="${P_SPACE[$REPLY]}"; fi
  fi
  [[ -n "$NT_AS" ]] || anfs_fail_next 1 "dsm notice list --space <space>" "which space asks: the current directory is in none (--space)"
  [[ -n "${NT_PARENT[$NT_AS]+x}" ]] || anfs_fail_next 1 "wsm ls" "$NT_AS: no such space here"
}

# The register space <s> posts to and reads from, into NT_RI (its store's index), FMT_SRC and
# FMT_PI (it, for the writers and links), NT_REPO (its wsm repository id), NT_RFROM (own, a space
# above, default): its stores.register, up the tree, else its docs at the top of its tree
_nt_register() {
  local s="$1" out repo="" from="" top i n=0
  NT_RI="" NT_REPO=""
  # the store finder's (stores: register, up the tree)
  if [[ -n "${NT_REG[$s]:-}" ]]; then
    repo="${NT_REG[$s]}" from="${NT_REGFROM[$s]:-}"
  fi
  if [[ -z "$repo" ]]; then
    top="$s"
    while [[ -n "${NT_PARENT[$top]:-}" ]] && (( n++ < 64 )); do top="${NT_PARENT[$top]}"; done
    repo="${NT_DOCS[$top]:-}" from=default
  fi
  [[ -n "$repo" ]] || anfs_fail_next 1 "dsm store show --space $s" "space $s has no register: its tree's top has no docs store (stores: {docs: ...})"
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok && "${P_SID[$i]}" == "$repo" ]] || continue
    NT_RI="$i"; break
  done
  [[ -n "$NT_RI" ]] || anfs_fail_next 1 "dsm store list" "the register of $s is $repo: not a store dsm reads here (cloned, with .anfs/id, $DSM_STORE_FILE and notices/)"
  NT_REPO="$repo" NT_RFROM="$from"
  FMT_SRC="${P_SCANON[$NT_RI]}" FMT_PI="$NT_RI"
}

# --- Reading the register -----------------------------------------------------------------------

# What a notice and a sidecar of responses are, read ({file, doc} each, a stream): jq
# shellcheck disable=SC2016
NT_JQ_ALL='[.[] | select(.doc | type == "object") | .doc + {file: (.file | ltrimstr($src))}
  | select(.id | type == "string")] | sort_by(.posted_at // "", .id)'
# shellcheck disable=SC2016
NT_JQ_QA='[.[] | select(.doc | type == "object") | {(.file | sub(".*/"; "") | rtrimstr(".qa.yml")):
  [.doc.rounds[]? as $r | $r.questions[]? | . + {round: $r.round, asked_by: ($r.asked_by.harness // null), asked_at: ($r.asked_at // null)}]}] | add // {}'

# Every notice of the register (FMT_SRC) into NT_ALL (a JSON array, each with its file), their
# responses into NT_QA ({id: [questions, each with its round's asker]}): from the register's
# index (index.sh's notices and notice_qa, brought current first, as dsm list's), else (no index:
# DSM_INDEX=off, no sqlite3) from the files. A register with no notice reads nothing
_nt_load() {
  local f
  local -a files=() qas=()
  shopt -s nullglob
  for f in "$FMT_SRC"/notices/*.yml; do
    if [[ "$f" == *.qa.yml ]]; then qas+=("$f"); else files+=("$f"); fi
  done
  shopt -u nullglob
  NT_ALL="[]" NT_QA="{}" NT_UP="[]"
  (( ${#files[@]} )) || return 0
  ! _nt_load_index || return 0
  NT_ALL=$(yq -o=json -I=0 '{"file": filename, "doc": .}' "${files[@]}" 2>/dev/null |
    jq -sc --arg src "$FMT_SRC/" "$NT_JQ_ALL") || NT_ALL="[]"
  if (( ${#qas[@]} )); then
    NT_QA=$(yq -o=json -I=0 '{"file": filename, "doc": .}' "${qas[@]}" 2>/dev/null |
      jq -sc "$NT_JQ_QA") || NT_QA="{}"
  fi
}

# _nt_load's from the register's index: 1 when there is none here or it cannot be brought current
# (the files are read then)
_nt_load_index() {
  local out
  _index_lib 2>/dev/null || return 1
  _idx_usable || return 1
  _idx_refresh 2>/dev/null || return 1
  out=$(_idx_sql "SELECT json_object(
      'all', (SELECT json_group_array(json(r)) FROM (SELECT json_object('file', path, 'doc', json(doc)) AS r FROM notices WHERE doc IS NOT NULL ORDER BY path)),
      'qa', (SELECT json_group_array(json(r)) FROM (SELECT json_object('file', path, 'doc', json(doc)) AS r FROM notice_qa ORDER BY path)));" 2>/dev/null) || return 1
  out=$(jq -c --arg src "$FMT_SRC/" "(.all | $NT_JQ_ALL), (.qa | $NT_JQ_QA)" <<< "$out" 2>/dev/null) || return 1
  { IFS= read -r NT_ALL && IFS= read -r NT_QA; } <<< "$out" || { NT_ALL="[]" NT_QA="{}"; return 1; }
}

# The backlinks of every notice (refs.sh's _ref_backlinks: each store's index ATTACHed), as a JSON
# array into NT_UP: target, id, type, store, store_id, repo, path, title, state, via, url, and spaces
# (the spaces whose docs are that store: whose uptake it is)
_nt_uptake() {
  local recs
  NT_UP="[]"
  [[ "$NT_ALL" != "[]" ]] || return 0
  local -a ids=()
  mapfile -t ids < <(jq -r '.[].id' <<< "$NT_ALL")
  recs=$( ( _ref_backlinks "$NT_RI" "" "${ids[@]}" ) 2>/dev/null) || recs=""
  [[ -n "$recs" ]] || return 0
  NT_UP=$(jq -Rsc --arg us "$US" --argjson docs "$NT_DOCSMAP" '
    split("\n") | map(select(length > 0) | split($us)
      | {target: .[0], id: .[1], type: .[2], store: .[3], store_id: .[4], repo: .[5], path: .[6], title: .[7],
         state: .[8], via: .[9], url: (if (.[12] // "") == "" then null else .[12] end)}
      | .repo as $r | . + {spaces: [$docs | to_entries[] | select(.value == $r) | .key]})' <<< "$recs") || NT_UP="[]"
}

# The rows of the register for the asking space, into NT_ROWS (row's, chronological)
_nt_rows() {
  local today base="" q=""
  _nt_today; today="$REPLY"
  if [[ -n "${DSM_UI_URL:-}" ]]; then
    _fmt_ui_base "${NT_RI:-}"; base="$REPLY"
  fi
  NT_ROWS=$(jq -c --arg as "$NT_AS" --argjson t "$NT_TREE" --arg today "$today" --argjson qa "$NT_QA" \
      --argjson up "$NT_UP" --arg base "$base" --arg q "$q" "$NT_JQ_DEFS"'
    . as $all | map(row($all; $as; $t; $today; $qa; $up; $base; $q)
      + {asker: $as})' <<< "$NT_ALL") || anfs_fail 1 "the register's notices could not be read (dsm lint)"
}

# The asking space, its register and its notices (and their uptake when <uptake> is true)
_nt_open() {
  _nt_need
  _nt_asker
  _nt_register "$NT_AS"
  _nt_load
  [[ "${1:-true}" != true ]] || _nt_uptake
  _nt_rows
}

# Notice <id> of the register into NT_ROW (its row) and NT_DOC (as written); a failure when none
_nt_find() {
  local id="$1"
  [[ "$id" =~ $FMT_ID_RE ]] || cli_usage_err "$id: a notice's id is <prefix>-<hash> (dsm notice list)"
  NT_ROW=$(jq -c --arg id "$id" 'map(select(.id == $id)) | first // empty' <<< "$NT_ROWS")
  NT_DOC=$(jq -c --arg id "$id" 'map(select(.id == $id)) | first // empty' <<< "$NT_ALL")
  [[ -n "$NT_ROW" ]] || anfs_fail_next "$EX_NOTFOUND" "dsm notice list" "$id: no notice of the register ${P_NAME[$NT_RI]} (of $NT_AS) has that id"
  NT_ID="$id" NT_FILE="$FMT_SRC/notices/$id.yml" NT_QAFILE="$FMT_SRC/notices/$id.qa.yml"
}

# --- Writing --------------------------------------------------------------------------------------

# Who: the agent (DSM_AGENT), else the person
_nt_by() { REPLY="${DSM_AGENT:-human:${USER:-$(id -un)}}"; }

# A fresh notice id of the register into REPLY: its prefix, random characters, none an item's or
# a notice's (items/ and notices/), nor an old name in MIGRATION.md
_nt_new_id() {
  local p="${P_PREFIX[$NT_RI]:-${P_NAME[$NT_RI]}}" id n c len=4 count tries=0
  local -a all=()
  shopt -s nullglob
  all=("$FMT_SRC"/items/*.md "$FMT_SRC"/notices/*.yml)
  shopt -u nullglob
  count=${#all[@]}
  (( count <= 500 )) || len=5
  (( count <= 1500 )) || len=6
  while :; do
    id="$p-"
    for (( n = 0; n < len; n++ )); do c=$(( SRANDOM % 36 )); id+="${FMT_ALPHABET:$c:1}"; done
    if ! compgen -G "$FMT_SRC/items/${id}[-.]*" >/dev/null && ! compgen -G "$FMT_SRC/notices/$id.*" >/dev/null &&
       ! { [[ -f "$FMT_SRC/MIGRATION.md" ]] && grep -q -- "$id" "$FMT_SRC/MIGRATION.md"; }; then
      REPLY="$id"; return 0
    fi
    (( ++tries < 100 )) || anfs_fail 1 "no free id after 100 tries"
  done
}

# <json> as YAML under <head> into <file>, its keys with no value left out
_nt_write() {
  local file="$1" json="$2" head="$3" yaml
  yaml=$(jq 'walk(if type == "object" then with_entries(select(.value != null)) else . end)' <<< "$json" |
    yq -p json -o yaml -P '.') || anfs_fail 1 "cannot write $(anfs_display "$file"): the YAML did not form"
  mkdir -p -- "${file%/*}"
  anfs_write_atomic "$file" "$head"$'\n'"$yaml"$'\n' || anfs_fail 1 "cannot write $(anfs_display "$file")"
}

# The register's lock (a notice's writes, one at a time)
_nt_lock() {
  NT_LOCK="$DSM_STATE_HOME/locks/notice-$1"
  mkdir -p -- "${NT_LOCK%/*}"
  anfs_lock "$NT_LOCK" 100 || anfs_fail 1 "notice $1 is being written (${ANFS_LOCK_WHY:-locked}): try again"
}
_nt_unlock() { [[ -z "${NT_LOCK:-}" ]] || anfs_unlock "$NT_LOCK"; NT_LOCK=""; }

# Commit <file>... of the register with <message> and Dsm-Item: <id> (and --trailer's, -m's),
# unless --no-commit; NT_COMMIT: its short hash
_nt_commit() {
  local id="$1" msg="$2" tr t
  shift 2
  NT_COMMIT=""
  [[ "${CLI_OPT[no-commit]:-false}" != true ]] || return 0
  if ! git -C "$FMT_SRC" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    anfs_warn "$(anfs_display "$FMT_SRC") is not a git repository: nothing committed"
    return 0
  fi
  tr="Dsm-Item: $id"
  if [[ -n "${CLI_OPT[trailer]:-}" ]]; then
    while IFS= read -r t; do [[ -z "$t" ]] || tr+=$'\n'"$t"; done <<< "${CLI_OPT[trailer]}"
  fi
  [[ -z "${CLI_OPT[message]:-}" ]] || msg="${CLI_OPT[message]}"
  git -C "$FMT_SRC" add -- "$@" || { _nt_unlock; anfs_fail 1 "git add failed in $(anfs_display "$FMT_SRC")"; }
  git -C "$FMT_SRC" commit -q --only -m "$msg" -m "$tr" -- "$@" >/dev/null ||
    { _nt_unlock; anfs_fail 1 "git commit failed in $(anfs_display "$FMT_SRC"): the files are written, not committed"; }
  NT_COMMIT=$(git -C "$FMT_SRC" rev-parse --short HEAD)
}

# An event about notice <id> into the register's space: <type> <id> [key=value...] (never fails)
_nt_event_log() {
  [[ "${CLI_OPT[no-commit]:-false}" != true ]] || return 0
  if ! declare -F anfs_event_log >/dev/null; then
    [[ -f "$ANFS_LIB_DIR/events.sh" ]] || return 0
    # shellcheck source=/dev/null
    source "$ANFS_LIB_DIR/events.sh"
  fi
  anfs_event_log --at "$FMT_SRC" "$@"
}

# A comma list of spaces (--responsible ...) checked, into REPLY (space-separated)
_nt_spaces() {
  local opt="$1" v="${CLI_OPT[$1]:-}" s out=""
  for s in ${v//,/ }; do
    [[ "$s" =~ $NT_SPACE_RE ]] || cli_usage_err "--$opt: $s is not a space id"
    [[ -n "${NT_PARENT[$s]+x}" ]] || anfs_fail_next 1 "wsm ls" "--$opt: $s: no such space here"
    [[ " $out " == *" $s "* ]] || out+="${out:+ }$s"
  done
  REPLY="$out"
}

# A date option checked (YYYY-MM-DD) into REPLY ("" none)
_nt_date() {
  REPLY="${CLI_OPT[$1]:-}"
  [[ -z "$REPLY" || "$REPLY" =~ $NT_DATE_RE ]] || cli_usage_err "--$1: a date, YYYY-MM-DD"
}

# Words as a JSON array into REPLY
_nt_jarr() { REPLY=$(jq -nc --arg w "$1" '$w | split(" ") | map(select(length > 0))'); }

# --- dsm notice post ------------------------------------------------------------------------

_nt_cmd_post() {
  local title="$*" summary="${CLI_OPT[summary]:-}" resp cons inf aud comment_by expires sup="" state=final
  local doc="null" by at id file qafile json qa="" s who="" denied="" k
  [[ -n "${title//[[:space:]]/}" ]] || cli_usage_err "a notice needs a title"
  [[ ${#title} -le 120 && "$title" != *$'\n'* ]] || cli_usage_err "a title is one line of at most 120 characters"
  [[ -n "${summary//[[:space:]]/}" ]] || cli_usage_err "--summary: what it says, enough to act on without the document"
  _nt_need
  _nt_asker
  _nt_spaces responsible; resp="$REPLY"
  _nt_spaces consulted; cons="$REPLY"
  _nt_spaces informed; inf="$REPLY"
  aud="${CLI_OPT[audience]:-all}"
  if [[ "$aud" != all ]]; then _nt_spaces audience; aud="$REPLY"; fi
  for s in $resp $cons $inf; do
    [[ " $who " != *" $s "* ]] || cli_usage_err "$s is named twice (one of --responsible, --consulted, --informed)"
    who+=" $s"
  done
  _nt_date comment-by; comment_by="$REPLY"
  _nt_date expires; expires="$REPLY"
  [[ -z "$comment_by" && "${CLI_OPT[proposed]:-false}" != true ]] || state=proposed
  _nt_today
  if [[ -n "$comment_by" && "$comment_by" < "$REPLY" ]]; then cli_usage_err "--comment-by $comment_by: in the past"; fi
  if [[ -n "$expires" && "$expires" < "$REPLY" ]]; then cli_usage_err "--expires $expires: in the past"; fi
  # demanding is governed: authority over each Responsible and Consulted space
  for s in $resp $cons; do
    _nt_authority "$NT_AS" "$s" || denied+="${denied:+, }$s"
  done
  [[ -z "$denied" ]] || anfs_fail_next 1 "dsm help notices" \
    "$NT_AS may not name $denied Responsible or Consulted: it is not above them, and no space on their way up grants it (space.yml notices.demand); inform them instead (--informed)"
  # the canonical document, a {store, id} (FORMAT.md 2.11), from the poster's own store first
  if [[ -n "${CLI_OPT[document]:-}" ]]; then
    local home="" i
    for i in "${!P_NAME[@]}"; do [[ "${P_STATUS[$i]}" != ok || "${P_SID[$i]}" != "${NT_DOCS[$NT_AS]:-}" ]] || home="$i"; done
    _ref_entry "${CLI_OPT[document]}" || cli_usage_err "--document: {store: <store id>, id: <id or path>}, <store id>:<id>, or an id"
    _ref_resolve "$RE_Q" "$RE_T" "$home" ||
      anfs_fail_next 1 "dsm show ${CLI_OPT[document]}" "--document ${CLI_OPT[document]}: ${RR_STATUS/missing/no such record}"
    # an item by its id, a unit by its name, anything else by its path
    local dt="$RE_T"
    case "$RR_TYPE" in
      item) [[ "$dt" =~ $FMT_ID_RE ]] || { [[ "${RR_PATH##*/}" =~ ^($FMT_ID_PAT) ]] && dt="${BASH_REMATCH[1]}"; } ;;
      unit) [[ "$dt" != */* ]] || { dt="${RR_PATH##*/}"; dt="${dt%.md}"; } ;;
      *) dt="$RR_PATH" ;;
    esac
    doc=$(jq -nc --arg s "${P_STORE[$RR_I]:-${P_SID[$RR_I]}}" --arg id "$dt" '{store: $s, id: $id}')
  fi
  _nt_register "$NT_AS"
  _nt_load
  if [[ -n "${CLI_OPT[supersedes]:-}" ]]; then
    sup="${CLI_OPT[supersedes]}"
    k=$(jq -r --arg id "$sup" 'map(select(.id == $id)) | first | if . == null then "none" else "\(.state)\t\(.poster)" end' <<< "$NT_ALL")
    [[ "$k" != none ]] || anfs_fail_next 1 "dsm notice list" "--supersedes $sup: no notice of the register has that id"
    [[ "${k%%$'\t'*}" != withdrawn ]] || anfs_fail 1 "--supersedes $sup: it was withdrawn"
    _nt_under "${k#*$'\t'}" "$NT_AS" || anfs_fail 1 "--supersedes $sup: it is ${k#*$'\t'}'s; only it, or a space above it, supersedes it"
  fi
  _nt_by; by="$REPLY"
  _now; _rp_iso_now "$REPLY"; at="$REPLY"
  _nt_new_id; id="$REPLY"
  file="$FMT_SRC/notices/$id.yml" qafile="$FMT_SRC/notices/$id.qa.yml"
  local jr jc ji ja
  _nt_jarr "$resp"; jr="$REPLY"
  _nt_jarr "$cons"; jc="$REPLY"
  _nt_jarr "$inf"; ji="$REPLY"
  if [[ "$aud" == all ]]; then ja='"all"'; else _nt_jarr "$aud"; ja="$REPLY"; fi
  json=$(jq -nc --arg id "$id" --arg title "$title" --arg summary "$summary" --arg pub "$NT_AS" --arg at "$at" \
      --arg by "$by" --arg state "$state" --argjson doc "$doc" --argjson aud "$ja" --argjson r "$jr" --argjson c "$jc" \
      --argjson i "$ji" --arg cb "$comment_by" --arg sup "$sup" --arg ex "$expires" '
    def nz: if . == "" then null else . end;
    {type: "notice", id: $id, title: $title, summary: $summary, poster: $pub, posted_at: $at, posted_by: $by,
     state: $state, document: $doc, audience: $aud,
     raci: {responsible: (if $r == [] then null else $r end), accountable: [$pub],
            consulted: (if $c == [] then null else $c end), informed: (if $i == [] then null else $i end)},
     comment_by: ($cb | nz), supersedes: ($sup | nz), expires: ($ex | nz),
     final_at: (if $state == "final" then $at else null end)}')
  _nt_lock "$id"
  _nt_write "$file" "$json" "$NT_HEAD"
  local -a paths=("$file")
  # the responses' sidecar: a question per Responsible and Consulted space (Q&A's shape)
  if [[ -n "$resp$cons" ]]; then
    local session="${DSM_SESSION:-}" qhead
    qa=$(jq -nc --arg id "$id" --argjson r "$jr" --argjson c "$jc" --arg by "$by" --arg at "$at" --arg session "$session" '
      ([$r[] | {space: ., role: "responsible", prompt: "**\(.)** (Responsible): acknowledge this notice, and act on it through an item of yours whose refs: names \($id). A note is a comment."}]
       + [$c[] | {space: ., role: "consulted", prompt: "**\(.)** (Consulted): acknowledge this notice. A note is your comment on it."}]) as $qs
      | {type: "qa", item: $id, rounds: [{round: 1, asked_by: {harness: $by, session: (if $session == "" then null else $session end)}, asked_at: $at,
          questions: ($qs | to_entries | map(.value + {id: "Q\(.key + 1)", type: "bool", state: "open"} | {id, prompt, type, state, space, role}))}]}')
    # shellcheck disable=SC2059
    printf -v qhead "$NT_QA_HEAD" "$id"
    _nt_write "$qafile" "$qa" "$qhead"
    paths+=("$qafile")
  fi
  _nt_commit "$id" "notice $id: $title ($state)" "${paths[@]}"
  _nt_unlock
  _nt_event_log notice.posted "$id" state="$state" poster="$NT_AS" responsible="${resp// /,}" consulted="${cons// /,}" \
    ${sup:+supersedes="$sup"}
  _fmt_url notice "$id"
  if anfs_json_on; then
    anfs_result id "$id" path "$file" state "$state" poster "$NT_AS" register "${P_NAME[$NT_RI]}" commit "$NT_COMMIT" url "$REPLY"
    return 0
  fi
  anfs_info "notice $id posted to the register ${P_NAME[$NT_RI]} ($state)"
  [[ -z "$NT_COMMIT" ]] || anfs_info "committed $NT_COMMIT (Dsm-Item: $id)"
  printf '%s\n' "$(anfs_display "$file")"
  [[ -z "$REPLY" ]] || printf '%s\n' "$REPLY"
}

# --- dsm notice list ---------------------------------------------------------------------------

_nt_cmd_list() {
  local rows
  _nt_open true
  rows="$NT_ROWS"
  [[ "${CLI_OPT[in-force]:-false}" != true ]] || rows=$(jq -c 'map(select(.in_force))' <<< "$rows")
  ANFS_TABLE_EMPTY="no notices${CLI_OPT[in-force]:+ in force} in the register ${P_NAME[$NT_RI]}"
  jq -r --arg us "$US" '.[] | [.id, .state, .date, .poster, (.role // ""), (.status // ""), (.title | gsub("\n"; " ")),
      (.summary // "" | gsub("\n"; " ")), (.posted_at // ""), (.audience | join(" ")), (.responsible | join(" ")),
      (.consulted | join(" ")), (.informed | join(" ")), (.comment_by // ""), (.expires // ""), (.supersedes // ""),
      (.superseded_by | join(" ")), (.document // ""), (.visible | tostring), (.in_force | tostring), (.owed | tostring),
      (.pending | tostring), .written, (.path // ""), (.url // ""), .asker, $reg] | join($us)' --arg reg "${P_NAME[$NT_RI]}" <<< "$rows" |
    anfs_table
}

# --- dsm notice show ---------------------------------------------------------------------------

_nt_cmd_show() {
  local id="$1" row s
  _nt_open true
  _nt_find "$id"
  row=$(jq -c --arg reg "${P_NAME[$NT_RI]}" --arg repo "${P_SID[$NT_RI]}" --arg src "$FMT_SRC/" \
    '. + {register: $reg, register_repo: $repo, file: ($src + .path)}' <<< "$NT_ROW")
  if [[ "${CLI_OPT[url]:-false}" == true ]]; then _fmt_url_only "$(jq -r '.url // ""' <<< "$row")"; return 0; fi
  if anfs_json_on; then printf '%s\n' "$row"; return 0; fi
  # the text through lib/anfs/detail.sh (--detail-json records: --json is the row above)
  local -a f=() l=()
  _nt_q() { jq -r "$1" <<< "$row"; }
  mapfile -d '' -t f < <(jq -j '
    def s: if . == null then "" else tostring end;
    [.id, .title, .state,
     (if .written != .state then "written \(.written)" else "" end),
     (if .posted_at then "\(.posted_at) by \(.poster)" else "by \(.poster)" end),
     (.posted_by | s), .register, .register_repo,
     (.comment_by | s), (if .comment_open then "open" else "" end), (.expires | s), (.supersedes | s),
     (.document | s),
     (if .withdrawn then "\(.withdrawn.at // "-") by \(.withdrawn.space // .withdrawn.by // "-")" else "" end),
     (.withdrawn.reason // "" | s), (.url | s), .asker,
     ([.role, .status, (if .visible then empty else "not addressed to you" end)] | map(select(. != null and . != "")) | join(", ")),
     (.summary // "" | rtrimstr("\n"))] | map(s + "\u0000") | join("")' <<< "$row")
  anfs_field id "${f[0]}"
  anfs_field title "${f[1]}"
  anfs_field state "${f[2]}" "${f[3]}"
  anfs_field posted "${f[4]}" "${f[5]}"
  anfs_field register "${f[6]}" "${f[7]}"
  mapfile -t l < <(_nt_q '.audience[]?')
  anfs_items --header audience ${l[@]+"${l[@]}"}
  anfs_field comment_by "${f[8]}" "${f[9]}"
  anfs_field expires "${f[10]}"
  anfs_field supersedes "${f[11]}"
  mapfile -t l < <(_nt_q '.superseded_by[]?')
  anfs_items --header superseded_by ${l[@]+"${l[@]}"}
  anfs_field document "${f[12]}"
  anfs_field withdrawn "${f[13]}" "${f[14]}"
  anfs_field url "${f[15]}"
  anfs_field you "${f[16]}" "${f[17]}"
  anfs_block summary "${f[18]}"
  # each addressed space: its role, its status, the response's comment, the items acting on it
  while IFS=$'\t' read -r -d '' s n; do
    anfs_entry raci "$s" "$n"
  done < <(jq -j '.statuses[] | "\(.role)  \(.space)\(if .status then "  \(.status)" else "" end)"
      + (if .response.note then "  \"\(.response.note | gsub("\n"; " ") | .[0:80])\"" else "" end)
      + "\t" + ([.items[]? | "\(.id) \(.state)"] | join(", ")) + "\u0000"' <<< "$row")
  while IFS=$'\t' read -r -d '' s n; do
    anfs_entry named_by "$s" "$n"
  done < <(jq -j '.uptake[]? | "\(.id)\t\(.store), \(.via): \(.title // "" | gsub("\n"; " "))\u0000"' <<< "$row")
  anfs_detail
  s=$(jq -r '.owed' <<< "$row")
  [[ "$s" != true ]] || anfs_next "dsm notice respond $id --space $NT_AS [--comment TEXT]"
}

# --- dsm notice respond ------------------------------------------------------------------------

_nt_cmd_respond() {
  local id="$1" q="${CLI_OPT[question]:-}" comment="${CLI_OPT[comment]-}" ack="${CLI_OPT[ack]:-yes}" st space role
  local by at out what vjson setnote=false state=answered
  [[ -z "${CLI_OPT[comment]+x}" ]] || setnote=true
  case "${ack,,}" in yes|y|true|1) vjson=true ;; no|n|false|0) vjson=false ;; *) cli_usage_err "--ack: yes or no" ;; esac
  [[ "${CLI_OPT[discuss]:-false}" != true ]] || state=discuss
  [[ -z "$q" || "$q" =~ ^[qQ][1-9][0-9]*$ ]] || cli_usage_err "--question: Q<n>, as dsm notice show lists them"
  [[ -z "$q" ]] || q="Q${q:1}"
  _nt_open false
  _nt_find "$id"
  st=$(jq -r '.state' <<< "$NT_ROW")
  [[ "$st" == proposed || "$st" == final ]] || anfs_fail 1 "notice $id is $st: no response is owed"
  [[ -f "$NT_QAFILE" ]] || anfs_fail 1 "notice $id names no Responsible or Consulted space: nothing to respond to"
  QA_ID="$id" QA_FILE="$NT_QAFILE" QA_REL="notices/$id.qa.yml"
  _nt_by; by="$REPLY"
  _now; _rp_iso_now "$REPLY"; at="$REPLY"
  _nt_lock "$id"
  _qa_read "$QA_FILE" "$id" || { _nt_unlock; anfs_fail 1 "$QA_REL: $QA_WHY (dsm lint)"; }
  # the question: --question's, else the asking space's (Responsible before Consulted)
  if [[ -n "$q" ]]; then
    IFS=$'\t' read -r space role < <(jq -r --arg q "$q" '[.rounds[]?.questions[]? | select(.id == $q)] | first // empty | [.space, .role] | @tsv' <<< "$QA_JSON") || true
    [[ -n "${space:-}" ]] || { _nt_unlock; anfs_fail_next "$EX_NOTFOUND" "dsm notice show $id" "notice $id has no question $q"; }
  else
    IFS=$'\t' read -r q role < <(jq -r --arg s "$NT_AS" '[.rounds[]?.questions[]? | select(.space == $s)] | sort_by(.role != "responsible") | first // empty | [.id, .role] | @tsv' <<< "$QA_JSON") || true
    [[ -n "${q:-}" ]] || { _nt_unlock; anfs_fail 1 "$NT_AS is not Responsible or Consulted on notice $id: nothing is owed (dsm notice show $id)"; }
    space="$NT_AS"
  fi
  out=$(jq -c --arg q "$q" --arg st "$state" --argjson v "$vjson" --argjson sn "$setnote" --arg note "$comment" --arg by "$by" --arg at "$at" '
    (.rounds[].questions[] | select(.id == $q)) |= (. + {state: $st, value: $v, answered_by: $by, answered_at: $at}
      | (if $sn then . + {note: (if $note == "" or $note == "-" then null else $note end)} else . end))' <<< "$QA_JSON") ||
    { _nt_unlock; anfs_fail 1 "$QA_REL: could not be changed"; }
  QA_JSON="$out"
  local qhead
  # shellcheck disable=SC2059
  printf -v qhead "$NT_QA_HEAD" "$id"
  _nt_write "$QA_FILE" "$QA_JSON" "$qhead"
  if [[ "$state" == discuss ]]; then what="to discuss"
  elif [[ "$(jq -r --arg q "$q" '[.rounds[].questions[] | select(.id == $q)] | first | .note // ""' <<< "$QA_JSON")" != "" ]]; then what="commented"
  elif [[ "$vjson" == true ]]; then what="acknowledged"
  else what="not acknowledged"; fi
  _nt_commit "$id" "notice $id: $space ($role) $what" "$QA_FILE"
  _nt_unlock
  _nt_event_log notice.responded "$id" space="$space" role="$role" question="$q" response="${what// /-}"
  if anfs_json_on; then anfs_result id "$id" question "$q" space "$space" role "$role" response "$what" commit "$NT_COMMIT"; return 0; fi
  anfs_info "notice $id: $space ($role) $what"
  [[ -z "$NT_COMMIT" ]] || anfs_info "committed $NT_COMMIT (Dsm-Item: $id)"
  [[ "$role" != responsible ]] || anfs_next "act through an item of $space's whose refs: names $id ({store: ${P_STORE[$NT_RI]}, id: $id})"
}

# --- dsm notice final, withdraw ----------------------------------------------------------------

# The asking space may change notice NT_DOC: it is the poster or above it
_nt_owner() {
  local pub
  pub=$(jq -r '.poster // ""' <<< "$NT_DOC")
  _nt_under "$pub" "$NT_AS" || anfs_fail 1 "notice $NT_ID is $pub's: only it, or a space above it, may $1 it (--space)"
}

_nt_cmd_final() {
  local id="$1" st open pending json at
  _nt_open false
  _nt_find "$id"
  _nt_owner "make final"
  st=$(jq -r '.state' <<< "$NT_ROW")
  [[ "$st" == proposed ]] || anfs_fail 1 "notice $id is $st, not proposed"
  IFS=$'\t' read -r open pending < <(jq -r '[(.comment_open | tostring), ([.statuses[] | select(.role == "consulted" and .status == "pending") | .space] | join(", "))] | @tsv' <<< "$NT_ROW")
  # held while the comment period is open and a Consulted space has not answered
  [[ "$open" != true || -z "$pending" ]] ||
    anfs_fail 1 "notice $id is held until $(jq -r '.comment_by' <<< "$NT_ROW"): $pending (Consulted) have not responded"
  _now; _rp_iso_now "$REPLY"; at="$REPLY"
  json=$(jq -c --arg at "$at" 'del(.file) | .state = "final" | .final_at = $at' <<< "$NT_DOC")
  _nt_lock "$id"
  _nt_write "$NT_FILE" "$json" "$NT_HEAD"
  _nt_commit "$id" "notice $id: final" "$NT_FILE"
  _nt_unlock
  _nt_event_log notice.final "$id" poster="$(jq -r '.poster' <<< "$NT_DOC")"
  if anfs_json_on; then anfs_result id "$id" state final commit "$NT_COMMIT"; return 0; fi
  anfs_info "notice $id: final"
  [[ -z "$NT_COMMIT" ]] || anfs_info "committed $NT_COMMIT (Dsm-Item: $id)"
}

_nt_cmd_withdraw() {
  local id="$1" reason="${CLI_OPT[reason]:-}" st json at by
  _nt_open false
  _nt_find "$id"
  _nt_owner withdraw
  st=$(jq -r '.written' <<< "$NT_ROW")
  [[ "$st" != withdrawn ]] || anfs_fail 1 "notice $id is withdrawn already"
  _nt_by; by="$REPLY"
  _now; _rp_iso_now "$REPLY"; at="$REPLY"
  json=$(jq -c --arg at "$at" --arg by "$by" --arg sp "$NT_AS" --arg r "$reason" \
    'del(.file) | .state = "withdrawn" | .withdrawn = {at: $at, by: $by, space: $sp, reason: (if $r == "" then null else $r end)}' <<< "$NT_DOC")
  _nt_lock "$id"
  _nt_write "$NT_FILE" "$json" "$NT_HEAD"
  _nt_commit "$id" "notice $id: withdrawn${reason:+: $reason}" "$NT_FILE"
  _nt_unlock
  _nt_event_log notice.withdrawn "$id" space="$NT_AS"
  if anfs_json_on; then anfs_result id "$id" state withdrawn commit "$NT_COMMIT"; return 0; fi
  anfs_info "notice $id: withdrawn"
  [[ -z "$NT_COMMIT" ]] || anfs_info "committed $NT_COMMIT (Dsm-Item: $id)"
}

# --- lint ------------------------------------------------------------------------------------------

# Every notices/*.yml checked (FORMAT.md 2.12), as LINT rows [notice]: YAML, type notice, its id
# its file's and with the store's prefix, the fields and their shapes, supersedes a notice here,
# the document a reference that resolves; each notices/<id>.qa.yml a sidecar of a notice, in
# Q&A's shape, each question naming its space and role
_fmt_lint_notices() {
  local f rel id json errs line p="${FMT_PREFIX:-}" ids
  local -a files=() qas=()
  shopt -s nullglob
  for f in "$FMT_SRC"/notices/*; do
    if [[ "$f" == *.qa.yml ]]; then qas+=("$f"); elif [[ "$f" == *.yml ]]; then files+=("$f")
    else _lint "${f#"$FMT_SRC"/}" 0 notice error "notices/ holds <id>.yml (a notice) and <id>.qa.yml (its responses) only"
    fi
  done
  shopt -u nullglob
  (( ${#files[@]} + ${#qas[@]} )) || return 0
  command -v yq >/dev/null && command -v jq >/dev/null || return 0
  ids=" "
  for f in "${files[@]}"; do id="${f##*/}"; ids+="${id%.yml} "; done
  for f in "${files[@]}"; do
    rel="${f#"$FMT_SRC"/}" id="${f##*/}" id="${id%.yml}"
    if ! json=$(yq -o=json -I=0 '.' "$f" 2>/dev/null) || [[ "$json" != "{"* ]]; then
      _lint "$rel" 0 notice error "not YAML, or not a mapping (type: notice, id, title, ...)"
      continue
    fi
    # shellcheck disable=SC2016
    errs=$(jq -r --arg id "$id" --arg p "$p" --arg ids "$ids" --arg dre "$NT_DATE_RE" --arg sre "$NT_SPACE_RE" '
      def str($k): (.[$k] | type) == "string" and (.[$k] | length) > 0;
      def spaces: type == "array" and all(.[]; type == "string" and test($sre));
      (if .type != "notice" then "type: \(.type // "none" | tostring): a notice has type: notice" else empty end),
      (if .id != $id then "id: \(.id // "none" | tostring): the file is \($id).yml" else empty end),
      (if $p != "" and ($id | startswith($p + "-") | not) then "id \($id): not of the store'"'"'s prefix \($p)" else empty end),
      (["title", "summary", "poster", "posted_at", "state"][] as $k | if str($k) then empty else "\($k): missing" end),
      (if (.state | IN("proposed", "final", "withdrawn")) or .state == null then empty else "state: \(.state | tostring): one of proposed, final, withdrawn (superseded and expired are read, not written)" end),
      (if (.poster | type) == "string" and (.poster | test($sre) | not) then "poster: not a space id" else empty end),
      (if .audience == null or .audience == "all" or (.audience | spaces) then empty else "audience: all, or a list of spaces" end),
      (if .raci == null then empty elif (.raci | type) != "object" then "raci: a mapping (responsible, accountable, consulted, informed)"
       else (.raci | to_entries[] | if (.key | IN("responsible", "accountable", "consulted", "informed")) | not then "raci.\(.key): not a role (responsible, accountable, consulted, informed)"
             elif (.value | spaces) | not then "raci.\(.key): a list of spaces" else empty end) end),
      (if .raci.accountable != null and .raci.accountable != [.poster] then "raci.accountable: the poster, [\(.poster)]" else empty end),
      (["comment_by", "expires"][] as $k | if .[$k] == null or ((.[$k] | tostring) | test($dre)) then empty else "\($k): a date, YYYY-MM-DD" end),
      (if .comment_by != null and .state == "final" and .final_at == null then "comment_by on a final notice with no final_at" else empty end),
      (.supersedes as $s | if $s == null then empty elif ($s | type) != "string" or ($ids | contains(" " + $s + " ") | not) then "supersedes: \($s | tostring): no notice of this register" elif $s == $id then "supersedes: itself" else empty end),
      (if .document == null then empty elif (.document | type) != "object" or (.document.store | type) != "string" or (.document.id | type) != "string" then "document: {store: <store id>, id: <id or path>}" else empty end),
      (if .state == "withdrawn" and (.withdrawn.at | type) != "string" then "withdrawn, with no withdrawn.at" else empty end)
    ' <<< "$json" 2>/dev/null) || errs="its fields could not be read"
    while IFS= read -r line; do [[ -z "$line" ]] || _lint "$rel" 0 notice error "$line"; done <<< "$errs"
    # the document resolves (a store not here: a warning, as refs: is)
    local ds dt
    IFS=$'\t' read -r ds dt < <(jq -r 'if (.document | type) == "object" then [.document.store // "", .document.id // ""] | @tsv else empty end' <<< "$json") || true
    if [[ -n "${ds:-}" && -n "${dt:-}" ]]; then
      _ref_resolve "$ds" "$dt" "${FMT_PI:-}" || case "$RR_STATUS" in
        nostore) _lint "$rel" 0 notice warning "document $ds:$dt: store $ds is not on this machine (dsm store list)" ;;
        *) _lint "$rel" 0 notice error "document $ds:$dt: no such item, unit or document" ;;
      esac
    fi
    ds="" dt=""
  done
  for f in "${qas[@]}"; do
    rel="${f#"$FMT_SRC"/}" id="${f##*/}" id="${id%.qa.yml}"
    if [[ "$ids" != *" $id "* ]]; then _lint "$rel" 0 notice error "responses of no notice: notices/$id.yml is none"; continue; fi
    if ! json=$(yq -o=json -I=0 '.' "$f" 2>/dev/null) || [[ "$json" != "{"* ]]; then
      _lint "$rel" 0 notice error "not YAML, or not a mapping (type: qa, item, rounds)"
      continue
    fi
    errs=$(jq -r --arg id "$id" "$QA_JQ_DEFS"'
      (if .type != "qa" then "type: \(.type // "none" | tostring): responses have type: qa" else empty end),
      (if .item != $id then "item: \(.item // "none" | tostring): the file is \($id)'"'"'s" else empty end),
      (if (.rounds | type) != "array" then "rounds: a list of rounds" else
        (.rounds[]? | .questions[]? | (qerrs("\(.id // "?")"; true)),
          (if (.space | type) != "string" then "\(.id // "?"): no space" else empty end),
          (if (.role | IN("responsible", "consulted")) | not then "\(.id // "?"): role \(.role // "none" | tostring): responsible or consulted" else empty end)),
        ([.rounds[]?.questions[]?.id | strings] | group_by(.) | map(select(length > 1) | .[0]) | .[] | "\(.): two questions have this id")
      end)' <<< "$json" 2>/dev/null) || errs="its questions could not be read"
    while IFS= read -r line; do [[ -z "$line" ]] || _lint "$rel" 0 notice error "$line"; done <<< "$errs"
  done
}
