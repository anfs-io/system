#!/usr/bin/env bash
# anfs: moving a source. `anfs organization migrate`'s relocation (a checkout from before the
# organisations, sources/<label>, to sources/<org>/anfs or sources/<org>/<label>; anfs-25m4x) is
# one engine: the checkout moves, and everything this machine
# keeps about it follows: the machine's list, every record and claim that names <old org>/<name>
# (only when the organisation's label changes: an address never names a source, anfs-t0r8s), every
# path into the checkout, and every link into it. Nothing is installed or removed (no package, no
# brew/cask/mise software, no file), and no hook runs: the content did not change, only where it
# is kept and what it is called.
#
# A move is: the ids (RN_OLD -> RN_NEW, organisations' labels; the same when only a delegated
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
#   psm        skills.yml: (ids) a linked skill's address and asked, every entry's by:; (always) dir
#   pmm        each machine's state.yml: (ids) the image (<org>/<image>); (always) paths into the
#              clone. A machine's name (<org>-<name>, a VM and its disk) stays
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
# Runs under ppm's and psm's run locks (no install or remove meanwhile). Requires paths.sh,
# sources.sh, log.sh, link.sh, files.sh, record.sh and yq. Functions only; the bash floor (5.2).

# --- Names --------------------------------------------------------------------------------------

# yq: <old>/... as <new>/..., bare (core/x) or after a label's prefix (dep:, stack:, container:)
_RN_ID='sub("^([A-Za-z0-9_.@+-]*:)?" + strenv(RN_ORE) + "/"; "${1}" + strenv(RN_NEW) + "/")'
# yq: every string that is a path into the old clone (as given, and canonical) made one into the new
# (one pass: a path rewritten into the new clone is not rewritten again when the new place is
# inside the old one, sources/lgat to sources/lgat/anfs)
_RN_PATHS='(.. | select(tag == "!!str" and (. == strenv(RN_P1) or .[0:((strenv(RN_P1)|length)+1)] == strenv(RN_P1) + "/"
    or . == strenv(RN_P2) or .[0:((strenv(RN_P2)|length)+1)] == strenv(RN_P2) + "/")))
  |= (if . == strenv(RN_P1) or .[0:((strenv(RN_P1)|length)+1)] == strenv(RN_P1) + "/"
      then strenv(RN_Q1) + .[(strenv(RN_P1)|length):] else strenv(RN_Q2) + .[(strenv(RN_P2)|length):] end)'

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
_rn_edit() {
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
  RN_KOLD="$old" RN_KNEW="$new"
  RN_OLD="${old%%/*}" RN_NEW="${new%%/*}" RN_ORE="${RN_OLD//./\\.}"
  RN_IDS=false
  [[ "$RN_OLD" == "$RN_NEW" ]] || RN_IDS=true
  RN_S="$ANFS_SOURCES_HOME"
  _anfs_link_canon "$RN_S"; RN_SC="$_ANFS_P"
  anfs_conf_value wsm WSM_SPACES_HOME || REPLY="$HOME/spaces"
  d="$REPLY"
  case "$d" in "~"|"~/"*) d="$HOME${d#\~}" ;; '$HOME'|'$HOME/'*) d="$HOME${d#\$HOME}" ;; esac
  RN_ROOT="$d"
  RN_DOLD="$3" RN_DNEW="$4" RN_WOLD="$5" RN_WNEW="$6"
  RN_NESTED=false
  [[ "$RN_DNEW" != "$RN_DOLD"/* ]] || RN_NESTED=true
  RN_P1="$RN_DOLD" RN_Q1="$RN_DNEW"
  _anfs_link_canon "$RN_DOLD"; RN_P2="$_ANFS_P"
  _anfs_link_canon "$RN_DNEW"; RN_Q2="$_ANFS_P"
  export RN_OLD RN_NEW RN_ORE RN_P1 RN_Q1 RN_P2 RN_Q2 RN_KOLD RN_KNEW
  RN_PPM="${PPM_STATE_HOME:-$XDG_STATE_HOME/ppm}"
  RN_INST="$RN_PPM/installed"
  RN_PSM="${PSM_STATE_HOME:-$XDG_STATE_HOME/psm}/skills.yml"
  RN_PMM="${PMM_DATA_HOME:-$XDG_DATA_HOME/pmm}/machines"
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
  for f in "$RN_STACKS/$RN_OLD"/*.yml; do
    [[ -f "$f" && -e "$RN_STACKS/$RN_NEW/${f##*/}" ]] || continue
    RN_REFUSE+=("both $RN_OLD/${f##*/} and $RN_NEW/${f##*/} are installed stacks ($(_rn_disp "$RN_STACKS")): anfs remove one first")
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

# One tracker merged into another (both ppm's): who asks, files, links and software are
# the union; the rest is <into>'s. -n: nothing. Usage: _rn_merge_tracker <from> <into>
_rn_merge_tracker() {
  local out
  $RN_DRY && return 0
  out=$(yq eval-all '
    select(fileIndex == 0) as $a | select(fileIndex == 1) as $b
    | ($a * $b)
    | .by = ((($a.by // []) + ($b.by // [])) | unique)
    | .files = ((($a.files // []) + ($b.files // [])) | unique)
    | .links = ((($a.links // []) + ($b.links // [])) | unique_by(.dest))
    | .installed_deps = (($a.installed_deps // {}) *+ ($b.installed_deps // {}) | map_values(unique))
    | with(select((.by | length) == 0); del(.by)) | with(select((.files | length) == 0); del(.files))
    | with(select((.links | length) == 0); del(.links))
    | with(select((.installed_deps | length) == 0); del(.installed_deps))
  ' "$1" "$2") || { RN_FAILED+=("$(_rn_disp "$2")"); return 1; }
  anfs_write_atomic "$2" "$out"$'\n' || { RN_FAILED+=("$(_rn_disp "$2")"); return 1; }
  rm -f -- "$1"
}

_rn_step_ppm() {
  local t pkg into moved=0 merged=0 n=0 m="$RN_PPM/backup/manifest" c
  local -a names=()
  if ! $RN_IDS; then
    # only where the checkout is: the paths into it
    for t in "$RN_INST"/*/*.yml; do
      [[ -f "$t" ]] || continue
      _rn_edit "$t" "$_RN_PATHS" && n=$((n + 1))
    done
    (( n == 0 )) || _rn_item "$(_rn_disp "$RN_INST")/*/*.yml" rewrite rewritten "$n tracker$( ((n == 1)) || echo s): paths into the checkout"
    return 0
  fi
  # the trackers of <old>: to installed/<new>/
  for t in "$RN_INST/$RN_OLD"/*.yml; do
    [[ -f "$t" ]] || continue
    pkg="${t##*/}" into="$RN_INST/$RN_NEW/$pkg"
    if [[ -f "$into" ]]; then
      _rn_merge_tracker "$t" "$into" && merged=$((merged + 1)) && names+=("${pkg%.yml}")
    else
      $RN_DRY || { mkdir -p -- "$RN_INST/$RN_NEW" && mv -- "$t" "$into"; } || { RN_FAILED+=("$(_rn_disp "$t")"); continue; }
      moved=$((moved + 1))
    fi
  done
  $RN_DRY || rmdir -- "$RN_INST/$RN_OLD" 2>/dev/null || true
  if (( moved + merged > 0 )); then
    _rn_item "$(_rn_disp "$RN_INST/$RN_OLD")/" move moved \
      "$moved tracker$( ((moved == 1)) || echo s) -> installed/$RN_NEW/$( ((merged == 0)) || echo ", $merged merged into the one $RN_NEW has (${names[*]})")"
  fi
  # in every tracker: who asks, and paths into the clone
  for t in "$RN_INST"/*/*.yml; do
    [[ -f "$t" ]] || continue
    _rn_edit "$t" "(select(has(\"by\")) | .by[] | select(tag == \"!!str\")) |= $_RN_ID | $_RN_PATHS" && n=$((n + 1))
  done
  (( n == 0 )) || _rn_item "$(_rn_disp "$RN_INST")/*/*.yml" rewrite rewritten \
    "$n tracker$( ((n == 1)) || echo s): by: labels $RN_OLD/... -> $RN_NEW/..., paths into the clone"
  if _rn_edit "$RN_INST/claims.yml" "(.[] | select(has(\"claimant\")) | .claimant) |= $_RN_ID | (.[] | select(has(\"owner\")) | .owner) |= $_RN_ID"; then
    _rn_item "$(_rn_disp "$RN_INST/claims.yml")" rewrite rewritten "claimant and owner $RN_OLD/... -> $RN_NEW/..."
  fi
  if [[ -f "$m" ]]; then
    c=$(awk -F'\t' -v o="$RN_OLD/" 'index($1, o) == 1 { n++ } END { print n + 0 }' "$m")
    if (( c > 0 )); then
      if ! $RN_DRY; then
        awk -F'\t' -v OFS='\t' -v o="$RN_OLD/" -v n="$RN_NEW/" 'index($1, o) == 1 { $1 = n substr($1, length(o) + 1) } { print }' "$m" > "$m.tmp" &&
          mv -- "$m.tmp" "$m" || RN_FAILED+=("$(_rn_disp "$m")")
      fi
      _rn_item "$(_rn_disp "$m")" rewrite rewritten "$c owner$( ((c == 1)) || echo s) $RN_OLD/... -> $RN_NEW/..."
    fi
  fi
}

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
      if K="$RN_NEW/${k#"$RN_OLD"/}" yq -e 'has(strenv(K))' "$f" >/dev/null 2>&1; then
        expr+=" | del(.[\"$k\"])"
      else
        expr+=" | with_entries(select(.key == \"$k\").key = \"$RN_NEW/${k#"$RN_OLD"/}\")"
      fi
    done < <(yq -r 'keys | .[]' "$f" 2>/dev/null | grep -F -- "$RN_OLD/" | awk -v o="$RN_OLD/" 'index($0, o) == 1')
    (( n > 0 )) || continue
    _rn_edit "$f" "$expr | $_RN_PATHS" || continue
    _rn_item "$(_rn_disp "$f")" rewrite rewritten "$n registration$( ((n == 1)) || echo s) $RN_OLD/... -> $RN_NEW/..."
  done
}

_rn_step_stacks() {
  local f n=0 moved=0
  if ! $RN_IDS; then
    for f in "$RN_STACKS"/*/*.yml; do
      [[ -f "$f" ]] || continue
      _rn_edit "$f" "$_RN_PATHS" && n=$((n + 1))
    done
    (( n == 0 )) || _rn_item "$(_rn_disp "$RN_STACKS")/*/*.yml" rewrite rewritten "$n record$( ((n == 1)) || echo s): paths into the checkout"
    return 0
  fi
  for f in "$RN_STACKS/$RN_OLD"/*.yml; do
    [[ -f "$f" ]] || continue
    $RN_DRY || { mkdir -p -- "$RN_STACKS/$RN_NEW" && mv -- "$f" "$RN_STACKS/$RN_NEW/${f##*/}"; } || { RN_FAILED+=("$(_rn_disp "$f")"); continue; }
    moved=$((moved + 1))
  done
  $RN_DRY || rmdir -- "$RN_STACKS/$RN_OLD" 2>/dev/null || true
  (( moved == 0 )) || _rn_item "$(_rn_disp "$RN_STACKS/$RN_OLD")/" move moved "$moved record$( ((moved == 1)) || echo s) -> stacks/$RN_NEW/"
  for f in "$RN_STACKS"/*/*.yml; do
    [[ -f "$f" ]] || continue
    _rn_edit "$f" "(select(has(\"stack\")) | .stack) |= $_RN_ID
      | (select(has(\"resources\")) | .resources[] | select(has(\"resource\")) | .resource) |= $_RN_ID
      | (select(has(\"resources\")) | .resources[] | select(has(\"from\")) | .from) |= $_RN_ID
      | $_RN_PATHS" && n=$((n + 1))
  done
  (( n == 0 )) || _rn_item "$(_rn_disp "$RN_STACKS")/*/*.yml" rewrite rewritten "$n record$( ((n == 1)) || echo s): stack, resources and from $RN_OLD/... -> $RN_NEW/..."
}

_rn_step_psm() {
  local f="$RN_PSM" a dups="" expr
  [[ -s "$f" ]] || return 0
  if ! $RN_IDS; then
    _rn_edit "$f" "$_RN_PATHS" || return 0
    _rn_item "$(_rn_disp "$f")" rewrite rewritten "dir: paths into the checkout"
    return 0
  fi
  # an address <new> has already: its by and asked take the old one's, which goes
  while IFS= read -r a; do
    [[ -n "$a" ]] || continue
    dups+="${a#"$RN_OLD"/} "
  done < <(yq -r '.skills[]? | select(.how == "link") | .address' "$f" 2>/dev/null | awk -v o="$RN_OLD/" 'index($0, o) == 1')
  expr="."
  for a in $dups; do
    if O="$RN_OLD/$a" N="$RN_NEW/$a" yq -e '[.skills[]? | select(.address == strenv(N))] | length > 0' "$f" >/dev/null 2>&1; then
      expr+=" | (.skills[] | select(.address == \"$RN_NEW/$a\")) as \$n
        | (.skills[] | select(.address == \"$RN_NEW/$a\") | .by) = (([.skills[] | select(.address == \"$RN_OLD/$a\" or .address == \"$RN_NEW/$a\") | .by[]?]) | unique)
        | (.skills[] | select(.address == \"$RN_NEW/$a\") | .asked) = (([.skills[] | select(.address == \"$RN_OLD/$a\" or .address == \"$RN_NEW/$a\") | .asked[]?]) | unique)
        | del(.skills[] | select(.address == \"$RN_OLD/$a\"))"
    fi
  done
  expr+=" | (select(has(\"skills\")) | .skills[] | select(.how == \"link\") | .address) |= $_RN_ID
    | (select(has(\"skills\")) | .skills[] | select(.how == \"link\" and has(\"asked\")) | .asked[] | select(test(\":\") | not)) |= $_RN_ID
    | (select(has(\"skills\")) | .skills[] | select(has(\"by\")) | .by[] | select(tag == \"!!str\")) |= $_RN_ID
    | $_RN_PATHS"
  _rn_edit "$f" "$expr" || return 0
  _rn_item "$(_rn_disp "$f")" rewrite rewritten "address, asked, dir and by: $RN_OLD/... -> $RN_NEW/..."
}

_rn_step_pmm() {
  local f n=0 e="$_RN_PATHS"
  $RN_IDS && e="(select(has(\"image\")) | .image | select(tag == \"!!str\")) |= $_RN_ID | $_RN_PATHS"
  for f in "$RN_PMM"/*/state.yml "$RN_PMM"/*/*/state.yml; do
    [[ -f "$f" ]] || continue
    _rn_edit "$f" "$e" && n=$((n + 1))
  done
  (( n == 0 )) || _rn_item "$(_rn_disp "$RN_PMM")/*/state.yml" rewrite rewritten \
    "$n machine$( ((n == 1)) || echo s): image $RN_OLD/... -> $RN_NEW/... (machine names stay)"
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
  # every other dot directory of the home (an agent harness's, a shell's), three levels deep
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
    for p in ${ANFS_SKILL_PLACES[@]+"${ANFS_SKILL_PLACES[@]}"}; do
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
      case "$_ANFS_P" in "$RN_Q2"|"$RN_Q2"/*|"$RN_Q1"|"$RN_Q1"/*) continue ;; esac
    fi
    case "$_ANFS_P" in
      "$RN_P2") printf '%s\t\n' "$l" ;;
      "$RN_P1") printf '%s\t\n' "$l" ;;
      "$RN_P2"/*) printf '%s\t%s\n' "$l" "${_ANFS_P#"$RN_P2"/}" ;;
      "$RN_P1"/*) printf '%s\t%s\n' "$l" "${_ANFS_P#"$RN_P1"/}" ;;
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
      _ANFS_P="$RN_Q1${rest:+/$rest}"
    else
      _anfs_link_text "$dir" "$RN_Q2${rest:+/$rest}"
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
  # an organisation's container left empty by its last source moving out
  rmdir -- "${o%/*}" 2>/dev/null || true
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

# --- Relocation: the checkouts from before the organisations (anfs-25m4x) ----------------------
#
# A checkout at sources/<label> (one directory per source, before anfs-25m4x) moves to its place
# in its organisation: sources/<org>/anfs for an organisation's default source, sources/<org>/<name>
# for a delegated one; its spaces root's directory likewise ($WSM_SPACES_HOME/<label> to
# <org>[/<name>]). When the label is not the organisation's (core and stack become anfs/kernel and
# anfs/extensions, anfs-dev the organisation anfs), every record naming <label>/<x> names <org>/<x>.
# The same engine as a rename (above), with no list step: the list already names <new>.

# Usage: anfs_src_relocate <old label> <new id>   (CLI_OPT[dry-run]: -n). 0: moved, or nothing to
# move; 1: refused or failed (said)
anfs_src_relocate() {
  local old="$1" new="$2" r ppm_lock="" psm_lock="" sub
  RN_DRY=${RN_DRY_SET:-${CLI_OPT[dry-run]:-false}} RN_CHANGES=0 RN_FAILED=() RN_LIST=""
  gitsrc_subdir "$new"; sub="$REPLY"
  _rn_env "$old" "$new" "$ANFS_SOURCES_HOME/$old" "$ANFS_SOURCES_HOME/$sub" "" ""
  # its place in the spaces root: an organisation's default source is the organisation's
  # directory, any other source mounts at its label in it
  RN_WOLD="$RN_ROOT/$old" RN_WNEW="$RN_ROOT/${sub%/"$GITSRC_DEFAULT_DIR"}"
  # the ids: the label to the organisation's
  RN_OLD="$old" RN_NEW="${new%%/*}" RN_ORE="${old//./\\.}"
  RN_IDS=false
  [[ "$RN_OLD" == "$RN_NEW" ]] || RN_IDS=true
  export RN_OLD RN_NEW RN_ORE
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
    ppm_lock="$RN_PPM/run.lock" psm_lock="${RN_PSM%/*}/run.lock"
    anfs_record_lock "$ppm_lock" || { _gitsrc_err "ppm is running (${ANFS_LOCK_WHY:-its lock is held}): try again when it is done"; return 1; }
    if ! anfs_record_lock "$psm_lock"; then
      anfs_record_unlock "$ppm_lock"
      _gitsrc_err "psm is running (${ANFS_LOCK_WHY:-its lock is held}): try again when it is done"
      return 1
    fi
  fi
  if $RN_DRY; then
    _rn_step_clone; _rn_step_ppm; _rn_step_callbacks; _rn_step_stacks; _rn_step_psm; _rn_step_pmm
    _rn_step_wsm; _rn_step_links; _rn_step_alias
    return 0
  fi
  if ! _rn_step_clone; then
    anfs_record_unlock "$psm_lock"; anfs_record_unlock "$ppm_lock"
    _gitsrc_err "could not move $(_rn_disp "$RN_DOLD"): nothing else changed"
    return 1
  fi
  _rn_step_ppm; _rn_step_callbacks; _rn_step_stacks; _rn_step_psm; _rn_step_pmm; _rn_step_wsm
  _rn_step_links
  _rn_step_alias
  _rn_step_worktrees
  anfs_record_unlock "$psm_lock"; anfs_record_unlock "$ppm_lock"
  if (( ${#RN_FAILED[@]} > 0 )); then
    _gitsrc_err "moved $old to $(_rn_disp "$RN_DNEW"), but not all of it: ${RN_FAILED[*]} (run anfs organization migrate again)"
    return 1
  fi
}

# Every checkout of the machine's sources still at sources/<label> moved to its place:
# <map> is "old<TAB>new" lines (gitsrc_migrate's renames); a source of the merged view whose flat
# checkout (sources/<id>, a git checkout or a link) is there moves under its own id too.
# Unlisted directories are left as they are.
anfs_src_relocate_all() {
  local map="${1:-}" old new rc=0 i id
  local -A done_=()
  while IFS=$'\t' read -r old new; do
    [[ -n "$old" && -n "$new" ]] || continue
    done_[$old]=1
    [[ -e "$ANFS_SOURCES_HOME/$old/.git" || -L "$ANFS_SOURCES_HOME/$old" ]] || continue
    anfs_src_relocate "$old" "$new" || rc=1
  done <<< "$map"
  gitsrc_collect
  for i in "${!GITSRC_O_NAMES[@]}"; do
    id="${GITSRC_O_NAMES[$i]}"
    [[ -z "${done_[$id]:-}" ]] || continue
    [[ -e "$ANFS_SOURCES_HOME/$id/.git" || -L "$ANFS_SOURCES_HOME/$id" ]] || continue
    anfs_src_relocate "$id" "$id/$GITSRC_DEFAULT_DIR" || rc=1
  done
  return $rc
}
