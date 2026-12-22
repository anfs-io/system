#!/usr/bin/env bash
# gitsrc — git source repositories: three layers of source lists merged into one view, one
# directory per source, and the `src add|remove|set-url|set-ref|set-priority|set-ui|list|show|ssh|
# update|migrate` commands. anfs owns the sources (`anfs src`, configured by anfs_gitsrc_env at the
# bottom); every anfs tool reads its own top-level directory of each.
#
# Like everything in lib/anfs/ (what every tool sources), it only defines functions, depends on no
# tool, and is safe under `set -euo pipefail`. It is written for the bash floor (5.2, see bash.sh).
# It is configured with variables:
#
#   GITSRC_TOOL           name used in messages and usage (ppm, pcm)
#   GITSRC_LIST           the machine's list (~/.config/anfs/sources.yml): the highest layer, and
#                         the only file `src` writes (it starts empty, or absent)
#   GITSRC_ORGS_DIR       the organisations' declarations (~/.config/anfs/sources/<org>.yml), each
#                         a link `src` makes to the $GITSRC_DECL at the top of that org's .anfs
#                         checkout (gitsrc_org_link); read only for an org whose .anfs the
#                         machine's list names
#   GITSRC_DEFAULT_LIST   the tool's own default (anfs: inside the installed tool, read-only, never
#                         a file in ~/.config); the lowest layer. Empty: none
#   GITSRC_DECL           a source's own declaration, at the top of its checkout (sources.yml)
#   GITSRC_REPOS_DIR      where git sources are cloned, one directory per alias
#   GITSRC_CACHE_DIR      holds updated/<alias>: epoch of each repo's last clone or pull
#   GITSRC_UPDATE_TTL     seconds before a repo is stale for gitsrc_update_stale (default 86400)
#   GITSRC_QUIET_SKIPPED  true: report repos skipped for local changes only via debug
#   GITSRC_LINK_LOCAL     true: a local-path source is used where it is (gitsrc_dir returns the
#                         path); false: it lives at $GITSRC_REPOS_DIR/<alias> like a clone, and
#                         `src update` links it there when nothing is in the way (anfs)
#   GITSRC_DIRS           top-level directories `src list` reports a source as providing
#   GITSRC_STATE_DIR      where the last merged view is recorded (sources.view): set, with
#                         anfs_publish loaded, a source added, removed or changed since is an event
#                         (gitsrc_view_sync); anfs sets it, a tool that publishes nothing does not
#
# Every list is YAML, the shape of a space.yml's repos:
#
#   sources:
#     rjayroach: {url: git@github.com:rjayroach/.anfs, priority: 1}
#     lgat:      {url: git@github.com:lgat-io/anfs, resolve: explicit, priority: 2}
#     mine:      {url: ~/dev/mine}
#     core:      {ref: v0.50.0}
#     anfs-dev:  {url: git@github.com:anfs-io/.anfs, ui: {home: true}}
#
# The key is the source's alias (its label), url a git URL or a local path. Keys of an entry:
#   resolve:       auto (the default): a bare name, and a dependency, may resolve to this source;
#                  explicit: the source is cloned and updated like the rest, but its resources are
#                  reached only by their full name (lgat/solana), never by a bare one through
#                  priority, so its package layers are never installed on the host either
#                  (resolve.sh)
#   ref:           a tag or a branch the source follows (anfs-lje1i): `src update` fetches the tags
#                  (pruning the ones the remote deleted) and checks a tag out detached at it, a
#                  branch tracking origin's. None: the clone's branch (a clone left detached by a
#                  ref taken off goes back to its default branch)
#   priority:      a plain number, lower wins (1 over 2); only the machine's list has them (one in
#                  another layer is ignored, with a warning)
#   ui:            a map for the ui (anfs-z4d1u), carried as it is (src list --json's ui)
#
# The merge, lowest layer first: the tool's default, then each organisation's declaration (in the
# order the machine's list names their .anfs), then the machine's list. An entry of a higher layer
# is the same source as a lower one's when it has its alias, or its url (a git URL in any form:
# gitsrc_url_norm; a path): it overrides what it states (its alias too: a label override), and an
# entry with no url is an override of the lower source of its alias (a ref, a priority, resolve:,
# ui:) that keeps that source's place. A source's layer is the lowest that declares it (default,
# org, machine). The order (priority order, every reader's): the sources with a priority, lowest
# number first; then the rest by the layer of their highest url entry (the machine's, the
# organisations', the default) and, within a file, its listed order.

# One clone at one path (repo.sh), from the directory this file really lives in: its link resolved,
# so a pull that brings repo.sh works before anfs/anfs is installed again
_gitsrc_self="${BASH_SOURCE[0]}"
[[ "$_gitsrc_self" == */* ]] || _gitsrc_self="./$_gitsrc_self"
while [[ -L "$_gitsrc_self" ]]; do
  _gitsrc_link=$(readlink "$_gitsrc_self")
  [[ "$_gitsrc_link" == /* ]] || _gitsrc_link="${_gitsrc_self%/*}/$_gitsrc_link"
  _gitsrc_self="$_gitsrc_link"
done
# shellcheck source=/dev/null
source "${_gitsrc_self%/*}/repo.sh"
unset _gitsrc_self _gitsrc_link

: "${GITSRC_DECL:=sources.yml}"

# anfs_debug (log.sh) when the tool loaded it; else the tool's own debug, if it has one
gitsrc_debug() {
  if declare -F anfs_debug >/dev/null; then anfs_debug "$@"
  elif declare -F debug >/dev/null; then debug "$@"
  fi
  return 0
}

# True when a list of any layer is there to read (the machine's, an organisation's, the default)
gitsrc_any_list() {
  local f
  [[ -n "${GITSRC_LIST:-}" && -f "$GITSRC_LIST" ]] && return 0
  [[ -n "${GITSRC_DEFAULT_LIST:-}" && -f "$GITSRC_DEFAULT_LIST" ]] && return 0
  [[ -n "${GITSRC_ORGS_DIR:-}" ]] || return 1
  for f in "$GITSRC_ORGS_DIR"/*.yml; do [[ ! -f "$f" ]] || return 0; done
  return 1
}

# True for a git URL, false for a local path
gitsrc_is_git_url() {
  [[ "$1" == git@* || "$1" == *://* ]]
}

# The entries of list <file>, in its order, into GITSRC_E_NAMES, GITSRC_E_URLS (empty: an
# override, no url), GITSRC_E_RESOLVE (auto, explicit, or empty: not stated), GITSRC_E_REFS,
# GITSRC_E_PRIOS (a number; empty: none) and GITSRC_E_UIS (the ui: map as compact JSON; empty:
# none); none when there is no such file. YAML through yq; what a file held is kept with what it
# read to, so a process that reads the lists again and again (every lookup collects) runs yq once
# per list until one changes.
declare -gA _GITSRC_MEMO_TEXT=() _GITSRC_MEMO_ROWS=()
gitsrc_read_list() {
  local file="$1" text="" rows="" name res ref prio ui url
  GITSRC_E_NAMES=() GITSRC_E_URLS=() GITSRC_E_RESOLVE=() GITSRC_E_REFS=() GITSRC_E_PRIOS=() GITSRC_E_UIS=()
  [[ -n "$file" && -f "$file" ]] || return 0
  IFS= read -r -d '' text < "$file" || true
  if [[ -n "${_GITSRC_MEMO_TEXT[$file]+x}" && "${_GITSRC_MEMO_TEXT[$file]}" == "$text" ]]; then
    rows="${_GITSRC_MEMO_ROWS[$file]}"
  elif [[ "$text" == *sources:* ]]; then
    if ! rows=$(yq -p yaml -o yaml -r '(.sources // {}) | to_entries | .[] | (.value // {}) as $v
        | [.key, "=" + ($v.resolve // "" | tostring), "=" + ($v.ref // "" | tostring), "=" + ($v.priority // "" | tostring),
           "=" + (if $v.ui == null then "" else ($v.ui | @json) end), ($v.url // "" | tostring)] | join("	")' "$file" 2>/dev/null); then
      _gitsrc_warn "$file is not a source list (sources: {<alias>: {url: <git url or path>}}); ignoring it"
      rows=""
    fi
    [[ -z "$rows" ]] || rows+=$'\n'
  elif [[ "$text" =~ [^[:space:]] ]] && grep -qvE '^[[:space:]]*(#|$)' <<< "$text"; then
    _gitsrc_warn "$file is not a source list (sources: {<alias>: {url: <git url or path>}}); ignoring it"
  fi
  _GITSRC_MEMO_TEXT[$file]="$text" _GITSRC_MEMO_ROWS[$file]="$rows"
  # the url last, the others behind "=": an empty field between tabs would be lost (a tab is IFS
  # whitespace)
  while IFS=$'\t' read -r name res ref prio ui url; do
    [[ -n "$name" ]] || continue
    res="${res#=}" ref="${ref#=}" prio="${prio#=}" ui="${ui#=}"
    case "$res" in auto|explicit|"") ;; *)
      _gitsrc_warn "$file: source '$name' has resolve: '$res' (auto or explicit); ignoring it"
      res="" ;;
    esac
    if [[ -n "$prio" && ! "$prio" =~ ^[0-9]+$ ]]; then
      _gitsrc_warn "$file: source '$name' has priority '$prio', not a number (1 wins over 2); ignoring it"
      prio=""
    fi
    if [[ -n "$ui" && "$ui" != "{"* ]]; then
      _gitsrc_warn "$file: source '$name' has a ui: that is not a map; ignoring it"
      ui=""
    fi
    GITSRC_E_NAMES+=("$name") GITSRC_E_URLS+=("$url") GITSRC_E_RESOLVE+=("$res") GITSRC_E_REFS+=("$ref")
    GITSRC_E_PRIOS+=("$prio") GITSRC_E_UIS+=("$ui")
  done <<< "$rows"
}

# <url> as the merge compares it, into REPLY: a git URL normalised (gitsrc_url_norm), a path with
# ~ expanded and no trailing slash
_gitsrc_url_key() {
  if gitsrc_is_git_url "$1"; then gitsrc_url_norm "$1"; return; fi
  local p="$1"
  [[ "$p" != "~"* ]] || p="$HOME${p:1}"
  [[ "$p" == / ]] || p="${p%/}"
  REPLY="$p"
}

# The organisation a git URL is the .anfs record of (<host>/<owner>/.anfs; file:///<dir>/<owner>/.anfs
# too), in lower case, into REPLY; false for any other. Only a hint (an owner to label an org by):
# which sources are organisations is the merge's (gitsrc_collect)
gitsrc_url_org() {
  REPLY=""
  gitsrc_is_git_url "$1" || return 1
  gitsrc_url_norm "$1"
  [[ "$REPLY" =~ /([A-Za-z0-9][A-Za-z0-9-]*)/\.anfs$ ]] || { REPLY=""; return 1; }
  REPLY="${BASH_REMATCH[1],,}"
}

# The default source's directory inside its organisation's (sources/<org>/anfs): one constant,
# a reserved name no delegated source may have
GITSRC_DEFAULT_DIR=anfs

# Source <id>'s directory under GITSRC_REPOS_DIR, into REPLY: an organisation's default source
# (<org>) at <org>/anfs, a delegated one (<org>/<name>) at <org>/<name>
gitsrc_subdir() {
  if [[ "$1" == */* ]]; then REPLY="$1"; else REPLY="$1/$GITSRC_DEFAULT_DIR"; fi
}

# True when <name> may be an organisation's label or a delegated source's name: letters, digits,
# . _ - (no /), not starting with . or -
gitsrc_name_ok() {
  [[ "$1" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]]
}

# The default list's organisation (its `org: {label: anfs, url: ...}`), into GITSRC_DEF_ORG_LABEL
# and GITSRC_DEF_ORG_URL; empty without one
_gitsrc_default_org() {
  GITSRC_DEF_ORG_LABEL="" GITSRC_DEF_ORG_URL=""
  [[ -n "${GITSRC_DEFAULT_LIST:-}" && -f "$GITSRC_DEFAULT_LIST" ]] || return 0
  local t
  t=$(yq -r '[(.org.label // ""), (.org.url // "")] | join("	")' "$GITSRC_DEFAULT_LIST" 2>/dev/null) || return 0
  GITSRC_DEF_ORG_LABEL="${t%%$'\t'*}" GITSRC_DEF_ORG_URL="${t#*$'\t'}"
}

# The merged view (the header's rule), every source by its id (an organisation's label for its
# default source, <org>/<name> for a delegated one), into GITSRC_NAMES (the ids), GITSRC_URLS,
# GITSRC_RESOLVE (auto or explicit: a delegated source is explicit when its organisation's
# default source is), GITSRC_REFS, GITSRC_PRIOS (its organisation's number, from the machine's
# list; empty: none), GITSRC_UIS (JSON; empty: none), GITSRC_LAYERS (default, org, machine: the
# lowest that declares it), GITSRC_ORGS (its organisation's label) and GITSRC_MINE (url: the
# machine's list has an entry with a url for it, so src remove takes it off; ovr: only an
# override; empty: none), in priority order: an organisation's sources together, its default
# source first, then the delegated ones in its declaration's order (the default list's after).
# Computed once per content of the files read.
declare -g _GITSRC_VIEW_SIG="" _GITSRC_VIEW=""
gitsrc_collect() {
  local -a files=() layers=() orgs=()
  local f t sig="" j k key url org def_label=""
  # the machine's list first: it says which organisations are on this machine (its keys with no
  # /, each an organisation's default source), so which declarations are read
  gitsrc_read_list "${GITSRC_LIST:-}"
  local -a m_names=(${GITSRC_E_NAMES[@]+"${GITSRC_E_NAMES[@]}"}) m_urls=(${GITSRC_E_URLS[@]+"${GITSRC_E_URLS[@]}"})
  _gitsrc_default_org
  if [[ -n "$GITSRC_DEF_ORG_LABEL" ]]; then
    def_label="$GITSRC_DEF_ORG_LABEL"
    # the machine's label for the default list's organisation, when it lists it
    if [[ -n "$GITSRC_DEF_ORG_URL" ]]; then
      _gitsrc_url_key "$GITSRC_DEF_ORG_URL"; k="$REPLY"
      for j in "${!m_names[@]}"; do
        [[ -n "${m_urls[$j]}" && "${m_names[$j]}" != */* ]] || continue
        _gitsrc_url_key "${m_urls[$j]}"
        [[ "$REPLY" == "$k" ]] || continue
        def_label="${m_names[$j]}"
        break
      done
    fi
  fi
  [[ -z "${GITSRC_DEFAULT_LIST:-}" ]] || { files+=("$GITSRC_DEFAULT_LIST") layers+=(default) orgs+=("$def_label"); }
  if [[ -n "${GITSRC_ORGS_DIR:-}" && -d "$GITSRC_ORGS_DIR" ]]; then
    for j in "${!m_names[@]}"; do
      org="${m_names[$j]}"
      [[ -n "${m_urls[$j]}" && "$org" != */* ]] || continue
      f="$GITSRC_ORGS_DIR/$org.yml"
      [[ -f "$f" && " ${orgs[*]} " != *" $org "* ]] || continue
      files+=("$f") layers+=(org) orgs+=("$org")
    done
  fi
  files+=("${GITSRC_LIST:-}") layers+=(machine) orgs+=("")
  for f in "${files[@]}"; do
    t=""
    [[ -z "$f" || ! -f "$f" ]] || { IFS= read -r -d '' t < "$f" || true; }
    sig+="$f"$'\x1e'"$t"$'\x1d'
  done
  if [[ "$sig" == "$_GITSRC_VIEW_SIG" ]]; then
    eval "$_GITSRC_VIEW"
    return 0
  fi

  # Every entry is given its source's id first: in the default list <org>/<key>; in org <o>'s
  # declaration <o> for the entry with <o>'s url (the declaration naming itself), else <o>/<key>;
  # in the machine's list the key as it is (<org>, or <org>/<name>)
  local -a names=() urls=() res=() refs=() prios=() uis=() lay=() org_of=() mine=() rank=() at_li=()
  local -A by_key=() by_url=() org_url=()
  local li nl=${#files[@]} r i id e_res e_ref e_prio e_ui
  for j in "${!m_names[@]}"; do
    [[ -n "${m_urls[$j]}" && "${m_names[$j]}" != */* ]] || continue
    _gitsrc_url_key "${m_urls[$j]}"; org_url[${m_names[$j]}]="$REPLY"
  done
  for li in "${!files[@]}"; do
    gitsrc_read_list "${files[$li]}"
    org="${orgs[$li]}"
    # the rank a url entry of this layer gives within its organisation: the declaration's order
    # (its own entry first), the default list's after it, the machine's additions last
    case "${layers[$li]}" in machine) r=200000 ;; org) r=0 ;; default) r=100000 ;; esac
    for j in "${!GITSRC_E_NAMES[@]}"; do
      key="${GITSRC_E_NAMES[$j]}" url="${GITSRC_E_URLS[$j]}"
      e_res="${GITSRC_E_RESOLVE[$j]}" e_ref="${GITSRC_E_REFS[$j]}" e_prio="${GITSRC_E_PRIOS[$j]}" e_ui="${GITSRC_E_UIS[$j]}"
      if [[ "${layers[$li]}" == machine ]]; then
        id="$key"
        if [[ "$id" == */*/* ]] || ! gitsrc_name_ok "${id%%/*}" || { [[ "$id" == */* ]] && ! gitsrc_name_ok "${id#*/}"; }; then
          _gitsrc_warn "${files[$li]}: '$key' is no source (<org>, or <org>/<name>); ignoring it"
          continue
        fi
        if [[ "$id" == */* && "${id#*/}" == "$GITSRC_DEFAULT_DIR" ]]; then
          _gitsrc_warn "${files[$li]}: '$key': $GITSRC_DEFAULT_DIR is the default source's own directory, no delegated source may have it; ignoring it"
          continue
        fi
      else
        if ! gitsrc_name_ok "$key"; then
          _gitsrc_warn "${files[$li]}: '$key' is no source name (letters, digits, . _ -); ignoring it"
          continue
        fi
        [[ -n "$org" ]] || { _gitsrc_warn "${files[$li]}: no org: {label: <org>} names its organisation; ignoring '$key'"; continue; }
        id="$org/$key"
        if [[ -n "$url" && -n "${org_url[$org]+x}" ]]; then
          _gitsrc_url_key "$url"
          [[ "$REPLY" != "${org_url[$org]}" ]] || id="$org"
        fi
        if [[ "$id" == */* && "$key" == "$GITSRC_DEFAULT_DIR" ]]; then
          _gitsrc_warn "${files[$li]}: '$key': $GITSRC_DEFAULT_DIR is the default source's own directory, no delegated source may have it; ignoring it"
          continue
        fi
      fi
      if [[ -n "$e_prio" && ( "${layers[$li]}" != machine || "$id" == */* ) ]]; then
        _gitsrc_warn "${files[$li]}: '$key' has a priority: only an organisation in the machine's list ($(_gitsrc_disp "${GITSRC_LIST:-sources.yml}")) has one; ignoring it"
        e_prio=""
      fi
      i=""
      [[ -z "${by_key[$id]+x}" ]] || i="${by_key[$id]}"
      if [[ -z "$i" && -n "$url" ]]; then
        # the same repo under another name, in the same organisation: a label override
        _gitsrc_url_key "$url"
        k="${id%%/*}"$'\x1f'"$REPLY"
        [[ -z "${by_url[$k]+x}" ]] || i="${by_url[$k]}"
        if [[ -n "$i" && "${at_li[$i]}" == "$li" ]]; then
          _gitsrc_warn "${files[$li]}: source '$key' has the url of '${names[$i]}' ($url); ignoring it"
          continue
        fi
        if [[ -n "$i" && "${names[$i]//[^\/]/}" != "${id//[^\/]/}" ]]; then
          _gitsrc_warn "${files[$li]}: source '$key' has the url of '${names[$i]}' ($url): write it as ${names[$i]}; ignoring it"
          continue
        fi
      fi
      if [[ -z "$url" ]]; then
        if [[ -z "$i" ]]; then
          _gitsrc_warn "${files[$li]}: source '$key' has no url, and no other list has it; ignoring it"
          continue
        fi
        [[ "${layers[$li]}" != machine || -n "${mine[$i]}" ]] || mine[i]=ovr
      elif [[ -z "$i" ]]; then
        i=${#names[@]}
        names+=("$id") urls+=("$url") res+=(auto) refs+=("") prios+=("") uis+=("") lay+=("${layers[$li]}")
        org_of+=("${id%%/*}") mine+=("") rank+=("$(( r + j ))")
      else
        # the same source: this layer's url and name (a label override within its organisation)
        unset "by_key[${names[$i]}]"
        _gitsrc_url_key "${urls[$i]}"; unset "by_url[${names[$i]%%/*}"$'\x1f'"$REPLY]"
        names[i]="$id" urls[i]="$url"
        [[ "${layers[$li]}" == machine ]] || rank[i]=$(( r + j ))
      fi
      if [[ -n "$url" ]]; then
        at_li[i]="$li"
        by_key[$id]="$i"
        _gitsrc_url_key "$url"; by_url[${id%%/*}$'\x1f'$REPLY]="$i"
        [[ "${layers[$li]}" != machine ]] || mine[i]=url
      fi
      [[ -z "$e_res" ]] || res[i]="$e_res"
      [[ -z "$e_ref" ]] || refs[i]="$e_ref"
      [[ -z "$e_prio" ]] || prios[i]="$e_prio"
      [[ -z "$e_ui" ]] || uis[i]="$e_ui"
    done
  done

  # The organisations' order: a priority first (lowest first), then the rest as the machine's
  # list names them, then those only the default list has. Within one, its default source first,
  # then by rank.
  local -A o_pos=() o_prio=() o_res=()
  local n=0
  for j in "${!m_names[@]}"; do
    org="${m_names[$j]}"
    [[ "$org" != */* && -z "${o_pos[$org]+x}" ]] || continue
    o_pos[$org]=$n; n=$((n + 1))
  done
  for i in "${!names[@]}"; do
    org="${org_of[$i]}"
    [[ -n "${o_pos[$org]+x}" ]] || { o_pos[$org]=$((100000 + n)); n=$((n + 1)); }
    if [[ "${names[$i]}" != */* ]]; then
      o_prio[$org]="${prios[$i]}" o_res[$org]="${res[$i]}"
    fi
  done
  for i in "${!names[@]}"; do
    org="${org_of[$i]}"
    [[ "${names[$i]}" == */* ]] || continue
    prios[i]="${o_prio[$org]:-}"
    [[ "${o_res[$org]:-auto}" != explicit ]] || res[i]=explicit
  done
  local -a order=()
  if (( ${#names[@]} > 0 )); then
    mapfile -t order < <(for i in "${!names[@]}"; do
      org="${org_of[$i]}"
      if [[ "${names[$i]}" == */* ]]; then k="${rank[$i]}"; else k=-1; fi
      if [[ -n "${o_prio[$org]:-}" ]]; then
        printf '0\t%012d\t%012d\t%013d\t%s\n' "${o_prio[$org]}" "${o_pos[$org]}" "$((k + 1))" "$i"
      else
        printf '1\t%012d\t%012d\t%013d\t%s\n' 0 "${o_pos[$org]}" "$((k + 1))" "$i"
      fi
    done | LC_ALL=C sort -t$'\t' -k1,1n -k2,2n -k3,3n -k4,4n | cut -f5)
  fi
  GITSRC_NAMES=() GITSRC_URLS=() GITSRC_RESOLVE=() GITSRC_REFS=() GITSRC_PRIOS=() GITSRC_UIS=()
  GITSRC_LAYERS=() GITSRC_ORGS=() GITSRC_MINE=()
  for i in ${order[@]+"${order[@]}"}; do
    GITSRC_NAMES+=("${names[$i]}") GITSRC_URLS+=("${urls[$i]}") GITSRC_RESOLVE+=("${res[$i]}")
    GITSRC_REFS+=("${refs[$i]}") GITSRC_PRIOS+=("${prios[$i]}") GITSRC_UIS+=("${uis[$i]}")
    GITSRC_LAYERS+=("${lay[$i]}") GITSRC_ORGS+=("${org_of[$i]}") GITSRC_MINE+=("${mine[$i]}")
    gitsrc_debug "Source: ${urls[$i]} -> ${names[$i]} (${lay[$i]}, resolve: ${res[$i]}${prios[$i]:+, priority: ${prios[$i]}}${refs[$i]:+, ref: ${refs[$i]}})"
  done
  _GITSRC_VIEW_SIG="$sig"
  _GITSRC_VIEW=$(declare -p GITSRC_NAMES GITSRC_URLS GITSRC_RESOLVE GITSRC_REFS GITSRC_PRIOS GITSRC_UIS \
    GITSRC_LAYERS GITSRC_ORGS GITSRC_MINE | sed 's/^declare -a /declare -ga /')
}

# <path> as a person reads it (~ for HOME)
_gitsrc_disp() {
  case "$1" in "$HOME"/*) printf '~/%s\n' "${1#"$HOME"/}" ;; *) printf '%s\n' "$1" ;; esac
}

# The position of collected source <alias>, into REPLY; false when there is none
_gitsrc_at() {
  local i
  REPLY=""
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == "$1" ]] || continue
    REPLY="$i"
    return 0
  done
  return 1
}

# The ref collected source <alias> follows, into REPLY (empty: none, or no such source)
gitsrc_ref() {
  _gitsrc_at "$1" || return 0
  REPLY="${GITSRC_REFS[$REPLY]:-}"
}

# True when a bare name may resolve to collected source <alias> (resolve: auto; or it is no
# source: only a listed explicit one is not). Call gitsrc_collect first.
gitsrc_auto() {
  _gitsrc_at "$1" || return 0
  [[ "${GITSRC_RESOLVE[$REPLY]:-auto}" == auto ]]
}

# Position of an alias in the collected sources (lower is higher priority); 9999 if absent
gitsrc_index() {
  if _gitsrc_at "$1"; then echo "$REPLY"; else echo 9999; fi
}

# Directory holding source $1: the clone under GITSRC_REPOS_DIR, or with GITSRC_LINK_LOCAL the
# local path itself. Uses the collected sources; an unknown alias maps to GITSRC_REPOS_DIR.
gitsrc_dir() {
  gitsrc_dir_reply "$1"
  echo "$REPLY"
}

# gitsrc_dir into REPLY, in this shell (a loop over every source forks nothing)
gitsrc_dir_reply() {
  local i url
  gitsrc_subdir "$1"
  REPLY="$GITSRC_REPOS_DIR/$REPLY"
  [[ "${GITSRC_LINK_LOCAL:-false}" == true ]] || return 0
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == "$1" ]] || continue
    url="${GITSRC_URLS[$i]}"
    gitsrc_is_git_url "$url" && return 0
    [[ "$url" != "~"* ]] || url="$HOME${url:1}"
    REPLY="$url"
    return 0
  done
  return 0
}

# State of source $1 (collected)
gitsrc_status() {
  gitsrc_dir_reply "$1"
  anfs_repo_status "$REPLY"
}

# --- src list ----------------------------------------------------------------------------------

# The GITSRC_DIRS a source has, space-separated
gitsrc_provides() {
  local dir tld out=""
  dir=$(gitsrc_dir "$1")
  for tld in ${GITSRC_DIRS:-}; do
    [[ -d "$dir/$tld" ]] && out="$out $tld"
  done
  echo "${out# }"
}

# When source <alias> (at <dir>) last fetched, as an epoch in REPLY (empty: never known): git's
# FETCH_HEAD (a fetch or a pull, anfs's or by hand), or the last clone or pull `src update`
# recorded, whichever is later (a fresh clone writes no FETCH_HEAD)
gitsrc_fetched_reply() {
  local mark="" f
  f=$(gitsrc_updated_file "$1")
  [[ ! -f "$f" ]] || read -r mark < "$f" || true
  [[ "$mark" =~ ^[0-9]+$ ]] || mark=""
  anfs_repo_fetched "$2"
  [[ -z "$mark" ]] || [[ -n "$REPLY" && "$REPLY" -ge "$mark" ]] || REPLY="$mark"
}

# An epoch as ISO 8601 UTC, into REPLY (empty stays empty)
_gitsrc_iso() {
  if [[ -n "$1" ]]; then TZ=UTC printf -v REPLY '%(%Y-%m-%dT%H:%M:%SZ)T' "$1"; else REPLY=""; fi
}

# One source's facts for list and show, into GITSRC_S_*: its directory (PATH), what it pulls from
# (URL: the clone's origin when cloned, since `src ssh` switches it and the list's URL is only used
# for the first clone; the link's target when linked, as it is never pulled; else the list's),
# LINK (the link's target; empty: not a link), STATE (anfs_repo_status's word) and repo.sh's
# ANFS_REPO_* for a clone (anfs_repo_state), FETCHED (epoch) and FETCHED_AGO (from <now>), REF
# (the ref it follows: gitsrc_ref; empty none) and TAG (the tag a detached HEAD is at, empty: on
# a branch, or at no tag). A detached HEAD at a tag shows that tag as its branch, and when it is
# its ref it is no "no upstream": a tag has none, and the source is where its list says.
gitsrc_facts() {
  local name="$1" listurl="$2" now="$3"
  gitsrc_dir_reply "$name"
  GITSRC_S_PATH="$REPLY" GITSRC_S_URL="$listurl" GITSRC_S_LINK="" GITSRC_S_FETCHED="" GITSRC_S_FETCHED_AGO=""
  GITSRC_S_TAG=""
  gitsrc_ref "$name"; GITSRC_S_REF="$REPLY"
  [[ ! -L "$GITSRC_S_PATH" ]] || GITSRC_S_LINK=$(readlink "$GITSRC_S_PATH")
  if anfs_repo_state "$GITSRC_S_PATH"; then
    if [[ -z "$ANFS_REPO_BRANCH" ]]; then
      GITSRC_S_TAG=$(git -C "$GITSRC_S_PATH" describe --tags --exact-match HEAD 2>/dev/null) || GITSRC_S_TAG=""
      if [[ -n "$GITSRC_S_REF" ]] && git -C "$GITSRC_S_PATH" show-ref -q --verify "refs/tags/$GITSRC_S_REF" 2>/dev/null &&
         [[ "$(git -C "$GITSRC_S_PATH" rev-parse -q --verify "refs/tags/$GITSRC_S_REF^{commit}")" == "$(git -C "$GITSRC_S_PATH" rev-parse -q --verify HEAD)" ]]; then
        GITSRC_S_TAG="$GITSRC_S_REF"
        ANFS_REPO_STATE="${ANFS_REPO_STATE/, no upstream/}"
        [[ "$ANFS_REPO_STATE" != "no upstream" ]] || ANFS_REPO_STATE=clean
      fi
      ANFS_REPO_BRANCH="$GITSRC_S_TAG"
    fi
    GITSRC_S_STATE="$ANFS_REPO_STATE"
    if [[ -n "$GITSRC_S_LINK" ]]; then
      GITSRC_S_URL="$GITSRC_S_LINK"   # a linked source is where it is: nothing pulls it (gitsrc_update)
    else
      GITSRC_S_URL=$(git -C "$GITSRC_S_PATH" remote get-url origin 2>/dev/null) || GITSRC_S_URL="$listurl"
    fi
    gitsrc_fetched_reply "$name" "$GITSRC_S_PATH"
    GITSRC_S_FETCHED="$REPLY"
    [[ -z "$REPLY" ]] || { anfs_ago "$REPLY" "$now"; GITSRC_S_FETCHED_AGO="$REPLY"; }
  else
    [[ -z "$GITSRC_S_LINK" ]] || GITSRC_S_URL="$GITSRC_S_LINK"
    if [[ -d "$GITSRC_S_PATH" ]]; then GITSRC_S_STATE=local; else GITSRC_S_STATE=missing; fi
  fi
}

# One row per collected source, in priority order (the columns of GITSRC_LIST_TABLE)
gitsrc_list_rows() {
  local i now name
  printf -v now '%(%s)T' -1
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"
    gitsrc_facts "$name" "${GITSRC_URLS[$i]}" "$now"
    _gitsrc_iso "$GITSRC_S_FETCHED"
    anfs_row "$name" "$GITSRC_S_STATE" "$ANFS_REPO_BRANCH" "$ANFS_REPO_AHEAD" "$ANFS_REPO_BEHIND" \
      "$GITSRC_S_FETCHED_AGO" "${GITSRC_RESOLVE[$i]}" "${GITSRC_PRIOS[$i]}" "$GITSRC_S_URL" "${GITSRC_LAYERS[$i]}" \
      "${GITSRC_ORGS[$i]}" "${GITSRC_UIS[$i]}" "$(gitsrc_provides "$name")" \
      "$ANFS_REPO_UPSTREAM" "$REPLY" "$GITSRC_S_PATH" "$GITSRC_S_REF"
  done
}

# `src list`: the sources in priority order (lib/anfs/table.sh; --json has provides as a list, ui
# as its map), in these columns: the command that runs it declares them (cli_cmd --table). The
# terminal's columns are where each stands (they fit 80 columns); the long ones (url, provides,
# path) are --json, --columns and `src show`'s. RESOLVE is explicit for a source whose resources
# only its full name reaches (resolve: explicit), else auto; PRIO the machine's priority (empty:
# none). layer is the lowest list that declares it (default, org, machine), org the organisation
# whose declaration that is. BRANCH is the tag a detached source is at (its ref: v0.50.0); ref is
# the ref its list gives it (--json, --columns; null: none).
# shellcheck disable=SC2034 # the command's declaration
GITSRC_LIST_TABLE="SOURCE:source STATUS:status BRANCH:branch AHEAD:ahead# BEHIND:behind# FETCHED:fetched_ago \
RESOLVE:resolve PRIO:priority# :url :layer :org :ui{} :provides[] :upstream :fetched :path :ref"
gitsrc_list() {
  gitsrc_collect
  if [[ ${#GITSRC_NAMES[@]} -eq 0 ]] && ! gitsrc_any_list; then
    if anfs_json_on; then echo '[]'; else echo "No sources configured"; fi
    return 0
  fi
  gitsrc_view_sync
  gitsrc_list_rows | anfs_table
}
# `src list --fetch`, `src show --fetch`: fetch every clone (linked ones too: a fetch moves only
# the remote-tracking refs, never the branch or the working tree), or the named aliases, or those
# matching the globs given with --match, all at once; a local directory and a missing source are
# skipped. Each failure is a warning (`<alias>: fetch failed: <git's line>`); false when one
# failed. Nothing is pulled: that is `src update`.
gitsrc_fetch() {
  local match=false i name dir n=0 failed=false g ok tmp
  [[ "${1:-}" != --match ]] || { match=true; shift; }
  local -a names=() pids=() errs=()
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"
    if [[ $# -gt 0 ]]; then
      ok=false
      for g in "$@"; do
        if $match; then
          # shellcheck disable=SC2053 # a glob
          [[ "${name,,}" != ${g,,} ]] || { ok=true; break; }
        else
          [[ "$name" != "$g" ]] || { ok=true; break; }
        fi
      done
      $ok || continue
    fi
    gitsrc_dir_reply "$name"
    dir="$REPLY"
    [[ -d "$dir/.git" || -f "$dir/.git" ]] || continue
    [[ -n "${tmp:-}" ]] || tmp=$(mktemp -d)
    names+=("$name") errs+=("$tmp/$n")
    ( if anfs_repo_fetch "$dir"; then : > "${errs[$n]}"; else printf '%s\n' "$REPLY" > "${errs[$n]}"; fi ) &
    pids+=("$!")
    n=$(( n + 1 ))
  done
  for i in "${!pids[@]}"; do
    wait "${pids[$i]}" || true
    if [[ -s "${errs[$i]}" ]]; then
      failed=true
      _gitsrc_warn "${names[$i]}: fetch failed: $(< "${errs[$i]}")"
    fi
  done
  [[ -z "${tmp:-}" ]] || rm -rf -- "$tmp"
  ! $failed
}

# A warning: anfs_warn when the tool loaded log.sh, else on stderr
_gitsrc_warn() {
  if declare -F anfs_warn >/dev/null; then anfs_warn "$*"; else echo "${GITSRC_TOOL:-anfs}: warning: $*" >&2; fi
}

# An error, the command going on (the caller returns): `<tool>: <msg>` on stderr, logged with log.sh
_gitsrc_err() {
  if declare -F _anfs_say >/dev/null; then _anfs_say error "$*"; _anfs_log error "$*"
  else echo "${GITSRC_TOOL:-anfs}: $*" >&2; fi
}

# An error, then exit <code>: anfs_fail when the tool loaded log.sh, else `<tool>: <msg>` on stderr
_gitsrc_fail() {
  local code="$1"
  shift
  if declare -F anfs_fail >/dev/null; then anfs_fail "$code" "$*"; fi
  echo "${GITSRC_TOOL:-anfs}: $*" >&2
  exit "$code"
}

# --- src show ----------------------------------------------------------------------------------

# show's keys (--detail): the fixed ones, then counts.<kind> for each kind in GITSRC_DIRS (the
# registered kinds: paths.sh's anfs_tool_dir and anfs_gitsrc_env), so a kind added there is
# declared and counted by the same list. `cli_cmd ... --detail "$(gitsrc_show_detail)"`
# shellcheck disable=SC2034 # the command's declaration
GITSRC_SHOW_DETAIL="source:Name status branch ahead# behind# fetched_ago:- url:URL ref layer org resolve priority# ui provides[] upstream \
fetched path linked?:- link:Links_to changed#:- untracked#:- \
commit{}:Last_commit commit.sha:SHA commit.subject commit.date counts{}:Resources"
gitsrc_show_detail() {
  local k out="$GITSRC_SHOW_DETAIL"
  for k in ${GITSRC_DIRS:-}; do out+=" counts.$k#"; done
  printf '%s\n' "$out"
}

# How many resources of kind <kind> source dir <dir> holds, into REPLY; false when it holds no
# <kind>/. By the file each holds (what its tool reads): a known kind's marker; spaces at any
# depth; isos/ the entries of its catalog; any other kind, its folders (one per resource).
_gitsrc_count_kind() {
  local d="$1" k="$2"
  case "$k" in
    images) # images/; machines/images/ before anfs/pmm 0.15.0, still read for one release
      if [[ -d "$d/images" ]]; then _gitsrc_count "$d/images" image.yml; return 0; fi
      [[ -d "$d/machines/images" ]] || return 1
      _gitsrc_count "$d/machines/images" image.yml; return 0 ;;
  esac
  [[ -d "$d/$k" ]] || return 1
  case "$k" in
    packages) _gitsrc_count "$d/$k" package.yml ;;
    containers) _gitsrc_count "$d/$k" compose.yml ;;
    machines) _gitsrc_count "$d/$k" machine.yml ;;
    skills) _gitsrc_count "$d/$k" SKILL.md ;;
    spaces) REPLY=$(find "$d/$k" -name space.yml -type f 2>/dev/null | wc -l); REPLY="${REPLY//[[:space:]]/}" ;;
    stacks) _gitsrc_count "$d/$k" stack.yml ;;
    reports) _gitsrc_count "$d/$k" report.md ;;
    releases) _gitsrc_count "$d/$k" release.yml ;;
    devices) _gitsrc_count "$d/$k" device.yml ;;
    isos) REPLY=0; [[ ! -f "$d/$k/isos.yml" ]] || REPLY=$(yq 'length' "$d/$k/isos.yml" 2>/dev/null) || REPLY=0
      [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=0 ;;
    *) _gitsrc_count "$d/$k" . ;;
  esac
}

# The resources under <dir> whose directory holds <marker>, one level down; into REPLY
_gitsrc_count() {
  local -a m=()
  shopt -s nullglob
  m=("$1"/*/"$2")
  shopt -u nullglob
  REPLY=${#m[@]}
}

# True when list <file> names source <alias>
_gitsrc_in_list() {
  local n
  gitsrc_read_list "$1"
  for n in ${GITSRC_E_NAMES[@]+"${GITSRC_E_NAMES[@]}"}; do
    [[ "$n" != "$2" ]] || return 0
  done
  return 1
}

# `src show <alias>`: one source, everything about it (detail.sh; GITSRC_SHOW_DETAIL). 69 when
# no list has it.
gitsrc_show() {
  local name="$1" i url="" now note="" k
  gitsrc_collect
  i=$(gitsrc_index "$name")
  if [[ "$i" == 9999 ]]; then
    if declare -F anfs_fail >/dev/null; then anfs_fail 69 "no source '$name' (anfs src list)"; fi
    echo "${GITSRC_TOOL:-anfs}: no source '$name'" >&2
    return 69
  fi
  url="${GITSRC_URLS[$i]}"
  printf -v now '%(%s)T' -1
  gitsrc_facts "$name" "$url" "$now"

  anfs_field source "$name"
  if [[ "$GITSRC_S_STATE" == dirty* ]]; then
    note="$ANFS_REPO_CHANGED changed, $ANFS_REPO_UNTRACKED untracked"
  fi
  anfs_field status "$GITSRC_S_STATE" "$note"
  note=""
  case "${GITSRC_LAYERS[$i]}" in
    default) note="the tool's own list" ;;
    org) note="${GITSRC_ORGS[$i]}'s declaration ($(_gitsrc_disp "$GITSRC_ORGS_DIR/${GITSRC_ORGS[$i]}.yml"))" ;;
    machine) note="this machine's list ($(_gitsrc_disp "$GITSRC_LIST"))" ;;
  esac
  [[ "${GITSRC_LAYERS[$i]}" == machine || -z "${GITSRC_MINE[$i]}" ]] || note+="; this machine's list overrides it"
  anfs_field layer "${GITSRC_LAYERS[$i]}" "$note"
  anfs_field org "${GITSRC_ORGS[$i]}"
  if [[ "${GITSRC_RESOLVE[$i]}" == auto ]]; then anfs_field resolve auto
  else anfs_field resolve explicit "only a full name ($name/<name>) reaches its resources; none is installed by a bare one"
  fi
  if [[ -n "${GITSRC_PRIOS[$i]}" ]]; then anfs_field priority "${GITSRC_PRIOS[$i]}"
  else anfs_field --text none priority "" "after every numbered source, in layer and list order"
  fi
  anfs_field ui "${GITSRC_UIS[$i]}"
  anfs_field url "$GITSRC_S_URL"
  if [[ -n "$GITSRC_S_REF" ]]; then
    if [[ -n "$GITSRC_S_TAG" && "$GITSRC_S_TAG" == "$GITSRC_S_REF" ]]; then note="a tag: detached at it"
    elif [[ -n "$ANFS_REPO_BRANCH" && "$ANFS_REPO_BRANCH" == "$GITSRC_S_REF" ]]; then note="a branch: checked out"
    else note="not checked out yet: anfs src update $name"
    fi
    anfs_field --text "$GITSRC_S_REF" ref "$GITSRC_S_REF" "$note"
  else
    anfs_field ref ""
  fi
  anfs_field path "$GITSRC_S_PATH"
  if [[ -n "$GITSRC_S_LINK" ]]; then
    anfs_field linked true
    anfs_field link "$GITSRC_S_LINK"
  else
    anfs_field linked false
  fi
  if [[ "$GITSRC_S_STATE" != local && "$GITSRC_S_STATE" != missing ]]; then
    local shown="(detached)"
    [[ -z "$ANFS_REPO_BRANCH" ]] || shown="$ANFS_REPO_BRANCH"
    anfs_field --text "$shown" branch "$ANFS_REPO_BRANCH"
    shown=none
    [[ -z "$ANFS_REPO_UPSTREAM" ]] || shown="$ANFS_REPO_UPSTREAM"
    anfs_field --text "$shown" upstream "$ANFS_REPO_UPSTREAM"
    anfs_field ahead "$ANFS_REPO_AHEAD"
    anfs_field behind "$ANFS_REPO_BEHIND"
    _gitsrc_iso "$GITSRC_S_FETCHED"
    anfs_field --text "${REPLY:-never}" fetched "$REPLY" "$GITSRC_S_FETCHED_AGO"
    anfs_field fetched_ago "$GITSRC_S_FETCHED_AGO"
    anfs_field changed "$ANFS_REPO_CHANGED"
    anfs_field untracked "$ANFS_REPO_UNTRACKED"
    anfs_repo_last_commit "$GITSRC_S_PATH"
    if [[ -n "$ANFS_REPO_SHA" ]]; then
      anfs_group commit
      anfs_field sha "$ANFS_REPO_SHA"
      anfs_field subject "$ANFS_REPO_SUBJECT"
      anfs_field date "$ANFS_REPO_DATE"
      anfs_group_end
    fi
  fi
  # shellcheck disable=SC2046 # words
  anfs_items provides $(gitsrc_provides "$name")
  if [[ -d "$GITSRC_S_PATH" ]]; then
    local any=false n
    for k in ${GITSRC_DIRS:-}; do
      _gitsrc_count_kind "$GITSRC_S_PATH" "$k" || continue
      n="$REPLY"
      $any || { anfs_group counts; any=true; }
      anfs_field "$k" "$n"
    done
    ! $any || anfs_group_end
  fi
  anfs_detail
}

# --- src add / remove --------------------------------------------------------------------------

# A new list's first lines (gitsrc_list_writable)
GITSRC_LIST_HEAD='# The organisations and sources of this machine, written by anfs src only (add, remove, set-*).
# A key is an organisation (its default source, checked out at sources/<org>/anfs) or
# <org>/<name> (a delegated source of it, at sources/<org>/<name>); it overrides the list the tool
# ships and the organisations declarations: priority: N on an organisation (1 wins over 2), ref:,
# resolve: explicit (its resources reached only by their full name, <org>/<name>), ui:.
sources:'

# True when list <file> may be written: it is there, or is made (with GITSRC_LIST_HEAD)
gitsrc_list_writable() {
  local f="$1"
  [[ -n "$f" ]] || { _gitsrc_err "no source list to write (GITSRC_LIST)"; return 1; }
  [[ -f "$f" ]] || { mkdir -p "$(dirname "$f")"; printf '%s\n' "$GITSRC_LIST_HEAD" > "$f"; }
}

# Change list <file> by yq <expr> and write it back, through a link (yq -i would put a plain file
# in its place). Variables for the expression come in the
# environment (strenv). <op> [<arg>...] is the same change as a line edit, which leaves every other
# line byte for byte (comments, quoting, inline maps, order: anfs-lssr): add-end|add-top <alias>
# <url> [<resolve> [<ref> [<priority>]]], del <alias>, url <alias> <url>, rename <alias> <new>, set
# <alias> <value> (FIELD: the key). The line edit is written
# only when yq reads it as <expr> would make the list; else (a list in a shape it does not know)
# yq's own output is.
_gitsrc_list_edit() {
  local f="$1" expr="$2" want got out
  shift 2
  want=$(yq -p yaml -o json -I0 "$expr" "$f") || { _gitsrc_err "could not edit $f"; return 1; }
  if [[ $# -gt 0 ]] && out=$(_gitsrc_list_lines "$f" "$@") &&
     got=$(printf '%s\n' "$out" | yq -p yaml -o json -I0 . 2>/dev/null) && [[ "$got" == "$want" ]]; then
    printf '%s\n' "$out" > "$f"
    return
  fi
  out=$(yq -p yaml -o yaml "$expr" "$f") || { _gitsrc_err "could not edit $f"; return 1; }
  printf '%s\n' "$out" > "$f"
}

# List <file> with <op> (_gitsrc_list_edit) done on its lines, on stdout; false when the list is
# not one the line edit knows: a block `sources:` map of one entry a key, each an inline
# {url: ...} map or a block map with a url: line.
_gitsrc_list_lines() {
  OP="$2" KEY="$3" VAL="${4:-}" RESOLVE="${5:-}" REF="${6:-}" PRIO="${7:-}" awk '
    function ind(s) { match(s, /^ */); return RLENGTH }
    function bare(s) { sub(/^[ \t]+/, "", s); return s }
    function skip(s,  t) { t = bare(s); return t == "" || substr(t, 1, 1) == "#" }
    # the key of a "key: ..." line, its text after the colon in REST, its quote in KQ
    function keyof(s,  t, q, i) {
      t = bare(s); KQ = ""
      q = substr(t, 1, 1)
      if (q == "\"" || q == "\047") {
        i = index(substr(t, 2), q); if (!i || substr(t, i + 2, 1) != ":") return ""
        KQ = q; REST = substr(t, i + 3); return substr(t, 2, i - 1)
      }
      i = index(t, ":"); if (!i) return ""
      REST = substr(t, i + 1); t = substr(t, 1, i - 1); sub(/[ \t]+$/, "", t); return t
    }
    # <v> as a YAML scalar quoted with <q> (none: plain when it may be, else double-quoted)
    function scal(v, q,  o, i, c) {
      if (q == "" && v ~ /^[A-Za-z0-9~\/._@+][A-Za-z0-9~\/._@:+=%-]*$/ && v !~ /:$/) return v
      if (q == "\047") { o = ""; for (i = 1; i <= length(v); i++) { c = substr(v, i, 1); o = o c; if (c == "\047") o = o c }; return q o q }
      o = ""; for (i = 1; i <= length(v); i++) { c = substr(v, i, 1); if (c == "\\" || c == "\"") o = o "\\"; o = o c }
      return "\"" o "\""
    }
    # <s> with the scalar at <p> (in flow: <flow>) replaced by <v>, in its own quoting
    function repl(s, p, v, flow,  q, t, i, e) {
      q = substr(s, p, 1); t = substr(s, p + 1)
      if (q == "\047") { e = 0; for (i = 1; i <= length(t); i++) if (substr(t, i, 1) == q) { if (substr(t, i + 1, 1) == q) i++; else { e = i; break } } }
      else if (q == "\"") { e = 0; for (i = 1; i <= length(t); i++) { if (substr(t, i, 1) == "\\") i++; else if (substr(t, i, 1) == q) { e = i; break } } }
      else {
        q = ""; t = substr(s, p)
        if (flow) { match(t, /^[^,}]*/) } else { if (!match(t, / #/)) RSTART = length(t) + 1; RLENGTH = RSTART - 1 }
        e = RLENGTH; while (e > 0 && substr(t, e, 1) ~ /[ \t]/) e--
        return substr(s, 1, p - 1) scal(v, q) substr(t, e + 1)
      }
      if (!e) return ""
      return substr(s, 1, p - 1) scal(v, q) substr(t, e + 1)
    }
    { L[++n] = $0 }
    END {
      op = ENVIRON["OP"]; key = ENVIRON["KEY"]; val = ENVIRON["VAL"]
      for (i = 1; i <= n; i++) if (L[i] ~ /^sources:[ \t]*(#.*)?$/) { s = i; break }
      if (!s) exit 1
      e = n + 1
      for (i = s + 1; i <= n; i++) if (!skip(L[i]) && ind(L[i]) == 0) { e = i; break }
      ei = 0; m = 0; hit = 0
      for (i = s + 1; i < e; i++) {
        if (skip(L[i])) continue
        if (!ei) ei = ind(L[i])
        if (ind(L[i]) < ei) exit 1
        if (ind(L[i]) > ei) { if (!m) exit 1; last[m] = i; continue }
        k = keyof(L[i]); if (k == "") exit 1
        m++; first[m] = i; last[m] = i; name[m] = k
        if (k == key) { hit = m; hq = KQ; hrest = REST }
      }
      if (!ei) ei = 2
      pad = sprintf("%" ei "s", "")
      if (op == "add-end" || op == "add-top") {
        if (hit) exit 1
        parts = val != "" ? "url: " scal(val, "") : ""
        if (ENVIRON["RESOLVE"] != "") parts = parts (parts != "" ? ", " : "") "resolve: " scal(ENVIRON["RESOLVE"], "")
        if (ENVIRON["REF"] != "") parts = parts (parts != "" ? ", " : "") "ref: " scal(ENVIRON["REF"], "")
        if (ENVIRON["PRIO"] != "") parts = parts (parts != "" ? ", " : "") "priority: " ENVIRON["PRIO"]
        line = pad scal(key, "") ": {" parts "}"
        at = op == "add-top" ? (m ? first[1] - 1 : s) : (m ? last[m] : s)
        for (i = 1; i <= n; i++) { print L[i]; if (i == at) print line }
        exit 0
      }
      if (!hit) exit 1
      a = first[hit]; b = last[hit]
      if (op == "del") { for (i = 1; i <= n; i++) if (i < a || i > b) print L[i]; exit 0 }
      # set <alias> <value> (FIELD in the environment: ref, priority, resolve): an inline {...}
      # entry takes <field>: <value> (empty: loses it); a block one is yq'"'"'s to write
      if (op == "set") {
        fld = ENVIRON["FIELD"]
        if (a != b) exit 1
        t = L[a]
        if (!match(t, /\{.*\}/)) exit 1
        pre = substr(t, 1, RSTART); body = substr(t, RSTART + 1, RLENGTH - 2); post = substr(t, RSTART + RLENGTH - 1)
        if (body ~ /[{}"]/ || index(body, "\047")) exit 1
        nb = split(body, f, ","); out = ""
        for (i = 1; i <= nb; i++) {
          x = f[i]; y = x; sub(/^[ \t]+/, "", y)
          if (index(y, fld) == 1 && substr(y, length(fld) + 1) ~ /^[ \t]*:/) continue
          out = out (out != "" ? "," : "") x
        }
        if (val != "") out = out (out != "" ? ", " : "") fld ": " scal(val, "")
        sub(/^[ \t]+/, "", out)
        L[a] = pre out post
        for (i = 1; i <= n; i++) print L[i]
        exit 0
      }
      if (op == "rename") {
        p = index(L[a], hq key hq ":")
        L[a] = substr(L[a], 1, p - 1) scal(val, hq) substr(L[a], p + length(hq key hq))
      } else if (op == "url") {
        t = hrest; sub(/^[ \t]+/, "", t)
        if (substr(t, 1, 1) == "{") {
          if (!match(L[a], /[{,][ \t]*url[ \t]*:[ \t]*/)) exit 1
          r = repl(L[a], RSTART + RLENGTH, val, 1)
          if (r == "") exit 1
          L[a] = r
        } else {
          if (t != "" && substr(t, 1, 1) != "#") exit 1
          for (i = a + 1; i <= b; i++) {
            if (skip(L[i]) || keyof(L[i]) != "url") continue
            match(L[i], /^ *url[ \t]*:[ \t]*/)
            r = repl(L[i], RLENGTH + 1, val, 0); if (r == "") exit 1
            L[i] = r; done = 1; break
          }
          if (!done) exit 1
        }
      } else exit 1
      for (i = 1; i <= n; i++) print L[i]
    }' "$1"
}

# The alias list <file> gives <url> (in any form: _gitsrc_url_key), into REPLY; false when it lists
# no such url
_gitsrc_alias_of() {
  local j want
  REPLY=""
  _gitsrc_url_key "$2"; want="$REPLY"
  gitsrc_read_list "$1"
  for j in ${GITSRC_E_URLS[@]+"${!GITSRC_E_URLS[@]}"}; do
    [[ -n "${GITSRC_E_URLS[$j]}" ]] || continue
    _gitsrc_url_key "${GITSRC_E_URLS[$j]}"
    [[ "$REPLY" == "$want" ]] || continue
    REPLY="${GITSRC_E_NAMES[$j]}"
    return 0
  done
  REPLY=""
  return 1
}

# The url the machine's list gives <alias>, into REPLY (empty: an override, or no entry); false
# when it has no entry for it
_gitsrc_mine_url() {
  local j
  REPLY=""
  gitsrc_read_list "$GITSRC_LIST"
  for j in ${GITSRC_E_NAMES[@]+"${!GITSRC_E_NAMES[@]}"}; do
    [[ "${GITSRC_E_NAMES[$j]}" == "$1" ]] || continue
    REPLY="${GITSRC_E_URLS[$j]}"
    return 0
  done
  return 1
}

# A local path is used in place, so it must have files: a bare repository (a push target, say)
# has none, and linking it finds nothing in it. Refused, with the file:// URL that clones it.
_gitsrc_not_bare() {
  local p
  [[ "$(git -C "$1" rev-parse --is-bare-repository 2>/dev/null)" == true ]] || return 0
  p=$(cd -- "$1" && pwd)
  _gitsrc_fail 1 "$1 is a bare git repository, with no files to use in place: give it as file://$p to clone it"
}

# <url> as a list holds it, into REPLY: a git URL as it is; a local path checked (a directory, not
# a bare repo) and whole (a relative one means nothing to the next command, run from elsewhere),
# `~` as written
_gitsrc_url_arg() {
  local url="$1" path
  REPLY="$url"
  gitsrc_is_git_url "$url" && return 0
  path="$url"
  [[ "$path" != "~"* ]] || path="$HOME${path:1}"
  [[ -d "$path" ]] || _gitsrc_fail 1 "$url is neither a git URL nor a directory"
  _gitsrc_not_bare "$path"
  [[ "$url" == /* || "$url" == "~"* ]] || url=$(cd -- "$url" && pwd)
  url="${url%/}"
  [[ -n "$url" ]] || url=/
  REPLY="$url"
}

# A priority: a plain number, 1 or more (lower wins)
_gitsrc_prio_ok() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]]
}

# `src add [--top] [--explicit] [--ref REF] [--priority N] <url|owner> [alias]`: an entry in the
# machine's list, at its end (--top: its start); --explicit writes resolve: explicit, --ref ref: REF
# (a tag or branch the next src update checks out), --priority priority: N. An entry the machine's
# list has for the alias with no url (an override of a lower layer's source) takes the url.
gitsrc_add() {
  local top=false resolve="" ref="" prio=""
  while [[ "${1:-}" == --top || "${1:-}" == --explicit || "${1:-}" == --ref || "${1:-}" == --priority ]]; do
    case "$1" in
      --top) top=true ;;
      --explicit) resolve=explicit ;;
      --ref) [[ $# -ge 2 && -n "$2" ]] || _gitsrc_fail 64 "--ref needs a tag or a branch"; ref="$2"; shift ;;
      --priority) [[ $# -ge 2 ]] && _gitsrc_prio_ok "$2" || _gitsrc_fail 64 "--priority needs a number (1 or more; lower wins)"; prio="$2"; shift ;;
    esac
    shift
  done

  [[ $# -gt 0 ]] || _gitsrc_fail 64 "src add needs a git URL, a directory or a GitHub owner (usage: $GITSRC_TOOL src add [--top] [--explicit] [--ref REF] [--priority N] <url|owner> [alias])"
  [[ -z "$ref" ]] || _gitsrc_ref_ok "$ref" || _gitsrc_fail 64 "'$ref' is not a tag or branch name"

  local url="$1" list="$GITSRC_LIST" owner=""
  # A bare GitHub owner (no scheme, host, : or /, and no directory of that name here): the
  # organisation's anfs record, its repo <owner>/.anfs, by https as the shipped sources are
  # (src ssh rewrites it); the alias defaults to the owner
  if [[ "$url" != *[:/]* && ! -d "$url" && "$url" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]]; then
    owner="$url"
    url="https://github.com/$owner/.anfs"
  fi
  _gitsrc_url_arg "$url"; url="$REPLY"

  local alias="${2:-${owner:-$(anfs_repo_name "$url")}}"
  [[ -n "$alias" ]] || _gitsrc_fail 64 "$url names no directory: give the source an alias"
  # local is every tool's own config directory, the implicit source (pcm, pmm, psm)
  [[ "$alias" != local ]] || _gitsrc_fail 64 "'local' is reserved (each tool's own config directory): give the source another alias"
  # an organisation (its default source), or <org>/<name>: a delegated source of it
  if [[ "$alias" == */* ]]; then
    [[ "$alias" != */*/* ]] && gitsrc_name_ok "${alias%%/*}" && gitsrc_name_ok "${alias#*/}" ||
      _gitsrc_fail 64 "'$alias' is not a source (<org>, or <org>/<name>: letters, digits, . _ -)"
    [[ "${alias#*/}" != "$GITSRC_DEFAULT_DIR" ]] ||
      _gitsrc_fail 64 "'$alias': $GITSRC_DEFAULT_DIR is the default source's own directory (sources/${alias%%/*}/$GITSRC_DEFAULT_DIR): give the source another name"
  else
    gitsrc_name_ok "$alias" || _gitsrc_fail 64 "'$alias' is not an organisation's label (letters, digits, . _ -)"
  fi
  gitsrc_list_writable "$list" || exit 1

  # Already listed
  if _gitsrc_alias_of "$list" "$url"; then
    echo "Source already exists: $url"
    _gitsrc_add_link "$url"
    return
  fi
  if _gitsrc_mine_url "$alias"; then
    [[ -z "$REPLY" ]] || _gitsrc_fail 1 "this machine's list has a source '$alias' already, with another url: give this one another alias"
    # an override of a lower layer's source: it takes the url (and the rest given)
    A="$alias" U="$url" RS="$resolve" R="$ref" P="$prio" _gitsrc_list_edit "$list" \
      '.sources[strenv(A)].url = strenv(U) | (select(strenv(RS) != "") | .sources[strenv(A)].resolve = strenv(RS)) // .
       | (select(strenv(R) != "") | .sources[strenv(A)].ref = strenv(R)) // .
       | (select(strenv(P) != "") | .sources[strenv(A)].priority = (strenv(P) | tonumber)) // .' || exit 1
  else
    local expr='{"url": strenv(U)}'
    [[ -z "$resolve" ]] || expr="${expr%\}}, \"resolve\": strenv(RS)}"
    [[ -z "$ref" ]] || expr="${expr%\}}, \"ref\": strenv(R)}"
    [[ -z "$prio" ]] || expr="${expr%\}}, \"priority\": (strenv(P) | tonumber)}"
    if $top; then
      A="$alias" U="$url" RS="$resolve" R="$ref" P="$prio" _gitsrc_list_edit "$list" \
        ".sources = ({strenv(A): $expr} + (.sources // {})) | .sources[strenv(A)] style=\"flow\"" \
        add-top "$alias" "$url" "$resolve" "$ref" "$prio" || exit 1
    else
      A="$alias" U="$url" RS="$resolve" R="$ref" P="$prio" _gitsrc_list_edit "$list" \
        ".sources[strenv(A)] = $expr | .sources[strenv(A)] style=\"flow\"" \
        add-end "$alias" "$url" "$resolve" "$ref" "$prio" || exit 1
    fi
  fi
  echo "Added source: $url ($alias${resolve:+, resolve: $resolve}${ref:+, ref: $ref}${prio:+, priority: $prio})"
  _gitsrc_add_link "$url" "$alias"
}

# A local path is linked as soon as it is added (gitsrc_link_local), not at the next `src update`:
# every reader finds it at once, and an organisation's .anfs its declaration (gitsrc_org_link).
# <alias> defaults to the one the machine's list gives <url>. False when the link could not be
# made (something in the way); the source stays listed.
_gitsrc_add_link() {
  local url="$1" alias="${2:-}"
  gitsrc_is_git_url "$url" && return 0
  if [[ -z "$alias" ]] && _gitsrc_alias_of "$GITSRC_LIST" "$url"; then
    alias="$REPLY"
  fi
  [[ -n "$alias" ]] || return 0
  gitsrc_link_local "$url" "$alias" || return 1
  gitsrc_org_link "$alias" "$url"
}

# The source a command names, <alias> or a url, into REPLY (its alias in the merged view); false
# when no list has it. Call gitsrc_collect first.
_gitsrc_named() {
  local i
  if _gitsrc_at "$1"; then REPLY="$1"; return 0; fi
  gitsrc_is_git_url "$1" || [[ "$1" == /* || "$1" == "~"* ]] || return 1
  _gitsrc_url_key "$1"; local want="$REPLY"
  for i in "${!GITSRC_URLS[@]}"; do
    _gitsrc_url_key "${GITSRC_URLS[$i]}"
    [[ "$REPLY" == "$want" ]] || continue
    REPLY="${GITSRC_NAMES[$i]}"
    return 0
  done
  return 1
}

# Where a source not in the machine's list comes from, for a message
_gitsrc_from() {
  local i
  _gitsrc_at "$1" || return 0
  i="$REPLY"
  case "${GITSRC_LAYERS[$i]}" in
    org) REPLY="${GITSRC_ORGS[$i]}'s declaration ($(_gitsrc_disp "$GITSRC_ORGS_DIR/${GITSRC_ORGS[$i]}.yml"))" ;;
    *) REPLY="the tool's own list" ;;
  esac
}

# `src remove <alias|url>`: the machine's entry taken off (an override: the lower source is as its
# layer declares it again). A source only a lower layer declares is refused, saying what to do
# instead (src set-resolve explicit). An organisation's .anfs takes its declaration's link along.
gitsrc_remove() {
  [[ $# -gt 0 ]] || _gitsrc_fail 64 "src remove needs a URL or an alias (usage: $GITSRC_TOOL src remove <url-or-alias>)"
  local target="$1" list="$GITSRC_LIST" alias="" url=""
  gitsrc_collect
  if _gitsrc_in_list "$list" "$target"; then alias="$target"
  elif _gitsrc_alias_of "$list" "$target"; then alias="$REPLY"
  fi
  if [[ -z "$alias" ]]; then
    if _gitsrc_named "$target"; then
      _gitsrc_from "$REPLY"
      echo "Source $target is $REPLY's, not this machine's list's: it stays (reach it by its full name only: $GITSRC_TOOL src set-resolve $target explicit)"
    else
      echo "Source not found: $target ($GITSRC_TOOL src list)"
    fi
    return 1
  fi
  _gitsrc_mine_url "$alias"; url="$REPLY"
  A="$alias" _gitsrc_list_edit "$list" 'del(.sources[strenv(A)])' del "$alias" || return 1
  if [[ -n "$url" ]]; then echo "Removed source: $target"
  else echo "Removed this machine's override of $alias: it is as $( _gitsrc_from "$alias"; echo "$REPLY") declares it"
  fi
  [[ -z "$url" ]] || gitsrc_org_unlink "$alias"
}

# `src set-url <alias> <url>`: the source takes <url>, in the machine's list, in one write: its
# entry there, or a new one over a lower layer's source (its place and the rest stay). A local path
# is taken as src add takes it (a directory, listed whole). A clone of the old URL has its origin
# follow a git URL (another origin is left, said); a source whose directory is a link (a checkout
# elsewhere) keeps its own origin, and a local path is linked as add links one (a clone in the way
# stays, said). Refused: an alias no list has, a url another source of the machine's list has.
gitsrc_set_url() {
  [[ $# -eq 2 ]] || _gitsrc_fail 64 "src set-url needs an alias and a URL (usage: $GITSRC_TOOL src set-url <alias> <url>)"
  local alias="$1" url="$2" list="$GITSRC_LIST" old="" dir origin o i
  _gitsrc_url_arg "$url"; url="$REPLY"
  gitsrc_list_writable "$list" || exit 1
  gitsrc_collect
  _gitsrc_at "$alias" || _gitsrc_fail 1 "no source '$alias' ($GITSRC_TOOL src list)"
  i="$REPLY" old="${GITSRC_URLS[$i]}"
  if _gitsrc_alias_of "$list" "$url" && [[ "$REPLY" != "$alias" ]]; then
    _gitsrc_fail 1 "your source '$REPLY' has $url already"
  fi
  if [[ "$old" == "$url" ]]; then
    echo "Source $alias is $url already"
  elif _gitsrc_mine_url "$alias" && [[ -n "$REPLY" ]]; then
    A="$alias" U="$url" _gitsrc_list_edit "$list" '.sources[strenv(A)].url = strenv(U)' url "$alias" "$url" || exit 1
    echo "Source $alias: $old -> $url"
  else
    A="$alias" U="$url" _gitsrc_list_edit "$list" \
      '.sources[strenv(A)] = ((.sources[strenv(A)] // {}) + {"url": strenv(U)}) | .sources[strenv(A)] style="flow"' || exit 1
    echo "Source $alias: $old -> $url (in this machine's list, over $(_gitsrc_from "$alias"; echo "$REPLY"))"
  fi
  gitsrc_subdir "$alias"; dir="$GITSRC_REPOS_DIR/$REPLY"
  if ! gitsrc_is_git_url "$url"; then
    _gitsrc_add_link "$url" "$alias" || true
  elif [[ -L "$dir" ]]; then
    echo "$alias: a link to $(readlink "$dir"), not a clone: its origin is left alone"
  elif origin=$(git -C "$dir" remote get-url origin 2>/dev/null) && [[ "$origin" != "$url" ]]; then
    # only a clone of the old URL (any form of it) follows; an origin set otherwise is its own (a
    # repo made in place and pushed by hand, gh repo create's)
    gitsrc_url_norm "$origin"; o="$REPLY"
    gitsrc_url_norm "$old"
    if [[ "$o" == "$REPLY" ]]; then
      git -C "$dir" remote set-url origin "$url" || _gitsrc_fail 1 "could not set $dir's origin to $url"
      echo "$alias: origin -> $url"
    else
      gitsrc_url_norm "$url"
      [[ "$o" == "$REPLY" ]] || echo "$alias: origin is $origin, not $old: left alone"
    fi
  fi
}

# True when <ref> may be a tag or a branch name (git check-ref-format's rules, as a branch)
_gitsrc_ref_ok() {
  [[ "$1" != -* ]] && git check-ref-format --allow-onelevel "refs/tags/$1" 2>/dev/null
}

# Source <alias>'s <field> (ref, priority, resolve) set to <value> (empty: unset) in the machine's
# list, in one write: its entry there takes it; a source only a lower layer declares gets an
# override entry (<alias>: {<field>: <value>}), which keeps its place; an override left with
# nothing is taken off. The value it had into _GITSRC_WAS. False (said) for no such source; 2
# when it is so already.
_gitsrc_set_field() {
  local alias="$1" field="$2" val="$3" list="$GITSRC_LIST" i expr
  gitsrc_list_writable "$list" || exit 1
  gitsrc_collect
  _gitsrc_at "$alias" || { _gitsrc_err "no source '$alias' ($GITSRC_TOOL src list)"; return 1; }
  i="$REPLY"
  case "$field" in
    ref) _GITSRC_WAS="${GITSRC_REFS[$i]}" ;;
    priority) _GITSRC_WAS="${GITSRC_PRIOS[$i]}" ;;
    resolve) _GITSRC_WAS="${GITSRC_RESOLVE[$i]}" ;;
  esac
  [[ "$_GITSRC_WAS" != "$val" ]] || return 2
  expr='strenv(V)'
  [[ "$field" != priority ]] || expr='(strenv(V) | tonumber)'
  if _gitsrc_mine_url "$alias"; then
    if [[ -n "$val" ]]; then
      A="$alias" V="$val" FIELD="$field" _gitsrc_list_edit "$list" ".sources[strenv(A)].$field = $expr" set "$alias" "$val" || exit 1
    elif [[ -z "$REPLY" ]] && [[ "$(A="$alias" yq -p yaml -o json -I0 ".sources[strenv(A)] | del(.$field) | length" "$list")" == 0 ]]; then
      A="$alias" _gitsrc_list_edit "$list" 'del(.sources[strenv(A)])' del "$alias" || exit 1
    else
      A="$alias" FIELD="$field" _gitsrc_list_edit "$list" "del(.sources[strenv(A)].$field)" set "$alias" "" || exit 1
    fi
  elif [[ -n "$val" ]]; then
    A="$alias" V="$val" _gitsrc_list_edit "$list" \
      ".sources[strenv(A)] = {\"$field\": $expr} | .sources[strenv(A)] style=\"flow\"" add-end "$alias" "" \
      "$([[ "$field" != resolve ]] || echo "$val")" "$([[ "$field" != ref ]] || echo "$val")" "$([[ "$field" != priority ]] || echo "$val")" || exit 1
  fi
  return 0
}

# `src set-ref <alias> <ref>` / `src set-ref --unset <alias>`: the ref source <alias> follows (a
# tag or a branch; --unset: none, its default branch), checked out by the next `src update
# <alias>` (_gitsrc_set_field). Refused: an alias no list has, a ref that is no ref name.
gitsrc_set_ref() {
  local unset=false rc=0
  [[ "${1:-}" != --unset ]] || { unset=true; shift; }
  if $unset; then
    [[ $# -eq 1 ]] || _gitsrc_fail 64 "src set-ref --unset needs an alias (usage: $GITSRC_TOOL src set-ref --unset <alias>)"
  else
    [[ $# -eq 2 ]] || _gitsrc_fail 64 "src set-ref needs an alias and a tag or branch (usage: $GITSRC_TOOL src set-ref <alias> <ref>, or --unset <alias>)"
    _gitsrc_ref_ok "$2" || _gitsrc_fail 64 "'$2' is not a tag or branch name"
  fi
  local alias="$1" ref="${2:-}"
  _gitsrc_set_field "$alias" ref "$ref" || rc=$?
  case $rc in
    1) exit 1 ;;
    2) if [[ -n "$ref" ]]; then echo "Source $alias follows $ref already"; else echo "Source $alias follows no ref already"; fi
       return 0 ;;
  esac
  if [[ -n "$ref" ]]; then
    echo "Source $alias: ref ${_GITSRC_WAS:-none} -> $ref (anfs src update $alias checks it out)"
  else
    echo "Source $alias: ref $_GITSRC_WAS -> none, its default branch (anfs src update $alias checks it out)"
  fi
}

# `src set-priority <alias> <n>` / `--unset <alias>`: the source's priority, a plain number (1 wins
# over 2), in the machine's list (_gitsrc_set_field); --unset: none, after every numbered source
gitsrc_set_priority() {
  local unset=false rc=0
  [[ "${1:-}" != --unset ]] || { unset=true; shift; }
  if $unset; then
    [[ $# -eq 1 ]] || _gitsrc_fail 64 "src set-priority --unset needs an alias (usage: $GITSRC_TOOL src set-priority --unset <alias>)"
  else
    [[ $# -eq 2 ]] || _gitsrc_fail 64 "src set-priority needs an alias and a number (usage: $GITSRC_TOOL src set-priority <alias> <n>, or --unset <alias>)"
    _gitsrc_prio_ok "$2" || _gitsrc_fail 64 "'$2' is not a priority (a number, 1 or more; lower wins)"
  fi
  local alias="$1" prio="${2:-}"
  _gitsrc_set_field "$alias" priority "$prio" || rc=$?
  case $rc in
    1) exit 1 ;;
    2) echo "Source $alias has ${prio:+priority }${prio:-no priority} already"; return 0 ;;
  esac
  echo "Source $alias: priority ${_GITSRC_WAS:-none} -> ${prio:-none}"
}

# `src set-resolve <alias> auto|explicit`: whether a bare name may resolve to the source (auto) or
# only its full name reaches it (explicit), in the machine's list (_gitsrc_set_field). auto on a
# source whose own layer says auto takes this machine's resolve: off.
gitsrc_set_resolve() {
  local rc=0
  [[ $# -eq 2 && ( "$2" == auto || "$2" == explicit ) ]] ||
    _gitsrc_fail 64 "src set-resolve needs an alias and auto or explicit (usage: $GITSRC_TOOL src set-resolve <alias> auto|explicit)"
  _gitsrc_set_field "$1" resolve "$2" || rc=$?
  case $rc in
    1) exit 1 ;;
    2) echo "Source $1 resolves $2 already"; return 0 ;;
  esac
  echo "Source $1: resolve $_GITSRC_WAS -> $2"
}

# `src set-ui <alias> <map>` / `--unset <alias>`: the source's ui: map (YAML or JSON, a map; carried
# as it is: src list --json's ui), in the machine's list: its entry there, or an override entry
# over a lower layer's source. --unset takes it off (an override left with nothing goes).
gitsrc_set_ui() {
  local unset=false list="$GITSRC_LIST" alias ui="" json
  [[ "${1:-}" != --unset ]] || { unset=true; shift; }
  if $unset; then
    [[ $# -eq 1 ]] || _gitsrc_fail 64 "src set-ui --unset needs an alias (usage: $GITSRC_TOOL src set-ui --unset <alias>)"
  else
    [[ $# -eq 2 ]] || _gitsrc_fail 64 "src set-ui needs an alias and a map (usage: $GITSRC_TOOL src set-ui <alias> '{home: true}', or --unset <alias>)"
    json=$(printf '%s\n' "$2" | yq -p yaml -o json -I0 'select(tag == "!!map")' 2>/dev/null) || json=""
    [[ "$json" == "{"* ]] || _gitsrc_fail 64 "'$2' is not a map (YAML or JSON: '{home: true}')"
    ui="$json"
  fi
  alias="$1"
  gitsrc_list_writable "$list" || exit 1
  gitsrc_collect
  _gitsrc_at "$alias" || _gitsrc_fail 1 "no source '$alias' ($GITSRC_TOOL src list)"
  if [[ "${GITSRC_UIS[$REPLY]}" == "$ui" ]]; then
    if $unset; then echo "Source $alias has no ui: already"; else echo "Source $alias has that ui: already"; fi
    return 0
  fi
  if $unset; then
    _gitsrc_mine_url "$alias" || { echo "Source $alias's ui: is $(_gitsrc_from "$alias"; echo "$REPLY")'s: this machine's list has none to take off"; return 0; }
    if [[ -z "$REPLY" ]] && [[ "$(A="$alias" yq -p yaml -o json -I0 '.sources[strenv(A)] | del(.ui) | length' "$list")" == 0 ]]; then
      A="$alias" _gitsrc_list_edit "$list" 'del(.sources[strenv(A)])' del "$alias" || exit 1
    else
      A="$alias" _gitsrc_list_edit "$list" 'del(.sources[strenv(A)].ui)' || exit 1
    fi
    echo "Source $alias: ui: taken off"
    return 0
  fi
  if _gitsrc_mine_url "$alias"; then
    A="$alias" UI="$ui" _gitsrc_list_edit "$list" '.sources[strenv(A)].ui = (strenv(UI) | from_json) | .sources[strenv(A)].ui style="flow"' || exit 1
  else
    A="$alias" UI="$ui" _gitsrc_list_edit "$list" \
      '.sources[strenv(A)] = {"ui": (strenv(UI) | from_json)} | .sources[strenv(A)] style="flow"' || exit 1
  fi
  echo "Source $alias: ui: $ui"
}

# --- src migrate -------------------------------------------------------------------------------

# `src migrate [<from-dir>]`: the old lists (user.yml and system.yml in <from-dir>, by default the
# directory the machine's list is in) become the machine's list, once: user.yml's entries in its
# order, each with priority 1..n (its place, so the order is what it was), its alias, url,
# resolve (active: false is resolve: explicit) and ref; a ref-only entry (a ref for a system.yml
# source) an override with that ref. system.yml's sources are the tool's own list now: nothing of
# it is kept. Both files go (a link is taken away; a plain file is moved under
# $GITSRC_STATE_DIR/migrated/). Refused when the machine's list has a source already; nothing to do
# without user.yml or system.yml. Then each organisation's .anfs links its declaration.
gitsrc_migrate() {
  local from="${1:-${GITSRC_LIST%/*}}" list="$GITSRC_LIST" user sys rows out f n=0 name res ref url keep t
  user="$from/user.yml" sys="$from/system.yml"
  # the renames, "old<TAB>new" lines, for the checkouts' relocation
  local map=""
  if [[ ! -e "$user" && ! -L "$user" && ! -e "$sys" && ! -L "$sys" ]]; then
    echo "No user.yml or system.yml in $(_gitsrc_disp "$from"): the lists are migrated"
    _gitsrc_migrate_rest ""
    return
  fi
  gitsrc_read_list "$list"
  if [[ ${#GITSRC_E_NAMES[@]} -gt 0 ]]; then
    _gitsrc_err "$(_gitsrc_disp "$list") lists sources already: migrate it by hand from $(_gitsrc_disp "$user") (or take it away first)"
    return 1
  fi
  out="$GITSRC_LIST_HEAD"
  if [[ -f "$user" ]]; then
    rows=$(yq -p yaml -o yaml -r '(.sources // {}) | to_entries | .[] | (.value // {}) as $v
        | [.key, ($v.active == false | tostring), "=" + ($v.ref // "" | tostring), ($v.url // "" | tostring)] | join("	")' "$user") ||
      { _gitsrc_err "$(_gitsrc_disp "$user") is not a source list: nothing migrated"; return 1; }
    # the default list's organisation and sources, for the names they now have: its .anfs is the
    # organisation (anfs-dev: anfs), an entry for one of its sources (core, stack) is <org>/<name>
    local -A d_url=() d_key=()
    local dk du dorg=""
    _gitsrc_default_org
    dorg="$GITSRC_DEF_ORG_LABEL"
    if [[ -n "$dorg" ]]; then
      gitsrc_read_list "$GITSRC_DEFAULT_LIST"
      for dk in "${!GITSRC_E_NAMES[@]}"; do
        d_key[${GITSRC_E_NAMES[$dk]}]=1
        [[ -z "${GITSRC_E_URLS[$dk]}" ]] || { _gitsrc_url_key "${GITSRC_E_URLS[$dk]}"; d_url[$REPLY]="${GITSRC_E_NAMES[$dk]}"; }
      done
    fi
    while IFS=$'\t' read -r name res ref url; do
      [[ -n "$name" ]] || continue
      ref="${ref#=}"
      keep=""
      local oname="$name"
      if [[ -n "$dorg" ]]; then
        du=""
        [[ -z "$url" ]] || { _gitsrc_url_key "$url"; du="$REPLY"; }
        if [[ -n "$du" && -n "$GITSRC_DEF_ORG_URL" ]] && _gitsrc_url_key "$GITSRC_DEF_ORG_URL" && [[ "$du" == "$REPLY" ]]; then
          [[ "$name" == "$dorg" ]] || echo "Renamed: $name -> $dorg (the organisation's label)"
          name="$dorg"
          # the tool's own organisation: its sources (core, stack) were reached by bare names, and
          # its default source is one of them now, so it is not explicit
          if [[ "$res" == true ]]; then
            echo "Not explicit: $dorg (the tool's own organisation, whose sources bare names reach)"
            res=false
          fi
        elif [[ -n "$du" && -n "${d_url[$du]+x}" ]]; then
          echo "Renamed: $name -> $dorg/${d_url[$du]} (a source of the organisation $dorg)"
          name="$dorg/${d_url[$du]}"
        elif [[ -z "$url" && -n "${d_key[$name]+x}" ]]; then
          echo "Renamed: $name -> $dorg/$name (a source of the organisation $dorg)"
          name="$dorg/$name"
        fi
      fi
      if [[ -n "$url" && "$name" == */* ]]; then
        keep="url: $(_gitsrc_yaml_scalar "$url")"
        [[ -z "$ref" ]] || keep+=", ref: $(_gitsrc_yaml_scalar "$ref")"
      elif [[ -n "$url" ]]; then
        n=$((n + 1))
        keep="url: $(_gitsrc_yaml_scalar "$url")"
        [[ "$res" != true ]] || keep+=", resolve: explicit"
        [[ -z "$ref" ]] || keep+=", ref: $(_gitsrc_yaml_scalar "$ref")"
        keep+=", priority: $n"
      else
        [[ -n "$ref" ]] || continue
        keep="ref: $(_gitsrc_yaml_scalar "$ref")"
        [[ "$res" != true ]] || keep+=", resolve: explicit"
      fi
      out+=$'\n'"  $(_gitsrc_yaml_scalar "$name"): {$keep}"
      [[ -z "$url" ]] || map+="$oname"$'\t'"$name"$'\n'
    done <<< "$rows"
  fi
  mkdir -p "${list%/*}"
  printf '%s\n' "$out" > "$list.$$" && yq -p yaml -o json -I0 . "$list.$$" >/dev/null && mv -f "$list.$$" "$list" ||
    { rm -f "$list.$$"; _gitsrc_err "could not write $(_gitsrc_disp "$list")"; return 1; }
  echo "Migrated: $(_gitsrc_disp "$user") -> $(_gitsrc_disp "$list") ($n sources, priorities 1..$n in their order)"
  for f in "$user" "$sys"; do
    if [[ -L "$f" ]]; then
      t=$(readlink "$f" 2>/dev/null) || t=""
      rm -f -- "$f" && echo "Removed: $(_gitsrc_disp "$f")${t:+ (a link to $t)}"
    elif [[ -e "$f" ]]; then
      mkdir -p "${GITSRC_STATE_DIR:-$from}/migrated"
      mv -f -- "$f" "${GITSRC_STATE_DIR:-$from}/migrated/${f##*/}" &&
        echo "Moved: $(_gitsrc_disp "$f") -> $(_gitsrc_disp "${GITSRC_STATE_DIR:-$from}/migrated/${f##*/}")"
    fi
  done
  _gitsrc_migrate_rest "$map"
}

# The rest of a migration: the checkouts still at sources/<label> moved to their organisation's
# (rename.sh's anfs_src_relocate_all: the tool's own sources' old labels, core and stack, as
# <org>/<name>; <map>'s renames; every organisation's own), then the organisations' declarations
# linked. Run again, it moves what is left.
_gitsrc_migrate_rest() {
  local map="$1" f k
  _gitsrc_default_org
  if [[ -n "$GITSRC_DEF_ORG_LABEL" ]]; then
    gitsrc_read_list "$GITSRC_DEFAULT_LIST"
    for k in ${GITSRC_E_NAMES[@]+"${GITSRC_E_NAMES[@]}"}; do
      map+="$k"$'\t'"$GITSRC_DEF_ORG_LABEL/$k"$'\n'
    done
  fi
  if declare -F anfs_src_relocate_all >/dev/null; then
    anfs_src_relocate_all "$map" || return 1
  fi
  gitsrc_collect
  for f in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_MINE[$f]}" == url ]] || continue
    gitsrc_org_link "${GITSRC_NAMES[$f]}" "${GITSRC_URLS[$f]}" || true
  done
}

# <v> as a plain YAML scalar when it may be one, else double-quoted
_gitsrc_yaml_scalar() {
  local v="$1"
  if [[ "$v" =~ ^[A-Za-z0-9~/._@+][A-Za-z0-9~/._@:+=%-]*$ && "$v" != *: ]]; then printf '%s' "$v"; return; fi
  v="${v//\\/\\\\}" v="${v//\"/\\\"}"
  printf '"%s"' "$v"
}

# --- organisations' declarations ---------------------------------------------------------------

# Source <id>'s declaration linked as its organisation's ($GITSRC_ORGS_DIR/<org>.yml ->
# <its dir>/$GITSRC_DECL), when it is an organisation's default source (an id with no /) and holds
# one; a link of its that is there with no declaration behind it is taken away. Nothing for a
# delegated source, or without GITSRC_ORGS_DIR. False when the link could not be made.
gitsrc_org_link() {
  local alias="$1" url="${2:-}" dir link
  [[ -n "${GITSRC_ORGS_DIR:-}" && "$alias" != */* ]] || return 0
  if [[ -z "$url" ]]; then _gitsrc_at "$alias" || return 0; url="${GITSRC_URLS[$REPLY]}"; fi
  gitsrc_subdir "$alias"; dir="$GITSRC_REPOS_DIR/$REPLY"
  if ! gitsrc_is_git_url "$url" && [[ "${GITSRC_LINK_LOCAL:-false}" == true ]]; then
    dir="$url"; [[ "$dir" != "~"* ]] || dir="$HOME${dir:1}"
  fi
  link="$GITSRC_ORGS_DIR/$alias.yml"
  if [[ ! -f "$dir/$GITSRC_DECL" ]]; then
    if [[ -L "$link" && "$(readlink "$link")" == "$dir/$GITSRC_DECL" ]]; then
      rm -f -- "$link" && echo "Unlinked: $(_gitsrc_disp "$link") ($alias has no $GITSRC_DECL)"
    fi
    return 0
  fi
  [[ ! -L "$link" || "$(readlink "$link")" != "$dir/$GITSRC_DECL" ]] || return 0
  if [[ -e "$link" && ! -L "$link" ]]; then
    _gitsrc_warn "$(_gitsrc_disp "$link") is a file, not a link: $alias's declaration ($GITSRC_DECL) is not linked over it"
    return 1
  fi
  mkdir -p "$GITSRC_ORGS_DIR" && ln -sfn -- "$dir/$GITSRC_DECL" "$link" || return 1
  echo "Linked: $(_gitsrc_disp "$link") -> $alias's $GITSRC_DECL (the organisation's declaration)"
}

# The link of organisation <org>'s declaration taken away (its default source is off the
# machine's list)
gitsrc_org_unlink() {
  [[ -n "${GITSRC_ORGS_DIR:-}" && "$1" != */* ]] || return 0
  local f="$GITSRC_ORGS_DIR/$1.yml"
  [[ -L "$f" ]] || return 0
  rm -f -- "$f" && echo "Unlinked: $(_gitsrc_disp "$f") ($1's declaration)"
}

# --- your own repo ------------------------------------------------------------------------------
#
# Your customization repo is a source of the machine's list, the highest-priority one there that
# a bare name reaches (gitsrc_own_repo). It names itself in its own declaration, the $GITSRC_DECL
# at its top (`you: {url: git@github.com:you/.anfs}`): the alias it is listed under. **There is no
# magic alias** (anfs-xyil, the person's decision on anfs-khyn): a repo whose declaration names no
# source for it is its repo's name (anfs_repo_name_reply: lcuser for file:///x/lcuser.git), or the
# alias --as gives. `user` is never an alias: a declaration that names the repo `user` (old
# install.sh's shape) has that entry renamed to the repo's name, and a host with a `user` source
# is migrated (rename.sh's anfs_src_user_migrate).

GITSRC_OWN_LIST="$GITSRC_DECL"

# True when <alias> may name your own repo: an alias (letters, digits, . _ -), neither `local`
# (every tool's own config directory) nor `user` (the layer)
gitsrc_own_alias_ok() {
  [[ "$1" =~ ^[A-Za-z0-9._-]+$ && "$1" != . && "$1" != .. && "$1" != local && "$1" != user ]]
}

# True when <dir> is a clone of git URL <url> (its origin, in any form: gitsrc_url_norm)
_gitsrc_clone_of() {
  local o
  o=$(git -C "$1" remote get-url origin 2>/dev/null) || return 1
  gitsrc_url_norm "$o"; o="$REPLY"
  gitsrc_url_norm "$2"
  [[ "$o" == "$REPLY" ]]
}

# In <dir>'s own list, the entry <from> renamed <to> (dropped when it lists <to> already): what
# --as, or the end of the `user` alias, makes of a list that names the repo otherwise. Nothing for
# an old-format list. Says so on stderr: the file is the repo's, to commit.
_gitsrc_own_rekey() {
  local dir="$1" from="$2" to="$3" f
  f="$dir/$GITSRC_OWN_LIST"
  [[ -f "$f" ]] && _gitsrc_in_list "$f" "$from" || return 0
  if _gitsrc_in_list "$f" "$to"; then
    A="$from" _gitsrc_list_edit "$f" 'del(.sources[strenv(A)])' del "$from" || return 1
  else
    RN_OLD="$from" RN_NEW="$to" _gitsrc_list_edit "$f" \
      '.sources |= with_entries(select(.key == strenv(RN_OLD)).key = strenv(RN_NEW))' rename "$from" "$to" || return 1
  fi
  echo "$to: its own list named it '$from', now '$to': commit $GITSRC_OWN_LIST in $to" >&2
}

# The alias the old `user` source takes (anfs-xyil): its own list's for it, unless that is `user`,
# else its repo's name (the URL your list gives it, else its clone's origin, else the directory a
# local path's link names). Into REPLY (empty: it gives none); false when there is no `user`
# source on this host (listed, or at sources/user). Call gitsrc_collect first.
gitsrc_user_target() {
  local dir="$GITSRC_REPOS_DIR/user" i url="" t
  REPLY=""
  i=$(gitsrc_index user)
  [[ "$i" != 9999 || -e "$dir" || -L "$dir" ]] || return 1
  [[ "$i" == 9999 ]] || url="${GITSRC_URLS[$i]}"
  [[ -n "$url" ]] || url=$(git -C "$dir" remote get-url origin 2>/dev/null) || url=""
  if [[ -d "$dir" ]] && gitsrc_own_alias "$dir" "$url" && [[ "$REPLY" != user ]]; then return 0; fi
  REPLY=""
  if [[ -L "$dir" ]] && ! gitsrc_is_git_url "$url"; then
    t=$(cd -P -- "$dir" 2>/dev/null && pwd -P) && anfs_repo_name_reply "$t"
  elif [[ -n "$url" ]]; then
    anfs_repo_name_reply "$url"
  fi
  return 0
}

# A git URL in one form for comparing: host/path, without a scheme, user, port, .git or a trailing
# slash, the host in lower case and a GitHub path too (git@github.com:O/r.git, ssh://git@github.com/o/r and https://github.com/o/r
# are all github.com/o/r). Into REPLY.
gitsrc_url_norm() {
  local u="${1%/}"
  u="${u%.git}"
  case "$u" in
    *://*) u="${u#*://}"; u="${u#*@}"
           if [[ "$u" =~ ^([^/:]+):[0-9]+(/.*)$ ]]; then u="${BASH_REMATCH[1]}${BASH_REMATCH[2]}"; fi ;;
    *@*:*) u="${u#*@}"; u="${u%%:*}/${u#*:}" ;;
  esac
  # the host is case-blind; so is a GitHub path
  local h="${u%%/*}"
  h="${h,,}"
  if [[ "$h" == github.com ]]; then REPLY="${u,,}"; else REPLY="$h${u#"${u%%/*}"}"; fi
}

# The alias <dir>'s own declaration ($GITSRC_OWN_LIST) gives the repo: the entry whose URL is
# <url> or the clone's origin (gitsrc_url_norm), or whose path is <dir>. Into REPLY; false when it
# names none (or the repo has no declaration).
gitsrc_own_alias() {
  local dir="$1" url="${2:-}" list want=" " origin cdir u j p
  list="$dir/$GITSRC_OWN_LIST"
  REPLY=""
  [[ -f "$list" ]] || return 1
  cdir=$(cd -P -- "$dir" 2>/dev/null && pwd -P) || return 1
  if [[ -n "$url" ]] && gitsrc_is_git_url "$url"; then gitsrc_url_norm "$url"; want+="$REPLY "; fi
  origin=$(git -C "$dir" remote get-url origin 2>/dev/null) || origin=""
  if [[ -n "$origin" ]]; then gitsrc_url_norm "$origin"; want+="$REPLY "; fi
  gitsrc_read_list "$list"
  for j in ${GITSRC_E_URLS[@]+"${!GITSRC_E_URLS[@]}"}; do
    u="${GITSRC_E_URLS[$j]}"
    if gitsrc_is_git_url "$u"; then
      gitsrc_url_norm "$u"
      [[ "$want" == *" $REPLY "* ]] || continue
    else
      [[ "$u" != "~"* ]] || u="$HOME${u:1}"
      p=$(cd -P -- "$u" 2>/dev/null && pwd -P) || continue
      [[ "$p" == "$cdir" ]] || continue
    fi
    REPLY="${GITSRC_E_NAMES[$j]}"
    return 0
  done
  REPLY=""
  return 1
}

# The alias list <file> gives the git repo <url>, in any of its forms (gitsrc_url_norm), into
# REPLY; false when it lists none
_gitsrc_alias_of_repo() {
  local j want
  REPLY=""
  gitsrc_url_norm "$2"; want="$REPLY"
  gitsrc_read_list "$1"
  for j in ${GITSRC_E_URLS[@]+"${!GITSRC_E_URLS[@]}"}; do
    gitsrc_is_git_url "${GITSRC_E_URLS[$j]}" || continue
    gitsrc_url_norm "${GITSRC_E_URLS[$j]}"
    [[ "$REPLY" == "$want" ]] || continue
    REPLY="${GITSRC_E_NAMES[$j]}"
    return 0
  done
  REPLY=""
  return 1
}

# Add your own repo (<url>: a git URL or a local path) at the top of the machine's list, priority 1,
# under its name, and clone or link it there. Its name: [as] (anfs setup --repo's --as) when given;
# else, for a repo the machine's list has already (in any form: a rerun of anfs setup --repo), the
# alias it has there; else the alias its own declaration ($GITSRC_DECL) gives it; else its repo's
# name (anfs_repo_name_reply). Never `user` (anfs-xyil): a host with a `user` source has it
# renamed first (anfs_src_user_migrate, when rename.sh is loaded), and an own list that names the
# repo `user`, or other than --as, has that entry renamed (_gitsrc_own_rekey). A git URL is cloned
# under --as or its repo's name first (its list is in the clone), then moved to the alias its list
# gives. A name taken by another source stops it (1), saying what to do; nothing is guessed.
# Messages on stderr; the alias on stdout. What anfs setup --repo and anfs onboard run.
gitsrc_add_own() {
  local url="$1" as="${2:-}" alias="" fb dir to own="" listed=false
  if [[ "$url" == "~"* ]]; then url="$HOME${url:1}"; fi
  if [[ -n "$as" ]] && ! gitsrc_own_alias_ok "$as"; then
    _gitsrc_err "--as: '$as' cannot name your repo (letters, digits, . _ -; not user or local)"
    return 64
  fi
  # an old-shape host: its `user` source takes its name before anything is added
  if declare -F anfs_src_user_migrate >/dev/null; then anfs_src_user_migrate || return 1; fi

  if ! gitsrc_is_git_url "$url"; then
    [[ -d "$url" ]] || { _gitsrc_err "$url is neither a git URL nor a directory"; return 1; }
    _gitsrc_not_bare "$url"
    if gitsrc_own_alias "$url" "$url"; then own="$REPLY"; fi
    alias="$as"
    [[ -n "$alias" || "$own" == user ]] || alias="$own"
    if [[ -z "$alias" ]]; then
      anfs_repo_name_reply "$(cd -P -- "$url" && pwd -P)"
      alias="$REPLY"
    fi
    if ! gitsrc_own_alias_ok "$alias"; then
      _gitsrc_err "$url: its name '$alias' cannot be an alias (not user or local; letters, digits, . _ -): give it one with --as <alias>"
      return 64
    fi
    [[ -n "$own" ]] || _gitsrc_own_warn "$url" "$alias"
    [[ -z "$own" || "$own" == "$alias" ]] || _gitsrc_own_rekey "$url" "$own" "$alias"
    gitsrc_add --top --priority 1 "$url" "$alias" >&2
    gitsrc_update "$alias" >&2 || return 1
    echo "$alias"
    return 0
  fi

  if _gitsrc_alias_of_repo "$GITSRC_LIST" "$url"; then
    fb="$REPLY" listed=true
  else
    fb="$as"
    if [[ -z "$fb" ]]; then anfs_repo_name_reply "$url"; fb="$REPLY"; fi
    if ! gitsrc_own_alias_ok "$fb"; then
      _gitsrc_err "$url: its repo's name '$fb' cannot be an alias (not user or local; letters, digits, . _ -): give it one with --as <alias>"
      return 64
    fi
    to="$GITSRC_REPOS_DIR/$fb"
    if [[ -e "$to" || -L "$to" ]] && ! _gitsrc_clone_of "$to" "$url"; then
      _gitsrc_err "$(anfs_display "$to" 2>/dev/null || echo "$to") is there already and is not a clone of $url: move it away, or give your repo another alias with --as <alias>"
      return 1
    fi
    gitsrc_add --top --priority 1 "$url" "$fb" >&2
  fi
  gitsrc_update "$fb" >&2 || return 1
  dir="$GITSRC_REPOS_DIR/$fb"
  if gitsrc_own_alias "$dir" "$url"; then own="$REPLY"; else _gitsrc_own_warn "$url" "$fb"; fi
  if [[ -n "$as" ]]; then alias="$as"
  elif $listed || [[ -z "$own" || "$own" == user ]]; then alias="$fb"   # listed: kept as it is
  else alias="$own"
  fi
  [[ -z "$own" || "$own" == "$alias" ]] || [[ "$own" != user && -z "$as" ]] ||
    _gitsrc_own_rekey "$dir" "$own" "$alias"
  [[ "$alias" != "$fb" ]] || { echo "$fb"; return 0; }

  # --as for a repo listed already: its records follow (anfs src rename)
  if $listed; then
    if ! declare -F anfs_src_rename_auto >/dev/null; then
      _gitsrc_err "$url is the source '$fb': rename it with anfs src rename $fb $alias"
      return 1
    fi
    anfs_src_rename_auto "$fb" "$alias" || return 1
    echo "$alias"
    return 0
  fi
  to="$GITSRC_REPOS_DIR/$alias"
  if [[ -e "$to" || -L "$to" ]]; then
    if ! _gitsrc_clone_of "$to" "$url"; then
      rm -rf -- "$dir"
      gitsrc_remove "$fb" >/dev/null
      _gitsrc_err "$url's own list names it '$alias', but $(anfs_display "$to" 2>/dev/null || echo "$to") is not a clone of it: move it away, or give your repo another alias with --as <alias>"
      return 1
    fi
    rm -rf -- "$dir"   # the clone just made; the one at its own alias is the same repo
  else
    mv -- "$dir" "$to"
    [[ ! -f "$GITSRC_CACHE_DIR/updated/$fb" ]] || mv -f -- "$GITSRC_CACHE_DIR/updated/$fb" "$GITSRC_CACHE_DIR/updated/$alias"
  fi
  gitsrc_remove "$fb" >/dev/null
  gitsrc_add --top --priority 1 "$url" "$alias" >&2
  echo "$alias"
}

_gitsrc_own_warn() {
  _gitsrc_warn "$1's declaration ($GITSRC_OWN_LIST at its top) lists no source for the repo itself; it is the '$2' source: add '$2: {url: <its url>}' under its sources:" >&2
}

# The alias of your own repo, into REPLY: the highest-priority source the machine's list declares
# (with a url) that a bare name reaches (gitsrc_add_own lists yours there, priority 1); false when
# there is none. No `user` fallback (anfs-xyil). Call gitsrc_collect first.
gitsrc_own_repo() {
  local i
  REPLY=""
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_MINE[$i]}" == url && "${GITSRC_RESOLVE[$i]}" == auto ]] || continue
    REPLY="${GITSRC_NAMES[$i]}"
    return 0
  done
  return 1
}

# --- src ssh -----------------------------------------------------------------------------------

# Rewrite a GitHub HTTPS entry to SSH in one list file; false if the file doesn't list the URL
gitsrc_ssh_rewrite_in_file() {
  local file="$1" url="$2" ssh
  _gitsrc_alias_of "$file" "$url" || return 1
  gitsrc_list_writable "$file" || return 1
  ssh=$(anfs_repo_ssh_url "$url")
  A="$REPLY" U="$ssh" _gitsrc_list_edit "$file" '.sources[strenv(A)].url = strenv(U)' url "$REPLY" "$ssh"
}

# Switch GitHub HTTPS entries of the machine's list and the origin remotes of cloned sources to
# SSH. A lower layer's list (the tool's, an organisation's declaration) is never edited: its URL is
# only used for a source's first clone, and a clone's origin is what it pulls from (src list
# shows it).
gitsrc_ssh() {
  local filter="${1:-}" list="$GITSRC_LIST"
  gitsrc_collect

  local i name url repo_dir remote changed noted found=false low
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"
    [[ -z "$filter" || "$name" == "$filter" ]] || continue
    found=true
    changed=false
    noted=false
    low=false
    url="${GITSRC_URLS[$i]}"
    repo_dir=$(gitsrc_dir "$name")

    if [[ "$url" == https://github.com/* ]]; then
      if [[ -f "$list" ]] && gitsrc_ssh_rewrite_in_file "$list" "$url"; then
        echo "$name: $(basename "$list") -> $(anfs_repo_ssh_url "$url")"
        changed=true
      else
        # an https entry of a lower layer's list, which is not edited
        low=true
      fi
    fi

    # A linked source is someone's checkout elsewhere (a local path, anfs setup --sources): its
    # origin is theirs
    if [[ -L "$repo_dir" ]]; then
      $changed || echo "$name: a link to $(readlink "$repo_dir"), not a clone: its origin is left alone"
      continue
    fi

    if remote=$(anfs_repo_ssh "$repo_dir"); then
      if $low; then
        _gitsrc_from "$name"
        echo "$name: origin -> $remote; the https URL of $REPLY is only used for the first clone"
      else
        echo "$name: origin -> $remote"
      fi
      changed=true
    elif $low; then
      echo "$name: https in $(_gitsrc_from "$name"; echo "$REPLY"), only used for the first clone"
      noted=true
    fi

    { $changed || $noted; } || echo "$name: already SSH"
  done

  $found || { echo "Source not found: $filter"; return 1; }
}

# --- src update --------------------------------------------------------------------------------
# $GITSRC_CACHE_DIR/updated/<alias> holds the epoch of a repo's last clone or pull. Tracking each
# repo separately means one repo skipped for local changes stays stale on its own.

# updated/<org>/anfs, updated/<org>/<name>: the sources' own layout (gitsrc_subdir)
gitsrc_updated_file() {
  gitsrc_subdir "$1"
  echo "$GITSRC_CACHE_DIR/updated/$REPLY"
}

gitsrc_mark_updated() {
  local f
  f=$(gitsrc_updated_file "$1")
  mkdir -p "${f%/*}"
  date +%s > "$(gitsrc_updated_file "$1")"
  rm -f "$(gitsrc_updated_file "$1").failed"
}

# A failed clone or pull is recorded too, so an unreachable source is retried once per
# GITSRC_UPDATE_TTL by the automatic updates instead of by every command. `src update` always tries.
gitsrc_mark_failed() {
  local f
  f=$(gitsrc_updated_file "$1")
  mkdir -p "${f%/*}"
  date +%s > "$(gitsrc_updated_file "$1").failed"
}

# True when <file> holds a timestamp older than GITSRC_UPDATE_TTL seconds, or is missing
_gitsrc_older_than_ttl() {
  local last
  [[ -f "$1" ]] || return 0
  last=$(cat "$1" 2>/dev/null)
  [[ "$last" =~ ^[0-9]+$ ]] || return 0
  (( $(date +%s) - last > ${GITSRC_UPDATE_TTL:-86400} ))
}

# True when a repo was neither updated nor attempted-and-failed within GITSRC_UPDATE_TTL seconds
gitsrc_stale() {
  local file
  file=$(gitsrc_updated_file "$1")
  _gitsrc_older_than_ttl "$file" && _gitsrc_older_than_ttl "$file.failed"
}

# `src update [--auto] [alias...]`: clone missing and pull existing git sources, all of them or the
# named aliases. Local paths are never cloned or pulled, and neither is a source whose directory
# is a link, whatever its line says (`anfs setup --sources`, or a local --repo whose own sources.yml
# names it by URL): it is a checkout elsewhere, someone's working copy (gitsrc_linked). Sources with uncommitted changes are
# skipped and stay stale. False if any was skipped or failed. Each source whose HEAD moved (a
# clone, a pull that brought commits) is a source.updated event in the host scope (subject the
# alias; from, to: the commits), when the tool has events.sh (anfs does): anfs report wait reads a
# fix's state again on it.
# --auto: skipped sources are reported in one line (via debug with GITSRC_QUIET_SKIPPED=true).
gitsrc_update() {
  local auto=false
  [[ "${1:-}" == "--auto" ]] && { auto=true; shift; }
  local wanted=" $* " all_updated=true i repo_url repo_name dir ref line skipped=() failed=() kept=()

  gitsrc_collect
  gitsrc_view_sync

  for i in "${!GITSRC_URLS[@]}"; do
    repo_url="${GITSRC_URLS[$i]}"
    repo_name="${GITSRC_NAMES[$i]}"
    gitsrc_subdir "$repo_name"; dir="$GITSRC_REPOS_DIR/$REPLY"

    [[ $# -eq 0 || "$wanted" == *" $repo_name "* ]] || continue
    if ! gitsrc_is_git_url "$repo_url"; then
      gitsrc_link_local "$repo_url" "$repo_name" || all_updated=false
      continue
    fi

    if gitsrc_linked "$repo_name"; then
      $auto || echo "Not pulling $repo_name: a link to $(readlink "$dir") (a local checkout)"
      continue
    fi

    ref="${GITSRC_REFS[$i]:-}"
    # an organisation's checkout from before the organisations (sources/<org> itself a clone of its
    # url): moved into its place, sources/<org>/anfs, not cloned again
    if [[ ! -d "$dir" && "$repo_name" != */* && -e "$GITSRC_REPOS_DIR/$repo_name/.git" ]]; then
      if _gitsrc_clone_of "$GITSRC_REPOS_DIR/$repo_name" "$repo_url" && declare -F anfs_src_relocate >/dev/null; then
        echo "Moving: $(_gitsrc_disp "$GITSRC_REPOS_DIR/$repo_name") -> $(_gitsrc_disp "$dir") (the organisation's default source)"
        ( RN_DRY_SET=false anfs_src_relocate "$repo_name" "$repo_name" ) || { failed+=("$repo_name"); all_updated=false; continue; }
      else
        echo "Skipping $repo_name: $(_gitsrc_disp "$GITSRC_REPOS_DIR/$repo_name") is a checkout of another repo, in the way of $(_gitsrc_disp "$dir"): move it away"
        failed+=("$repo_name"); all_updated=false
        continue
      fi
    fi
    if [[ ! -d "$dir" ]]; then
      echo "Cloning: $repo_url${ref:+ ($ref)}"
      if anfs_repo_clone "$repo_url" "$dir"; then
        if [[ -n "$ref" ]] && ! _gitsrc_to_ref "$repo_name" "$dir" "$ref" "$auto"; then
          gitsrc_mark_failed "$repo_name"
          failed+=("$repo_name")
          all_updated=false
          continue
        fi
        gitsrc_mark_updated "$repo_name"
        _gitsrc_moved "$repo_name" "" "$dir"
      else
        gitsrc_mark_failed "$repo_name"
        failed+=("$repo_name")
        all_updated=false
      fi
      continue
    fi

    if anfs_repo_dirty "$dir"; then
      if $auto; then
        skipped+=("$repo_name")
      else
        echo "Skipping $repo_name: has uncommitted changes. Please commit or stash them first."
      fi
      all_updated=false
      continue
    fi

    echo "Updating: $repo_name${ref:+ ($ref)}"
    local before rc=0
    before=$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null) || before=""
    if [[ -n "$ref" ]]; then
      _gitsrc_ref_update "$dir" "$ref" "$auto" || rc=$?
    else
      _gitsrc_attach_default "$dir" || rc=$?
      if (( rc == 0 )); then
        if $auto; then anfs_repo_update --ff-only "$dir" || rc=$?
        else anfs_repo_update "$dir" || rc=$?
        fi
      fi
    fi
    case $rc in
      0)
        gitsrc_mark_updated "$repo_name"
        _gitsrc_moved "$repo_name" "$before" "$dir"
        (( ANFS_REPO_REBASED == 0 )) ||
          echo "Rebased $repo_name: $(_gitsrc_commits "$ANFS_REPO_REBASED") of yours onto $ANFS_REPO_UPSTREAM (not pushed yet)"
        ;;
      3)
        gitsrc_mark_failed "$repo_name"
        kept+=("$repo_name")
        all_updated=false
        $auto || _gitsrc_kept "$repo_name" "$dir"
        ;;
      4)
        gitsrc_mark_failed "$repo_name"
        failed+=("$repo_name")
        all_updated=false
        echo "Not updating $repo_name: $REPLY"
        ;;
      5)
        gitsrc_mark_failed "$repo_name"
        kept+=("$repo_name")
        all_updated=false
        if ! $auto; then
          echo "Not moving $repo_name: its detached HEAD has commits no branch or tag has:"
          while IFS= read -r line; do echo "  $line"; done <<< "$ANFS_REPO_UNPUSHED"
          echo "Nothing was changed. Keep them on a branch first: git -C $dir branch <name> HEAD"
        fi
        ;;
      *)
        gitsrc_mark_failed "$repo_name"
        failed+=("$repo_name")
        all_updated=false
        ;;
    esac
  done

  # each organisation's .anfs among them links its declaration; the sources a new or changed
  # declaration brings are cloned in the same run (once: _GITSRC_UPDATE_DEPTH)
  local before_names=" ${GITSRC_NAMES[*]} " n newer=()
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ $# -eq 0 || "$wanted" == *" ${GITSRC_NAMES[$i]} "* ]] || continue
    [[ "${GITSRC_MINE[$i]}" == url ]] || continue
    if $auto; then gitsrc_org_link "${GITSRC_NAMES[$i]}" >/dev/null || true
    else gitsrc_org_link "${GITSRC_NAMES[$i]}" || true
    fi
  done
  gitsrc_collect
  for n in "${GITSRC_NAMES[@]}"; do [[ "$before_names" == *" $n "* ]] || newer+=("$n"); done
  if [[ ${#newer[@]} -gt 0 && "${_GITSRC_UPDATE_DEPTH:-0}" == 0 ]]; then
    gitsrc_view_sync
    local -a again=()
    ! $auto || again+=(--auto)
    _GITSRC_UPDATE_DEPTH=1 gitsrc_update ${again[@]+"${again[@]}"} "${newer[@]}" || all_updated=false
  fi

  if $auto && [[ ${#kept[@]} -gt 0 ]]; then
    local klist
    printf -v klist '%s, ' "${kept[@]}"
    echo "Not updated (commits of yours, and the upstream moved): ${klist%, } — $GITSRC_TOOL src update rebases them, or says why it cannot"
  fi

  if $auto && [[ ${#failed[@]} -gt 0 ]]; then
    local flist
    printf -v flist '%s, ' "${failed[@]}"
    echo "Not updated (unreachable): ${flist%, } — retried automatically after ${GITSRC_UPDATE_TTL:-86400}s, or now with: $GITSRC_TOOL src update"
  fi

  if [[ ${#skipped[@]} -gt 0 ]]; then
    local list
    printf -v list '%s, ' "${skipped[@]}"
    if [[ "${GITSRC_QUIET_SKIPPED:-false}" == true ]]; then
      gitsrc_debug "Not updated (uncommitted changes): ${list%, }"
    else
      echo "Not updated (uncommitted changes): ${list%, }"
    fi
  fi

  $auto || _gitsrc_unpushed "$@"
  $all_updated
}

# A source with a ref (gitsrc_collect's GITSRC_REFS), brought to it: the tags fetched with the
# ones origin deleted pruned (--tags --prune --prune-tags), then a tag checked out detached at it,
# or a branch checked out (made tracking origin's when there is none) and updated as any branch
# is (anfs_repo_update: --ff-only when <auto> is true). Returns anfs_repo_update's codes (0 done,
# 1 git failed, 3 the branch's commits do not rebase), 4 no such tag or branch on origin (REPLY
# says so) and 5 commits that would be left behind (a detached HEAD whose commits no branch or
# tag has: ANFS_REPO_UNPUSHED; nothing changed).
_gitsrc_ref_update() {
  local dir="$1" ref="$2" auto="${3:-false}" want head
  ANFS_REPO_UPSTREAM="" ANFS_REPO_REBASED=0 ANFS_REPO_UNPUSHED="" REPLY=""
  git -C "$dir" fetch -q --tags --prune --prune-tags origin || return 1
  if git -C "$dir" show-ref -q --verify "refs/tags/$ref"; then
    want=$(git -C "$dir" rev-parse -q --verify "refs/tags/$ref^{commit}") || return 1
    head=$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null) || head=""
    if ! git -C "$dir" symbolic-ref -q HEAD >/dev/null; then
      [[ "$head" != "$want" ]] || return 0
      _gitsrc_orphans "$dir" || return 5
    fi
    git -C "$dir" -c advice.detachedHead=false checkout -q --detach "$want" || return 1
    return 0
  fi
  if git -C "$dir" show-ref -q --verify "refs/remotes/origin/$ref"; then
    if [[ "$(git -C "$dir" symbolic-ref -q --short HEAD 2>/dev/null)" != "$ref" ]]; then
      git -C "$dir" symbolic-ref -q HEAD >/dev/null || _gitsrc_orphans "$dir" || return 5
      if git -C "$dir" show-ref -q --verify "refs/heads/$ref"; then
        git -C "$dir" checkout -q "$ref" || return 1
      else
        git -C "$dir" checkout -q -b "$ref" --track "origin/$ref" || return 1
      fi
    fi
    git -C "$dir" rev-parse -q --verify '@{upstream}' >/dev/null 2>&1 ||
      git -C "$dir" branch -q --set-upstream-to "origin/$ref" "$ref" || return 1
    if [[ "$auto" == true ]]; then anfs_repo_update --ff-only "$dir"; else anfs_repo_update "$dir"; fi
    return
  fi
  REPLY="origin has no tag or branch '$ref' (anfs src set-ref to change it)"
  return 4
}

# A fresh clone of a source with a ref, taken to it (_gitsrc_ref_update); its failure said
_gitsrc_to_ref() {
  local name="$1" dir="$2" ref="$3" auto="${4:-false}" rc=0
  _gitsrc_ref_update "$dir" "$ref" "$auto" || rc=$?
  (( rc == 0 )) && return 0
  if (( rc == 4 )); then echo "Not checking out $ref in $name: $REPLY"
  else echo "Not checking out $ref in $name: git failed (it stays on its default branch)"
  fi
  return 1
}

# True when the detached HEAD of <dir> has no commit that no branch, remote branch or tag has:
# moving it loses nothing. Else false, those commits in ANFS_REPO_UNPUSHED
_gitsrc_orphans() {
  ANFS_REPO_UNPUSHED=$(git -C "$1" log --format='%h %s' HEAD --not --branches --remotes --tags 2>/dev/null) || return 0
  [[ -z "$ANFS_REPO_UNPUSHED" ]]
}

# A source with no ref whose HEAD is detached (a ref taken off its list, or a checkout by hand)
# goes back to its default branch (anfs_repo_default_branch), so it is updated as before; one on
# a branch is left on it. _gitsrc_ref_update's codes (5: commits only the detached HEAD has)
_gitsrc_attach_default() {
  local dir="$1"
  git -C "$dir" symbolic-ref -q HEAD >/dev/null && return 0
  anfs_repo_default_branch "$dir" || return 1
  _gitsrc_orphans "$dir" || return 5
  if git -C "$dir" show-ref -q --verify "refs/heads/$REPLY"; then
    git -C "$dir" checkout -q "$REPLY" || return 1
  else
    git -C "$dir" checkout -q -b "$REPLY" --track "origin/$REPLY" || return 1
  fi
}

# "1 commit", "3 commits"
_gitsrc_commits() {
  if (( $1 == 1 )); then echo "1 commit"; else echo "$1 commits"; fi
}

# What src update says when a source's commits and its upstream diverged and the commits do not
# rebase cleanly (anfs_repo_update's 3): the commits, that nothing changed, and how to keep them.
# Nothing in anfs resets a source: they stay where they are until the person decides.
_gitsrc_kept() {
  local name="$1" dir="$2" n tip line
  n=$(grep -c . <<< "$ANFS_REPO_UNPUSHED")
  tip="${ANFS_REPO_UNPUSHED%%$'\n'*}" tip="${tip%% *}"
  echo "Not updating $name: $(_gitsrc_commits "$n") here are not on $ANFS_REPO_UPSTREAM, which moved too, and they do not rebase cleanly onto it:"
  while IFS= read -r line; do echo "  $line"; done <<< "$ANFS_REPO_UNPUSHED"
  echo "Nothing was changed. Keep them before anything moves this branch:"
  echo "  rebase them by hand, then push: git -C $dir rebase $ANFS_REPO_UPSTREAM; $GITSRC_TOOL src push $name"
  echo "  or keep them on a branch: git -C $dir branch unpushed-$tip $tip"
}

# The last lines of src update: one per source (of those named; every one when none is) whose
# checkout has commits its upstream lacks ("core: 3 unpushed", as of the fetch the update just
# did), or whose branch tracks none; then how to push them. Linked checkouts too: nothing pulls
# them, but work in them is as easily lost.
_gitsrc_unpushed() {
  local wanted=" $* " i name dir names=()
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"; gitsrc_subdir "$name"; dir="$GITSRC_REPOS_DIR/$REPLY"
    [[ $# -eq 0 || "$wanted" == *" $name "* ]] || continue
    anfs_repo_state "$dir" || continue
    if [[ -z "$ANFS_REPO_BRANCH" ]]; then continue
    elif [[ -z "$ANFS_REPO_UPSTREAM" ]]; then echo "$name: branch $ANFS_REPO_BRANCH tracks no upstream (unpushed)"
    elif [[ -n "$ANFS_REPO_AHEAD" ]] && (( ANFS_REPO_AHEAD > 0 )); then
      echo "$name: $ANFS_REPO_AHEAD unpushed"
      names+=("$name")
    fi
  done
  [[ ${#names[@]} -eq 0 ]] || echo "Push them: $GITSRC_TOOL src push ${names[*]}"
}

# --- source.added, source.removed, source.changed ---------------------------------------------------
# The merged view (what gitsrc_collect read) is recorded in $GITSRC_STATE_DIR/sources.view, one
# tab-separated row a source, in priority order: alias, url, resolve, ref, priority, layer and ui
# (all but the first two behind a mark, so an empty field is not lost), then the rank (the place in
# the order). gitsrc_view_sync compares the current view with it and publishes, in the host scope,
# one event for each difference, then records the current view: so an edit made by hand, or by any
# tool, or a layer's file changing (an organisation's declaration pulled, the tool's own list in a
# new release), is told at the next `src list` or `src update` (and at a `src` command that edits).
#   source.added    subject alias; url, resolve, ref, priority, rank, layer, ui
#   source.removed  subject alias; url, resolve, ref, priority, layer, ui (what it had)
#   source.changed  subject alias; changed (the keys, comma-separated, of url resolve ref priority
#                   rank layer ui), each changed key as its new value, and <key>_was its old one
# priority is the machine's number (empty: none); rank the place among the sources both views
# have, so a source that kept its relative place has the same rank whatever was added before it.
# A relabel (the machine's list giving a source another alias) is a removal and an addition. No
# record yet: it is made, and nothing is published. Never fails the caller. Call gitsrc_collect
# first.
gitsrc_view_sync() {
  [[ -n "${GITSRC_STATE_DIR:-}" ]] && declare -F anfs_publish >/dev/null || return 0
  local file="$GITSRC_STATE_DIR/sources.view" cur="" old="" i
  for i in "${!GITSRC_NAMES[@]}"; do
    cur+="${GITSRC_NAMES[$i]}"$'\t'"${GITSRC_URLS[$i]}"$'\t'"=${GITSRC_RESOLVE[$i]:-auto}"$'\t'"=${GITSRC_REFS[$i]:-}"
    cur+=$'\t'"=${GITSRC_PRIOS[$i]:-}"$'\t'"=${GITSRC_LAYERS[$i]:-}"$'\t'"=${GITSRC_UIS[$i]:-}"$'\t'"$((i + 1))"$'\n'
  done
  if [[ -f "$file" ]]; then
    IFS= read -r -d '' old < "$file" || true
    [[ "$old" != "$cur" ]] || return 0
    _gitsrc_view_events "$old" "$cur" || true
  fi
  mkdir -p "$GITSRC_STATE_DIR" 2>/dev/null || return 0
  printf '%s' "$cur" > "$file.$$" 2>/dev/null && mv -f "$file.$$" "$file" 2>/dev/null || rm -f "$file.$$"
  return 0
}

# The events for the difference between two recorded views (gitsrc_view_sync)
_gitsrc_view_events() {
  local -A o=() n=() orank=() nrank=()
  local -a oo=() no=() kv
  local a u res ref pr lay ui p changed k
  # a record of the view before this one's shape (no layer) reads as one: every field
  while IFS=$'\t' read -r a u res ref pr lay ui p; do
    [[ -n "$a" ]] || continue
    o[$a.url]="$u" o[$a.resolve]="${res#=}" o[$a.ref]="${ref#=}" o[$a.priority]="${pr#=}" o[$a.layer]="${lay#=}" o[$a.ui]="${ui#=}"
    oo+=("$a")
  done <<< "$1"
  while IFS=$'\t' read -r a u res ref pr lay ui p; do
    [[ -n "$a" ]] || continue
    n[$a.url]="$u" n[$a.resolve]="${res#=}" n[$a.ref]="${ref#=}" n[$a.priority]="${pr#=}" n[$a.layer]="${lay#=}" n[$a.ui]="${ui#=}"
    no+=("$a")
  done <<< "$2"
  # rank among the sources both have: the place in that order
  p=0
  for a in ${oo[@]+"${oo[@]}"}; do [[ -z "${n[$a.url]+x}" ]] || orank[$a]=$((++p)); done
  p=0
  for a in ${no[@]+"${no[@]}"}; do [[ -z "${o[$a.url]+x}" ]] || nrank[$a]=$((++p)); done
  for a in ${oo[@]+"${oo[@]}"}; do
    [[ -z "${n[$a.url]+x}" ]] || continue
    anfs_publish --host source.removed "$a" "url=${o[$a.url]}" "resolve=${o[$a.resolve]}" "ref=${o[$a.ref]}" \
      "priority=${o[$a.priority]}" "layer=${o[$a.layer]}" "ui=${o[$a.ui]}"
  done
  p=0
  for a in ${no[@]+"${no[@]}"}; do
    p=$((p + 1))
    if [[ -z "${o[$a.url]+x}" ]]; then
      anfs_publish --host source.added "$a" "url=${n[$a.url]}" "resolve=${n[$a.resolve]}" "ref=${n[$a.ref]}" \
        "priority=${n[$a.priority]}" "rank=$p" "layer=${n[$a.layer]}" "ui=${n[$a.ui]}"
      continue
    fi
    changed="" kv=()
    for k in url resolve ref priority layer ui; do
      [[ "${o[$a.$k]}" != "${n[$a.$k]}" ]] || continue
      changed+=",$k"; kv+=("$k=${n[$a.$k]}" "${k}_was=${o[$a.$k]}")
    done
    if [[ "${orank[$a]}" != "${nrank[$a]}" ]]; then changed+=,rank; kv+=("rank=$p" "rank_was=${orank[$a]}"); fi
    [[ -z "$changed" ]] || anfs_publish --host source.changed "$a" "changed=${changed#,}" "${kv[@]}"
  done
}

# source.updated for <alias> when its HEAD is not <before> any more (events.sh's anfs_publish, when
# the tool sourced it; never fails the update)
_gitsrc_moved() {
  declare -F anfs_publish >/dev/null || return 0
  local after
  after=$(git -C "$3" rev-parse -q --verify HEAD 2>/dev/null) || return 0
  [[ "$after" != "$2" ]] || return 0
  anfs_publish --host source.updated "$1" "from=$2" "to=$after"
}

# A local-path source lives where it is; without GITSRC_LINK_LOCAL it is linked into the repos
# dir so every reader finds every source at $GITSRC_REPOS_DIR/<alias>. Never pulled.
gitsrc_link_local() {
  local path="$1" name="$2" dir
  [[ "${GITSRC_LINK_LOCAL:-false}" == true ]] && return 0
  [[ "$path" == "~"* ]] && path="$HOME${path:1}"
  gitsrc_subdir "$name"; dir="$GITSRC_REPOS_DIR/$REPLY"
  # The source may be the directory itself (a repo created in place, e.g. by anfs onboard)
  [[ "$path" == "$dir" ]] && return 0
  if [[ -L "$dir" ]]; then
    [[ "$(readlink "$dir")" == "$path" ]] && return 0
    rm -f "$dir"
  elif [[ -e "$dir" ]]; then
    echo "Skipping $name: $dir is in the way of the link to $path"
    return 1
  fi
  [[ -d "$path" ]] || { echo "Skipping $name: $path does not exist"; return 1; }
  mkdir -p "${dir%/*}"
  ln -s "$path" "$dir"
  echo "Linked: $path ($name)"
}

# True when source <alias>'s directory under GITSRC_REPOS_DIR is a link: a checkout that lives
# elsewhere, never cloned or pulled (gitsrc_update)
gitsrc_linked() {
  gitsrc_subdir "$1"
  [[ -L "$GITSRC_REPOS_DIR/$REPLY" ]]
}

# Update only the git sources that are stale; fresh ones aren't touched, nor linked ones
gitsrc_update_stale() {
  local stale=() i
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    gitsrc_is_git_url "${GITSRC_URLS[$i]}" || continue
    ! gitsrc_linked "${GITSRC_NAMES[$i]}" || continue
    if gitsrc_stale "${GITSRC_NAMES[$i]}"; then
      stale+=("${GITSRC_NAMES[$i]}")
    fi
  done

  [[ ${#stale[@]} -gt 0 ]] || return 0
  gitsrc_debug "Stale repos: ${stale[*]}"
  gitsrc_update --auto "${stale[@]}" || gitsrc_debug "Some repos were not updated; they stay stale"
}

# --- the src command ---------------------------------------------------------------------------

# --- anfs --------------------------------------------------------------------------------------

# Configure gitsrc for anfs's sources (paths.sh sets the ANFS_* paths and loads anfs.env)
anfs_gitsrc_env() {
  GITSRC_TOOL=anfs
  GITSRC_UPDATE_TTL="${ANFS_UPDATE_CACHE_DURATION:-86400}"
  GITSRC_QUIET_SKIPPED="${ANFS_QUIET_SKIPPED_REPOS:-false}"
  GITSRC_LIST="$ANFS_SOURCES_LIST"
  GITSRC_ORGS_DIR="$ANFS_SOURCES_ORGS"
  GITSRC_DEFAULT_LIST="$ANFS_SOURCES_DEFAULT"
  GITSRC_DECL=sources.yml
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_CACHE_DIR="$ANFS_CACHE_HOME"
  GITSRC_STATE_DIR="$ANFS_STATE_HOME"
  GITSRC_LINK_LOCAL=false
  local t
  GITSRC_DIRS=""
  for t in $ANFS_TOOLS; do GITSRC_DIRS="$GITSRC_DIRS $(anfs_tool_dir "$t")"; done
  # rsm's reports/, vrm's releases/ and dvm's devices/, read where they are (not an install's
  # tools); stacks/ and isos/ are anfs's own (lib/anfs/stacks.sh, lib/anfs/iso.sh), no tool's
  GITSRC_DIRS="${GITSRC_DIRS# } $(anfs_tool_dir rsm) $(anfs_tool_dir vrm) $(anfs_tool_dir dvm) stacks isos"
  # the lists before the layered sources.yml (anfs-25m4x) are not read: said, until migrated
  local old
  for old in user.yml system.yml; do
    [[ -e "$ANFS_CONFIG_HOME/$old" || -L "$ANFS_CONFIG_HOME/$old" ]] || continue
    _gitsrc_warn "$(_gitsrc_disp "$ANFS_CONFIG_HOME/$old") is not read any more (the sources are $(_gitsrc_disp "$ANFS_SOURCES_LIST")): anfs src migrate"
    break
  done
}
