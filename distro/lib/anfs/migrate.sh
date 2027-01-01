#!/usr/bin/env bash
# anfs: `anfs migrate`, the host's data moved to where the paths register (lib/anfs/paths) puts it
# (anfs-384f5, planet: every resource a person names under its organisation, organizations/<org>/
# <kind>/, tools/<tool> a tool's own files only). One step per tool, each the keeper of its own data
# and records; core runs them in order and then puts right what names the old places, for every
# tool at once. No compatibility link is left (nothing is in production): what still names an old
# place is rewritten, or said.
#
# A STEP is a package's declaration (package.yml meta: migrate; core names no tool, anfs-k61py):
#
#   meta:
#     migrate: {order: 10, run: [wsm, __migrate]}
#
# order its place (core's own passes run after every step); run its argv: the first word a tool on
# PATH, or a path from ~/ (an extension's script: ~/.local/lib/agm.d/<package>/migrate). The packages'
# declarations are ppm's (`ppm list --meta migrate --json`, read live from each package.yml);
# _ANFS_MIGRATE_DECLARED (that JSON) stands in for them (a test).
#
# A step is called `<run> [-n] [--check]`, stdin /dev/null, with
#   _ANFS_MIGRATE_MAP   a file of the directories moved, "<old> TAB <new>" a line: a step appends
#                      each one it moves (anfs_migrate_move does), -n too (the plan's file, so a
#                      later step's plan sees an earlier one's moves); a later step reads it to
#                      rewrite its records (anfs_migrate_rewrite) and core's passes read it all
#   _ANFS_MIGRATE_DRY   true under -n
# --check changes nothing: exit 75 when something of its own runs that the move would break, each
# on stderr as "stop: <what> (<command>)"; 0 when nothing does. Otherwise it moves its data (-n: says
# what it would), rewrites its own records, and prints a line per change (anfs_item: <thing> <verb>
# <detail>). Exit 0 done or nothing to do, 75 refused (something runs), 1 failed (said). A second run
# finds nothing at the old places and does nothing.
#
# THE RUN (anfs_migrate_run): every step's --check, and core's (an anfs service running), first: one
# refusal stops the run before anything moves, with every stop said. The checks and steps run the
# new code before the relink below: a tool whose library is still flat is given its package's
# (ANFS_<TOOL>_LIB_HOME) for them. Then the steps in order, then core's passes over the whole map:
#   links    every link under ~/.local (the sources' checkouts, .git and node_modules not entered),
#            ~/.config, the home's other dot directories three deep and its own links: an absolute
#            one naming an old place names the new; a relative one that no longer resolves (it, or
#            what it names, moved) is made again, relative, to the new place (a space's links to
#            the sources, a library's link into a space)
#   repos    each worktree's .git file and each clone's .git/worktrees/*/gitdir naming an old place
#            (a job's worktrees of a clone in a space: both ends move), rewritten
#   files    the text files naming an old place: anfs's settings and records (~/.config/anfs,
#            ~/.local/state/anfs, but the event log and the logs: history keeps the old names), the
#            services' units (launchd's io.anfs.*.plist, systemd's anfs units)
#   relink   the tools' libraries (anfs-3bcqh, weasel): each installed ~/.local/lib/<tool> whose
#            package now ships it at .local/lib/anfs/tools/<tool> goes, and the package's links are
#            made again (`ppm install -r -c -s -y`: links only, no hook, no software, its claims
#            kept), so ppm's records name the new place and its remove and implode take it
#   names    the renamed variables (anfs-5q0ek, pug; lib/anfs/renames.tsv): each *.local.env's old names
#            rewritten to the new (a name now internal, or gone, said and left); the environment,
#            the shell's and tmux's files and the person's own sources reported, never edited
# then `anfs validate` (its layout rows: nothing left at an old place). The map of a run that moved
# anything is kept, $ANFS_STATE_HOME/migrate/<epoch>.tsv.
#
# NEVER MOVED (ANFS_MIGRATE_NEVER, the register's roots named below): what a service's units name and
# a migration must never change under it. A step's move of such a root, of a place inside it or of a
# directory holding it is refused (anfs_migrate_move: 1, said); a link naming a place inside it is
# never made again, a unit naming it never rewritten; `anfs path update` refuses to move it. The
# updater's copy of its program (lib.updater, anfs-3zpg1) is the one: an upgrade's runner, which a
# move or a merge of anfs must never change while it runs.
#
# Functions only, the bash floor. Needs paths.sh, log.sh; link.sh and files.sh are sourced here.
[[ -z "${_ANFS_MIGRATE_SH:-}" ]] || return 0
_ANFS_MIGRATE_SH=1
ANFS_MIGRATE_NEVER=(lib.updater)
declare -F _anfs_link_text >/dev/null || source "${BASH_SOURCE[0]%/*}/link.sh"

# --- For a step -----------------------------------------------------------------------------------

# 0 when directory <dir> holds nothing but a file manager's litter, or nothing: Finder's .DS_Store
# (the one name the library skips anywhere), and on macOS its AppleDouble ._<name> files (elsewhere
# a ._ file is a file). An old place holding only that is empty: moved from, it goes with its litter.
# Usage: anfs_migrate_empty <dir>
anfs_migrate_empty() {
  local e b
  [[ -d "$1" && ! -L "$1" ]] || return 1
  [[ -n "${_ANFS_MIGRATE_OS:-}" ]] || _ANFS_MIGRATE_OS=$(uname -s 2>/dev/null || echo unknown)
  for e in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    [[ -e "$e" || -L "$e" ]] || continue
    [[ -f "$e" && ! -L "$e" ]] || return 1
    b="${e##*/}"
    [[ "$b" == .DS_Store ]] && continue
    [[ "$b" == ._?* && "$_ANFS_MIGRATE_OS" == Darwin ]] && continue
    return 1
  done
  return 0
}

# Remove directory <dir> when it is empty but for litter (anfs_migrate_empty), the litter with it;
# 1 when anything else is there (it stays). Each <dir> in turn.
# Usage: anfs_migrate_rmdir <dir>...
anfs_migrate_rmdir() {
  local rc=0
  while (( $# > 1 )); do anfs_migrate_rmdir "$1" || rc=1; shift; done
  (( $# )) || return "$rc"
  local e
  anfs_migrate_empty "$1" || return 1
  for e in "$1"/.DS_Store "$1"/._?*; do [[ -f "$e" && ! -L "$e" ]] && rm -f -- "$e"; done
  rmdir -- "$1" 2>/dev/null && return "$rc"
  return 1
}

# 0 under -n (_ANFS_MIGRATE_DRY, or CLI_OPT[dry-run])
anfs_migrate_dry() { [[ "${_ANFS_MIGRATE_DRY:-${CLI_OPT[dry-run]:-false}}" == true ]]; }

# 0 when <path> is a never-moved root's directory (ANFS_MIGRATE_NEVER), inside one or (but with
# inside) holds one; REPLY that root's id. Usage: anfs_migrate_never <path> [inside]
anfs_migrate_never() {
  local p="${1%/}" id d
  for id in "${ANFS_MIGRATE_NEVER[@]}"; do
    anfs_root "$id" || continue
    d="${REPLY%/}"
    if [[ "$p" == "$d" || "$p" == "$d"/* ]] || [[ "${2:-}" != inside && "$d" == "$p"/* ]]; then REPLY="$id"; return 0; fi
  done
  REPLY=""
  return 1
}

# Move directory <old> to <new> (its parents made), and append it to the map. Nothing at <old>: 0,
# nothing said (done before). <new> there and not empty: refused, 1. -n: said, the map appended,
# nothing moved. <what> says what it is (its spaces, a job's worktrees).
# Usage: anfs_migrate_move <old> <new> [what]
anfs_migrate_move() {
  local old="${1%/}" new="${2%/}" what="${3:-}"
  [[ -e "$old" || -L "$old" ]] || return 0
  [[ "$old" != "$new" ]] || return 0
  local p
  for p in "$old" "$new"; do
    anfs_migrate_never "$p" || continue
    anfs_item "$(anfs_display "$old")" refused "$(anfs_display "$p") is or holds $REPLY, which anfs migrate never moves (its service's units name it)"
    return 1
  done
  if [[ -e "$new" || -L "$new" ]]; then
    if anfs_migrate_empty "$new"; then
      anfs_migrate_dry || anfs_migrate_rmdir "$new" || { anfs_item "$(anfs_display "$old")" failed "could not use $(anfs_display "$new")"; return 1; }
    else
      anfs_item "$(anfs_display "$old")" refused "$(anfs_display "$new") is there already: move one into the other first"
      return 1
    fi
  fi
  if anfs_migrate_dry; then
    anfs_item "$(anfs_display "$old")" move "-> $(anfs_display "$new")${what:+ ($what)}"
  else
    mkdir -p -- "${new%/*}" && mv -- "$old" "$new" ||
      { anfs_item "$(anfs_display "$old")" failed "could not move it to $(anfs_display "$new")"; return 1; }
    anfs_item "$(anfs_display "$old")" moved "-> $(anfs_display "$new")${what:+ ($what)}"
    # the parent left empty, or holding only litter (spaces/<org> moved: spaces/), goes
    anfs_migrate_rmdir "${old%/*}" || true
  fi
  _anfs_migrate_map_add "$old" "$new"
}

# Record a move in the map, in both spellings when the parent's canonical path differs (a link
# above the home: /tmp and /private/tmp)
_anfs_migrate_map_add() {
  local old="$1" new="$2" co cn
  [[ -n "${_ANFS_MIGRATE_MAP:-}" ]] || return 0
  printf '%s\t%s\n' "$old" "$new" >> "$_ANFS_MIGRATE_MAP"
  co=$(cd -P -- "${old%/*}" 2>/dev/null && pwd -P) || co=""
  [[ -n "$co" ]] || co=$(cd -P -- "${new%/*}" 2>/dev/null && pwd -P) || co=""
  cn=$(cd -P -- "${new%/*}" 2>/dev/null && pwd -P) || cn=""
  if [[ -n "$co" && -n "$cn" && "$co/${old##*/}" != "$old" ]]; then
    printf '%s\t%s\n' "$co/${old##*/}" "$cn/${new##*/}" >> "$_ANFS_MIGRATE_MAP"
  fi
}

# The new place of a path the map moved (itself or a parent of it), into REPLY; 1 (REPLY the path)
# when no move covers it. The longest old place wins.
# Usage: anfs_migrate_mapped <path>
anfs_migrate_mapped() {
  local p="$1" o n best="" bn=""
  REPLY="$p"
  [[ -n "${_ANFS_MIGRATE_MAP:-}" && -f "$_ANFS_MIGRATE_MAP" ]] || return 1
  while IFS=$'\t' read -r o n; do
    [[ -n "$o" ]] || continue
    if [[ "$p" == "$o" || "$p" == "$o"/* ]] && (( ${#o} > ${#best} )); then best="$o" bn="$n"; fi
  done < "$_ANFS_MIGRATE_MAP"
  [[ -n "$best" ]] || return 1
  REPLY="$bn${p#"$best"}"
}

# The old place of a path now at a new one (the map read backwards), into REPLY; 1 for none
_anfs_migrate_unmapped() {
  local p="$1" o n best="" bo=""
  REPLY="$p"
  [[ -n "${_ANFS_MIGRATE_MAP:-}" && -f "$_ANFS_MIGRATE_MAP" ]] || return 1
  while IFS=$'\t' read -r o n; do
    [[ -n "$n" ]] || continue
    if [[ "$p" == "$n" || "$p" == "$n"/* ]] && (( ${#n} > ${#best} )); then best="$n" bo="$o"; fi
  done < "$_ANFS_MIGRATE_MAP"
  [[ -n "$best" ]] || return 1
  REPLY="$bo${p#"$best"}"
}

# Rewrite every path in text file <file> that the map moved (an old place, whole or as a parent:
# followed by /, a quote, a space, : , ; < ) ] } or the line's end) to its new place, the longest
# first; true when that changes it. Written atomically, its mode kept; -n: nothing written. A file
# that is no text (a NUL in it) is left.
# Usage: anfs_migrate_rewrite <file>
anfs_migrate_rewrite() {
  local f="$1" tmp mode
  [[ -f "$f" && -n "${_ANFS_MIGRATE_MAP:-}" && -s "$_ANFS_MIGRATE_MAP" ]] || return 1
  grep -qI '' "$f" 2>/dev/null || return 1
  _anfs_migrate_hit "$f" || return 1
  anfs_migrate_dry && return 0
  tmp="$f.migrate.$$"
  mode=$(stat -c %a -- "$f" 2>/dev/null || stat -f %Lp -- "$f" 2>/dev/null || echo 644)
  _ANFS_MIGRATE_MAP="$_ANFS_MIGRATE_MAP" perl -e '
    open(my $m, "<", $ENV{_ANFS_MIGRATE_MAP}) or die;
    my @p; while (<$m>) { chomp; my ($o, $n) = split /\t/; push @p, [$o, $n] if length $o; }
    @p = sort { length($b->[0]) <=> length($a->[0]) } @p;
    local $/; my $t = <STDIN>;
    my $alt = join "|", map { quotemeta $_->[0] } @p;
    my %to = map { $_->[0] => $_->[1] } @p;
    $t =~ s{($alt)(?=[/"\x27\s:;<,)\]\}]|\z)}{$to{$1}}g if @p;
    print $t;' < "$f" > "$tmp" && chmod "$mode" "$tmp" && mv -f -- "$tmp" "$f" || { rm -f -- "$tmp"; return 1; }
  return 0
}

# 0 when <file> names an old place of the map
_anfs_migrate_hit() {
  local o n
  while IFS=$'\t' read -r o n; do
    [[ -n "$o" ]] || continue
    grep -qF -- "$o" "$1" 2>/dev/null && return 0
  done < "$_ANFS_MIGRATE_MAP"
  return 1
}

# --- The run --------------------------------------------------------------------------------------

# The declared steps, in order, "<order> TAB <package> TAB <argv as JSON>" a line
_anfs_migrate_steps() {
  local json
  if [[ -n "${_ANFS_MIGRATE_DECLARED+x}" ]]; then json="$_ANFS_MIGRATE_DECLARED"
  else
    anfs_tool_bin ppm
    [[ -x "$REPLY" ]] || return 0
    json=$(ANFS_LOG=off ANFS_JSON= "$REPLY" list --meta migrate --json </dev/null 2>/dev/null) || return 0
  fi
  [[ "$json" == *[![:space:]]* && "$json" != "[]" ]] || return 0
  printf '%s' "$json" | jq -r '.[] | select(.status == null or .status == "installed" or .status == "outdated")
    | (.value | if type == "string" then (try fromjson catch .) else . end) as $v
    | select(($v | type) == "object" and (($v.run // []) | length) > 0)
    | [(($v.order // 50) | tostring), .package, ($v.run | tojson)] | @tsv' 2>/dev/null | sort -n -k1,1 -s
}

# A step's argv (JSON) into the array _ANFS_MIGRATE_ARGV: ~/ the home's, else the package root's
# (anfs_home_path); 1 when its first word is no executable here
_anfs_migrate_argv() {
  local w
  _ANFS_MIGRATE_ARGV=()
  while IFS= read -r w; do
    if [[ "$w" == "~/"* ]]; then anfs_home_path "${w#\~/}" || true; w="$REPLY"; fi
    _ANFS_MIGRATE_ARGV+=("$w")
  done < <(printf '%s' "$1" | jq -r '.[]')
  (( ${#_ANFS_MIGRATE_ARGV[@]} )) || return 1
  w="${_ANFS_MIGRATE_ARGV[0]}"
  if [[ "$w" == */* ]]; then [[ -x "$w" ]] || return 1
  else
    anfs_tool_bin "$w"
    if [[ -x "$REPLY" ]]; then _ANFS_MIGRATE_ARGV[0]="$REPLY"; else command -v "$w" >/dev/null 2>&1 || return 1; fi
  fi
}

# anfs's own check: no service of anfs's runs (they read the spaces and the jobs; anfs service
# list's running ones), each said as a stop. _ANFS_MIGRATE_SERVICES (names, space-separated) stands in
# for the service list (a test)
_anfs_migrate_check_core() {
  local s rc=0 how
  local -a up=() hows=()
  if [[ -n "${_ANFS_MIGRATE_SERVICES+x}" ]]; then
    for s in $_ANFS_MIGRATE_SERVICES; do up+=("$s") hows+=("launchctl bootout gui/\$(id -u)/io.anfs.$s"); done
  else
    declare -F anfs_service_units >/dev/null || source "$_ANFS_LIB_DIR/service.sh" 2>/dev/null || true
    if declare -F anfs_service_units >/dev/null; then
      local -A _mspec=()
      anfs_service_units
      for s in "${ANFS_SVCS[@]}"; do
        _mspec=()
        anfs_service_spec "$s" _mspec || continue
        [[ "${_mspec[kind]}" != timer ]] || continue
        anfs_service_state _mspec
        [[ "$REPLY" == running* ]] || continue
        up+=("$s")
        if [[ "$(anfs_service_os)" == macos ]]; then hows+=("launchctl bootout gui/\$(id -u)/${_mspec[label]}")
        else hows+=("systemctl --user stop ${_mspec[unit]}")
        fi
      done
    fi
  fi
  for s in "${up[@]}"; do
    echo "stop: the service $s (${hows[0]}; anfs service restart $s after)" >&2
    hows=("${hows[@]:1}")
    rc=75
  done
  # a root the register has no more, moved by this machine (machine.yml's paths:): its content is
  # not where the steps look
  local f="${_ANFS_MACHINE_FILE:-$ANFS_CONFIG_HOME/machine.yml}"
  if [[ -f "$f" ]] && grep -Eq '^[[:space:]]+(data\.spaces|data\.jobs|cache\.jobs):' "$f"; then
    echo "stop: $(anfs_display "$f")'s paths: moves a root there is no more (data.spaces, data.jobs, cache.jobs): move it back first (anfs path update <root>= with the anfs before planet)" >&2
    rc=75
  fi
  return "$rc"
}

# Usage: anfs_migrate_run   (CLI_OPT[dry-run]: -n)
anfs_migrate_run() {
  local dry=${CLI_OPT[dry-run]:-false} line order pkg argv rc=0 st map refused=0 failed=0 tmpd
  local -a steps=()
  while IFS= read -r line; do [[ -n "$line" ]] && steps+=("$line"); done < <(_anfs_migrate_steps)
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/anfs-migrate.XXXXXX") || anfs_fail 73 "could not make a temp directory"
  map="$tmpd/map.tsv"
  : > "$map"
  export _ANFS_MIGRATE_MAP="$map" _ANFS_MIGRATE_DRY="$dry"
  $dry && echo "Plan for anfs migrate; nothing is changed (-n):"
  # the steps run the new code, whose tools look for their libraries where the relink (after them)
  # puts them: until then each still flat is named for them, ANFS_<TOOL>_LIB_HOME its package's
  local -a libvars=()
  local e t dir v
  while IFS=$'\t' read -r e pkg t dir; do
    [[ -n "$e" ]] || continue
    v="${t^^}"; v="ANFS_${v//-/_}_LIB_HOME"
    export "$v=$dir"; libvars+=("$v")
  done < <(_anfs_migrate_flat_libs)
  # every check first: one refusal stops the run before anything moves
  _anfs_migrate_check_core || refused=1
  for line in "${steps[@]}"; do
    IFS=$'\t' read -r order pkg argv <<< "$line"
    if ! _anfs_migrate_argv "$argv"; then
      anfs_warn "$pkg's migrate step ($argv) is not here: skipped"
      continue
    fi
    st=0
    "${_ANFS_MIGRATE_ARGV[@]}" --check </dev/null || st=$?
    case "$st" in
      0) ;;
      75) refused=1 ;;
      *) anfs_warn "$pkg's migrate check failed (exit $st)"; refused=1 ;;
    esac
  done
  if (( refused )); then
    (( ${#libvars[@]} == 0 )) || unset "${libvars[@]}"
    rm -rf -- "$tmpd"
    anfs_fail 75 "anfs migrate refused: stop what runs (above), then run it again; nothing was moved"
  fi
  for line in "${steps[@]}"; do
    IFS=$'\t' read -r order pkg argv <<< "$line"
    _anfs_migrate_argv "$argv" || continue
    st=0
    if $dry; then "${_ANFS_MIGRATE_ARGV[@]}" -n </dev/null || st=$?
    else "${_ANFS_MIGRATE_ARGV[@]}" </dev/null || st=$?
    fi
    (( st == 0 )) || { anfs_warn "$pkg's migrate step failed (exit $st): run anfs migrate again once it is put right"; failed=1; }
  done
  (( ${#libvars[@]} == 0 )) || unset "${libvars[@]}"
  _anfs_migrate_relink || failed=1
  _anfs_migrate_names || failed=1
  _anfs_migrate_links || failed=1
  _anfs_migrate_repos || failed=1
  _anfs_migrate_files || failed=1
  if ! $dry && [[ -s "$map" ]]; then
    mkdir -p -- "$ANFS_STATE_HOME/migrate" && cp -- "$map" "$ANFS_STATE_HOME/migrate/$(date +%s).tsv" || true
  fi
  if $dry; then
    [[ -s "$map" ]] || echo "Nothing to move: this host's data is where the paths register puts it"
    echo "Nothing is changed (-n)"
    rm -rf -- "$tmpd"
    return "$failed"
  fi
  rm -rf -- "$tmpd"
  (( failed == 0 )) || anfs_fail 1 "anfs migrate did not finish: put right what is said above, then run it again"
  return 0
}

# --- Core's passes ------------------------------------------------------------------------------

# The tools' libraries still flat in ~/.local/lib: "<link> TAB <org>/<package> TAB <tool> TAB
# <dir>" a line, each an entry there (a directory link, or a directory of per-file links) into a
# source's packages/<package>/home/.local/lib/<tool> whose package now ships <dir>,
# .local/lib/anfs/tools/<tool>
_anfs_migrate_flat_libs() {
  local e t target pkgdir rel org base
  for e in "$_ANFS_LIB_LOCAL"/*; do
    t="${e##*/}"
    [[ "$t" != *.d && "$t" != anfs-git-hooks && "$t" != anfs ]] || continue
    target="" base="$_ANFS_LIB_LOCAL"
    if [[ -L "$e" ]]; then target=$(readlink -- "$e")
    elif [[ -d "$e" ]]; then
      # a directory of per-file links (a package without a directory link): each relative to it
      local f
      for f in "$e"/*; do [[ -L "$f" ]] && { target=$(readlink -- "$f"); target="${target%/*}" base="$e"; break; }; done
    fi
    [[ "$target" == */packages/*/home/.local/lib/"$t" ]] || continue
    pkgdir="${target%/home/.local/lib/$t}"
    [[ "$pkgdir" == /* ]] || pkgdir="$base/$pkgdir"
    [[ -d "$pkgdir/home/.local/lib/anfs/tools/$t" ]] || continue
    # packages/<package> in <org>/<label>: the organisation is two above packages/
    rel=$(cd -P -- "$pkgdir/../../.." 2>/dev/null && pwd -P) || continue
    org="${rel##*/}"
    printf '%s\t%s/%s\t%s\t%s\n' "$e" "$org" "${pkgdir##*/}" "$t" "$pkgdir/home/.local/lib/anfs/tools/$t"
  done
}

# relink: the tools' libraries to ~/.local/lib/anfs/tools/<tool> (anfs-3bcqh)
_anfs_migrate_relink() {
  local e pkg t rc=0
  local -a pkgs=()
  # a library link of long ago (~/.local/lib/anfs into core's checkout) would take the new links
  # into the checkout: it goes first
  if [[ -L "$_ANFS_LIB_LOCAL/anfs" ]]; then
    if anfs_migrate_dry; then anfs_item "$(anfs_display "$_ANFS_LIB_LOCAL/anfs")" remove "an old library link: ~/.local/lib/anfs is the libraries' directory now"
    else rm -f -- "$_ANFS_LIB_LOCAL/anfs" && anfs_item "$(anfs_display "$_ANFS_LIB_LOCAL/anfs")" removed "an old library link" || rc=1
    fi
  fi
  while IFS=$'\t' read -r e pkg t _; do
    [[ -n "$e" ]] || continue
    anfs_path_reply tool lib "tool=$t" || return 70
    anfs_item "$(anfs_display "$e")" "$(anfs_migrate_dry && echo relink || echo relinked)" "-> $(anfs_display "$REPLY") ($pkg)"
    [[ " ${pkgs[*]} " == *" $pkg "* ]] || pkgs+=("$pkg")
  done < <(_anfs_migrate_flat_libs)
  (( ${#pkgs[@]} )) || return "$rc"
  anfs_migrate_dry && { anfs_info "relink: ppm install -r -c -s -y ${pkgs[*]}"; return "$rc"; }
  ppm install -r -c -s -y "${pkgs[@]}" </dev/null >&2 || { anfs_warn "relink: ppm install -r ${pkgs[*]} failed"; rc=1; }
  return "$rc"
}

# The renames maps into _ANFS_RN_NEW[old]=new ("-" gone), once: core's (lib/anfs/renames.tsv) and each
# package's own, ~/.local/lib/anfs.d/<package>/renames.tsv (core names no package's variable)
_anfs_migrate_renames_load() {
  [[ -z "${_ANFS_RN_LOADED:-}" ]] || return 0
  declare -gA _ANFS_RN_NEW=()
  local o n f
  local -a files=("${BASH_SOURCE[0]%/*}/renames.tsv")
  while IFS= read -r f; do [[ -f "$f/renames.tsv" ]] && files+=("$f/renames.tsv"); done < <(anfs_lib_ext anfs)
  # and every source's, installed or not yet: a package's new file is linked only by its next
  # install, after the run that needs it (a migrate's -n, its names pass)
  for f in "${_ANFS_SOURCES_DIR:-/nonexistent}"/*/*/packages/*/home/.local/lib/anfs.d/*/renames.tsv; do
    [[ -f "$f" ]] && files+=("$f")
  done
  for f in "${files[@]}"; do
    while IFS=$'\t' read -r o n _; do
      [[ -n "$o" && "$o" != \#* ]] || continue
      _ANFS_RN_NEW[$o]="$n"
    done < "$f"
  done
  _ANFS_RN_LOADED=1
}

# What old name <old> is now, a line's text, into REPLY
_anfs_migrate_rn_says() {
  local n="${_ANFS_RN_NEW[$1]}"
  case "$n" in
    -) REPLY="$1: gone" ;;
    _*) REPLY="$1: internal now ($n), never set by hand" ;;
    *) REPLY="$1 -> $n" ;;
  esac
}

# The old names in text file <file>, one a line (a word: not part of a longer name)
_anfs_migrate_rn_find() {
  local w
  [[ -f "$1" ]] || return 0
  grep -ohE '[A-Za-z_][A-Za-z0-9_]*' -- "$1" 2>/dev/null | sort -u | while IFS= read -r w; do
    [[ -n "${_ANFS_RN_NEW[$w]+x}" ]] && printf '%s\n' "$w"
  done
}

# names: the renamed variables (anfs-5q0ek)
_anfs_migrate_names() {
  local f w tmp mode rc=0 n x d org
  local -a olds=() parts=() files=() sed=() e=()
  _anfs_migrate_renames_load
  # the settings files: rewritten (a public name), said (internal or gone: the person's to remove)
  files=("$ANFS_CONFIG_HOME/anfs.local.env")
  for f in "$ANFS_CONFIG_HOME"/tools/*/*.local.env; do files+=("$f"); done
  for f in "${files[@]}"; do
    [[ -f "$f" && ! -L "$f" ]] || continue
    mapfile -t olds < <(_anfs_migrate_rn_find "$f")
    (( ${#olds[@]} )) || continue
    parts=() sed=()
    for w in "${olds[@]}"; do
      _anfs_migrate_rn_says "$w"; parts+=("$REPLY")
      case "${_ANFS_RN_NEW[$w]}" in -|_*) ;; *) sed+=("s/(^|[^A-Za-z0-9_])$w([^A-Za-z0-9_]|\$)/\\1${_ANFS_RN_NEW[$w]}\\2/g") ;; esac
    done
    if anfs_migrate_dry || (( ${#sed[@]} == 0 )); then
      anfs_item "$(anfs_display "$f")" "$( (( ${#sed[@]} )) && { anfs_migrate_dry && echo rewrite || echo rewritten; } || echo said)" "$(IFS=';'; echo "${parts[*]}" | sed 's/;/; /g')"
      continue
    fi
    tmp="$f.migrate.$$"
    mode=$(stat -f %Lp -- "$f" 2>/dev/null || stat -c %a -- "$f" 2>/dev/null) || mode=600
    e=()
    for x in "${sed[@]}"; do e+=(-e "$x"); done
    if sed -E "${e[@]}" -- "$f" > "$tmp" && chmod -- "$mode" "$tmp" && mv -f -- "$tmp" "$f"; then
      anfs_item "$(anfs_display "$f")" rewritten "$(IFS=';'; echo "${parts[*]}" | sed 's/;/; /g')"
    else
      rm -f -- "$tmp"; anfs_item "$(anfs_display "$f")" failed "could not rewrite it"; rc=1
    fi
  done
  # the environment, the shell's and tmux's files: said, never edited
  olds=()
  while IFS= read -r w; do [[ -n "${_ANFS_RN_NEW[$w]+x}" ]] && olds+=("$w"); done < <(compgen -e)
  if (( ${#olds[@]} )); then
    parts=(); for w in "${olds[@]}"; do _anfs_migrate_rn_says "$w"; parts+=("$REPLY"); done
    anfs_item environment said "${#olds[@]} old name$( (( ${#olds[@]} == 1 )) || echo s) set: $(IFS=';'; echo "${parts[*]}" | sed 's/;/; /g') (where it is exported: change it, then open a new shell)"
  fi
  for f in "$HOME"/.zshenv "$HOME"/.zprofile "$HOME"/.zshrc "$HOME"/.bashrc "$HOME"/.bash_profile "$HOME"/.profile \
    "$HOME"/.tmux.conf "${XDG_CONFIG_HOME:-$HOME/.config}"/tmux/tmux.conf; do
    [[ -f "$f" ]] || continue
    mapfile -t olds < <(_anfs_migrate_rn_find "$f")
    (( ${#olds[@]} )) || continue
    anfs_item "$(anfs_display "$f")" said "old names: ${olds[*]} (yours to change)"
  done
  # the person's own sources (every organisation's but anfs's): the files naming an old name, said
  for d in "${_ANFS_SOURCES_DIR:-/nonexistent}"/*/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}" org="${d%/*}" org="${org##*/}"
    [[ "$org" != anfs ]] || continue
    n=$(git -C "$d" grep -lwF -f <(printf '%s\n' "${!_ANFS_RN_NEW[@]}") 2>/dev/null | wc -l | tr -d ' ') || n=0
    (( n )) && anfs_item "$(anfs_display "$d")" said "$n file$( (( n == 1 )) || echo s) name an old variable (yours to change: anfs validate names each one set)"
  done
  return "$rc"
}

# The links a move may have to make again, one a line (rename.sh's places: ~/.local without the
# sources' checkouts, .git and node_modules; ~/.config; the home's other dot directories three deep;
# its own links)
_anfs_migrate_candidates() {
  local -a places=() shallow=() p
  local src="${_ANFS_SOURCES_DIR:-}" csrc=""
  [[ -z "$src" ]] || csrc=$(cd -P -- "$src" 2>/dev/null && pwd -P) || csrc="$src"
  for p in "$HOME/.local" "$HOME/.config"; do [[ -d "$p" ]] && places+=("$p"); done
  if (( ${#places[@]} )); then
    find -P "${places[@]}" \( -name .git -o -name node_modules -o -path "${src:-/nonexistent}" -o -path "${csrc:-/nonexistent}" \) -prune \
      -o -type l -print 2>/dev/null
  fi
  for p in "$HOME"/.[!.]* "$HOME"/..?*; do
    [[ -d "$p" && ! -L "$p" && "$p" != "$HOME/.local" && "$p" != "$HOME/.config" ]] && shallow+=("$p")
  done
  if (( ${#shallow[@]} )); then
    find -P "${shallow[@]}" -maxdepth 3 \( -name .git -o -name node_modules \) -prune -o -type l -print 2>/dev/null
  fi
  find -P "$HOME" -mindepth 1 -maxdepth 1 -type l -print 2>/dev/null
  return 0
}

# A path made plain, lexically (no . or .., no //), into REPLY
_anfs_migrate_norm() {
  local p="$1" part out=""
  local -a parts=() keep=()
  IFS=/ read -ra parts <<< "$p"
  for part in "${parts[@]}"; do
    case "$part" in
      ""|.) ;;
      ..) (( ${#keep[@]} )) && unset 'keep[${#keep[@]}-1]' ;;
      *) keep+=("$part") ;;
    esac
  done
  for part in "${keep[@]}"; do out+="/$part"; done
  REPLY="${out:-/}"
}

_anfs_migrate_links() {
  local l t dir odir ndir tgt new n=0 bad=0 dry=false
  anfs_migrate_dry && dry=true
  [[ -s "$_ANFS_MIGRATE_MAP" ]] || return 0
  while IFS= read -r l; do
    [[ -L "$l" ]] || continue
    t=$(readlink -- "$l") || continue
    dir="${l%/*}"
    # a link into a never-moved root (~/.local/bin/anfs-updater) names what never moves
    if [[ "$t" == /* ]]; then _anfs_migrate_norm "$t"; else _anfs_migrate_norm "$dir/$t"; fi
    ! anfs_migrate_never "$REPLY" inside || continue
    if [[ "$t" == /* ]]; then
      _anfs_migrate_norm "$t"
      anfs_migrate_mapped "$REPLY" || continue
      new="$REPLY"
      n=$((n + 1))
      $dry || ln -sfn -- "$new" "$l" || { bad=$((bad + 1)); anfs_warn "could not make $(anfs_display "$l") again"; }
      continue
    fi
    # relative: its directory before the move and after it (a real run finds it after: the map
    # read backwards; -n before), what it named then, and that place once moved
    if $dry; then
      odir="$dir"; anfs_migrate_mapped "$dir"; ndir="$REPLY"
    else
      ndir="$dir"; _anfs_migrate_unmapped "$dir"; odir="$REPLY"
    fi
    _anfs_migrate_norm "$odir/$t"
    anfs_migrate_mapped "$REPLY"; tgt="$REPLY"
    _anfs_link_text "$ndir" "$tgt"
    [[ "$_ANFS_P" != "$t" ]] || continue
    # a link that named nothing before names nothing now: left as it is
    $dry || [[ -e "$tgt" || -L "$tgt" ]] || continue
    n=$((n + 1))
    $dry || ln -sfn -- "$_ANFS_P" "$l" || { bad=$((bad + 1)); anfs_warn "could not make $(anfs_display "$l") again"; }
  done < <(_anfs_migrate_candidates | awk '!seen[$0]++')
  if (( n )); then
    if $dry; then anfs_item "links" relink "$n link$( ((n == 1)) || echo s) naming a moved place, or moved away from what it names"
    else anfs_item "links" relinked "$((n - bad)) link$( ((n - bad == 1)) || echo s) naming a moved place, or moved away from what it names"
    fi
  fi
  (( bad == 0 ))
}

# Each git worktree's .git file and each clone's worktrees' gitdir files that name an old place
_anfs_migrate_repos() {
  local f n=0 bad=0 root
  [[ -s "$_ANFS_MIGRATE_MAP" ]] || return 0
  local -a roots=()
  for root in "$ANFS_DATA_HOME" "$ANFS_CACHE_HOME"; do [[ -d "$root" ]] && roots+=("$root"); done
  (( ${#roots[@]} )) || return 0
  while IFS= read -r f; do
    [[ -f "$f" ]] || continue
    if anfs_migrate_rewrite "$f"; then n=$((n + 1)); fi
  done < <(find -P "${roots[@]}" \( -name node_modules \) -prune -o \
      \( -path '*/.git/worktrees/*/gitdir' -o \( -name .git -type f \) \) -print 2>/dev/null)
  # the files as they are once moved: a -n run reads them at their old places, a real run already
  # at the new (the find above saw them there)
  if (( n )); then
    if anfs_migrate_dry; then anfs_item "git worktrees" rewrite "$n .git and gitdir file$( ((n == 1)) || echo s) naming a moved place"
    else anfs_item "git worktrees" rewritten "$n .git and gitdir file$( ((n == 1)) || echo s) naming a moved place"
    fi
  fi
  (( bad == 0 ))
}

# anfs's settings and records, and the services' units, naming an old place
_anfs_migrate_files() {
  local f n=0
  local -a places=() units=()
  [[ -s "$_ANFS_MIGRATE_MAP" ]] || return 0
  for f in "$ANFS_CONFIG_HOME" "$ANFS_STATE_HOME"; do [[ -d "$f" ]] && places+=("$f"); done
  local -a never=()
  local id
  for id in "${ANFS_MIGRATE_NEVER[@]}"; do anfs_root "$id" && never+=("${REPLY%/}"); done
  for f in "$HOME"/Library/LaunchAgents/io.anfs.*.plist "$XDG_CONFIG_HOME"/systemd/user/anfs*.service \
      "$XDG_CONFIG_HOME"/systemd/user/io.anfs.*.service; do
    [[ -f "$f" && ! -L "$f" ]] || continue
    # a unit naming a never-moved root is its program's own (anfs-updater's): never rewritten
    for id in "${never[@]}"; do grep -qF -- "$id" "$f" 2>/dev/null && continue 2; done
    units+=("$f")
  done
  while IFS= read -r f; do
    anfs_migrate_rewrite "$f" || continue
    n=$((n + 1))
    if anfs_migrate_dry; then anfs_item "$(anfs_display "$f")" rewrite "the moved places it names"
    else anfs_item "$(anfs_display "$f")" rewritten "the moved places it names"
    fi
  done < <(
    if (( ${#places[@]} )); then
      # the event log and the logs are history; a secrets file (.env) is never read; a link is the
      # file of a package (its source's), never this host's to rewrite
      find -P "${places[@]}" \( -name events -o -name logs -o -name '*.log' -o -name '*.jsonl' -o -name .env \
        -o -name '*.migrate.*' \) -prune -o -type f -size -2M -print 2>/dev/null
    fi
    printf '%s\n' "${units[@]}")
  return 0
}

# --- validate's rows: nothing left at an old place ------------------------------------------------

# `anfs installation validate`'s layout rows (anfs-384f5): a resource a person names is under its
# organisation, tools/<tool> holds a tool's own files only. fail: the old roots holding anything
# (data's spaces/ and jobs/), and under data's or cache's tools/<tool>/ a directory named as an
# instance kind (the kinds with a path: spaces, jobs, machines, images, containers) or a part of one
# (volumes, snapshots, keys): `anfs migrate` moves them. warn: a directory there named as another
# kind, or a resource no kind keeps (sources, services, apps): legacy, the person's to remove.
# fail too: a tool's library left flat in ~/.local/lib (anfs-3bcqh).
# Usage: anfs_migrate_layout_rows
anfs_migrate_layout_rows() {
  local d k t base bad=0
  local -A inst=() other=()
  anfs_kinds_load 2>/dev/null || true
  # an instance kind's name, its tool: the tool whose own directory may not keep it (a directory of
  # that name under another tool's is that tool's own: a flasher's downloaded OS images)
  for k in "${ANFS_KINDS[@]}"; do
    if [[ -n "${ANFS_KIND_PATH[$k]:-}" && "${ANFS_KIND_PATH[$k]}" != organization ]]; then inst[$k]="${ANFS_KIND_TOOL[$k]:-}"
    elif [[ "${ANFS_KIND_CLASS[$k]:-}" == resource ]]; then other[$k]=1
    fi
  done
  # the instance kinds whether or not their package is installed here, and their parts
  for k in spaces:wsm jobs:agm machines:pmm images:pmm snapshots:pmm keys:pmm containers:pcm volumes:pcm; do
    inst[${k%%:*}]="${k#*:}"
  done
  for k in sources services apps; do [[ -n "${inst[$k]:-}" ]] || other[$k]=1; done
  for d in "$ANFS_DATA_HOME/spaces" "$ANFS_DATA_HOME/jobs"; do
    [[ -d "$d" ]] && ! anfs_migrate_empty "$d" || continue
    anfs_finding "$(anfs_display "$d")" layout fail "an old place, not empty: what an organisation runs is under organizations/<org>/" fix="anfs migrate"
    bad=1
  done
  if [[ -d "$ANFS_CACHE_HOME/jobs" ]] && ! anfs_migrate_empty "$ANFS_CACHE_HOME/jobs"; then
    n=$(ls -A -- "$ANFS_CACHE_HOME/jobs" | grep -v -x -e '\.DS_Store' -e '\._.*' | wc -l | tr -d ' ')
    anfs_finding "$(anfs_display "$ANFS_CACHE_HOME/jobs")" layout warn "an old place: $n job scratch director$( ((n == 1)) && echo y || echo ies) no job has (a cache: remove them)"
  fi
  for base in "$ANFS_DATA_HOME" "$ANFS_CACHE_HOME"; do
    for d in "$base"/tools/*/*/; do
      [[ -d "$d" ]] || continue
      d="${d%/}" k="${d##*/}" t="${d%/*}" t="${t##*/}"
      if [[ -n "${inst[$k]:-}" ]]; then
        [[ "$t" == "${inst[$k]}" ]] || continue
        anfs_finding "$(anfs_display "$d")" layout fail "a resource under tools/: its instances are under organizations/<org>/ (images: the cache's images/)" fix="anfs migrate"
        bad=1
      elif [[ -n "${other[$k]:-}" ]]; then
        anfs_finding "$(anfs_display "$d")" layout warn "a resource under tools/ that no kind keeps there: legacy, remove it when its content is checked"
      fi
    done
  done
  # a tool's library flat in ~/.local/lib (anfs-3bcqh): ~/.local/lib/anfs/tools/<tool> now
  local e pkg
  while IFS=$'\t' read -r e pkg t; do
    [[ -n "$e" ]] || continue
    anfs_finding "$(anfs_display "$e")" layout fail "$pkg's library flat in ~/.local/lib: it is in ~/.local/lib/anfs/tools/ now" fix="anfs migrate"
    bad=1
  done < <(_anfs_migrate_flat_libs)
  (( bad )) || anfs_finding "layout" layout ok "every resource under its organisation; tools/ a tool's own files; the tools' libraries under ~/.local/lib/anfs"
}
