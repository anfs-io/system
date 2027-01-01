#!/usr/bin/env bash
# dsm's store finder: the docs stores here, their ids, the tree each one reads, and each space's
# stores.
#
# A docs store is the repository a space's space.yml names in `dsm: {stores: {docs: <name>}}` (a
# name as `wsm repo list --json` gives it; anfs-pvkbg), read through wsm ls --json's sections. A
# space with none reads its parent's, up the tree; `dsm.stores.register` likewise (absent: the
# parent's; at the top, the top's docs). The repository `dsm.stores.register` names is a store of its
# own when it is no space's docs (a register only, anfs-4ysxi): it has store.yml and notices/, no
# items needed. A store is a directory with store.yml at its root (FORMAT.md 1, 2.6; spigot,
# 43zj1tmiuo): its id (`id:`, which names its index and its references across stores) and every
# setting, `prefix`, `planned`, `priorities`, `docs`, `glossary`, `format`.
#
# The store's repos (whose commits count for its items: _fmt_progress, the index) are its tree:
# every repository of the spaces that resolve their docs to it, but the stores themselves. A
# source the space works on is one of its repositories too, an entry with `source: <org>/<label>`
# (wsm's, anfs-mtsyn: the source's clone, linked into the space), counted from the source's own
# directory even where the link is not made.
#
# A store not migrated yet (no store.yml: a store before format 4, its settings and id in .anfs/)
# is read from its old files (DSM_OLD_FILE, DSM_OLD_ID_FILE) only for dsm migrate, and dsm validate
# says it is not migrated; old keys (name:, repos:) are read by nothing (dsm validate says so).
#
# A repo a store names is an id, never a path: a source's (`anfs/kernel`; an organisation's
# default source `<org>/anfs`, or `<org>`), a wsm repository id (`anfs/runtime`) or
# `<space>/<name>`, resolved through `anfs source ls --json` and `wsm repo list --json`.
#
#   _pj_lists               the lists, into PJ_DIR[id] (its clone here; "" not cloned), PJ_SRC
#                           (the source ids), PJ_WSM (the wsm ids), PJ_ID_OF[canonical dir],
#                           PJ_SPACE[id], PJ_NAME[id] (its name in its space), PJ_SPDIR[space]
#                           (installed)
#   _pj_roles               PJ_DOCS_OF[space] and PJ_REG_OF[space]: the stores each space resolves
#                           to; PJ_PARENT[space]: its parent ("" at the top); PJ_STORE_OF[id] (1: a
#                           space's own docs); PJ_SPFILE[space] (its space.yml)
#   _pj_space_dirs          PJ_SPACE_LINES: each installed space's directory and its store (#d),
#                           and every space's place in the tree (#t: dsm notice's)
#   _pj_discover            the cache's content (dsm.sh's _stores_load: STORES_HEAD, the
#                           watched paths, a line per store), on stdout
#
# Sourced by bin/dsm only when the cache is stale, and by the commands that write: never on
# check's and brief's path while the cache is fresh. Needs core's anfs_canon_reply, dsm.sh's (
# _common_of, _name_ok, _expand, ...), yq and jq. The bash floor.

# The store's own settings file, its id in it (FORMAT.md 2.6; dsm.sh's DSM_STORE_FILE)
PJ_FILE="$DSM_STORE_FILE"
# A store's id: 10 of a-z and 0-9 (wsm's repositories' and spaces' shape; what names its index)
PJ_SID_RE='^[a-z0-9]{10}$'


declare -gA PJ_DIR=() PJ_ID_OF=() PJ_KNOWN=() PJ_SPACE=() PJ_NAME=() PJ_PATH=() PJ_SPDIR=() PJ_DOCS_OF=() PJ_REG_OF=()
declare -gA PJ_PARENT=() PJ_STORE_OF=() PJ_SPFILE=() PJ_BYNAME=() PJ_REG_FROM=()
declare -ga PJ_SRC=() PJ_WSM=() PJ_WATCH=() PJ_SPACE_LINES=()
_PJ_LISTED=false _PJ_ROLES=false PJ_SH=""
# Each space's stores up the tree: lib/anfs/layers.sh (_pj_cascade)
declare -F anfs_layers_reset >/dev/null || source "$_ANFS_LIB_DIR/layers.sh"

# The repositories anfs knows here (see the header). Each list's failure is a warning (outside
# check and brief) and that list is empty: a store naming its ids has them unresolved
_pj_lists() {
  local out id dir space path name c home sh
  $_PJ_LISTED && return 0
  _PJ_LISTED=true
  PJ_DIR=() PJ_ID_OF=() PJ_KNOWN=() PJ_SRC=() PJ_WSM=() PJ_WATCH=() PJ_SPACE=() PJ_NAME=() PJ_PATH=() PJ_SPDIR=() PJ_BYNAME=()
  # what the lists are made from, for the cache: the source lists and their clones' directory,
  # the spaces' directory and, below, each installed space's and each clone
  # (the organisations' root: each one's spaces/ under it, organizations/<org>/spaces; anfs-384f5)
  if declare -F anfs_root >/dev/null; then anfs_root data.organizations; sh="$REPLY"
  else sh="${ANFS_DATA_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/anfs}/organizations"; fi
  PJ_SH="$sh"
  PJ_WATCH+=("$_ANFS_MACHINE_FILE" "$ANFS_ORGS_DIR" ${_ANFS_MACHINE_DEFAULT:+"$_ANFS_MACHINE_DEFAULT"} "$_ANFS_SOURCES_DIR" "$sh")
  if command -v anfs >/dev/null 2>&1; then
    # only the ids and paths: no clone's git asked (jersey anfs-6deiy)
    if out=$(anfs source ls --json --columns source,path </dev/null 2>/dev/null); then
      while IFS=$'\t' read -r id dir; do
        [[ -n "$id" ]] || continue
        [[ -n "$dir" && -d "$dir" ]] || dir=""
        PJ_SRC+=("$id") PJ_KNOWN[$id]=src PJ_DIR[$id]="$dir"
        # an organisation's default source, <org>/anfs, is named <org> too (a source: entry's id)
        [[ "$id" != */anfs ]] || { PJ_KNOWN[${id%/anfs}]=src PJ_DIR[${id%/anfs}]="$dir"; }
        if [[ -n "$dir" ]]; then anfs_canon_reply "$dir"; PJ_ID_OF[$REPLY]="${PJ_ID_OF[$REPLY]:-$id}"; PJ_WATCH+=("$dir"); fi
      done < <(jq -r '.[] | [.source // "", .path // ""] | @tsv' <<< "$out" 2>/dev/null)
    else
      $_DSM_HOT || anfs_warn "anfs source ls failed: the sources' repos are not found"
    fi
  fi
  if command -v wsm >/dev/null 2>&1; then
    # the sources each space works on (its source: entries, linked in or not yet): wsm ls --json's
    # sources (each with its link's status), not wsm repo list's source rows (anfs-pdmzq),
    # each a wsm repository <space>/<path>, listed after its space's own repositories
    local -A srcs=() spdir=()
    local -a spaces=()
    local ls="" sp p sdir st src
    # the same spaces as repo list (both of where dsm runs); _dsm_ls is roles' call too
    _dsm_ls; ls="$REPLY"
    while IFS="$US" read -r sp sdir p src name dir st; do
      [[ -n "$sp" ]] || continue
      if [[ -z "${spdir[$sp]+x}" ]]; then spdir[$sp]="$sdir"; spaces+=("$sp"); fi
      [[ -n "$p" ]] || continue
      # linked: the link in the space (its path there), else the source's own clone
      if [[ "$st" == ok && -n "$sdir" && -d "$sdir/$p" ]]; then dir="$sdir/$p"; else dir="${dir:-${PJ_DIR[$src]:-}}"; dir="-$dir"; fi
      srcs[$sp]+="$sp/$p$US$dir$US$sp$US$p$US${name:-$p}$US$src$RS"
    done < <(jq -r '.[]? | .space as $s | (.dir // "") as $d | ((.sources // {}) | to_entries) as $e |
      if ($e | length) == 0 then [$s, $d, "", "", "", "", ""] | join("\u001f")
      else $e[] | [$s, $d, .key, (.value.source // ""), (.value.name // ""), (.value.dir // ""), (.value.status // "")] | map(tostring) | join("\u001f") end' <<< "$ls" 2>/dev/null)
    # only what is read below: no clone's git status asked (jersey anfs-6deiy)
    if out=$(wsm repo list --json --columns repository,dir,space,path,name,source </dev/null 2>/dev/null); then
      local last="" e
      local -A seen_sp=()
      # fields joined by US, not a tab: an empty one (a repository not cloned has no dir) is kept
      while IFS="$US" read -r id dir space path name src; do
        [[ -n "$id" ]] || continue
        # a source: entry's row: ls's sources have it (above)
        [[ -z "$src" ]] || continue
        if [[ "$space" != "$last" ]]; then
          [[ -z "$last" || -n "${seen_sp[$last]:-}" ]] || { _pj_srcs_of "$last"; seen_sp[$last]=1; }
          last="$space"
        fi
        _pj_wsm_row "$id" "$dir" "$space" "$path" "$name"
      done < <(jq -r '.[] | [.repository // "", .dir // "", .space // "", .path // "", .name // "", .source // ""] | map(tostring) | join("\u001f")' <<< "$out" 2>/dev/null)
      [[ -z "$last" || -n "${seen_sp[$last]:-}" ]] || { _pj_srcs_of "$last"; seen_sp[$last]=1; }
      for sp in "${spaces[@]}"; do [[ -n "${seen_sp[$sp]:-}" ]] || { _pj_srcs_of "$sp"; seen_sp[$sp]=1; }; done
    else
      $_DSM_HOT || anfs_warn "wsm repo list failed: the spaces' repos are not found"
    fi
  fi
  return 0
}

# The sources space <sp> works on (_pj_lists' srcs: id US dir US space US path US name US source,
# RS-terminated; a dir starting - not linked: the source's clone, or none), as its repositories
_pj_srcs_of() {
  local e id dir space path name src
  local -a es=()
  IFS="$RS" read -ra es <<< "${srcs[$1]:-}" || true
  for e in "${es[@]}"; do
    IFS="$US" read -r id dir space path name src <<< "$e"
    [[ -n "$id" ]] || continue
    if [[ "$dir" == -* ]]; then
      # not linked in (yet): the source's own clone, by its id
      dir="${dir#-}"
      [[ -n "$dir" && -d "$dir" ]] || dir=""
      PJ_WSM+=("$id") PJ_KNOWN[$id]=wsm PJ_DIR[$id]="$dir" PJ_SPACE[$id]="$space" PJ_NAME[$id]="$name"
      [[ -z "$space" || -z "$name" ]] || PJ_BYNAME["$space/$name"]="$id"
      continue
    fi
    _pj_wsm_row "$id" "$dir" "$space" "$path" "$name"
  done
}

# One wsm repository into the lists: <id> <dir> (its clone or link; "" not here) <space> <path>
# <name>, its directory and its space's watched (a repo cloned, a space installed)
_pj_wsm_row() {
  local id="$1" dir="$2" space="$3" path="$4" name="$5" home c
  [[ -n "$dir" && -d "$dir" ]] || dir=""
  # its name (wsm 0.23's name:; an older wsm's path, the same by default)
  [[ -n "$name" ]] || name="$path"
  PJ_WSM+=("$id") PJ_KNOWN[$id]=wsm PJ_DIR[$id]="$dir" PJ_SPACE[$id]="$space" PJ_NAME[$id]="$name" PJ_PATH[$id]="$path"
  [[ -z "$space" || -z "$name" ]] || PJ_BYNAME["$space/$name"]="$id"
  [[ -n "$dir" ]] || return 0
  anfs_canon_reply "$dir"; PJ_ID_OF[$REPLY]="${PJ_ID_OF[$REPLY]:-$id}"
  PJ_WATCH+=("$dir")
  # the space's directory and those above it, up to the spaces'
  home="${dir%/"$path"}"
  [[ -n "$path" && "$home" != "$dir" ]] || return 0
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

# Each space's stores (see the header), from wsm ls --json (its sections: each space's dsm: block
# as written, its parent; dsm reads no space.yml, anfs-860hm, anfs-98gdy): `dsm.stores` (docs,
# register: names)
declare -gA _PJ_SPACES=() PJ_HASST=()
_pj_roles() {
  local out space parent f r hs d
  $_PJ_ROLES && return 0
  _PJ_ROLES=true
  PJ_DOCS_OF=() PJ_REG_OF=() PJ_REG_FROM=() PJ_PARENT=() PJ_STORE_OF=() PJ_SPFILE=() _PJ_SPACES=() PJ_HASST=()
  _pj_lists
  command -v wsm >/dev/null 2>&1 || return 0
  _dsm_ls; out="$REPLY"
  local -A own_docs=() own_reg=()
  # fields joined by US: an empty one is kept
  while IFS="$US" read -r space f parent hs d r; do
    [[ -n "$space" ]] || continue
    _PJ_SPACES[$space]=1 PJ_PARENT[$space]="$parent"
    if [[ -n "$f" ]]; then PJ_SPFILE[$space]="$f"; PJ_WATCH+=("$f"); fi
    [[ "$hs" != true ]] || PJ_HASST[$space]=1
    [[ -z "$d" ]] || ! _pj_by_name "$space" "$d" || own_docs[$space]="$REPLY"
    [[ -z "$r" ]] || ! _pj_by_name "$space" "$r" || own_reg[$space]="$REPLY"
  done < <(jq -r '.[]? | (.sections.dsm // {} | if type == "object" then . else {} end) as $x | ($x.stores // null) as $st |
    [.space // "", .file // "", .parent // "", ($x | has("stores")),
     (if ($st | type) == "object" then ($st.docs // "" | if type == "string" then . else "" end) else "" end),
     (if ($st | type) == "object" then ($st.register // "" | if type == "string" then . else "" end) else "" end)] | map(tostring) | join("\u001f")' <<< "$out" 2>/dev/null)
  for r in "${own_docs[@]}"; do PJ_STORE_OF[$r]=1; done
  _pj_cascade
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
      k="${_ANFS_LAYERS_FROM#up.}"
      PJ_DOCS_OF[$space]="${own_docs[${chain[$space.$k]}]}"
    fi
    anfs_layers_get "$key.register" || continue
    from="$_ANFS_LAYERS_FROM"
    if [[ "$from" == default ]]; then
      PJ_REG_OF[$space]="${own_docs[${chain[$space.$((len[$space] - 1))]}]}" PJ_REG_FROM[$space]=default
    else
      k="${from#up.}"
      PJ_REG_OF[$space]="${own_reg[${chain[$space.$k]}]}"
      if (( k == 0 )); then PJ_REG_FROM[$space]=own; else PJ_REG_FROM[$space]="${chain[$space.$k]}"; fi
    fi
  done
}

# Field <n> (1-based) of a cache line (US-joined), on stdout
_pj_field() { local IFS="$US" f; read -ra f <<< "$1"; printf '%s' "${f[$(( $2 - 1 ))]:-}"; }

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
# repository whose space resolves its docs to <sid>, but a store (a space's docs or register)
_pj_tree_ids() {
  local sid="$1" r out=""
  local -A regs=()
  _pj_roles
  for r in "${PJ_REG_OF[@]}"; do regs[$r]=1; done
  for r in "${PJ_WSM[@]}"; do
    [[ -z "${PJ_STORE_OF[$r]:-}" && -z "${regs[$r]:-}" ]] || continue
    [[ "${PJ_DOCS_OF[${PJ_SPACE[$r]:-}]:-}" == "$sid" ]] || continue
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
    for s in "${PJ_SRC[@]}"; do [[ "${s%%/*}" != "${id%%/*}" ]] || { org=true; break; }; done
    if [[ "$id" != */* ]]; then PJ_WHY="no such source (anfs source ls)"
    elif [[ "$id" != */*/* ]] && $org; then PJ_WHY="no such source or wsm repository (anfs source ls, wsm repo list)"
    else PJ_WHY="no such wsm repository (wsm repo list)"; fi
    return 1
  fi
  if [[ -z "${PJ_DIR[$id]}" ]]; then
    if [[ "${PJ_KNOWN[$id]}" == wsm ]]; then PJ_WHY="not cloned here (wsm repo install $id)"
    else PJ_WHY="not cloned here (anfs source pull $id)"; fi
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

# Read a store (a register only: <mode> register) into the cache's line, printed (dsm.sh's
# _stores_load reads its fields): <its settings file> <the repo's id> <its dir> [store|register].
# Its status is ok, or why it is skipped. Its prefix comes from its settings, its tree from the
# spaces; the old keys its settings still have, each named in the line's deprecated field
# ("unmigrated": read from DSM_OLD_FILE)
_pj_line() {
  local file="$1" sid="$2" sdir="$3" mode="${4:-store}" json='{}' name="" status="" prefix="" scanon scommon=""
  local kind id rest space="" spfile="" hasrepos=false store="" dep="" sidv=""
  local -a ids=() inames=() rpaths=() rcanon=() rcommon=() unres=() kept=() away=()
  local -A intree=()
  anfs_canon_reply "$sdir"; scanon="$REPLY"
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
      ("I\t" + (if (.id|t) == "string" then .id elif .id == null then "" else "!" end)),
      (if .repos == null then empty else "K\t" end)
    end'
  while IFS=$'\t' read -r kind rest; do
    case "$kind" in
      E) status="$rest" ;;
      N) name="$rest" ;;
      P) prefix="$rest" ;;
      I) sidv="$rest" ;;
      K) hasrepos=true ;;
    esac
  done < <(jq -r "$prog" <<< "$json" 2>/dev/null)
  [[ -f "$sdir/$PJ_FILE" ]] || dep+="${dep:+ }unmigrated"
  space="${PJ_SPACE[$sid]:-}" spfile="${PJ_SPFILE[$space]:-}"
  if [[ -z "$spfile" ]]; then spfile="${PJ_SPDIR[$space]:-}"; [[ -z "$spfile" ]] || spfile="$spfile/space.yml"; fi
  if [[ "$mode" == store ]]; then
    [[ -z "$name" ]] || dep+="${dep:+ }name"
    # its repos: its tree's, the sources its repositories name among them (an old repos: is not read)
    ! $hasrepos || dep+="${dep:+ }repos-ignored"
    _pj_tree_ids "$sid"
    [[ -z "$REPLY" ]] || IFS="$RS" read -ra ids <<< "$REPLY"
    # a repo of the tree not cloned here is this machine's: left out, not said (one named is said)
    for id in "${ids[@]}"; do intree[$id]=1; done
  fi
  if [[ -z "$status" ]]; then
    if [[ "$name" == "!" ]] || [[ -n "$name" ]] && ! _name_ok "$name"; then status="name: not a plain name (letters, digits, . _ -)"
    elif [[ "$prefix" == "!" ]] || [[ -n "$prefix" && ! "$prefix" =~ ^$DSM_PREFIX_PAT$ ]]; then
      status="prefix: not a store prefix (lowercase letters and digits, a letter first, at most $DSM_ID_PREFIX_MAX, never $DSM_ID_LEN: a new id's length)"
    fi
  fi
  # the label: the prefix, else the old name, else the space's
  if [[ -n "$prefix" && "$prefix" != "!" ]]; then name="$prefix"
  elif [[ -z "$name" || "$name" == "!" ]]; then _pj_label "${space:-$sid}"; name="${REPLY:-${sid//\//-}}"
  fi
  # the store's id: its store.yml's id:; a store not migrated yet, its .anfs/id (dsm migrate's); ""
  # when it has none or it is not one (dsm validate says so)
  if [[ ! -f "$sdir/$PJ_FILE" && -f "$sdir/$DSM_OLD_ID_FILE" ]]; then
    sidv=""; { IFS= read -r sidv < "$sdir/$DSM_OLD_ID_FILE"; } 2>/dev/null || true
    sidv="${sidv//[[:space:]]/}"
  fi
  [[ ! "$sidv" =~ $PJ_SID_RE ]] || store="$sidv"
  for id in "${ids[@]}"; do
    if [[ -n "${intree[$id]:-}" && -z "${PJ_DIR[$id]:-}" ]]; then
      [[ "${PJ_KNOWN[$id]:-}" != wsm ]] || away+=("${PJ_SPACE[$id]}/${PJ_NAME[$id]}")
      continue
    fi
    kept+=("$id")
    if _pj_resolve "$id"; then
      rpaths+=("$REPLY")
      anfs_canon_reply "$REPLY"; rcanon+=("$REPLY")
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
  # the store above it (its parent space's docs: anfs-hw0r8), a store's only
  local up=""
  if [[ "$mode" == store ]]; then _pj_up "$sid"; up="$REPLY"; fi
  local deffile="$file"
  [[ -z "$spfile" ]] || deffile="$spfile"
  local IFS="$RS"
  local kind=docs
  [[ "$mode" != register ]] || kind=register
  printf '%s\n' "$name$US$deffile$US${status:-ok}$US$kind$US$sdir$US$scanon$US$scommon$US${rpaths[*]}$US${rcanon[*]}$US${rcommon[*]}$US$prefix$US$sid$US${kept[*]}$US${inames[*]}$US${unres[*]}$US$store$US$space$US$dep$US$up$US$file$US${away[*]}"
}

# The cache's content (see the header): every space's docs store cloned here is a store, and every
# register that is no space's docs but has store.yml and notices/ (a register only). Two of one
# label: the second is skipped, naming the first
_pj_discover() {
  local id dir f line name w mode
  local -a found=() cands=()
  local -A seen_dir=() names=()
  _pj_lists
  _pj_roles
  for id in "${PJ_WSM[@]}"; do
    [[ -n "${PJ_STORE_OF[$id]:-}" && -n "${PJ_DIR[$id]}" ]] && cands+=("store$US$id")
  done
  local -A regs=()
  for id in "${PJ_REG_OF[@]}"; do regs[$id]=1; done
  for id in "${!regs[@]}"; do
    dir="${PJ_DIR[$id]:-}"
    [[ -z "${PJ_STORE_OF[$id]:-}" && -n "$dir" ]] || continue
    # what makes it a store, each watched: its store.yml and notices/
    PJ_WATCH+=("$dir/$PJ_FILE" "$dir/notices")
    [[ -f "$dir/$PJ_FILE" && -d "$dir/notices" ]] && cands+=("register$US$id")
  done
  for w in "${cands[@]}"; do
    mode="${w%%"$US"*}" id="${w#*"$US"}"
    dir="${PJ_DIR[$id]}"
    [[ -n "$dir" ]] || continue
    anfs_canon_reply "$dir"
    [[ -z "${seen_dir[$REPLY]:-}" ]] || continue
    # its settings: store.yml, else (not migrated yet: before format 4) the old file
    f="$dir/$PJ_FILE"
    [[ "$mode" == register || -f "$f" || ! -f "$dir/$DSM_OLD_FILE" ]] || f="$dir/$DSM_OLD_FILE"
    seen_dir[$REPLY]=1
    PJ_WATCH+=("$dir/$PJ_FILE" "$dir/$DSM_OLD_FILE" "$dir/$DSM_OLD_ID_FILE")
    line=$(_pj_line "$f" "$id" "$dir" "$mode")
    name="${line%%"$US"*}"
    # a docs store whose prefix another store has (anfs-ivt4w: its bare ids are ambiguous, and
    # qualified by its id): named <prefix>.<space> ("/" made "."), its prefix kept
    if [[ -n "${names[$name]:-}" && "$mode" == store && -n "${PJ_SPACE[$id]:-}" && -n "$(_pj_field "$line" 16)" ]]; then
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
  for w in "${PJ_WATCH[@]}"; do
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
# _nt_tree), which would cost it wsm and a yq per space.yml every time. What is not here yet is
# watched where it will appear (anfs-qqh1n), so the cache is found again once it does: a space not
# installed, its link (organizations/<org>/spaces/<rest>/space.yml, what wsm install makes); a store (a space's docs or
# register) of an installed space not cloned, its clone's .git (what wsm repo list's dir needs)
_pj_space_dirs() {
  local out s d id
  local -A dirs=() known=() want=()
  PJ_SPACE_LINES=()
  for s in "${!PJ_SPDIR[@]}"; do dirs[$s]="${PJ_SPDIR[$s]}" known[$s]=1; done
  for s in "${!PJ_PARENT[@]}" "${!PJ_DOCS_OF[@]}"; do known[$s]=1; done
  if command -v wsm >/dev/null 2>&1; then
    _dsm_ls; out="$REPLY"
    while IFS=$'\t' read -r s d; do
      [[ -n "$s" ]] || continue
      known[$s]=1
      [[ -n "$d" && -d "$d" ]] || continue
      dirs[$s]="$d"
    done < <(jq -r '.[]? | [.space // "", .dir // ""] | @tsv' <<< "$out" 2>/dev/null)
  fi
  for s in "${!dirs[@]}"; do
    [[ -n "${PJ_DOCS_OF[$s]:-}" ]] || continue
    anfs_canon_reply "${dirs[$s]}"
    PJ_WATCH+=("$REPLY/space.yml")
    PJ_SPACE_LINES+=("#d $REPLY$US${PJ_DOCS_OF[$s]}$US$s$US${PJ_REG_OF[$s]:-}")
  done
  for s in "${!known[@]}"; do
    if [[ -z "${dirs[$s]:-}" && -n "$PJ_SH" ]]; then
      if declare -F anfs_space_dir >/dev/null; then anfs_space_dir "$s"; PJ_WATCH+=("$REPLY/space.yml")
      else d="${s#*/}"; [[ "$s" == */* ]] || d=""; PJ_WATCH+=("$PJ_SH/${s%%/*}/spaces${d:+/$d}/space.yml"); fi
    fi
    PJ_SPACE_LINES+=("#t $s$US${PJ_PARENT[$s]:-}$US${PJ_DOCS_OF[$s]:-}$US${PJ_REG_OF[$s]:-}$US${PJ_REG_FROM[$s]:-}$US${dirs[$s]:-}")
  done
  for id in "${PJ_DOCS_OF[@]}" "${PJ_REG_OF[@]}"; do want[$id]=1; done
  for id in "${!want[@]}"; do
    [[ -z "${PJ_DIR[$id]:-}" && "${PJ_KNOWN[$id]:-}" == wsm && -n "${PJ_PATH[$id]:-}" ]] || continue
    s="${PJ_SPACE[$id]:-}"
    [[ -n "$s" && -n "${dirs[$s]:-}" ]] || continue
    PJ_WATCH+=("${dirs[$s]}/${PJ_PATH[$id]}/.git")
  done
}
