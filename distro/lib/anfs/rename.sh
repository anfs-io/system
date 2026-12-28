#!/usr/bin/env bash
# anfs: moving a source. The relocation (a checkout from before the organisations, sources/<label>,
# to sources/<org>/anfs or sources/<org>/<label>; anfs-25m4x; source pull's move of a flat
# checkout of an organisation's .anfs) is one engine: the checkout moves, and everything this machine
# keeps about it follows: the machine's list, every record and claim that names <old org>/<name>
# (only when the organisation's label changes: an address never names a source, anfs-t0r8s), every
# path into the checkout, and every link into it. Nothing is installed or removed (no package, no
# brew/cask/mise software, no file), and no hook runs: the content did not change, only where it
# is kept and what it is called.
#
# A move is: the ids (_RN_OLD -> _RN_NEW, organisations' labels; the same when only a delegated
# source's name changes), the checkout (RN_DOLD -> RN_DNEW) and its place in the spaces root
# (RN_WOLD -> RN_WNEW). What follows, in this order:
#   clone      RN_DOLD to RN_DNEW, and a link at RN_DOLD to it while the rest runs (every path
#              through the old name keeps working, and a run that stops half way is finished by
#              running it again); none when the new place is inside the old one (sources/lgat to
#              sources/lgat/anfs), the links being made again in the same run. A clone's git
#              worktrees elsewhere are repaired (git worktree repair). A local-path source (a link
#              elsewhere) gets the same link at the new place
#   cache      the clone's last-update stamp ($ANFS_CACHE_HOME/updated/<subdir>)
#   ppm        (ids) installed/<old>/<pkg>.yml to installed/<new>/ (a tracker <new> has already is
#              merged: who asks, files, links and software are the union, the rest the newer
#              tracker's); in every tracker the by: labels naming <old>/ (dep:<old>/x, stack:<old>/x,
#              container:<old>/x, any --by label); claims.yml's claimant and owner; the backup
#              manifest's owner. (always) paths into the clone, in every tracker
#   callbacks  (ids) anfs's registrations ($ANFS_STATE_HOME/callbacks/<tool>.yml), keyed by package
#   stacks     (ids) anfs's stack records: stacks/<old>/<name>.yml to stacks/<new>/, and in every
#              record stack:, each resource and from:
#   psm        its skills, by psm (`psm __relocate`, below): (ids) a linked skill's address and
#              asked, every entry's by:; (always) dir
#   pmm        its machines, by pmm (`pmm __relocate`): (ids) the image (<org>/<image>); (always)
#              paths into the clone. A machine's name (<org>-<name>, a VM and its disk) stays
#   wsm        the spaces root's RN_WOLD to RN_WNEW (its spaces, clones and files): wsm records
#              nothing else, a space is installed when its link is there
#   links      every link under the home's places (~/.local, ~/.config and the spaces root whole,
#              the home's other dot directories three levels deep, the home's own dotfile links;
#              .git and node_modules not entered, the sources' checkouts neither) into the old
#              checkout made one into the new checkout:
#              relative in link.sh's form (anfs_link_text) when it was relative, absolute when it was
# Then the link at RN_DOLD is taken away, unless a link still goes through it (kept, with a warning
# naming them). The event log is history and keeps the old names.
#
# Refused (nothing changes): the new place is taken by something else, or the names collide (a
# stack record both have). -n prints the plan and changes nothing.
#
# Runs under ppm's run lock (no install or remove meanwhile); psm's `__relocate` takes psm's. When
# a step fails the old name stays a link to the new place, so that running it again finishes the
# move. Requires paths.sh,
# sources.sh, log.sh, link.sh, files.sh, record.sh and yq. Functions only; the bash floor (5.2).
# The ppm step is ppm's (its records are its own): lib/ppm/relocate.sh's ppm_relocate, with its
# lock (ppm_lock), sourced here.
declare -F ppm_relocate >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/relocate.sh"

# --- Names --------------------------------------------------------------------------------------

# The two rewrites, for this file's steps and for a keeper's `__relocate` (anfs_relocate_args, below)
# yq: <old>/... as <new>/..., bare (core/x) or after a label's prefix (dep:, stack:, container:)
ANFS_RN_ID='sub("^([A-Za-z0-9_.@+-]*:)?" + strenv(_RN_ORE) + "/"; "${1}" + strenv(_RN_NEW) + "/")'
# yq: every string that is a path into the old clone (as given, and canonical) made one into the new
# (one pass: a path rewritten into the new clone is not rewritten again when the new place is
# inside the old one, sources/lgat to sources/lgat/anfs)
ANFS_RN_PATHS='(.. | select(tag == "!!str" and (. == strenv(_RN_P1) or .[0:((strenv(_RN_P1)|length)+1)] == strenv(_RN_P1) + "/"
    or . == strenv(_RN_P2) or .[0:((strenv(_RN_P2)|length)+1)] == strenv(_RN_P2) + "/")))
  |= (if . == strenv(_RN_P1) or .[0:((strenv(_RN_P1)|length)+1)] == strenv(_RN_P1) + "/"
      then strenv(_RN_Q1) + .[(strenv(_RN_P1)|length):] else strenv(_RN_Q2) + .[(strenv(_RN_P2)|length):] end)'

_rn_disp() { anfs_display "$1"; }

# A changed thing: the thing, its verb (-n: the present, else the past), what changed
# Usage: _rn_item <thing> <verb> <past> <detail>
_rn_item() {
  RN_CHANGES=$((RN_CHANGES + 1))
  if $RN_DRY; then anfs_item "$1" "$2" "$4"; else anfs_item "$1" "$3" "$4"; fi
}

# <file>'s mode, octal (to keep a 600 state.yml 600)
_rn_mode() { stat -c %a -- "$1" 2>/dev/null || stat -f %Lp -- "$1" 2>/dev/null || echo 644; }

# Apply yq <expr> to <file>; true when that changes it, and then (not -n) it is written atomically
# with its mode. RN_* are in the environment.
anfs_relocate_edit() {
  local f="$1" expr="$2" before after
  [[ -s "$f" ]] || return 1
  before=$(yq '.' "$f" 2>/dev/null) || return 1
  after=$(yq "$expr" "$f" 2>/dev/null) || { anfs_warn "could not read $(_rn_disp "$f"): left as it is"; return 1; }
  [[ "$before" != "$after" ]] || return 1
  $RN_DRY && return 0
  anfs_write_atomic "$f" "$after"$'\n' "$(_rn_mode "$f")" || { RN_FAILED+=("$(_rn_disp "$f")"); return 1; }
}

# --- The plan's facts ---------------------------------------------------------------------------

# Where everything is, into RN_*: the tools' state, the clone in both forms, the spaces root
_rn_env() {
  local old="$1" new="$2" d
  _RN_KOLD="$old" _RN_KNEW="$new"
  _RN_OLD="${old%%/*}" _RN_NEW="${new%%/*}" _RN_ORE="${_RN_OLD//./\\.}"
  RN_IDS=false
  [[ "$_RN_OLD" == "$_RN_NEW" ]] || RN_IDS=true
  RN_S="$_ANFS_SOURCES_DIR"
  _anfs_link_canon "$RN_S"; RN_SC="$_ANFS_P"
  # the organisations' root (each one's spaces, jobs, machines, containers: their links)
  anfs_root data.organizations
  d="$REPLY"
  RN_ROOT="$d"
  RN_DOLD="$3" RN_DNEW="$4" RN_WOLD="$5" RN_WNEW="$6"
  RN_NESTED=false
  [[ "$RN_DNEW" != "$RN_DOLD"/* ]] || RN_NESTED=true
  _RN_P1="$RN_DOLD" _RN_Q1="$RN_DNEW"
  _anfs_link_canon "$RN_DOLD"; _RN_P2="$_ANFS_P"
  _anfs_link_canon "$RN_DNEW"; _RN_Q2="$_ANFS_P"
  export _RN_OLD _RN_NEW _RN_ORE _RN_P1 _RN_Q1 _RN_P2 _RN_Q2 _RN_KOLD _RN_KNEW
  RN_STACKS="$ANFS_STATE_HOME/stacks"
  RN_CB="$ANFS_STATE_HOME/callbacks"
}

# The clone, into RN_CLONE: dir (a real directory at the old place), alias (a link to the new
# place, after a move by hand or a stopped run), local (a link elsewhere: a local-path source), none
# (nothing there, or the new place is there already and the old one holds only it: done)
_rn_clone_kind() {
  local o="$RN_DOLD" n="$RN_DNEW" co cn
  RN_CLONE=none
  if [[ -L "$o" ]]; then
    co=$(cd -P -- "$o" 2>/dev/null && pwd -P) || co=""
    cn=$(cd -P -- "$n" 2>/dev/null && pwd -P) || cn=""
    if [[ -n "$co" && "$co" == "$cn" ]]; then RN_CLONE=alias; else RN_CLONE=local; fi
  elif [[ -d "$o" ]]; then
    if $RN_NESTED && [[ -e "$n" || -L "$n" ]] && [[ ! -e "$o/.git" ]]; then RN_CLONE=none
    else RN_CLONE=dir
    fi
  fi
}

# --- Checks -------------------------------------------------------------------------------------

# The places the move needs (both kinds of move)
_rn_check_places() {
  local f
  _rn_clone_kind
  if [[ "$RN_CLONE" == dir || "$RN_CLONE" == local ]] && ! $RN_NESTED && [[ -e "$RN_DNEW" || -L "$RN_DNEW" ]]; then
    RN_REFUSE+=("$(_rn_disp "$RN_DNEW") is there already: a different source (move it away, or choose another name)")
  fi
  $RN_IDS || { _rn_check_spaces; return 0; }
  # Names both have that cannot be merged
  for f in "$RN_STACKS/$_RN_OLD"/*.yml; do
    [[ -f "$f" && -e "$RN_STACKS/$_RN_NEW/${f##*/}" ]] || continue
    RN_REFUSE+=("both $_RN_OLD/${f##*/} and $_RN_NEW/${f##*/} are installed stacks ($(_rn_disp "$RN_STACKS")): stm remove one first")
  done
  _rn_check_spaces
}

_rn_check_spaces() {
  if [[ "$RN_WOLD" != "$RN_WNEW" && -d "$RN_WOLD" && ! -L "$RN_WOLD" && -e "$RN_WNEW" && "$RN_WNEW" != "$RN_WOLD"/* ]] &&
     [[ -n "$(ls -A -- "$RN_WOLD" 2>/dev/null)" && -n "$(ls -A -- "$RN_WNEW" 2>/dev/null)" ]]; then
    RN_REFUSE+=("both $(_rn_disp "$RN_WOLD") and $(_rn_disp "$RN_WNEW") are there: move the spaces of one into the other first")
  fi
  return 0
}

# --- The steps ----------------------------------------------------------------------------------

_rn_step_clone() {
  local o="$RN_DOLD" n="$RN_DNEW" t tmp so sn
  case "$RN_CLONE" in
    dir)
      if ! $RN_DRY; then
        if $RN_NESTED; then
          tmp="${o%/*}/.${o##*/}.moving.$$"
          mv -- "$o" "$tmp" && mkdir -p -- "${n%/*}" && mv -- "$tmp" "$n" || return 1
        else
          mkdir -p -- "${n%/*}" && mv -- "$o" "$n" || return 1
          # the old name keeps working until every link is made again (and a stopped run resumes)
          ln -s -- "$n" "$o" || return 1
        fi
      fi
      _rn_item "$(_rn_disp "$o")" move moved "-> $(_rn_disp "$n")" ;;
    local)
      t=$(readlink -- "$o")
      if ! $RN_DRY; then
        if $RN_NESTED; then rm -f -- "$o" && mkdir -p -- "${n%/*}" || return 1
        else mkdir -p -- "${n%/*}" || return 1
        fi
        ln -s -- "$t" "$n" || return 1
      fi
      _rn_item "$(_rn_disp "$n")" link linked "-> $t (a local-path source, as $(_rn_disp "$o") was)" ;;
  esac
  # the last-update stamp: updated/<subdir> (the flat updated/<label> before the organisations)
  so="$GITSRC_CACHE_DIR/updated/${RN_DOLD#"$RN_S"/}" sn="$GITSRC_CACHE_DIR/updated/${RN_DNEW#"$RN_S"/}"
  if [[ -f "$so" ]]; then
    if ! $RN_DRY; then
      tmp="$so.moving.$$"
      mv -f -- "$so" "$tmp" && mkdir -p -- "${sn%/*}" && mv -f -- "$tmp" "$sn" || return 1
      [[ ! -f "$so.failed" ]] || mv -f -- "$so.failed" "$sn.failed" 2>/dev/null || true
    fi
    _rn_item "$(_rn_disp "$so")" move moved "-> updated/${RN_DNEW#"$RN_S"/}"
  fi
}

# ppm's records: ppm's own step (lib/ppm/relocate.sh, ppm_relocate), in this process
_rn_step_ppm() { ppm_relocate; }

_rn_step_callbacks() {
  local f k n expr
  $RN_IDS || return 0
  for f in "$RN_CB"/*.yml; do
    [[ -s "$f" ]] || continue
    n=0 expr="."
    while IFS= read -r k; do
      [[ -n "$k" ]] || continue
      n=$((n + 1))
      # a registration <new> has already is the newer one
      if K="$_RN_NEW/${k#"$_RN_OLD"/}" yq -e 'has(strenv(K))' "$f" >/dev/null 2>&1; then
        expr+=" | del(.[\"$k\"])"
      else
        expr+=" | with_entries(select(.key == \"$k\").key = \"$_RN_NEW/${k#"$_RN_OLD"/}\")"
      fi
    done < <(yq -r 'keys | .[]' "$f" 2>/dev/null | grep -F -- "$_RN_OLD/" | awk -v o="$_RN_OLD/" 'index($0, o) == 1')
    (( n > 0 )) || continue
    anfs_relocate_edit "$f" "$expr | $ANFS_RN_PATHS" || continue
    _rn_item "$(_rn_disp "$f")" rewrite rewritten "$n registration$( ((n == 1)) || echo s) $_RN_OLD/... -> $_RN_NEW/..."
  done
}

_rn_step_stacks() {
  local f n=0 moved=0
  if ! $RN_IDS; then
    for f in "$RN_STACKS"/*/*.yml; do
      [[ -f "$f" ]] || continue
      anfs_relocate_edit "$f" "$ANFS_RN_PATHS" && n=$((n + 1))
    done
    (( n == 0 )) || _rn_item "$(_rn_disp "$RN_STACKS")/*/*.yml" rewrite rewritten "$n record$( ((n == 1)) || echo s): paths into the checkout"
    return 0
  fi
  for f in "$RN_STACKS/$_RN_OLD"/*.yml; do
    [[ -f "$f" ]] || continue
    $RN_DRY || { mkdir -p -- "$RN_STACKS/$_RN_NEW" && mv -- "$f" "$RN_STACKS/$_RN_NEW/${f##*/}"; } || { RN_FAILED+=("$(_rn_disp "$f")"); continue; }
    moved=$((moved + 1))
  done
  $RN_DRY || rmdir -- "$RN_STACKS/$_RN_OLD" 2>/dev/null || true
  (( moved == 0 )) || _rn_item "$(_rn_disp "$RN_STACKS/$_RN_OLD")/" move moved "$moved record$( ((moved == 1)) || echo s) -> stacks/$_RN_NEW/"
  for f in "$RN_STACKS"/*/*.yml; do
    [[ -f "$f" ]] || continue
    anfs_relocate_edit "$f" "(select(has(\"stack\")) | .stack) |= $ANFS_RN_ID
      | (select(has(\"resources\")) | .resources[] | select(has(\"resource\")) | .resource) |= $ANFS_RN_ID
      | (select(has(\"resources\")) | .resources[] | select(has(\"from\")) | .from) |= $ANFS_RN_ID
      | $ANFS_RN_PATHS" && n=$((n + 1))
  done
  (( n == 0 )) || _rn_item "$(_rn_disp "$RN_STACKS")/*/*.yml" rewrite rewritten "$n record$( ((n == 1)) || echo s): stack, resources and from $_RN_OLD/... -> $_RN_NEW/..."
}

# A keeper's records (psm's skills, pmm's machines): rewritten by the tool, `<tool> __relocate [-n]
# <old org> <new org> <old checkout> <new checkout>` (anfs_relocate_args), whose lines are this
# run's; nothing when the tool is not installed. Its failure is the run's.
_rn_step_keeper() {
  local tool="$1" bin out rc=0 thing verb detail
  local -a dry=()
  anfs_tool_bin "$tool"; bin="$REPLY"
  [[ -x "$bin" ]] || return 0
  ! $RN_DRY || dry=(-n)
  out=$("$bin" __relocate "${dry[@]}" "$_RN_OLD" "$_RN_NEW" "$RN_DOLD" "$RN_DNEW" </dev/null) || rc=$?
  while IFS=$'\t' read -r thing verb detail; do
    [[ -n "$thing" && -n "$verb" ]] || continue
    RN_CHANGES=$((RN_CHANGES + 1))
    anfs_item "$thing" "$verb" "$detail"
  done <<< "$out"
  (( rc == 0 )) || RN_FAILED+=("$tool's records ($tool __relocate: exit $rc)")
}

_rn_step_wsm() {
  local o="$RN_WOLD" n="$RN_WNEW" tmp e
  [[ "$o" != "$n" && -d "$o" && ! -L "$o" ]] || return 0
  if [[ "$n" == "$o"/* ]]; then
    # into itself (spaces/lgat to spaces/lgat/x): what it holds goes one level down
    $RN_DRY || { tmp="${o%/*}/.${o##*/}.moving.$$"; mv -- "$o" "$tmp" && mkdir -p -- "${n%/*}" && mv -- "$tmp" "$n"; } ||
      { RN_FAILED+=("$(_rn_disp "$o")"); return 1; }
  elif [[ -e "$n" ]]; then
    # one of them empty (checked): what the other holds stays or moves in
    [[ -n "$(ls -A -- "$o" 2>/dev/null)" ]] || return 0
    if ! $RN_DRY; then
      for e in "$o"/* "$o"/.[!.]* "$o"/..?*; do
        [[ -e "$e" || -L "$e" ]] || continue
        mv -- "$e" "$n/" || { RN_FAILED+=("$(_rn_disp "$e")"); return 1; }
      done
      rmdir -- "$o" 2>/dev/null || true
    fi
  else
    $RN_DRY || { mkdir -p -- "${n%/*}" && mv -- "$o" "$n"; } || { RN_FAILED+=("$(_rn_disp "$o")"); return 1; }
  fi
  _rn_item "$(_rn_disp "$o")" move moved "-> $(_rn_disp "$n") (its spaces, clones and files)"
}

# --- For a keeper: its own records -------------------------------------------------------------

# A keeper's `__relocate [-n] <old org> <new org> <old checkout> <new checkout>` (_rn_step_keeper):
# the move's facts into RN_* (exported, for ANFS_RN_ID and ANFS_RN_PATHS; RN_IDS true when the ids
# change, RN_DRY under -n), for anfs_relocate_edit on each of its records. It prints a line per
# record it changed, "<thing>\t<verb>\t<what changed>" (the verb rewrite under -n, else
# rewritten), and exits 1 when a write failed (RN_FAILED). 64: the arguments are wrong.
anfs_relocate_args() {
  RN_DRY=false RN_FAILED=()
  [[ "${1:-}" != -n ]] || { RN_DRY=true; shift; }
  if [[ $# -ne 4 || -z "$1" || -z "$2" || -z "$3" || -z "$4" ]]; then
    echo "${CLI_TOOL:-anfs}: usage: ${CLI_TOOL:-anfs} __relocate [-n] <old org> <new org> <old checkout> <new checkout>" >&2
    return 64
  fi
  _RN_OLD="$1" _RN_NEW="$2" _RN_ORE="${1//./\\.}" RN_DOLD="$3" RN_DNEW="$4"
  RN_IDS=false
  [[ "$_RN_OLD" == "$_RN_NEW" ]] || RN_IDS=true
  _RN_P1="$RN_DOLD" _RN_Q1="$RN_DNEW"
  _anfs_link_canon "$RN_DOLD"; _RN_P2="$_ANFS_P"
  _anfs_link_canon "$RN_DNEW"; _RN_Q2="$_ANFS_P"
  export _RN_OLD _RN_NEW _RN_ORE _RN_P1 _RN_Q1 _RN_P2 _RN_Q2
}

# --- Links --------------------------------------------------------------------------------------

# Every link a move may have to make again, one path per line (the header's places; .git and
# node_modules not entered, nor the sources' checkouts, whose own links are not this machine's)
_rn_candidates() {
  local -a places=() shallow=() p
  for p in "$HOME/.local" "$HOME/.config" "$RN_ROOT"; do
    [[ -d "$p" ]] && places+=("$p")
  done
  if (( ${#places[@]} > 0 )); then
    find -P "${places[@]}" \( -name .git -o -name node_modules -o -path "$RN_S" -o -path "$RN_SC" \) -prune \
      -o -type l -print 2>/dev/null
  fi
  # every other dot directory of the home (a harness's, a shell's), three levels deep
  for p in "$HOME"/.[!.]* "$HOME"/..?*; do
    [[ -d "$p" && ! -L "$p" && "$p" != "$HOME/.local" && "$p" != "$HOME/.config" ]] && shallow+=("$p")
  done
  if (( ${#shallow[@]} > 0 )); then
    find -P "${shallow[@]}" -maxdepth 3 \( -name .git -o -name node_modules \) -prune -o -type l -print 2>/dev/null
  fi
  find -P "$HOME" -mindepth 1 -maxdepth 1 -type l -print 2>/dev/null
  # a skill place of a tool outside those (anfs_skill_places)
  if declare -F anfs_skill_places >/dev/null; then
    anfs_skill_places "$HOME" user 2>/dev/null || true
    for p in "${ANFS_SKILL_PLACES[@]}"; do
      [[ -d "$p" ]] || continue
      find -P "$p" -mindepth 1 -maxdepth 1 -type l -print 2>/dev/null
    done
  fi
  return 0
}

# Link <path>'s target, lexically (its directory canonical, the text applied without resolving,
# so a path through the link sources/<old> is still seen as one), into _ANFS_P; 1 when not a link
_rn_target() {
  local l="$1" t dir
  t=$(readlink -- "$l") || return 1
  if [[ "$t" != /* ]]; then
    dir="${l%/*}"
    dir=$(cd -P -- "$dir" 2>/dev/null && pwd -P) || return 1
    t="$dir/$t"
  fi
  _anfs_link_norm "$t"
}

# The links into the old checkout: "<link>\t<rest>" per line (rest: the path inside it; empty
# for a link to the checkout itself). A link into the new place that is under the old one
# (nested) is not one.
_rn_old_links() {
  local l
  _rn_candidates | awk '!seen[$0]++' | while IFS= read -r l; do
    [[ -L "$l" && "$l" != "$RN_DOLD" ]] || continue
    _rn_target "$l" || continue
    if $RN_NESTED; then
      case "$_ANFS_P" in "$_RN_Q2"|"$_RN_Q2"/*|"$_RN_Q1"|"$_RN_Q1"/*) continue ;; esac
    fi
    case "$_ANFS_P" in
      "$_RN_P2") printf '%s\t\n' "$l" ;;
      "$_RN_P1") printf '%s\t\n' "$l" ;;
      "$_RN_P2"/*) printf '%s\t%s\n' "$l" "${_ANFS_P#"$_RN_P2"/}" ;;
      "$_RN_P1"/*) printf '%s\t%s\n' "$l" "${_ANFS_P#"$_RN_P1"/}" ;;
    esac
  done
}

_rn_step_links() {
  local l rest dir n=0 bad=0
  while IFS=$'\t' read -r l rest; do
    [[ -n "$l" ]] || continue
    n=$((n + 1))
    $RN_DRY && continue
    dir=$(cd -P -- "${l%/*}" && pwd -P) || { bad=$((bad + 1)); RN_FAILED+=("$(_rn_disp "$l")"); continue; }
    # absolute stays absolute (the new place as the old one was written), relative relative
    if [[ "$(readlink -- "$l")" == /* ]]; then
      _ANFS_P="$_RN_Q1${rest:+/$rest}"
    else
      _anfs_link_text "$dir" "$_RN_Q2${rest:+/$rest}"
    fi
    ln -sfn -- "$_ANFS_P" "$l" || { bad=$((bad + 1)); RN_FAILED+=("$(_rn_disp "$l")"); }
  done < <(_rn_old_links)
  (( n == 0 )) || _rn_item "links" relink relinked \
    "$((n - bad)) link$( ((n - bad == 1)) || echo s) into $(_rn_disp "$RN_DOLD")/... -> $(_rn_disp "$RN_DNEW")/..."
}

# The link sources/<old> -> <new> goes, unless a link still goes through it
_rn_step_alias() {
  local o="$RN_DOLD" left
  [[ "$RN_CLONE" == dir || "$RN_CLONE" == alias || "$RN_CLONE" == local ]] || return 0
  $RN_NESTED && return 0
  if $RN_DRY; then
    _rn_item "$(_rn_disp "$o")" unlink unlinked "the old name (a link, once nothing goes through it)"
    return 0
  fi
  _rn_clone_kind
  [[ "$RN_CLONE" == alias ]] || return 0
  left=$(_rn_old_links | cut -f1)
  if [[ -n "$left" ]]; then
    anfs_warn "kept $(_rn_disp "$o") -> $(_rn_disp "$RN_DNEW"): these links still go through it: $(printf '%s ' $left)"
    return 0
  fi
  rm -f -- "$o" && _rn_item "$(_rn_disp "$o")" unlink unlinked "the old place (a link to $(_rn_disp "$RN_DNEW"))"
  # an organisation's container left empty by its last source moving out (a root's parent is
  # the person's: anfs_dir_relocate keeps it)
  ${RN_KEEP_PARENT:-false} || rmdir -- "${o%/*}" 2>/dev/null || true
}

# The checkouts' git worktrees elsewhere made to point at them again (an organisation's container
# holds several): once the old place is gone, so that no path through it is taken for good
_rn_step_worktrees() {
  local t
  $RN_DRY && return 0
  for t in "$RN_DNEW" "$RN_DNEW"/*; do
    [[ -d "$t/.git" && -d "$t/.git/worktrees" ]] || continue
    if git -C "$t" worktree repair >/dev/null 2>&1; then
      _rn_item "$(_rn_disp "$t")" repair repaired "its git worktrees point at it"
    else
      anfs_warn "git worktree repair in $(_rn_disp "$t") did not finish: run it there"
    fi
  done
}

# --- The command ---------------------------------------------------------------------------------

# --- A root moved (anfs path update, anfs-61j5z) -------------------------------------------------
#
# A root of the paths register (lib/anfs/paths: data.jobs, data.sources, cache.scratch, ...) moves
# whole: the same engine with no ids changing (an address never names a root). The directory moves
# (a link left at the old place while the rest runs), ppm's records' paths into it, the stacks'
# records', psm's and pmm's (their __relocate), every link into it, then the link at the old place
# goes; each git repository moved (a source's clone, a job's worktree, at most three levels down)
# is repaired (git worktree repair, both ways). Nothing at the old place: nothing to move (the
# caller still records the new place). machine.yml is the caller's (anfs path update), and so are
# the spaces' installs. -n (RN_DRY_SET=true, or CLI_OPT[dry-run]) prints the plan.
# Usage: anfs_dir_relocate <old dir> <new dir>. 0: moved, or nothing there; 1: refused or failed
anfs_dir_relocate() {
  local old="$1" new="$2" r
  local RN_KEEP_PARENT=true
  RN_DRY=${RN_DRY_SET:-${CLI_OPT[dry-run]:-false}} RN_CHANGES=0 RN_FAILED=() RN_LIST=""
  _rn_env "-/-" "-/-" "$old" "$new" "" ""
  [[ "$RN_DOLD" != "$RN_DNEW" ]] || return 0
  _rn_clone_kind
  [[ "$RN_CLONE" != none ]] || return 0
  # an empty directory there already is the new place: the move goes into it
  if [[ "$RN_CLONE" == dir && -d "$new" && ! -L "$new" && -z "$(ls -A -- "$new" 2>/dev/null)" ]]; then
    $RN_DRY || rmdir -- "$new" || { _gitsrc_err "could not use $(_rn_disp "$new")"; return 1; }
  fi
  RN_REFUSE=()
  _rn_check_places
  if (( ${#RN_REFUSE[@]} > 0 )); then
    for r in "${RN_REFUSE[@]}"; do anfs_item "$(_rn_disp "$old")" refused "$r"; done
    _gitsrc_err "$(_rn_disp "$old") was not moved to $(_rn_disp "$new"): nothing of it changed"
    return 1
  fi
  if $RN_DRY; then
    _rn_step_clone; _rn_step_ppm; _rn_step_stacks; _rn_step_keeper psm; _rn_step_keeper pmm
    _rn_step_links; _rn_step_alias; _rn_step_repos
    return 0
  fi
  ppm_lock || { _gitsrc_err "ppm is running (${_ANFS_LOCK_WHY:-its lock is held}): try again when it is done"; return 1; }
  if ! _rn_step_clone; then
    ppm_unlock
    _gitsrc_err "could not move $(_rn_disp "$old"): nothing else changed"
    return 1
  fi
  # the spaces root moved: its links are read at the new place
  [[ "$RN_ROOT" != "$old" ]] || RN_ROOT="$new"
  _rn_step_ppm; _rn_step_stacks; _rn_step_keeper psm; _rn_step_keeper pmm
  _rn_step_links
  (( ${#RN_FAILED[@]} > 0 )) || _rn_step_alias
  _rn_step_repos
  ppm_unlock
  if (( ${#RN_FAILED[@]} > 0 )); then
    _gitsrc_err "moved $(_rn_disp "$old") to $(_rn_disp "$new"), but not all of it: ${RN_FAILED[*]}"
    return 1
  fi
}

# Each git repository under the moved place, six levels down at most (sources/<org>/<label>,
# organizations/<org>/jobs/<job>/<repo>, a space's clones), made to find its worktrees, and each worktree its repository: git worktree
# repair in a clone with worktrees, and in a worktree (its .git a file)
_rn_step_repos() {
  local g t n=0
  $RN_DRY && { [[ ! -d "$RN_DOLD" ]] || n=$(find -P "$RN_DOLD" -mindepth 2 -maxdepth 7 -name .git -prune -print 2>/dev/null | wc -l | tr -d ' ')
    (( n == 0 )) || _rn_item "git repositories" repair repaired "$n under $(_rn_disp "$RN_DNEW") (git worktree repair)"; return 0; }
  while IFS= read -r g; do
    t="${g%/.git}"
    [[ -f "$g" || -d "$g/worktrees" ]] || continue
    if git -C "$t" worktree repair >/dev/null 2>&1; then n=$((n + 1))
    else anfs_warn "git worktree repair in $(_rn_disp "$t") did not finish: run it there"
    fi
  done < <(find -P "$RN_DNEW" -mindepth 2 -maxdepth 7 -name .git -prune -print 2>/dev/null)
  (( n == 0 )) || _rn_item "git repositories" repair repaired "$n under $(_rn_disp "$RN_DNEW") (git worktree repair)"
}

# --- Relocation: the checkouts from before the organisations (anfs-25m4x) ----------------------
#
# A checkout at sources/<label> (one directory per source, before anfs-25m4x) moves to its place
# in its organisation: sources/<org>/anfs for an organisation's default source, sources/<org>/<name>
# for a delegated one; its spaces root's directory likewise (<spaces home>/<label> to
# <org>[/<name>]). When the label is not the organisation's (core and stack become anfs/kernel and
# anfs/extensions, anfs-dev the organisation anfs), every record naming <label>/<x> names <org>/<x>.
# The same engine as a rename (above), with no list step: the list already names <new>.

# Usage: anfs_src_relocate <old label> <new id>   (CLI_OPT[dry-run]: -n). 0: moved, or nothing to
# move; 1: refused or failed (said)
anfs_src_relocate() {
  local old="$1" new="$2" r sub
  RN_DRY=${RN_DRY_SET:-${CLI_OPT[dry-run]:-false}} RN_CHANGES=0 RN_FAILED=() RN_LIST=""
  gitsrc_subdir "$new"; sub="$REPLY"
  _rn_env "$old" "$new" "$_ANFS_SOURCES_DIR/$old" "$_ANFS_SOURCES_DIR/$sub" "" ""
  # its place in the spaces root: an organisation's default source is the organisation's
  # directory, any other source mounts at its label in it
  anfs_space_dir "$old"; RN_WOLD="$REPLY"
  anfs_space_dir "${sub%/"$GITSRC_DEFAULT_DIR"}"; RN_WNEW="$REPLY"
  # the ids: the label to the organisation's
  _RN_OLD="$old" _RN_NEW="${new%%/*}" _RN_ORE="${old//./\\.}"
  RN_IDS=false
  [[ "$_RN_OLD" == "$_RN_NEW" ]] || RN_IDS=true
  export _RN_OLD _RN_NEW _RN_ORE
  [[ "$RN_DOLD" != "$RN_DNEW" ]] || return 0
  _rn_clone_kind
  [[ "$RN_CLONE" != none ]] || return 0
  RN_REFUSE=()
  _rn_check_places
  if (( ${#RN_REFUSE[@]} > 0 )); then
    for r in "${RN_REFUSE[@]}"; do anfs_item "$old" refused "$r"; done
    _gitsrc_err "$(_rn_disp "$RN_DOLD") was not moved to $(_rn_disp "$RN_DNEW"): nothing of it changed"
    return 1
  fi
  if ! $RN_DRY; then
    ppm_lock || { _gitsrc_err "ppm is running (${_ANFS_LOCK_WHY:-its lock is held}): try again when it is done"; return 1; }
  fi
  if $RN_DRY; then
    _rn_step_clone; _rn_step_ppm; _rn_step_callbacks; _rn_step_stacks; _rn_step_keeper psm; _rn_step_keeper pmm
    _rn_step_wsm; _rn_step_links; _rn_step_alias
    return 0
  fi
  if ! _rn_step_clone; then
    ppm_unlock
    _gitsrc_err "could not move $(_rn_disp "$RN_DOLD"): nothing else changed"
    return 1
  fi
  _rn_step_ppm; _rn_step_callbacks; _rn_step_stacks; _rn_step_keeper psm; _rn_step_keeper pmm; _rn_step_wsm
  _rn_step_links
  # a step that failed: the old name stays, for the run again (its clone step finds the link)
  (( ${#RN_FAILED[@]} > 0 )) || _rn_step_alias
  _rn_step_worktrees
  ppm_unlock
  if (( ${#RN_FAILED[@]} > 0 )); then
    _gitsrc_err "moved $old to $(_rn_disp "$RN_DNEW"), but not all of it: ${RN_FAILED[*]} (run ${GITSRC_TOOL:-anfs} source pull again)"
    return 1
  fi
}
