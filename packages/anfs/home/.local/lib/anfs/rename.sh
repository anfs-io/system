#!/usr/bin/env bash
# anfs: `anfs src rename <old> <new>` — a source takes another alias, and everything the host keeps
# about it follows: the clone, your list, every record and claim that names <old>/<name>, and every
# link into the clone. Nothing is installed or removed (no package, no brew/cask/mise software, no
# file), and no hook runs: the content did not change, only its alias.
#
# What follows the alias, in this order:
#   clone      sources/<old> to sources/<new>, and a link sources/<old> -> <new> while the rest
#              runs (every path through the old name keeps working, and a run that stops half way
#              is finished by running it again). A sources/<old> that is already a link to
#              sources/<new> (a clone moved by hand) is that state. A local-path source (a link
#              elsewhere) gets the same link at <new>
#   cache      the clone's last-update stamp ($ANFS_CACHE_HOME/updated/<alias>)
#   list       your list's entry (user.yml, often a link into the clone: written through it), its
#              key renamed in place; an old-format user.list is refused with the message every
#              writer gives (gitsrc_list_writable). The system list is shipped and never edited,
#              so a source only it lists is refused
#   ppm        installed/<old>/<pkg>.yml to installed/<new>/ (a tracker <new> has already, from an
#              install -f under the new name, is merged: who asks, files, links, resources and
#              software are the union, the rest the newer tracker's); in every tracker, the by:
#              labels naming <old>/ (dep:<old>/x, stack:<old>/x, container:<old>/x, any --by
#              label) and paths into the clone; claims.yml's claimant and owner; the backup
#              manifest's owner
#   callbacks  anfs's registrations ($ANFS_STATE_HOME/callbacks/<tool>.yml), keyed by package
#   stacks     anfs's stack records: stacks/<old>/<name>.yml to stacks/<new>/, and in every record
#              stack:, each resource and from:
#   psm        skills.yml: a linked skill's address, asked and dir (an npx skill's owner/repo is
#              GitHub's, not a source's: left alone); every entry's by:. An address <new> has
#              already is merged (by and asked)
#   pmm        each machine's state.yml: the image (<source>/<image>) and paths into the clone. A
#              machine's name (<source>-<name>, a VM and its disk) stays: it is only a name
#   wsm        the source's directory in the spaces root ($WSM_SPACES_HOME/<old> to <new>): wsm
#              records nothing else, a space is installed when its link is there
#   links      every link into sources/<old>/... becomes one into sources/<new>/..., in the form
#              the tools write (relative, link.sh's anfs_link_text): each tracker's files and
#              links: dests, claims.yml's files, the skills folders (anfs_skill_places) and the
#              spaces root's mirror of the source's spaces/ (with each directory's .*/skills/)
# Then the link sources/<old> is taken away, unless a link still goes through it (it is kept,
# with a warning naming them). The event log is history and keeps the old alias.
#
# Refused (nothing changes): <new> is a different source (another clone at sources/<new>, or
# listed with another URL), the names collide (a stack record both have), the system list alone
# lists <old>, or nothing on the host names <old>. -n prints the plan and changes nothing.
#
# Runs under ppm's and psm's run locks (no install or remove meanwhile). Requires paths.sh,
# sources.sh, log.sh, link.sh, files.sh, record.sh and yq. Functions only; the bash floor (5.2).

# --- Names --------------------------------------------------------------------------------------

# yq: <old>/... as <new>/..., bare (core/x) or after a label's prefix (dep:, stack:, container:)
_RN_ID='sub("^([A-Za-z0-9_.@+-]*:)?" + strenv(RN_ORE) + "/"; "${1}" + strenv(RN_NEW) + "/")'
# yq: every string that is a path into the old clone (as given, and canonical) made one into the new
_RN_PATHS='(.. | select(tag == "!!str" and (. == strenv(RN_P1) or .[0:((strenv(RN_P1)|length)+1)] == strenv(RN_P1) + "/"))) |= strenv(RN_Q1) + .[(strenv(RN_P1)|length):]
  | (.. | select(tag == "!!str" and (. == strenv(RN_P2) or .[0:((strenv(RN_P2)|length)+1)] == strenv(RN_P2) + "/"))) |= strenv(RN_Q2) + .[(strenv(RN_P2)|length):]'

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
  RN_OLD="$old" RN_NEW="$new" RN_ORE="${old//./\\.}"
  RN_S="$ANFS_SOURCES_HOME"
  _anfs_link_canon "$RN_S"; RN_SC="$_ANFS_P"
  RN_P1="$RN_S/$old" RN_Q1="$RN_S/$new" RN_P2="$RN_SC/$old" RN_Q2="$RN_SC/$new"
  export RN_OLD RN_NEW RN_ORE RN_P1 RN_Q1 RN_P2 RN_Q2
  RN_PPM="${PPM_STATE_HOME:-$XDG_STATE_HOME/ppm}"
  RN_INST="$RN_PPM/installed"
  RN_PSM="${PSM_STATE_HOME:-$XDG_STATE_HOME/psm}/skills.yml"
  RN_PMM="${PMM_DATA_HOME:-$XDG_DATA_HOME/pmm}/machines"
  RN_STACKS="$ANFS_STATE_HOME/stacks"
  RN_CB="$ANFS_STATE_HOME/callbacks"
  anfs_conf_value wsm WSM_SPACES_HOME || REPLY="$HOME/spaces"
  d="$REPLY"
  case "$d" in "~"|"~/"*) d="$HOME${d#\~}" ;; '$HOME'|'$HOME/'*) d="$HOME${d#\$HOME}" ;; esac
  RN_ROOT="$d"
}

# The URL list <file> gives <alias>, into REPLY; false when it does not list it
_rn_url_in() {
  local j
  REPLY=""
  [[ -n "$1" ]] || return 1
  gitsrc_read_list "$1"
  for j in ${GITSRC_E_NAMES[@]+"${!GITSRC_E_NAMES[@]}"}; do
    [[ "${GITSRC_E_NAMES[$j]}" == "$2" ]] || continue
    REPLY="${GITSRC_E_URLS[$j]}"
    return 0
  done
  return 1
}

# Two list URLs that name one source (a git URL in any form, or one path)
_rn_same_url() {
  local a b
  if gitsrc_is_git_url "$1" && gitsrc_is_git_url "$2"; then
    gitsrc_url_norm "$1"; a="$REPLY"; gitsrc_url_norm "$2"; b="$REPLY"
    [[ "$a" == "$b" ]]
  else
    a="$1" b="$2"
    [[ "$a" != "~"* ]] || a="$HOME${a:1}"
    [[ "$b" != "~"* ]] || b="$HOME${b:1}"
    [[ "${a%/}" == "${b%/}" ]]
  fi
}

# The clone, into RN_CLONE: dir (a real directory at sources/<old>), alias (a link to
# sources/<new>, after a move by hand or a stopped run), local (a link elsewhere: a local-path
# source), none
_rn_clone_kind() {
  local o="$RN_S/$RN_OLD" n="$RN_S/$RN_NEW" co cn
  RN_CLONE=none
  if [[ -L "$o" ]]; then
    co=$(cd -P -- "$o" 2>/dev/null && pwd -P) || co=""
    cn=$(cd -P -- "$n" 2>/dev/null && pwd -P) || cn=""
    if [[ -n "$co" && "$co" == "$cn" ]]; then RN_CLONE=alias; else RN_CLONE=local; fi
  elif [[ -d "$o" ]]; then
    RN_CLONE=dir
  fi
}

# --- Checks -------------------------------------------------------------------------------------

# Everything that refuses the rename, as messages in RN_REFUSE; the user list's part in RN_LIST
# (rename, drop: <new> is listed too with the same URL, or nothing)
_rn_check() {
  local ufile sfile uold="" unew="" sold="" snew="" f
  RN_REFUSE=() RN_LIST=""
  [[ "$RN_OLD" != "$RN_NEW" ]] || RN_REFUSE+=("the names are the same")
  for f in "$RN_OLD" "$RN_NEW"; do
    [[ "$f" =~ ^[A-Za-z0-9._-]+$ && "$f" != . && "$f" != .. ]] || RN_REFUSE+=("'$f' is not an alias (letters, digits, . _ -)")
  done
  [[ "$RN_NEW" != local ]] || RN_REFUSE+=("'local' is reserved (each tool's own config directory)")
  [[ "$RN_NEW" != user ]] || RN_REFUSE+=("'user' is the layer (user.yml), never an alias: give the source its name (anfs-xyil)")
  (( ${#RN_REFUSE[@]} == 0 )) || return 0

  ufile=$(gitsrc_user_list_read)
  sfile=$(gitsrc_system_list_read)
  # A list in the old format is converted by hand first, as every writer says
  if [[ -n "$ufile" ]] && { [[ "$ufile" == *.list ]] || gitsrc_list_old "$ufile"; }; then
    gitsrc_list_writable "$(gitsrc_user_list_file)" 2>/dev/null ||
      RN_REFUSE+=("$(_rn_disp "$ufile") is a source list in the old format: write it as user.yml (sources: {<alias>: {url: <url>}}) first (core/anfs README, \"Source lists\")")
    return 0
  fi
  _rn_url_in "$ufile" "$RN_OLD" && uold="$REPLY"
  _rn_url_in "$ufile" "$RN_NEW" && unew="$REPLY"
  _rn_url_in "$sfile" "$RN_OLD" && sold="$REPLY"
  _rn_url_in "$sfile" "$RN_NEW" && snew="$REPLY"
  if [[ -z "$uold" && -n "$sold" ]]; then
    RN_REFUSE+=("$RN_OLD is the system list's ($(_rn_disp "$sfile"), shipped and never edited)")
  fi
  local url="${uold:-$sold}" other
  for other in "$unew" "$snew"; do
    [[ -n "$other" && -n "$url" ]] || continue
    _rn_same_url "$url" "$other" || RN_REFUSE+=("$RN_NEW is a different source ($other; $RN_OLD is $url)")
  done
  if [[ -n "$uold" ]]; then
    if [[ -n "$unew" ]]; then RN_LIST=drop; else RN_LIST=rename; fi
  fi

  _rn_clone_kind
  if [[ "$RN_CLONE" == dir || "$RN_CLONE" == local ]] && [[ -e "$RN_S/$RN_NEW" || -L "$RN_S/$RN_NEW" ]]; then
    RN_REFUSE+=("$(_rn_disp "$RN_S/$RN_NEW") is there already: a different source (move it away, or rename to another alias)")
  fi

  # Names both have that cannot be merged
  for f in "$RN_STACKS/$RN_OLD"/*.yml; do
    [[ -f "$f" && -e "$RN_STACKS/$RN_NEW/${f##*/}" ]] || continue
    RN_REFUSE+=("both $RN_OLD/${f##*/} and $RN_NEW/${f##*/} are installed stacks ($(_rn_disp "$RN_STACKS")): anfs remove one first")
  done
  if [[ -d "$RN_ROOT/$RN_OLD" && ! -L "$RN_ROOT/$RN_OLD" && -e "$RN_ROOT/$RN_NEW" ]] &&
     [[ -n "$(ls -A -- "$RN_ROOT/$RN_OLD" 2>/dev/null)" ]]; then
    RN_REFUSE+=("both $(_rn_disp "$RN_ROOT/$RN_OLD") and $(_rn_disp "$RN_ROOT/$RN_NEW") are there: move the spaces of one into the other first")
  fi
  return 0
}

# --- The steps ----------------------------------------------------------------------------------

_rn_step_list() {
  local f
  [[ -n "$RN_LIST" ]] || return 0
  f=$(gitsrc_user_list_file)
  if [[ "$RN_LIST" == drop ]]; then
    $RN_DRY || A="$RN_OLD" _gitsrc_list_edit "$f" 'del(.sources[strenv(A)])' del "$RN_OLD" || return 1
    _rn_item "$(_rn_disp "$f")" rewrite rewritten "$RN_OLD's entry dropped: $RN_NEW lists the same source"
  else
    $RN_DRY || _gitsrc_list_edit "$f" '.sources |= with_entries(select(.key == strenv(RN_OLD)).key = strenv(RN_NEW))' \
      rename "$RN_OLD" "$RN_NEW" || return 1
    _rn_item "$(_rn_disp "$f")" rewrite rewritten "$RN_OLD: -> $RN_NEW:"
  fi
}

_rn_step_clone() {
  local o="$RN_S/$RN_OLD" n="$RN_S/$RN_NEW" t
  case "$RN_CLONE" in
    dir)
      if ! $RN_DRY; then
        mv -- "$o" "$n" || return 1
        # the old name keeps working until every link is made again (and a stopped run resumes)
        ln -s -- "$RN_NEW" "$o" || return 1
      fi
      _rn_item "$(_rn_disp "$o")" move moved "-> $(_rn_disp "$n")" ;;
    local)
      t=$(readlink -- "$o")
      $RN_DRY || ln -s -- "$t" "$n" || return 1
      _rn_item "$(_rn_disp "$n")" link linked "-> $t (a local-path source, as $(_rn_disp "$o") is)" ;;
  esac
  if [[ -f "$GITSRC_CACHE_DIR/updated/$RN_OLD" ]]; then
    $RN_DRY || mv -f -- "$GITSRC_CACHE_DIR/updated/$RN_OLD" "$GITSRC_CACHE_DIR/updated/$RN_NEW" || return 1
    _rn_item "$(_rn_disp "$GITSRC_CACHE_DIR/updated/$RN_OLD")" move moved "-> updated/$RN_NEW"
  fi
}

# One tracker merged into another (both ppm's): who asks, files, links, resources and software are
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
    | .resources = (($a.resources // {}) *+ ($b.resources // {}) | map_values(unique))
    | .installed_deps = (($a.installed_deps // {}) *+ ($b.installed_deps // {}) | map_values(unique))
    | with(select((.by | length) == 0); del(.by)) | with(select((.files | length) == 0); del(.files))
    | with(select((.links | length) == 0); del(.links))
    | with(select((.resources | length) == 0); del(.resources))
    | with(select((.installed_deps | length) == 0); del(.installed_deps))
  ' "$1" "$2") || { RN_FAILED+=("$(_rn_disp "$2")"); return 1; }
  anfs_write_atomic "$2" "$out"$'\n' || { RN_FAILED+=("$(_rn_disp "$2")"); return 1; }
  rm -f -- "$1"
}

_rn_step_ppm() {
  local t pkg into moved=0 merged=0 n=0 m="$RN_PPM/backup/manifest" c
  local -a names=()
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
  local f n=0
  for f in "$RN_PMM"/*/state.yml "$RN_PMM"/*/*/state.yml; do
    [[ -f "$f" ]] || continue
    _rn_edit "$f" "(select(has(\"image\")) | .image | select(tag == \"!!str\")) |= $_RN_ID | $_RN_PATHS" && n=$((n + 1))
  done
  (( n == 0 )) || _rn_item "$(_rn_disp "$RN_PMM")/*/state.yml" rewrite rewritten \
    "$n machine$( ((n == 1)) || echo s): image $RN_OLD/... -> $RN_NEW/... (machine names stay)"
}

_rn_step_wsm() {
  local o="$RN_ROOT/$RN_OLD" n="$RN_ROOT/$RN_NEW"
  [[ -d "$o" && ! -L "$o" ]] || return 0
  if [[ -e "$n" ]]; then
    # an empty one (checked): nothing to move
    return 0
  fi
  $RN_DRY || mv -- "$o" "$n" || { RN_FAILED+=("$(_rn_disp "$o")"); return 1; }
  _rn_item "$(_rn_disp "$o")" move moved "-> $(_rn_disp "$n") (its spaces, clones and files)"
}

# --- Links --------------------------------------------------------------------------------------

# Every place a link into the old clone may be, one path per line (links or not; -n reads them
# where they are now, a run where they are after the moves)
_rn_candidates() {
  local t d rel m root c src
  for t in "$RN_INST"/*/*.yml; do
    [[ -f "$t" ]] || continue
    yq -r '(.files[]? // ""), (.links[]?.dest // "")' "$t" 2>/dev/null | while IFS= read -r c; do
      [[ -n "$c" ]] || continue
      c="${c%/}"
      [[ "$c" == /* ]] || c="$HOME/$c"
      printf '%s\n' "$c"
    done
  done
  [[ ! -s "$RN_INST/claims.yml" ]] || yq -r 'keys | .[]' "$RN_INST/claims.yml" 2>/dev/null | sed "s|^|$HOME/|"
  # the skills folders
  if declare -F anfs_skill_places >/dev/null; then
    anfs_skill_places "$HOME" user 2>/dev/null || true
    for d in ${ANFS_SKILL_PLACES[@]+"${ANFS_SKILL_PLACES[@]}"}; do
      for c in "$d"/*; do [[ ! -L "$c" ]] || printf '%s\n' "$c"; done
    done
  else
    for c in "$HOME/.agents/skills"/*; do [[ ! -L "$c" ]] || printf '%s\n' "$c"; done
  fi
  # the spaces root's mirror of the source's spaces/ (wsm walks only that, too)
  for root in "$RN_ROOT/$RN_OLD" "$RN_ROOT/$RN_NEW"; do
    [[ -d "$root" ]] || continue
    for src in "$RN_S/$RN_NEW/spaces" "$RN_S/$RN_OLD/spaces"; do
      [[ -d "$src" ]] || continue
      while IFS= read -r d; do
        rel="${d#"$src"}"
        m="$root$rel"
        [[ -d "$m" ]] || continue
        for c in "$m"/* "$m"/.* "$m"/.*/skills/*; do
          [[ "${c##*/}" != . && "${c##*/}" != .. && -L "$c" ]] && printf '%s\n' "$c"
        done
      done < <(find -H "$src" -name .git -prune -o -type d -print 2>/dev/null)
      break
    done
  done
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

# The links into the old clone: "<link>\t<rest>" per line (rest: the path inside the clone)
_rn_old_links() {
  local l
  _rn_candidates | awk '!seen[$0]++' | while IFS= read -r l; do
    [[ -L "$l" ]] || continue
    _rn_target "$l" || continue
    case "$_ANFS_P" in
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
    _anfs_link_text "$dir" "$RN_SC/$RN_NEW/$rest"
    ln -sfn -- "$_ANFS_P" "$l" || { bad=$((bad + 1)); RN_FAILED+=("$(_rn_disp "$l")"); }
  done < <(_rn_old_links)
  (( n == 0 )) || _rn_item "links" relink relinked \
    "$((n - bad)) link$( ((n - bad == 1)) || echo s) into sources/$RN_OLD/... -> sources/$RN_NEW/... (relative)"
}

# The link sources/<old> -> <new> goes, unless a link still goes through it
_rn_step_alias() {
  local o="$RN_S/$RN_OLD" left
  [[ "$RN_CLONE" == dir || "$RN_CLONE" == alias || "$RN_CLONE" == local ]] || return 0
  if $RN_DRY; then
    _rn_item "$(_rn_disp "$o")" unlink unlinked "the old name (a link, once nothing goes through it)"
    return 0
  fi
  _rn_clone_kind
  [[ "$RN_CLONE" == alias ]] || return 0
  left=$(_rn_old_links | cut -f1)
  if [[ -n "$left" ]]; then
    anfs_warn "kept $(_rn_disp "$o") -> $RN_NEW: these links still go through it: $(printf '%s ' $left)"
    return 0
  fi
  rm -f -- "$o" && _rn_item "$(_rn_disp "$o")" unlink unlinked "the old name (a link to $RN_NEW)"
}

# --- The command ---------------------------------------------------------------------------------

# Every step, for -n (a run does them one by one, stopping when the clone cannot move)
_rn_steps() {
  _rn_step_clone; _rn_step_list; _rn_step_ppm; _rn_step_callbacks; _rn_step_stacks
  _rn_step_psm; _rn_step_pmm; _rn_step_wsm; _rn_step_links; _rn_step_alias
}

# Usage: anfs_src_rename <old> <new>   (CLI_OPT[dry-run]: -n)
anfs_src_rename() {
  local old="${1%/}" new="${2%/}" r ppm_lock="" psm_lock=""
  RN_DRY=${CLI_OPT[dry-run]:-false} RN_CHANGES=0 RN_FAILED=()
  gitsrc_collect
  _rn_env "$old" "$new"
  _rn_check
  if (( ${#RN_REFUSE[@]} > 0 )); then
    for r in "${RN_REFUSE[@]}"; do anfs_item "$old" refused "$r"; done
    anfs_fail 1 "src rename refused: nothing changed"
  fi
  # nothing to do (renamed already, or never a source): said, not done
  ( RN_DRY=true; _rn_steps >/dev/null 2>&1; (( RN_CHANGES > 0 )) ) ||
    anfs_fail 69 "no source '$old': no clone, list entry, record or link names it (anfs src list)"

  if ! $RN_DRY; then
    ppm_lock="$RN_PPM/run.lock" psm_lock="${RN_PSM%/*}/run.lock"
    anfs_record_lock "$ppm_lock" || anfs_fail 75 "ppm is running (${ANFS_LOCK_WHY:-its lock is held}): try again when it is done"
    if ! anfs_record_lock "$psm_lock"; then
      anfs_record_unlock "$ppm_lock"
      anfs_fail 75 "psm is running (${ANFS_LOCK_WHY:-its lock is held}): try again when it is done"
    fi
  fi
  anfs_item_width "$(_rn_disp "$RN_INST")/*/*.yml"
  # -n: the links are read before anything moves
  if $RN_DRY; then
    _rn_steps
    anfs_summary "Would rename $old to $new: $RN_CHANGES change$( ((RN_CHANGES == 1)) || echo s) (-n: nothing changed; nothing is ever removed)"
    return 0
  fi
  if ! _rn_step_clone; then
    anfs_record_unlock "$psm_lock"; anfs_record_unlock "$ppm_lock"
    anfs_fail 1 "could not move $(_rn_disp "$RN_S/$old"): nothing else changed"
  fi
  # your list is often a link into the clone: written once the clone is at its new name (the old
  # one a link to it meanwhile)
  _rn_step_list || RN_FAILED+=("your list")
  _rn_step_ppm; _rn_step_callbacks; _rn_step_stacks; _rn_step_psm; _rn_step_pmm; _rn_step_wsm
  _rn_step_links
  _rn_step_alias
  anfs_record_unlock "$psm_lock"; anfs_record_unlock "$ppm_lock"
  if (( ${#RN_FAILED[@]} > 0 )); then
    anfs_summary "Renamed $old to $new, but not all of it: ${RN_FAILED[*]} (run it again)"
    return 1
  fi
  anfs_summary "Renamed $old to $new: $RN_CHANGES change$( ((RN_CHANGES == 1)) || echo s); nothing removed"
}

# --- Unattended: the old `user` alias (anfs-xyil) -----------------------------------------------
#
# There is no magic `user` source alias (the person's decision on anfs-khyn): a user source's alias
# is its name, so a second source in user.yml stays unique, and `user` is only the layer
# (user.yml). Old install.sh registered --repo as `user`; an upgrade migrates such a host by
# itself: install.sh --repo (gitsrc_add_own) and anfs src update call anfs_src_user_migrate,
# which renames the `user` source to its name (gitsrc_user_target) with everything above, with
# no question and one line. Nothing when the host has no `user` source; run again, nothing.

# anfs_src_rename <old> <new> with no -n and nothing printed but one line (stderr) when it is done;
# a refusal or a failure prints what it said, and is its exit
anfs_src_rename_auto() {
  local old="$1" new="$2" out rc=0 n="" f hint=""
  out=$( CLI_OPT[dry-run]=false; ANFS_JSON="" anfs_src_rename "$old" "$new" 2>&1 ) || rc=$?
  if (( rc != 0 )); then
    printf '%s\n' "$out" >&2
    return "$rc"
  fi
  [[ "$out" =~ :\ ([0-9]+)\ change ]] && n="${BASH_REMATCH[1]}"
  f="$ANFS_SOURCES_HOME/$new"
  if [[ -n "$(git -C "$f" status --porcelain -- "$GITSRC_OWN_LIST" 2>/dev/null)" ]]; then
    hint="; its list changed: commit $GITSRC_OWN_LIST in $new"
  fi
  echo "anfs: renamed the source '$old' to '$new'${n:+ ($n changes, nothing removed)}$hint" >&2
}

# The `user` source, if this host has one, renamed to its name. 1 (nothing changed) when it gives
# no name, or the name is another source's, saying so and what to do; 0 otherwise.
anfs_src_user_migrate() {
  local new r why=""
  gitsrc_collect
  gitsrc_user_target || return 0
  new="$REPLY"
  if [[ -z "$new" ]] || ! gitsrc_own_alias_ok "$new"; then
    _gitsrc_err "the source 'user' needs a name of its own (there is no 'user' alias) and its repo gives none${new:+ ($new cannot be one)}: rename it yourself: anfs src rename user <alias>"
    return 1
  fi
  _rn_env user "$new"
  _rn_check
  if (( ${#RN_REFUSE[@]} > 0 )); then
    for r in "${RN_REFUSE[@]}"; do why+="${why:+; }$r"; done
    _gitsrc_err "the source 'user' is to be renamed '$new', its name (there is no 'user' alias), but $why. Nothing changed: rename it yourself: anfs src rename user <alias>"
    return 1
  fi
  anfs_src_rename_auto user "$new" || return 1
  # its own list may still name it `user` (when your list is not a link into it)
  _gitsrc_own_rekey "$ANFS_SOURCES_HOME/$new" user "$new"
  gitsrc_collect
}
