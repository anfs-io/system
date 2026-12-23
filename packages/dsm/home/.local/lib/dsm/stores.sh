#!/usr/bin/env bash
# dsm's store finder: the docs stores here, their ids, the tree each one reads, and each space's
# stores.
#
# A docs store is the repository a space's space.yml names in `stores: {docs: <name>}` (a name as
# `wsm repo list --json` gives it; anfs-pvkbg), else, for a while, the one its repositories: entry
# marks `role: docs` (the old shape, read through wsm's role field; dsm lint says to migrate).
# A space with none reads its parent's, up the tree; `stores.register` likewise (absent: the
# parent's; at the top, the top's docs). The repository `stores.register` names is a store of its
# own when it is no space's docs (a register only, anfs-4ysxi): it has .anfs/id, .anfs/store.yml
# and notices/, no items needed. The store's own settings are its .anfs/store.yml (FORMAT.md
# 2.6): `prefix`, `planned`, `priorities`, `docs`. Its id is the repository's (lib/anfs/repo.sh's
# anfs_repo_id: .anfs/id).
#
# The store's repos (whose commits count for its items: _fmt_progress, the index) are its tree:
# every repository of the spaces that resolve their docs to it, but the stores themselves (and,
# in the old shape, role: reference ones). A source the space works on is one of its repositories
# too, an entry with `source: <org>/<label>` (wsm's, anfs-mtsyn: the source's clone, linked into the
# space), counted from the source's own directory even where the link is not made. The old
# `stores.also` is read by nothing (dsm lint says so; `wsm migrate` turns it into source: entries).
#
# A store not migrated yet (no .anfs/store.yml) is read from its old settings file (DSM_OLD_FILE),
# and dsm lint says to run `dsm migrate`. Of that file's old keys, `repos:` (a project's, before
# stores were found from spaces) is exactly the store's repos while its space has no stores:; a
# file with `name:` in a repo no space calls a store is an old project, read too.
#
# A repo a store names is an id, never a path: a source's (`anfs/kernel`; an organisation's
# default source `<org>/anfs`, or `<org>`), a wsm repository id (`anfs/runtime`) or
# `<space>/<name>`, resolved through `anfs source ls --json` and `wsm repo list --json`.
#
#   _pj_lists               the lists, into PJ_DIR[id] (its clone here; "" not cloned), PJ_SRC
#                           (the source ids), PJ_WSM (the wsm ids), PJ_ID_OF[canonical dir],
#                           PJ_ROLE[id] (wsm's role, the old shape's), PJ_SPACE[id], PJ_NAME[id]
#                           (its name in its space), PJ_SPDIR[space] (installed)
#   _pj_roles               PJ_DOCS_OF[space] and PJ_REG_OF[space]: the stores each space resolves
#                           to; PJ_PARENT[space]: its parent ("" at the top); PJ_STORE_OF[id] (1: a
#                           space's own docs); PJ_SPFILE[space] (its space.yml); PJ_OLD[space] (its
#                           stores are the old shape's role:)
#   _pj_space_dirs          PJ_SPACE_LINES: each installed space's directory and its store (#d),
#                           and every space's place in the tree (#t: dsm notice's)
#   _pj_discover            the cache's content (dsm.sh's _stores_load: STORES_HEAD, the
#                           watched paths, a line per store), on stdout
#
# Sourced by bin/dsm only when the cache is stale, and by the commands that write: never on
# check's and brief's path while the cache is fresh. Needs dsm.sh's functions (_canon,
# _common_of, _name_ok, _expand, ...), yq and jq. The bash floor.

# The store's own settings file, beside its .anfs/id (FORMAT.md 2.6; dsm.sh's DSM_STORE_FILE)
PJ_FILE="$DSM_STORE_FILE"

declare -gA PJ_DIR=() PJ_ID_OF=() PJ_KNOWN=() PJ_ROLE=() PJ_SPACE=() PJ_NAME=() PJ_SPDIR=() PJ_DOCS_OF=() PJ_REG_OF=()
declare -gA PJ_PARENT=() PJ_STORE_OF=() PJ_SPFILE=() PJ_OLD=() PJ_BYNAME=() PJ_REG_FROM=()
declare -ga PJ_SRC=() PJ_WSM=() PJ_WATCH=() PJ_SPACE_LINES=()
_PJ_LISTED=false _PJ_ROLES=false
# The repository id of a docs store (lib/anfs/repo.sh, anfs/anfs 0.46.0): an older core has none
# Each space's stores up the tree: lib/anfs/layers.sh (_pj_cascade)
declare -F anfs_layers_reset >/dev/null || source "$ANFS_LIB_DIR/layers.sh"
if ! declare -F anfs_repo_id >/dev/null && [[ -f "$ANFS_LIB_DIR/repo.sh" ]]; then
  # shellcheck source=/dev/null
  source "$ANFS_LIB_DIR/repo.sh"
fi

# The repositories anfs knows here (see the header). Each list's failure is a warning (outside
# check and brief) and that list is empty: a project naming its ids has them unresolved
_pj_lists() {
  local out id dir space path name c home sh
  $_PJ_LISTED && return 0
  _PJ_LISTED=true
  PJ_DIR=() PJ_ID_OF=() PJ_KNOWN=() PJ_SRC=() PJ_WSM=() PJ_WATCH=() PJ_ROLE=() PJ_SPACE=() PJ_NAME=() PJ_SPDIR=() PJ_BYNAME=()
  # what the lists are made from, for the cache: the source lists and their clones' directory,
  # the spaces' directory and, below, each installed space's and each clone
  sh="${WSM_SPACES_HOME:-}"
  if [[ -z "$sh" ]] && declare -F anfs_conf_value >/dev/null && anfs_conf_value wsm WSM_SPACES_HOME; then sh="$REPLY"; fi
  [[ -n "$sh" ]] || sh="$HOME/spaces"
  PJ_WATCH+=("$ANFS_MACHINE_FILE" "$ANFS_ORGS_DIR" ${ANFS_MACHINE_DEFAULT:+"$ANFS_MACHINE_DEFAULT"} "$ANFS_SOURCES_HOME" "$sh")
  if command -v anfs >/dev/null 2>&1; then
    if out=$(anfs source ls --json </dev/null 2>/dev/null); then
      while IFS=$'\t' read -r id dir; do
        [[ -n "$id" ]] || continue
        [[ -n "$dir" && -d "$dir" ]] || dir=""
        PJ_SRC+=("$id") PJ_KNOWN[$id]=src PJ_DIR[$id]="$dir"
        # an organisation's default source, <org>/anfs, is named <org> too (a source: entry's id)
        [[ "$id" != */anfs ]] || { PJ_KNOWN[${id%/anfs}]=src PJ_DIR[${id%/anfs}]="$dir"; }
        if [[ -n "$dir" ]]; then _canon "$dir"; PJ_ID_OF[$REPLY]="${PJ_ID_OF[$REPLY]:-$id}"; PJ_WATCH+=("$dir"); fi
      done < <(jq -r '.[] | [.source // "", .path // ""] | @tsv' <<< "$out" 2>/dev/null)
    else
      $_DSM_HOT || anfs_warn "anfs source ls failed: the sources' repos are not found"
    fi
  fi
  if command -v wsm >/dev/null 2>&1; then
    if out=$(wsm repo list --json </dev/null 2>/dev/null); then
      local role
      # fields joined by US, not a tab: an empty one (a repository not cloned has no dir) is kept
      while IFS="$US" read -r id dir space path role name src; do
        [[ -n "$id" ]] || continue
        [[ -n "$dir" && -d "$dir" ]] || dir=""
        # its name (wsm 0.23's name:; an older wsm's path, the same by default)
        [[ -n "$name" ]] || name="$path"
        # a source: entry not linked into its space (yet): the source's own clone, by its id
        if [[ -z "$dir" && -n "$src" && -n "${PJ_DIR[$src]:-}" ]]; then
          PJ_WSM+=("$id") PJ_KNOWN[$id]=wsm PJ_DIR[$id]="${PJ_DIR[$src]}" PJ_ROLE[$id]="${role:-code}" PJ_SPACE[$id]="$space" PJ_NAME[$id]="$name"
          [[ -z "$space" || -z "$name" ]] || PJ_BYNAME["$space/$name"]="$id"
          continue
        fi
        PJ_WSM+=("$id") PJ_KNOWN[$id]=wsm PJ_DIR[$id]="$dir" PJ_ROLE[$id]="${role:-code}" PJ_SPACE[$id]="$space" PJ_NAME[$id]="$name"
        [[ -z "$space" || -z "$name" ]] || PJ_BYNAME["$space/$name"]="$id"
        [[ -n "$dir" ]] || continue
        _canon "$dir"; PJ_ID_OF[$REPLY]="${PJ_ID_OF[$REPLY]:-$id}"
        PJ_WATCH+=("$dir")
        # the space's directory and those above it, up to the spaces' (a repo cloned, a space installed)
        home="${dir%/"$path"}"
        [[ -n "$path" && "$home" != "$dir" ]] || continue
        if [[ -n "$space" && -z "${PJ_SPDIR[$space]:-}" ]]; then
          PJ_SPDIR[$space]="$home"
          # its space.yml: its stores (followed: a link into the source)
          PJ_WATCH+=("$home/space.yml")
        fi
        c="$home"
        while [[ -n "$c" && "$c" != "$sh" && "$c" != / && "$c" == "$sh"/* ]]; do
          PJ_WATCH+=("$c")
          c="${c%/*}"
        done
        [[ "$home" == "$sh"/* ]] || PJ_WATCH+=("$home")
      done < <(jq -r '.[] | [.repository // "", .dir // "", .space // "", .path // "", .role // "", .name // "", .source // ""] | map(tostring) | join("\u001f")' <<< "$out" 2>/dev/null)
    else
      $_DSM_HOT || anfs_warn "wsm repo list failed: the spaces' repos are not found"
    fi
  fi
  return 0
}

# A repo a space names by name, into REPLY (a wsm repository id): <name> of space <space>, or
# <space>/<name> beyond it, or a wsm repository id as it is; 1 when wsm lists none of those
_pj_by_name() {
  local space="$1" ref="$2"
  REPLY=""
  if [[ "$ref" != */* && -n "${PJ_BYNAME["$space/$ref"]:-}" ]]; then REPLY="${PJ_BYNAME["$space/$ref"]}"; return 0; fi
  if [[ -n "${PJ_BYNAME[$ref]:-}" ]]; then REPLY="${PJ_BYNAME[$ref]}"; return 0; fi
  if [[ "${PJ_KNOWN[$ref]:-}" == wsm ]]; then REPLY="$ref"; return 0; fi
  return 1
}

# The parent of space <s> among the spaces known (the nearest whose id is a proper prefix of its
# own), into REPLY; "" at the top
_pj_parent_of() {
  local p="$1"
  REPLY=""
  while [[ "$p" == */* ]]; do
    p="${p%/*}"
    if [[ -n "${_PJ_SPACES[$p]+x}" ]]; then REPLY="$p"; return 0; fi
  done
}

# Each space's stores (see the header). With a wsm that says each space's space.yml (wsm ls
# --json's file, wsm 0.23), read here, one yq for them all: `stores:` (docs, register: names),
# else the old shape's role: (wsm's role field). An older wsm: wsm role list --json --role=docs, as
# before. _PJ_ROLES_OK false when neither can say (a wsm before 0.20.0): a store then reads its
# own space's code repos only
_PJ_ROLES_OK=false
declare -gA _PJ_SPACES=()
_pj_roles() {
  local out space repo parent f i d r k v
  $_PJ_ROLES && return 0
  _PJ_ROLES=true
  PJ_DOCS_OF=() PJ_REG_OF=() PJ_REG_FROM=() PJ_PARENT=() PJ_STORE_OF=() PJ_SPFILE=() PJ_OLD=() _PJ_SPACES=()
  _pj_lists
  command -v wsm >/dev/null 2>&1 || return 0
  local -a files=() fspaces=()
  if out=$(wsm ls --json </dev/null 2>/dev/null) && jq -e 'any(.[]?; has("file"))' >/dev/null 2>&1 <<< "$out"; then
    while IFS=$'\t' read -r space f; do
      [[ -n "$space" ]] || continue
      _PJ_SPACES[$space]=1
      [[ -n "$f" && -f "$f" ]] || continue
      PJ_SPFILE[$space]="$f" files+=("$f") fspaces+=("$space")
      PJ_WATCH+=("$f")
    done < <(jq -r '.[]? | [.space // "", .file // ""] | @tsv' <<< "$out" 2>/dev/null)
    _PJ_ROLES_OK=true
    local -A own_docs=() own_reg=() has_stores=()
    if [[ ${#files[@]} -gt 0 ]]; then
      # every document of each file, merged (anfs-a14pw's two-document files)
      while IFS=$'\t' read -r i k v; do
        [[ "$i" =~ ^[0-9]+$ && -n "${fspaces[$i]:-}" ]] || continue
        space="${fspaces[$i]}"
        case "$k" in
          S) has_stores[$space]=1 ;;
          D) [[ -n "$v" ]] && _pj_by_name "$space" "$v" && own_docs[$space]="$REPLY" ;;
          R) [[ -n "$v" ]] && _pj_by_name "$space" "$v" && own_reg[$space]="$REPLY" ;;
        esac
      done < <(yq ea -o=json -I=0 'select(tag == "!!map") | {"i": fileIndex, "s": has("stores"), "st": .stores}' "${files[@]}" 2>/dev/null |
        jq -r '.i as $i | (select(.s) | [.i, "S", ""]), (select(.st | type == "object") | .st |
          ((.docs // "" | select(type == "string" and . != "") | [$i, "D", .]), (.register // "" | select(type == "string" and . != "") | [$i, "R", .])))
          | @tsv' 2>/dev/null)
    fi
    # the old shape: a repository of the space with role: docs (register), as wsm says it
    for r in ${PJ_WSM[@]+"${PJ_WSM[@]}"}; do
      space="${PJ_SPACE[$r]:-}"
      [[ -n "$space" && -z "${has_stores[$space]:-}" ]] || continue
      case "${PJ_ROLE[$r]:-code}" in
        docs) [[ -n "${own_docs[$space]:-}" ]] || { own_docs[$space]="$r"; PJ_OLD[$space]=1; } ;;
        register) [[ -n "${own_reg[$space]:-}" ]] || { own_reg[$space]="$r"; PJ_OLD[$space]=1; } ;;
        reference) PJ_OLD[$space]=1 ;;
      esac
    done
    for r in "${own_docs[@]}"; do PJ_STORE_OF[$r]=1; done
    # each space's, up the tree
    for space in "${!_PJ_SPACES[@]}"; do
      _pj_parent_of "$space"; PJ_PARENT[$space]="$REPLY"
    done
    _pj_cascade
    return 0
  fi
  # an older wsm: the stores are its repos of role docs (the old shape)
  for r in ${PJ_WSM[@]+"${PJ_WSM[@]}"}; do
    [[ "${PJ_ROLE[$r]:-code}" != docs ]] || PJ_STORE_OF[$r]=1
    [[ "${PJ_ROLE[$r]:-code}" == code || -z "${PJ_SPACE[$r]:-}" ]] || PJ_OLD[${PJ_SPACE[$r]}]=1
  done
  out=$(wsm role list --json --role=docs </dev/null 2>/dev/null) || return 0
  _PJ_ROLES_OK=true
  while IFS="$US" read -r space repo parent; do
    [[ -n "$space" ]] || continue
    _PJ_SPACES[$space]=1
    PJ_PARENT[$space]="$parent"
    [[ -n "$repo" ]] || continue
    PJ_DOCS_OF[$space]="$repo"
  done < <(jq -r '.[] | select(.role == "docs") | [.space // "", .repository // "", .parent // ""] | map(tostring) | join("\u001f")' <<< "$out" 2>/dev/null)
}

# Each space's docs and register, the nearest up the tree that names one, on lib/anfs/layers.sh
# (anfs-of5oc): the layers lowest first are the default (register: the top space's docs), then
# each distance up the tree, the farthest first, to the space's own (up.0): layer up.<k> holds,
# for every space, what the space <k> levels above it names. One layer per distance, not per
# space, so the merge is a yq call a level. Into PJ_DOCS_OF, PJ_REG_OF and PJ_REG_FROM (own, the
# ancestor's id, default). Reads _pj_roles' own_docs and own_reg.
_pj_cascade() {
  local space s n k max=0 key j v from q
  local -A chain=() len=()
  for space in "${!_PJ_SPACES[@]}"; do
    s="$space" n=0
    while [[ -n "$s" ]] && (( n < 64 )); do chain[$space.$n]="$s" n=$((n + 1)) s="${PJ_PARENT[$s]:-}"; done
    len[$space]=$n
    (( n <= max )) || max=$n
  done
  anfs_layers_reset
  j=""
  for space in "${!_PJ_SPACES[@]}"; do
    v="${own_docs[${chain[$space.$((len[$space] - 1))]}]:-}"
    [[ -n "$v" ]] || continue
    _pj_json "$space"; q="$REPLY"
    _pj_json "$v"; j+=",$q:{\"register\":$REPLY}"
  done
  [[ -z "$j" ]] || anfs_layers_add default --json "{${j#,}}"
  for (( k = max - 1; k >= 0; k-- )); do
    j=""
    for space in "${!_PJ_SPACES[@]}"; do
      s="${chain[$space.$k]:-}"
      [[ -n "$s" ]] || continue
      v=""
      if [[ -n "${own_docs[$s]:-}" ]]; then _pj_json "${own_docs[$s]}"; v+=",\"docs\":$REPLY"; fi
      if [[ -n "${own_reg[$s]:-}" ]]; then _pj_json "${own_reg[$s]}"; v+=",\"register\":$REPLY"; fi
      [[ -n "$v" ]] || continue
      _pj_json "$space"; j+=",$REPLY:{${v#,}}"
    done
    [[ -z "$j" ]] || anfs_layers_add "up.$k" --json "{${j#,}}"
  done
  anfs_layers_merge || { anfs_warn "the stores up the tree: $ANFS_LAYERS_ERR"; return 0; }
  for space in "${!_PJ_SPACES[@]}"; do
    anfs_layers_key "$space"; key="$REPLY"
    if anfs_layers_get "$key.docs"; then
      k="${ANFS_LAYERS_FROM#up.}"
      PJ_DOCS_OF[$space]="${own_docs[${chain[$space.$k]}]}"
    fi
    anfs_layers_get "$key.register" || continue
    from="$ANFS_LAYERS_FROM"
    if [[ "$from" == default ]]; then
      PJ_REG_OF[$space]="${own_docs[${chain[$space.$((len[$space] - 1))]}]}" PJ_REG_FROM[$space]=default
    else
      k="${from#up.}"
      PJ_REG_OF[$space]="${own_reg[${chain[$space.$k]}]}"
      if (( k == 0 )); then PJ_REG_FROM[$space]=own; else PJ_REG_FROM[$space]="${chain[$space.$k]}"; fi
    fi
  done
}

# A JSON string for <text>, quotes included, into REPLY (no fork)
_pj_json() {
  local s="${1//\\/\\\\}"
  s="${s//\"/\\\"}"
  REPLY="\"$s\""
}

# The store above store <sid> (a wsm repository id) into REPLY: the docs its space's parent
# resolves to (the nearest store up the tree past its own space), "" at the top (anfs-hw0r8). A
# store never names itself (a parent that resolves back to it), so a walk up always ends
_pj_up() {
  local sid="$1" sp parent
  REPLY=""
  _pj_roles
  sp="${PJ_SPACE[$sid]:-}"
  [[ -n "$sp" ]] || return 0
  parent="${PJ_PARENT[$sp]:-}"
  [[ -n "$parent" ]] || return 0
  REPLY="${PJ_DOCS_OF[$parent]:-}"
  [[ "$REPLY" != "$sid" ]] || REPLY=""
}

# The repositories of store <sid>'s tree (a wsm repository id), RS-joined into REPLY: each wsm
# repository whose space resolves its docs to <sid>, but a store (a space's docs or register) and,
# in the old shape, a role: reference one
_pj_tree_ids() {
  local sid="$1" r sr sp="${PJ_SPACE[$1]:-}" out=""
  local -A regs=()
  _pj_roles
  for r in "${PJ_REG_OF[@]}"; do regs[$r]=1; done
  for r in ${PJ_WSM[@]+"${PJ_WSM[@]}"}; do
    [[ -z "${PJ_STORE_OF[$r]:-}" && -z "${regs[$r]:-}" ]] || continue
    # a role is read only in a space of the old shape (none in one with stores:)
    sr="${PJ_SPACE[$r]:-}"
    if [[ -n "$sr" && -n "${PJ_OLD[$sr]:-}" ]]; then
      case "${PJ_ROLE[$r]:-code}" in docs|register|reference) continue ;; esac
    fi
    if $_PJ_ROLES_OK; then [[ "${PJ_DOCS_OF[${PJ_SPACE[$r]:-}]:-}" == "$sid" ]] || continue
    else [[ -n "$sp" && "${PJ_SPACE[$r]:-}" == "$sp" ]] || continue
    fi
    out+="${out:+$RS}$r"
  done
  REPLY="$out"
}

# Resolve one id into REPLY (its clone's directory); 1 and PJ_WHY (unknown, not cloned here, a
# path) when it does not resolve. An id is a source's (anfs source ls: <org>, <org>/<label>) or a wsm
# repository's (<space>/<path>, or <space>/<name>): <org>/<name> may be either
_pj_resolve() {
  local id="$1"
  REPLY="" PJ_WHY=""
  if [[ "$id" == /* || "$id" == "~"* || "$id" == .* ]]; then PJ_WHY="a path, not an id"; return 1; fi
  if [[ -z "${PJ_KNOWN[$id]:-}" && -n "${PJ_BYNAME[$id]:-}" ]]; then id="${PJ_BYNAME[$id]}"; fi
  if [[ -z "${PJ_KNOWN[$id]:-}" ]]; then
    local s org=false
    for s in ${PJ_SRC[@]+"${PJ_SRC[@]}"}; do [[ "${s%%/*}" != "${id%%/*}" ]] || { org=true; break; }; done
    if [[ "$id" != */* ]]; then PJ_WHY="no such source (anfs source ls)"
    elif [[ "$id" != */*/* ]] && $org; then PJ_WHY="no such source or wsm repository (anfs source ls, wsm repo list)"
    else PJ_WHY="no such wsm repository (wsm repo list)"; fi
    return 1
  fi
  if [[ -z "${PJ_DIR[$id]}" ]]; then
    if [[ "${PJ_KNOWN[$id]}" == wsm ]]; then PJ_WHY="not cloned here (wsm repo install $id)"
    else PJ_WHY="not cloned here (anfs source update $id)"; fi
    return 1
  fi
  REPLY="${PJ_DIR[$id]}"
}

# Severity of an unresolved id's reason: error (the source names something that is no repo),
# warning (a repo this machine has not cloned)
_pj_sev() { case "$1" in "not cloned here"*) REPLY=warning ;; *) REPLY=error ;; esac; }

# A label for a store whose settings give none, from its space's id (anfs-dev: anfsdev) into REPLY
_pj_label() {
  local l="${1##*/}"
  l="${l,,}" l="${l//[^a-z0-9]/}"
  while [[ -n "$l" && ! "$l" =~ ^[a-z] ]]; do l="${l#?}"; done
  REPLY="${l:0:12}"
}

# What store <space>'s space.yml says of the store: PJ_HAS_STORES (true when it has stores:, the new
# shape) and PJ_ALSO_OLD (true when it still has stores.also, read by nothing now: dsm lint says so)
_pj_spacefile() {
  local f="$1" out
  PJ_HAS_STORES=false PJ_ALSO_OLD=false
  [[ -n "$f" && -f "$f" ]] || return 0
  out=$(yq ea -r '. as $d ireduce ({}; . * ($d // {})) | [has("stores"), ((.stores | tag) == "!!map" and .stores.also != null)] | join(" ")' "$f" 2>/dev/null) || return 0
  [[ "$out" != "true "* ]] || PJ_HAS_STORES=true
  [[ "$out" != *" true" ]] || PJ_ALSO_OLD=true
}

# Read a store (or an old project: <mode> project; a register only: <mode> register) into the
# cache's line, printed (dsm.sh's _stores_load reads its fields): <its settings file> <the repo's
# id> <its dir> [store|register|project]. Its status is ok, or why it is skipped. Its prefix comes
# from its settings, its tree from the spaces, the repos beyond it from its space's space.yml; the
# old keys where the space does not say, each named in the line's deprecated field ("unmigrated":
# read from DSM_OLD_FILE)
_pj_line() {
  local file="$1" sid="$2" sdir="$3" mode="${4:-project}" json='{}' name="" status="" prefix="" scanon scommon=""
  local kind id rest space="" spfile="" hasrepos=false store="" dep=""
  local -a ids=() inames=() rpaths=() rcanon=() rcommon=() unres=() kept=() away=()
  local -A intree=()
  _canon "$sdir"; scanon="$REPLY"
  _common_of "$sdir" && scommon="$REPLY"
  if [[ -f "$file" ]] && ! json=$(yq -o=json -I=0 '.' "$file" 2>/dev/null); then status="not YAML"; json='{}'; fi
  [[ -n "$json" && "$json" != null ]] || json='{}'
  # one jq: what each key of the settings is (another tool's keys in an old file are not read)
  # shellcheck disable=SC2016
  local prog='
    def t: type;
    if t != "object" then "E\tnot a map (prefix:, docs:, ...)"
    else
      ("N\t" + (if (.name|t) == "string" then .name elif .name == null then "" else "!" end)),
      ("P\t" + (if (.prefix|t) == "string" then .prefix elif .prefix == null then "" else "!" end)),
      (if .repos == null then empty elif (.repos|t) != "array" then "E\trepos: not a list of ids"
       else ("K\t", (.repos[] | if t == "string" then "R\t" + . else "X\trepos: an item is not an id" end)) end)
    end'
  while IFS=$'\t' read -r kind rest; do
    case "$kind" in
      E) status="$rest" ;;
      X) [[ -n "$status" ]] || status="$rest" ;;
      N) name="$rest" ;;
      P) prefix="$rest" ;;
      K) hasrepos=true ;;
      R) ids+=("$rest") ;;
      W) unres+=("warning - $rest") ;;
    esac
  done < <(jq -r "$prog" <<< "$json" 2>/dev/null)
  [[ "$mode" == project || -f "$sdir/$PJ_FILE" ]] || dep+="${dep:+ }unmigrated"
  if [[ "$mode" == store ]]; then
    space="${PJ_SPACE[$sid]:-}" spfile="${PJ_SPFILE[$space]:-}"
    if [[ -z "$spfile" ]]; then spfile="${PJ_SPDIR[$space]:-}"; [[ -z "$spfile" ]] || spfile="$spfile/space.yml"; fi
    _pj_spacefile "$spfile"
    ! $PJ_ALSO_OLD || dep+="${dep:+ }also"
    # its stores named by role: (the old shape), not stores:
    $PJ_HAS_STORES || [[ -z "${PJ_OLD[$space]:-}" && "${PJ_ROLE[$sid]:-code}" != docs ]] || dep+="${dep:+ }roles"
    [[ -z "$name" ]] || dep+="${dep:+ }name"
    # its repos: the old settings file's repos: while the space has no stores: (exactly those, as
    # before); else its tree's, the sources its repositories name among them
    if $hasrepos && ! $PJ_HAS_STORES; then
      dep+="${dep:+ }repos"
    else
      $hasrepos && dep+="${dep:+ }repos-ignored"
      ids=()
      _pj_tree_ids "$sid"
      [[ -z "$REPLY" ]] || IFS="$RS" read -ra ids <<< "$REPLY"
      # a repo of the tree not cloned here is this machine's: left out, not said (one named is said)
      for id in ${ids[@]+"${ids[@]}"}; do intree[$id]=1; done
    fi
  fi
  if [[ -z "$status" ]]; then
    if [[ "$mode" == project && -z "$name" ]]; then status="name: missing (the project's name)"
    elif [[ "$name" == "!" ]] || [[ -n "$name" ]] && ! _name_ok "$name"; then status="name: not a plain name (letters, digits, . _ -)"
    elif [[ "$prefix" == "!" ]] || [[ -n "$prefix" && ! "$prefix" =~ ^[a-z][a-z0-9]{0,11}$ ]]; then
      status="prefix: not an id prefix (lowercase letters and digits, a letter first, at most 12)"
    fi
  fi
  # the label: the prefix, else the old name, else the space's
  if [[ "$mode" != project ]]; then
    if [[ -n "$prefix" && "$prefix" != "!" ]]; then name="$prefix"
    elif [[ -z "$name" || "$name" == "!" ]]; then _pj_label "${space:-$sid}"; name="${REPLY:-${sid//\//-}}"
    fi
  elif [[ -z "$name" || "$name" == "!" ]]; then name="${sid//\//-}"
  fi
  # the store's id: the repository's (lib/anfs/repo.sh), "" when it has none (dsm lint says so)
  if declare -F anfs_repo_id >/dev/null && anfs_repo_id "$sdir"; then store="$REPLY"; fi
  for id in ${ids[@]+"${ids[@]}"}; do
    if [[ -n "${intree[$id]:-}" && -z "${PJ_DIR[$id]:-}" ]]; then
      [[ "${PJ_KNOWN[$id]:-}" != wsm ]] || away+=("${PJ_SPACE[$id]}/${PJ_NAME[$id]}")
      continue
    fi
    kept+=("$id")
    if _pj_resolve "$id"; then
      rpaths+=("$REPLY")
      _canon "$REPLY"; rcanon+=("$REPLY")
      if _common_of "$REPLY"; then rcommon+=("$REPLY"); else rcommon+=(""); fi
    else
      _pj_sev "$PJ_WHY"
      unres+=("$REPLY $id $PJ_WHY")
    fi
    # its name, as a space names it: <space>/<name> for a wsm repository, the id itself else
    local nid="$id"
    [[ -z "${PJ_BYNAME[$nid]:-}" || -n "${PJ_KNOWN[$nid]:-}" ]] || nid="${PJ_BYNAME[$nid]}"
    if [[ "${PJ_KNOWN[$nid]:-}" == wsm ]]; then inames+=("${PJ_SPACE[$nid]}/${PJ_NAME[$nid]}"); else inames+=("$id"); fi
  done
  [[ "$mode" != project ]] || dep="project"
  if [[ "$mode" == register ]]; then
    space="${PJ_SPACE[$sid]:-}" spfile="${PJ_SPFILE[$space]:-}"
    if [[ -z "$spfile" ]]; then spfile="${PJ_SPDIR[$space]:-}"; [[ -z "$spfile" ]] || spfile="$spfile/space.yml"; fi
  fi
  # the store above it (its parent space's docs: anfs-hw0r8), a store's only
  local up=""
  if [[ "$mode" == store ]]; then _pj_up "$sid"; up="$REPLY"; fi
  local deffile="$file"
  [[ "$mode" == project || -z "$spfile" ]] || deffile="$spfile"
  local IFS="$RS"
  local kind=docs
  [[ "$mode" != register ]] || kind=register
  printf '%s\n' "$name$US$deffile$US${status:-ok}$US$kind$US$sdir$US$scanon$US$scommon$US${rpaths[*]}$US${rcanon[*]}$US${rcommon[*]}$US$prefix$US$sid$US${kept[*]}$US${inames[*]}$US${unres[*]}$US$store$US$space$US$dep$US$up$US$file$US${away[*]}"
}

# The cache's content (see the header): every space's docs store cloned here is a store, and every
# register that is no space's docs but has .anfs/id, .anfs/store.yml and notices/ (a register
# only); then, for a while, every repo whose old settings file names a project (name:) that no
# space calls a store. Two of one label: the second is skipped, naming the first
_pj_discover() {
  local id dir f line name w mode
  local -a found=() cands=()
  local -A seen_dir=() names=()
  _pj_lists
  _pj_roles
  for id in ${PJ_WSM[@]+"${PJ_WSM[@]}"}; do
    [[ -n "${PJ_STORE_OF[$id]:-}" && -n "${PJ_DIR[$id]}" ]] && cands+=("store$US$id")
  done
  local -A regs=()
  for id in "${PJ_REG_OF[@]}"; do regs[$id]=1; done
  for id in "${!regs[@]}"; do
    dir="${PJ_DIR[$id]:-}"
    [[ -z "${PJ_STORE_OF[$id]:-}" && -n "$dir" ]] || continue
    PJ_WATCH+=("$dir/$PJ_FILE" "$dir/notices")
    [[ -f "$dir/.anfs/id" && -f "$dir/$PJ_FILE" && -d "$dir/notices" ]] && cands+=("register$US$id")
  done
  for id in ${PJ_SRC[@]+"${PJ_SRC[@]}"} ${PJ_WSM[@]+"${PJ_WSM[@]}"}; do cands+=("project$US$id"); done
  for w in ${cands[@]+"${cands[@]}"}; do
    mode="${w%%"$US"*}" id="${w#*"$US"}"
    dir="${PJ_DIR[$id]}"
    [[ -n "$dir" ]] || continue
    _canon "$dir"
    [[ -z "${seen_dir[$REPLY]:-}" ]] || continue
    # its settings: .anfs/store.yml, else (not migrated yet) the old file
    f="$dir/$PJ_FILE"
    [[ "$mode" == register || -f "$f" || ! -f "$dir/$DSM_OLD_FILE" ]] || f="$dir/$DSM_OLD_FILE"
    if [[ "$mode" == project ]]; then
      f="$dir/$DSM_OLD_FILE"
      [[ -f "$f" && ! -f "$dir/$PJ_FILE" ]] || continue
      # a store's own settings (no name:) in a repo no space calls a store: not a project
      yq -e '.name != null' "$f" >/dev/null 2>&1 || { yq -e 'tag == "!!map"' "$f" >/dev/null 2>&1 && continue; }
    fi
    seen_dir[$REPLY]=1
    PJ_WATCH+=("$dir/$PJ_FILE" "$dir/$DSM_OLD_FILE" "$dir/.anfs/id")
    # an id written and not committed yet: found again at the repo's next commit (its index)
    if [[ -f "$dir/.anfs/id" ]] && declare -F anfs_repo_id >/dev/null && ! anfs_repo_id "$dir"; then
      _common_of "$dir" && PJ_WATCH+=("$REPLY/index")
    fi
    line=$(_pj_line "$f" "$id" "$dir" "$mode")
    name="${line%%"$US"*}"
    # a docs store whose prefix another store has (anfs-ivt4w: its bare ids are ambiguous, and
    # qualified by its id): named <prefix>.<space> ("/" made "."), its prefix kept
    if [[ -n "${names[$name]:-}" && "$mode" == store && -n "${PJ_SPACE[$id]:-}" && -f "$dir/.anfs/id" ]]; then
      local alt="$name.${PJ_SPACE[$id]//\//.}"
      if [[ -z "${names[$alt]:-}" ]]; then name="$alt" line="$alt$US${line#*"$US"}"; fi
    fi
    if [[ -n "${names[$name]:-}" ]]; then
      local rest="${line#*"$US"}"; rest="${rest#*"$US"}"; rest="${rest#*"$US"}"
      line="$name$US$f${US}the name $name is $(anfs_display "${names[$name]}")'s too$US$rest"
    else
      names[$name]="$f"
    fi
    found+=("$line")
  done
  _pj_space_dirs
  printf '%s\n' "$STORES_HEAD"
  for w in ${PJ_WATCH[@]+"${PJ_WATCH[@]}"}; do
    [[ -n "$w" ]] || continue
    if [[ -e "$w" ]]; then printf '#w %s\n' "$w"; else printf '#a %s\n' "$w"; fi
  done
  [[ ${#PJ_SPACE_LINES[@]} -eq 0 ]] || printf '%s\n' "${PJ_SPACE_LINES[@]}" | LC_ALL=C sort
  [[ ${#found[@]} -eq 0 ]] || printf '%s\n' "${found[@]}" | LC_ALL=C sort
}

# Each installed space's directory and the docs store it resolves to (wsm ls, the stores), for
# the cache: PJ_SPACE_LINES, "#d <dir> US <the store's wsm id> US <space> US <its register's>" each, and each one's
# space.yml watched. A space's directory is its store's even when no repo of it is in it (a space
# with no docs and no repos of its own reads its parent's: anfs-kkeka). Then every space known
# (the stores', wsm ls's), "#t <space> US <parent> US <docs> US <register> US <register from> US
# <dir>" each (its directory as found, "" not installed): the tree dsm notice reads (notice.sh's
# _nt_tree), which would cost it wsm and a yq per space.yml every time
_pj_space_dirs() {
  local out s d
  local -A dirs=() known=()
  PJ_SPACE_LINES=()
  for s in "${!PJ_SPDIR[@]}"; do dirs[$s]="${PJ_SPDIR[$s]}" known[$s]=1; done
  for s in "${!PJ_PARENT[@]}" "${!PJ_DOCS_OF[@]}"; do known[$s]=1; done
  if command -v wsm >/dev/null 2>&1 && out=$(wsm ls --json </dev/null 2>/dev/null); then
    while IFS=$'\t' read -r s d; do
      [[ -n "$s" ]] || continue
      known[$s]=1
      [[ -n "$d" && -d "$d" ]] || continue
      dirs[$s]="$d"
    done < <(jq -r '.[]? | [.space // "", .dir // ""] | @tsv' <<< "$out" 2>/dev/null)
  fi
  for s in "${!dirs[@]}"; do
    [[ -n "${PJ_DOCS_OF[$s]:-}" ]] || continue
    _canon "${dirs[$s]}"
    PJ_WATCH+=("$REPLY/space.yml")
    PJ_SPACE_LINES+=("#d $REPLY$US${PJ_DOCS_OF[$s]}$US$s$US${PJ_REG_OF[$s]:-}")
  done
  for s in "${!known[@]}"; do
    PJ_SPACE_LINES+=("#t $s$US${PJ_PARENT[$s]:-}$US${PJ_DOCS_OF[$s]:-}$US${PJ_REG_OF[$s]:-}$US${PJ_REG_FROM[$s]:-}$US${dirs[$s]:-}")
  done
}
