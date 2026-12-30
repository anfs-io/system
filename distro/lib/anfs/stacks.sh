#!/usr/bin/env bash
# anfs: stacks — manifests of resources, applied to a target (units/stacks)
#
# A stack is stacks/<name>/stack.yml in a source, resolved like any resource (<org>/<name>, or a
# bare name through the priority order):
#
#   version: 0.2.0
#   description: ...
#   stacks: [lgat/base]               # installed first; its own organisation or a lower-priority one (ppm's rule)
#   packages: [anfs/ruby]            # each key a resource directory, its value a list of
#   skills: [lgat/rails-conventions]  # <org>/<name> (any psm address: owner/repo[:skill]); an entry may be a one-key map with status:
#   containers: [{ anfs/ui: { status: running } }]  # running|stopped (machines too)
#   machines: []
#
# No spaces: (dropped by units/machines/08, unused): a space is installed with `wsm install`.
#
# The order is anfs's, not the manifest's: the stacks depended on (depth-first, each once), then
# STACK_KINDS. Each kind is installed by its tool, once, with all of that kind's resources.
#
# The record, $ANFS_STATE_HOME/stacks/<org>/<name>.yml, is what stm remove reads: every resource
# the install touched and which stack brought it in. Packages and skills are claimed in their
# tool's own record (by: stack:<org>/<name>, lib/anfs/record.sh): install passes
# `--by stack:<id> --if-missing` to ppm (psm: --by; it has no --if-missing, installing again only
# puts links back), remove passes `--by stack:<id>` so they let go of that claim, and the tool
# removes what nobody else asks for. The tools are stack-blind: stack:<id> is a label anfs makes
# and they store. For the other kinds (containers, machines: their tools take no claims) the record
# says whether it was there before (before: true is never removed, and neither is what another
# record holds). A record written before claims (no claims: true) is migrated once
# (_stack_migrate): its packages' and skills' before: become the tools' claims.
#
# Requires paths.sh, sources.sh, resolve.sh and yq; table.sh for the lists. Functions only.

# Lines of fields with empty ones in them are joined by this, not a tab (read folds tabs)
_STACK_US=$'\x1f'
ANFS_STACKS_STATE="$ANFS_STATE_HOME/stacks"

# --- the kinds a stack holds ---------------------------------------------------------------------

# The kinds a stack may hold (anfs-k61py: stm names none above core): core's packages (ppm's), then
# every kind of the kinds register (lib/anfs/kinds.sh) whose declaration has stack:, in the
# register's order. A declaration's stack: (its package.yml, meta.kinds[]):
#   claims: true      its tool records who asked: install and remove --by stack:<id>
#   build: true       installed by a --build too
#   status: {<value>: <verb>}   the status: values an entry may have, and the tool's verb for each
#   supported: [<word>...]      the tool's check whose 69 says this machine cannot run the kind
#   have: <yq>        reads `<tool> list --json` as "<resource> TAB <state>" lines
# STACK_KINDS, STACK_BUILD_KINDS, STACK_CLAIM_KINDS (space-separated, in order) and STACK_K_*[kind]
# are set on first use (stack_kinds_load); a stack's packages can declare a kind their tool is not
# installed yet for (_stack_kinds_pending).
STACK_KINDS="" STACK_BUILD_KINDS="" STACK_CLAIM_KINDS=""
declare -gA STACK_K_CLAIMS=() STACK_K_BUILD=() STACK_K_STATUS=() STACK_K_SUPPORTED=() STACK_K_HAVE=()
_STACK_KINDS_LOADED=""
stack_kinds_load() {
  [[ -z "$_STACK_KINDS_LOADED" ]] || return 0
  _STACK_KINDS_LOADED=1
  local k
  anfs_kinds_load
  # packages: ppm's, core's own
  STACK_KINDS=packages STACK_BUILD_KINDS=packages STACK_CLAIM_KINDS=packages
  STACK_K_CLAIMS[packages]=true STACK_K_BUILD[packages]=true STACK_K_STATUS[packages]="" STACK_K_SUPPORTED[packages]=""
  STACK_K_HAVE[packages]='.[] | select(.status != null) | .package + "\tinstalled"'
  for k in "${ANFS_KINDS[@]}"; do
    [[ "$k" != packages && "${ANFS_KIND_CLASS[$k]}" == resource && -n "${ANFS_KIND_STACK[$k]:-}" ]] || continue
    _stack_kind_fields "$k" || continue
    STACK_KINDS+=" $k"
    [[ "${STACK_K_BUILD[$k]}" != true ]] || STACK_BUILD_KINDS+=" $k"
    [[ "${STACK_K_CLAIMS[$k]}" != true ]] || STACK_CLAIM_KINDS+=" $k"
  done
}
# Read again (a kind declared since: _stack_kinds_pending)
stack_kinds_reload() { _STACK_KINDS_LOADED=""; stack_kinds_load; }

# Kind <k>'s stack: fields into STACK_K_*; 1 when they do not read
_stack_kind_fields() {
  local k="$1" out c b st su h
  out=$(B="${ANFS_KIND_STACK[$k]}" yq -n -r 'strenv(B) | @base64d | from_json | (
    ((.claims // false) | tostring), ((.build // false) | tostring),
    ((.status // {}) | to_entries | map(.key + "=" + .value) | join(" ")),
    ((.supported // []) | join(" ")), (.have // ""))' 2>/dev/null) || return 1
  { IFS= read -r c; IFS= read -r b; IFS= read -r st; IFS= read -r su; IFS= read -r h; } <<< "$out"
  [[ -n "$h" ]] || return 1
  STACK_K_CLAIMS[$k]="$c" STACK_K_BUILD[$k]="$b" STACK_K_STATUS[$k]="$st" STACK_K_SUPPORTED[$k]="$su" STACK_K_HAVE[$k]="$h"
}

_stack_claims() { stack_kinds_load; [[ " $STACK_CLAIM_KINDS " == *" $1 "* ]]; }
_stack_is_kind() { stack_kinds_load; [[ " $STACK_KINDS " == *" $1 "* ]]; }

# The tool that installs a kind
stack_tool() {
  _stack_is_kind "$1" || return 1
  echo "${ANFS_KIND_TOOL[$1]}"
}

# The package that declares kind <k> (what installs its tool), into REPLY: its address, else the
# tool's name
_stack_kind_package() {
  REPLY="${ANFS_KIND_PACKAGE[$1]:-}"
  [[ "$REPLY" == */* ]] || REPLY="${ANFS_KIND_TOOL[$1]:-$1}"
}

# The kinds the stacks resolved name that the register does not know: declared by the packages
# they install (a tool a stack brings, not installed yet: its kind is its package.yml's). Then
# every resource's kind and status is checked (64: an unknown key, a status its kind does not take)
_stack_kinds_pending() {
  local q k r s line missing="" dir
  stack_kinds_load
  for q in "${STACK_ORDER[@]}"; do
    while IFS="$_STACK_US" read -r k r s; do
      [[ -n "$k" ]] || continue
      _stack_is_kind "$k" || [[ " $missing " == *" $k "* ]] || missing+=" $k"
    done <<< "${STACK_RES[$q]}"
  done
  if [[ -n "$missing" ]]; then
    local pkgs="" found
    for q in "${STACK_ORDER[@]}"; do
      while IFS="$_STACK_US" read -r k r s; do
        [[ "$k" != packages || -z "$r" ]] || pkgs+="$r"$'\n'
      done <<< "${STACK_RES[$q]}"
    done
    # each package's directory, the packages' sources read in a subshell (the stacks' are kept),
    # and its meta.kinds as ppm gives it (ppm list --all --meta kinds: every package's that
    # declares one, with its directory), matched by directory
    found=$(_ANFS_RESOLVE_MARKER=package.yml _ANFS_NAME_NEST=false; anfs_sources packages >/dev/null 2>&1
      while IFS= read -r r; do
        [[ -n "$r" ]] || continue
        dir=$(anfs_find packages "$r" 0 2>/dev/null) || continue
        dir="${dir%%$'\n'*}" dir="${dir##*$'\t'}"
        dir=$(cd -P -- "$dir" 2>/dev/null && pwd) && printf '%s\t%s\n' "$r" "$dir"
      done <<< "$pkgs")
    if [[ -n "$found" && -x "${_ANFS_DISTRO_BIN:-}/ppm" ]]; then
      local json v
      local -A kinds_of=()
      json=$(ANFS_LOG=off ANFS_JSON= "$_ANFS_DISTRO_BIN/ppm" list --all --meta kinds --json </dev/null 2>/dev/null) || json="[]"
      while IFS=$'\t' read -r dir v; do
        [[ -z "$dir" ]] || kinds_of[$dir]="$v"
      done < <(printf '%s' "$json" | yq -p json -r '.[] | select(.dir != null and .value != null) | .dir + "\t" + .value' 2>/dev/null)
      while IFS=$'\t' read -r r dir; do
        [[ -n "$r" && -n "${kinds_of[$dir]:-}" ]] || continue
        anfs_kinds_declare_json "$r" "${kinds_of[$dir]}" || true
      done <<< "$found"
    fi
    stack_kinds_reload
  fi
  local vals v
  for q in "${STACK_ORDER[@]}"; do
    while IFS="$_STACK_US" read -r k r s; do
      [[ -n "$k" ]] || continue
      _stack_is_kind "$k" ||
        _stack_fail 64 "stack $q: unknown key '$k' (stack.yml takes version, description, stacks, ${STACK_KINDS// /, })"
      [[ -n "$s" ]] || continue
      [[ -n "${STACK_K_STATUS[$k]}" ]] || _stack_fail 64 "stack $q: $k: $r: $k take no status"
      vals=""
      for v in ${STACK_K_STATUS[$k]}; do vals+="${vals:+ or }${v%%=*}"; done
      [[ " ${STACK_K_STATUS[$k]} " == *" $s="* ]] || _stack_fail 64 "stack $q: $k: $r: status '$s' ($vals)"
    done <<< "${STACK_RES[$q]}"
  done
}

# The executable of a kind's tool (stack_tool), printed: anfs_tool_bin's
stack_bin() {
  local t
  t=$(stack_tool "$1") || return 1
  anfs_tool_bin "$t"
  printf '%s\n' "$REPLY"
}

_stack_fail() {
  ! declare -F anfs_fail >/dev/null || anfs_fail "$@"
  echo "${CLI_TOOL:-stm}: ${*:2}" >&2
  exit "$1"
}

# --- the manifest --------------------------------------------------------------------------------

# Read and check <dir>/stack.yml of stack <q>: STACK_VERSION[q], STACK_DESC[q], STACK_RES[q]
# ("kind<TAB>resource<TAB>status" lines, kind order kept as written) and STACK_NEEDS[q] (the
# stacks: entries). Unknown keys, bad entries and statuses are 64.
declare -gA STACK_VERSION=() STACK_DESC=() STACK_RES=() STACK_NEEDS=() STACK_DIR=() STACK_DEPS=()
_stack_load() {
  local q="$1" dir="$2" file="$2/stack.yml" key line t name vtag status extra n
  [[ -f "$file" ]] || _stack_fail 1 "stack $q has no stack.yml ($(anfs_display "$dir"))"
  # yq missing is not the file's fault (anfs-5if9): the shape check below would read it as one
  command -v yq >/dev/null 2>&1 || _stack_fail 69 "yq is required (not on PATH: anfs/system installs it with Homebrew; is Homebrew's bin on your PATH?)"
  [[ "$(yq -r 'tag' "$file" 2>/dev/null)" == '!!map' ]] || _stack_fail 64 "stack $q: stack.yml is not a map"
  STACK_DIR[$q]="$dir"
  STACK_VERSION[$q]=$(yq -r '.version // ""' "$file")
  STACK_DESC[$q]=$(yq -r '.description // ""' "$file")
  STACK_RES[$q]="" STACK_NEEDS[$q]=""
  for key in $(yq -r 'keys | .[]' "$file"); do
    case "$key" in
      version|description) continue ;;
      stacks) ;;
      spaces) _stack_fail 64 "stack $q: spaces: is no longer a stack's (a space is installed with wsm install)" ;;
      # a kind: checked once the stacks are resolved (_stack_kinds_pending: a stack's packages
      # may declare it)
      *) [[ "$key" =~ ^[a-z][a-z0-9-]*$ ]] ||
           _stack_fail 64 "stack $q: unknown key '$key' (stack.yml takes version, description, stacks and the kinds of resources)" ;;
    esac
    t=$(K="$key" yq -r '.[strenv(K)] | tag' "$file")
    # a key that is no kind known yet, and no list: no kind at all
    [[ "$key" == stacks || "$t" == '!!seq' || "$t" == '!!null' ]] || _stack_is_kind "$key" ||
      _stack_fail 64 "stack $q: unknown key '$key' (stack.yml takes version, description, stacks, ${STACK_KINDS// /, })"
    [[ "$t" != '!!null' ]] || continue
    [[ "$t" == '!!seq' ]] || _stack_fail 64 "stack $q: $key is not a list"
    while IFS= read -r line; do
      [[ -n "$line" ]] || continue
      IFS=$'\t' read -r t n name vtag status extra <<< "$line"
      [[ "$status" != "~" ]] || status=""
      case "$t" in
        S) name="$n" status="" ;;
        M)
          [[ "$n" == 1 ]] || _stack_fail 64 "stack $q: $key: an entry is a name or a one-key map"
          [[ "$vtag" == '!!null' || "$vtag" == '!!map' ]] ||
            _stack_fail 64 "stack $q: $key: $name: its value is a map ({ status: ... })"
          extra="${extra//status/}" extra="${extra//,/}"
          [[ -z "$extra" ]] || _stack_fail 64 "stack $q: $key: $name: only status: is allowed"
          ;;
        *) _stack_fail 64 "stack $q: $key: an entry is a name or a one-key map" ;;
      esac
      [[ -n "$name" ]] || _stack_fail 64 "stack $q: $key: an empty entry"
      # a status: checked against its kind's (_stack_kinds_pending)
      if [[ "$key" == stacks ]]; then
        [[ -z "$status" ]] || _stack_fail 64 "stack $q: stacks: $name: stacks take no status"
        STACK_NEEDS[$q]+="$name"$'\n'
      else
        STACK_RES[$q]+="$key$_STACK_US$name$_STACK_US$status"$'\n'
      fi
    done < <(K="$key" yq -r '.[strenv(K)][] | ((select(tag == "!!str") | "S\t" + .) // (select(tag == "!!map") | "M\t" + (length | tostring) + "\t" + (to_entries | .[0] | .key + "\t" + (.value | tag) + "\t" + ((.value | select(tag == "!!map") | .status // "~") | tostring) + "\t" + ((.value | select(tag == "!!map") | keys | join(",")) // ""))) // ("X\t" + tag))' "$file")
  done
}

# --- resolving ------------------------------------------------------------------------------------

# The highest-priority stack <spec> names at or below source index <min>: "index<TAB>source<TAB>dir"
# into REPLY; false when there is none. <own>, the dependent's index, is resolve.sh's: its
# organisation's sources are one namespace with it, above <min> too (ppm's rule). Call anfs_sources
# stacks first.
stack_find() {
  local m
  m=$(anfs_find stacks "$1" "${2:-0}" "${3:--1}") || return 1
  REPLY="${m%%$'\n'*}"
}

# Resolve <spec>... with what they depend on, depth-first, each once, dependencies first:
# STACK_ORDER (<org>/<name>), STACK_TOP (the qualified names asked for), STACK_DEPS[q] (q's direct
# dependencies, qualified). A cycle is 1, naming the chain.
stack_resolve() {
  STACK_ORDER=() STACK_TOP=()
  declare -gA _STACK_DONE=() _STACK_ON=()
  # the source lists are YAML: without yq no stack is found, which is not the stack's fault
  command -v yq >/dev/null 2>&1 || _stack_fail 69 "yq is required (not on PATH: anfs/system installs it with Homebrew; is Homebrew's bin on your PATH?)"
  anfs_sources stacks
  local spec
  for spec in "$@"; do
    _stack_visit "$spec" 0 ""
    STACK_TOP+=("$_STACK_LAST")
  done
  _stack_kinds_pending
}

_stack_visit() {
  local spec="$1" min="$2" chain="$3" own="${4:--1}" idx src dir q need
  if ! stack_find "$spec" "$min" "$own"; then
    [[ -z "$chain" ]] || _stack_fail 1 "stack '$spec' not found (needed by ${chain##* -> }: a stack depends on its own organisation's sources or a lower-priority one)"
    _stack_fail 1 "stack '$spec' not found (stm list)"
  fi
  IFS=$'\t' read -r idx src dir <<< "$REPLY"
  _anfs_split "$spec"
  q="$src/$_ANFS_NAME"
  [[ -z "${_STACK_ON[$q]:-}" ]] || _stack_fail 1 "circular stack dependency: ${chain#* -> } -> $q"
  if [[ -n "${_STACK_DONE[$q]:-}" ]]; then _STACK_LAST="$q"; return 0; fi
  _STACK_ON[$q]=1
  _stack_load "$q" "$dir"
  STACK_DEPS[$q]=""
  while IFS= read -r need; do
    [[ -n "$need" ]] || continue
    _stack_visit "$need" "$idx" "$chain -> $q" "$idx"
    STACK_DEPS[$q]+="$_STACK_LAST "
  done <<< "${STACK_NEEDS[$q]}"
  unset '_STACK_ON[$q]'
  _STACK_DONE[$q]=1
  STACK_ORDER+=("$q")
  _STACK_LAST="$q"
}

# <q> and every stack it depends on, space-separated
_stack_closure_set() {
  local q="$1" d
  local -A seen=()
  local -a todo=("$q")
  while [[ ${#todo[@]} -gt 0 ]]; do
    q="${todo[0]}" todo=("${todo[@]:1}")
    [[ -z "${seen[$q]:-}" ]] || continue
    seen[$q]=1
    for d in ${STACK_DEPS[$q]:-}; do todo+=("$d"); done
  done
  echo " ${!seen[*]} "
}

# The resources of the stacks <q>... bring in (each with what it depends on), in install order:
# kind by STACK_KINDS, then as the stacks were resolved. One "kind resource status from" line
# each (joined by $_STACK_US); a resource two stacks name is the first one's.
stack_resources() {
  local set="" q kind line k r s
  for q in "$@"; do set+="$(_stack_closure_set "$q")"; done
  local -A seen=()
  for kind in $STACK_KINDS; do
    for q in "${STACK_ORDER[@]}"; do
      [[ "$set" == *" $q "* ]] || continue
      while IFS="$_STACK_US" read -r k r s; do
        [[ "$k" == "$kind" && -z "${seen[$k|$r]:-}" ]] || continue
        seen[$k|$r]=1
        printf '%s\n' "$k$_STACK_US$r$_STACK_US$s$_STACK_US$q"
      done <<< "${STACK_RES[$q]}"
    done
  done
}

# --- what is there: the tools' lists, read with --json -------------------------------------------

# STACK_HAVE[kind] holds "resource<TAB>actual" lines for what the kind's tool has installed. A tool
# that is not installed has nothing. STACK_GONE_PACKAGES: the installed packages no source has any
# more (ppm's gone), one per line. The tools' lists run at once, side by side (each is a second or
# so: anfs-jk1v0), then are read in the order given.
declare -gA STACK_HAVE=()
STACK_GONE_PACKAGES=""
stack_have_load() {
  local kind bin json tmp
  local -a run=() pids=()
  stack_kinds_load
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/anfs-have.XXXXXX") || tmp=""
  for kind in "$@"; do
    bin="$(stack_bin "$kind")"
    STACK_HAVE[$kind]=""
    [[ "$kind" != packages ]] || STACK_GONE_PACKAGES=""
    [[ -x "$bin" ]] || continue
    run+=("$kind")
    if [[ -n "$tmp" ]]; then
      _stack_have_list "$kind" "$bin" > "$tmp/$kind" 2>/dev/null &
      pids+=("$!")
    fi
  done
  [[ ${#pids[@]} -eq 0 ]] || wait "${pids[@]}" || true
  for kind in "${run[@]}"; do
    if [[ -n "$tmp" ]]; then json=$(< "$tmp/$kind")
    else json=$(_stack_have_list "$kind" "$(stack_bin "$kind")" 2>/dev/null) || json=""
    fi
    # what its declaration's have: reads of the tool's list (packages: ppm's, and the gone ones)
    [[ -z "${STACK_K_HAVE[$kind]:-}" ]] ||
      STACK_HAVE[$kind]=$(yq -p json -o yaml -r "${STACK_K_HAVE[$kind]}" <<< "$json" 2>/dev/null) || true
    [[ "$kind" != packages ]] ||
      STACK_GONE_PACKAGES=$(yq -p json -o yaml -r '.[] | select(.status == "gone") | .package' <<< "$json" 2>/dev/null) || true
  done
  [[ -z "$tmp" ]] || rm -rf -- "$tmp"
}

# A kind's tool's list, --json, on stdout (empty when it fails). Usage: _stack_have_list <kind> <bin>
_stack_have_list() {
  case "$1" in
    packages) "$2" list --status=installed,outdated,gone --json </dev/null || true ;;
    *) "$2" list --json </dev/null || true ;;
  esac
}

# The kinds the installed stacks' records hold, in STACK_KINDS' order, space-separated, into REPLY
_stack_record_kinds() {
  local -a files=("$ANFS_STACKS_STATE"/*/*.yml)
  local have k
  stack_kinds_load
  REPLY=""
  [[ -f "${files[0]}" ]] || return 0
  have=" $(yq -N -r '.resources[]?.kind' "${files[@]}" 2>/dev/null | tr '\n' ' ') "
  for k in $STACK_KINDS; do [[ "$have" != *" $k "* ]] || REPLY+="${REPLY:+ }$k"; done
}

# The actual state of <resource> of <kind> into REPLY (a bare name matches any source's); false
# when it is not there. After stack_have_load.
stack_actual() {
  local kind="$1" want="$2" r a
  while IFS=$'\t' read -r r a; do
    [[ -n "$r" && -n "$a" ]] || continue
    if [[ "$r" == "$want" || "$r" == */"$want" ]]; then REPLY="$a"; return 0; fi
  done <<< "${STACK_HAVE[$kind]:-}"
  REPLY=""
  return 1
}

# --- a stack core renamed ------------------------------------------------------------------------

# The stacks core renamed: <org>/<old> -> <org>/<new> (anfs-mku3m: the stack anfs/agents is
# anfs/bus, the person, 2026-12-24). stack.yml takes no key for it (an older stm refuses a key it
# does not know, so a stub stack would break it), so the renames are here, core's own stacks only.
declare -gA STACK_RENAMED=([anfs/agents]=anfs/bus)

# An installed stack by its old name becomes the new one's, nothing installed or removed and no
# hook run: its record moves (stacks/<org>/<new>.yml, stack: and every from: the new name), every
# other record's from:, and the claims on what it installed (ppm's trackers' and psm's skills'
# by: stack:<old>; psm's by psm, `psm __reclaim`, first, so that a psm run holding its record
# leaves the whole rename to the next run). A line each (renamed); both installed is said and
# left. Run by stm before an install or a remove and by ppm upgrade's tidy (stm __tidy), under
# ppm's run lock.
stack_tidy_renamed() {
  local old new of nf f n s=0 psm rc out
  for old in "${!STACK_RENAMED[@]}"; do
    new="${STACK_RENAMED[$old]}" of="$ANFS_STACKS_STATE/$old.yml" nf="$ANFS_STACKS_STATE/$new.yml"
    [[ -f "$of" ]] || continue
    if [[ -e "$nf" ]]; then
      anfs_item "$old" waits "the stack is $new now, and both are installed: stm remove $old"
      continue
    fi
    # ppm's records are ppm's (lib/ppm/installed.sh: its lock, its claims)
    declare -F ppm_lock >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh"
    ppm_lock || { anfs_item "$old" waits "ppm is running: its rename to $new is the next run's"; continue; }
    # psm's skills' claims, by psm (not installed: none)
    s=0
    anfs_tool_bin psm; psm="$REPLY"
    if [[ -x "$psm" ]]; then
      rc=0 s=$("$psm" __reclaim "stack:$old" "stack:$new" </dev/null) || rc=$?
      if (( rc != 0 )); then
        ppm_unlock
        if (( rc == 75 )); then anfs_item "$old" waits "psm is running: its rename to $new is the next run's"
        else anfs_item "$old" waits "psm __reclaim failed (exit $rc): its rename to $new is the next run's"
        fi
        continue
      fi
    fi
    export _STACK_RN_OLD="$old" _STACK_RN_NEW="$new"
    # its record, then every record's from:
    out=$(yq '.stack = strenv(_STACK_RN_NEW)' "$of") && anfs_record_write "$nf" "$out" && rm -f -- "$of"
    rmdir -- "${of%/*}" 2>/dev/null || true
    for f in "$ANFS_STACKS_STATE"/*/*.yml; do
      [[ -f "$f" ]] && grep -qF "\"$old\"" "$f" || continue
      out=$(yq '(.resources[]? | select(.from == strenv(_STACK_RN_OLD)) | .from) = strenv(_STACK_RN_NEW)' "$f") &&
        anfs_record_write "$f" "$out"
    done
    # the claims: ppm's records'
    ppm_claims_rename "stack:$old" "stack:$new"; n=$REPLY
    ppm_unlock
    anfs_item "$old" renamed "-> $new (the stack): its record, the claims of $n package$( ((n == 1)) || echo s) and $s skill$( ((s == 1)) || echo s)"
  done
  return 0
}

# --- the record -----------------------------------------------------------------------------------

stack_record_file() { echo "$ANFS_STACKS_STATE/$1.yml"; }

# A record's resources: "kind<TAB>resource<TAB>from<TAB>before" lines
stack_record_resources() {
  yq -r '.resources[]? | .kind + "\t" + .resource + "\t" + .from + "\t" + (.before | tostring)' "$1"
}

# Every record but those of <q>...: their resources' "kind|resource" keys, one per line, with the
# stack holding each
_stack_held_elsewhere() {
  local f q skip=" $* " k r
  for f in "$ANFS_STACKS_STATE"/*/*.yml; do
    [[ -f "$f" ]] || continue
    q="${f#"$ANFS_STACKS_STATE"/}" q="${q%.yml}"
    [[ "$skip" != *" $q "* ]] || continue
    while IFS=$'\t' read -r k r _ _; do
      [[ -n "$k" ]] && printf '%s|%s\t%s\n' "$k" "$r" "$q"
    done < <(stack_record_resources "$f")
  done
}

# The stack holding <key> ("kind|resource") in <held> (from _stack_held_elsewhere) into REPLY
_stack_holder() {
  local key value
  while IFS=$'\t' read -r key value; do
    if [[ "$key" == "$2" ]]; then REPLY="$value"; return 0; fi
  done <<< "$1"
  return 1
}

# Write the record of <q> from REC_LINES[q] ("kind<TAB>resource<TAB>from<TAB>before" lines)
declare -gA REC_LINES=() REC_BUILD=()
_stack_record_write() {
  local q="$1" file k r f b
  file=$(stack_record_file "$q")
  mkdir -p "$(dirname "$file")"
  {
    echo "stack: $q"
    echo "version: \"${STACK_VERSION[$q]:-}\""
    echo "installed_at: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "build: ${REC_BUILD[$q]:-false}"
    # packages and skills are claimed in their tools' records (by: stack:<q>): no before: for them
    echo "claims: true"
    echo "resources:"
    while IFS=$'\t' read -r k r f b; do
      [[ -n "$k" ]] || continue
      if _stack_claims "$k"; then printf '  - { kind: %s, resource: "%s", from: "%s" }\n' "$k" "$r" "$f"
      else printf '  - { kind: %s, resource: "%s", from: "%s", before: %s }\n' "$k" "$r" "$f" "$b"; fi
    done <<< "${REC_LINES[$q]:-}"
  } > "$file.tmp"
  mv "$file.tmp" "$file"
}

# Records written before claims (no claims: true), migrated once, before an install or a remove:
# each package and skill still there is claimed by the stack in its tool's record (--by). One
# that was there before the stack (before: true) keeps the person's claim (ppm: a tracker with no
# by: is manual; psm: manual added). One the stack installed itself (before: false) is the stack's
# alone (ppm: _PPM_MISSING_BY=none), so stm remove still removes it. Then the record is written
# again without before: for them. A claimed package no source has any more (ppm's gone: renamed,
# dropped) cannot be installed to claim it: it is skipped with a warning and the rest migrates
# (anfs-9q1t; its tracker stays as it is: `ppm list --status=gone`). A tool that fails leaves the
# record as it was (said; tried again next time).
_stack_migrate() {
  local f q k kk r fr b bin ok out loaded=false
  local -a mine=() theirs=() all=()
  stack_kinds_load
  for f in "$ANFS_STACKS_STATE"/*/*.yml; do
    [[ -f "$f" ]] || continue
    [[ "$(yq -r '.claims // false' "$f" 2>/dev/null)" != true ]] || continue
    q="${f#"$ANFS_STACKS_STATE"/}" q="${q%.yml}"
    $loaded || { stack_have_load $STACK_CLAIM_KINDS; loaded=true; }
    ok=true
    for k in $STACK_CLAIM_KINDS; do
      bin="$(stack_bin "$k")"
      mine=() theirs=() all=()
      while IFS=$'\t' read -r kk r fr b; do
        [[ "$kk" == "$k" ]] && stack_actual "$k" "$r" || continue
        if [[ "$k" == packages ]] && _stack_gone_package "$r"; then
          echo "${CLI_TOOL:-stm}: $q claims $r, which no source has any more: skipped (ppm list --status=gone; ppm remove $r when nothing needs it)" >&2
          continue
        fi
        all+=("$r")
        if [[ "$b" == true ]]; then theirs+=("$r"); else mine+=("$r"); fi
      done < <(stack_record_resources "$f")
      [[ ${#all[@]} -gt 0 ]] || continue
      [[ -x "$bin" ]] || { ok=false; continue; }
      echo "== $(stack_tool "$k"): $q's claims, from its record's before: (once) ${all[*]}" >&2
      case "$k" in
        packages)
          if [[ ${#mine[@]} -gt 0 ]]; then
            _PPM_MISSING_BY=none "$bin" install -y --by "stack:$q" --if-missing "${mine[@]}" </dev/null >&2 || ok=false
          fi
          if [[ ${#theirs[@]} -gt 0 ]]; then "$bin" install -y --by "stack:$q" --if-missing "${theirs[@]}" </dev/null >&2 || ok=false; fi
          ;;
        *)
          if [[ ${#theirs[@]} -gt 0 ]]; then "$bin" install -y "${theirs[@]}" </dev/null >&2 || ok=false; fi
          "$bin" install -y --by "stack:$q" "${all[@]}" </dev/null >&2 || ok=false
          # a record from before claims may have a bare `stack` claim (psm 0.2's): the named one
          # replaces it
          $ok && { "$bin" remove -y --by stack "${all[@]}" </dev/null >/dev/null || ok=false; }
          ;;
      esac
    done
    if ! $ok; then
      echo "${CLI_TOOL:-stm}: $q's record is not migrated yet (a tool failed or is missing); it is tried again next time" >&2
      continue
    fi
    out=$(CK=" $STACK_CLAIM_KINDS " yq '.claims = true | (.resources[] | select(strenv(CK) | contains(" " + .kind + " "))) |= del(.before)' "$f") &&
      printf '%s\n' "$out" > "$f.tmp" && mv "$f.tmp" "$f"
  done
}

# Whether package <r> (a bare name matches any source's) is installed and gone: no source has it
_stack_gone_package() {
  local g
  while IFS= read -r g; do
    [[ -n "$g" ]] || continue
    [[ "$g" == "$1" || "$g" == */"$1" ]] && return 0
  done <<< "$STACK_GONE_PACKAGES"
  return 1
}

# --- the commands --------------------------------------------------------------------------------

_stack_target() {
  [[ -z "${1:-}" || "$1" == host ]] ||
    _stack_fail 64 "-t $1: only host for now (container: and machine: targets are plan 04)"
}

# A container or a machine a stack's record holds that its manifest no longer declares (anfs/ui,
# which anfs/system 0.2.0 dropped: the base runs nothing, the person 2026-12-15) is let go of
# at the next install: left on the machine as it is, out of the record, so `stm remove` of the
# stack never removes it and a stack that declares it now holds it. Said, one line each. Packages
# and skills dropped from a manifest keep their claims (BACKLOG) while they are installed; one
# installed no more (a package renamed: ppm upgrade's tidy cleared it, no source
# has it; anfs-khyn run 8) leaves the record silently, nothing to let go of, so the stack reads
# installed, not partial. Rows: stack_resources' lines; REC_LINES and old (stack_install's) are
# changed in place. Reads STACK_HAVE (stack_have_load, done by then for the kinds the rows have).
_stack_let_go_dropped() {
  local q k r f b s line closure kept found kk rr ff
  for q in "${STACK_ORDER[@]}"; do
    [[ -n "${REC_LINES[$q]//$'\n'/}" ]] || continue
    closure=$(_stack_closure_set "$q")
    kept=""
    while IFS=$'\t' read -r k r f b; do
      [[ -n "$k" ]] || continue
      found=false
      for line in "$@"; do
        IFS="$_STACK_US" read -r kk rr s ff <<< "$line"
        [[ "$kk" == "$k" && "$rr" == "$r" && "$closure" == *" $ff "* ]] && { found=true; break; }
      done
      if ! $found && _stack_claims "$k"; then
        # its claim stays while it is installed; gone, it is dropped without a word
        if [[ -z "${STACK_HAVE[$k]+x}" || ! -x "$(stack_bin "$k")" ]] || stack_actual "$k" "$r"; then
          found=true
        else
          unset "old[$q|$k|$r]"
          continue
        fi
      fi
      if $found; then
        kept+="$k"$'\t'"$r"$'\t'"$f"$'\t'"$b"$'\n'
      else
        echo "${CLI_TOOL:-stm}: $q no longer has $k $r: left as it is, no longer $q's to remove" >&2
        unset "old[$q|$k|$r]"
      fi
    done <<< "${REC_LINES[$q]}"
    REC_LINES[$q]="$kept"
  done
}

# `stm install <stack>...`
stack_install() {
  local yes="$1" build="$2" target="$3" dry=${CLI_OPT[dry-run]:-false}
  shift 3
  _stack_target "$target"
  local spec
  anfs_sources stacks
  for spec in "$@"; do
    stack_find "$spec" && continue
    if [[ "${spec%/}" != */* && "$(gitsrc_index "${spec%/}")" != 9999 ]]; then
      _stack_fail 64 "'$spec' is a source, not a stack: did you mean anfs source install ${spec%/}"
    fi
  done
  stack_resolve "$@"
  $dry || _stack_migrate

  local kinds="$STACK_KINDS" line k r s f
  $build && kinds="$STACK_BUILD_KINDS"
  local -a rows=()
  mapfile -t rows < <(stack_resources "${STACK_TOP[@]}")

  # The tools the kinds need, before anything is installed. A tool the stacks' packages install
  # (anfs/pcm in system, which has containers) is checked again once the packages have run
  local -A need=() later=()
  for line in "${rows[@]}"; do
    IFS="$_STACK_US" read -r k r s f <<< "$line"
    [[ " $kinds " == *" $k "* ]] && need[$k]=1
  done
  for k in $STACK_KINDS; do
    [[ -n "${need[$k]:-}" ]] || continue
    [[ ! -x "$(stack_bin "$k")" ]] || continue
    if [[ -n "${need[packages]:-}" ]] && _stack_provides "$k" "${rows[@]}"; then
      later[$k]=1
      continue
    fi
    _stack_kind_package "$k"
    _stack_fail 69 "$(stack_tool "$k") is not installed, and the stack has $k (ppm install $REPLY)"
  done
  stack_have_load "${!need[@]}"

  # The plan
  local deps=() q
  for q in "${STACK_ORDER[@]}"; do [[ " ${STACK_TOP[*]} " == *" $q "* ]] || deps+=("$q"); done
  printf 'stm install %s%s%s:\n' "${STACK_TOP[*]}" "${deps[*]:+ (with ${deps[*]})}" "$($build && echo ', --build')"
  local -a there=()
  local -A todo=()
  for k in $STACK_KINDS; do
    [[ -n "${need[$k]:-}" ]] || continue
    local list=""
    for line in "${rows[@]}"; do
      IFS="$_STACK_US" read -r kk r s f <<< "$line"
      [[ "$kk" == "$k" ]] || continue
      if stack_actual "$k" "$r"; then there+=("$r"); else todo[$k]+="$r "; fi
      list+=" $r${s:+ ($s)}"
    done
    printf '  %-11s %s%s\n' "$k" "$(stack_tool "$k")" "$list"
  done
  [[ ${#there[@]} -eq 0 ]] || printf '  already installed: %s\n' "${there[*]}"
  # -n: the plan, then each tool's own plan where its install takes -n; nothing changed (no
  # record written, nothing installed)
  if $dry; then
    local bin
    local -a items
    for k in $STACK_KINDS; do
      [[ -n "${todo[$k]:-}" ]] || continue
      bin="$(stack_bin "$k")"
      if [[ ! -x "$bin" ]]; then echo "== $(stack_tool "$k"): not installed yet (the stack's packages bring it)"; continue; fi
      "$bin" help install 2>/dev/null </dev/null | grep -q -- '--dry-run' || continue
      read -ra items <<< "${todo[$k]}"
      echo "== $(stack_tool "$k") install -n ${items[*]}"
      "$bin" install -n "${items[@]}" </dev/null || true
    done
    echo "Nothing is changed (-n)"
    return 0
  fi
  # A stack is a group: the plan above is more than the names typed
  $yes || anfs_confirm "install changes this machine" "Install?"
  # Then a line per resource (units/cli/06's A): each tool runs quietly (-q), saying only what
  # failed; anfs says what each resource is now
  local -a names=()
  for line in "${rows[@]}"; do IFS="$_STACK_US" read -r k r s f <<< "$line"; names+=("$r"); done
  anfs_item_width "${names[@]}"
  STACK_DONE=0 STACK_FAILED=() STACK_SAID=() STACK_NEEDS_SUDO=false

  # The records: what each one held already (before is never flipped to false), and what was
  # there before this run and no stack's record holds
  declare -A old=()
  for q in "${STACK_ORDER[@]}"; do
    local file
    file=$(stack_record_file "$q")
    REC_LINES[$q]="" REC_BUILD[$q]=$build
    [[ -f "$file" ]] || continue
    REC_LINES[$q]=$(stack_record_resources "$file")$'\n'
    [[ "$(yq -r '.build' "$file")" == true ]] || REC_BUILD[$q]=false
    while IFS=$'\t' read -r k r f b; do [[ -n "$k" ]] && old[$q|$k|$r]=1; done <<< "${REC_LINES[$q]}"
  done
  _stack_let_go_dropped "${rows[@]}"
  # A resource any record holds (these stacks' too: anfs/system's anfs/ui, when the ui stack
  # takes it over) is anfs's, never "there before"
  local held_any
  held_any=$(_stack_held_elsewhere)
  local -A before=()
  for line in "${rows[@]}"; do
    IFS="$_STACK_US" read -r k r s f <<< "$line"
    before[$k|$r]=false
    if stack_actual "$k" "$r" && ! _stack_holder "$held_any" "$k|$r"; then before[$k|$r]=true; fi
  done

  local rc=0 closure
  local -a items
  local -A nostatus=()
  for k in $STACK_KINDS; do
    [[ -n "${need[$k]:-}" ]] || continue
    # Its tool came with the packages: what is there, now that it can be asked
    if [[ -n "${later[$k]:-}" ]]; then
      if [[ ! -x "$(stack_bin "$k")" ]]; then
        # Its package failed (ppm said why above: a whole run fails when its batched system or
        # brew packages do, a held dpkg lock on a fresh Debian host; anfs-khyn run 8): that is the
        # failure, not a tool missing
        local t fp=""
        t=$(stack_tool "$k")
        for r in "${STACK_FAILED[@]}"; do
          [[ "$r" == "$t" || "$r" == */"$t" ]] && { fp="$r"; break; }
        done
        [[ -z "$fp" ]] ||
          _stack_fail 1 "$t is not installed: $fp failed (said above), and ${STACK_TOP[*]} has $k; once that is fixed, run stm install ${STACK_TOP[*]} again"
        _stack_kind_package "$k"
        _stack_fail 69 "$t is still not installed after the packages, and the stack has $k (ppm install $REPLY)"
      fi
      stack_have_load "$k"
      todo[$k]=""
      for line in "${rows[@]}"; do
        IFS="$_STACK_US" read -r kk r s f <<< "$line"
        [[ "$kk" == "$k" ]] || continue
        before[$k|$r]=false
        if stack_actual "$k" "$r"; then
          _stack_holder "$held_any" "$k|$r" || before[$k|$r]=true
          continue
        fi
        todo[$k]+="$r "
      done
    fi
    read -ra items <<< "${todo[$k]:-}"
    # A kind this machine can't run (its declaration's supported: check is 69, and its tool says
    # why: containers on a Mac VM): not installed, no status, a warning; the rest goes on
    if _stack_unsupported "$k"; then
      local all="" up
      for line in "${rows[@]}"; do
        IFS="$_STACK_US" read -r kk r s f <<< "$line"
        [[ "$kk" == "$k" ]] || continue
        all+="$r "
        nostatus[$kk|$r]=1
      done
      up=" ${STACK_K_STATUS[$k]} " up="${up#* running=}" up="${up%% *}"
      [[ -n "$up" && "$up" != " "* ]] || up=install
      echo "${CLI_TOOL:-stm}: $k cannot run on this machine ($(stack_tool "$k") ${STACK_K_SUPPORTED[$k]} said why): on a host that can, $(stack_tool "$k") $up ${all% }" >&2
      items=()
    fi
    if _stack_claims "$k"; then
      # Each stack's record claims what it holds, there already or not: one run per stack, with
      # --by stack:<id> (--if-missing: what is installed is left as it is, and claimed)
      _stack_claim_kind "$k" "${rows[@]}" || rc=1
      local -a claimed=()
      for line in "${rows[@]}"; do
        IFS="$_STACK_US" read -r kk r s f <<< "$line"
        [[ "$kk" != "$k" ]] || claimed+=("$r")
      done
      _stack_report "$k" "${claimed[@]}"
    elif [[ ${#items[@]} -gt 0 ]]; then
      if ! _stack_install_kind "$k" "${items[@]}"; then
        rc=1
        # What failed to install gets no status: pcm install is pcm up already
        for r in "${items[@]}"; do nostatus[$k|$r]=1; done
      fi
      _stack_report "$k" "${items[@]}"
    fi
    # Recorded as the install goes, so a failed one leaves what it did
    for q in "${STACK_ORDER[@]}"; do
      closure=$(_stack_closure_set "$q")
      for line in "${rows[@]}"; do
        IFS="$_STACK_US" read -r kk r s f <<< "$line"
        [[ "$kk" == "$k" && "$closure" == *" $f "* && -z "${old[$q|$k|$r]:-}" ]] || continue
        REC_LINES[$q]+="$k"$'\t'"$r"$'\t'"$f"$'\t'"${before[$k|$r]}"$'\n'
        old[$q|$k|$r]=1
      done
      _stack_record_write "$q"
    done
    # A tool exited 77: a step needs sudo, and there is nobody here to give it (no terminal, no
    # SUDO_ASKPASS). The tool said what; nothing after it can work (the tools the packages bring),
    # so the install stops here with 77, which install.sh and a remote caller pass on (anfs-d29d)
    if $STACK_NEEDS_SUDO; then
      anfs_summary "Installed $STACK_DONE of $(( STACK_DONE + ${#STACK_FAILED[@]} )) resources of ${STACK_TOP[*]}"
      _stack_fail 77 "installing ${STACK_TOP[*]} needs sudo (said above): have an admin run that, or run stm install ${STACK_TOP[*]} in a terminal; then run it again"
    fi
  done

  if ! $build; then
    local -a st=()
    for line in "${rows[@]}"; do
      IFS="$_STACK_US" read -r k r s f <<< "$line"
      [[ -n "${nostatus[$k|$r]:-}" ]] || st+=("$line")
    done
    [[ ${#st[@]} -eq 0 ]] || _stack_apply_status "${st[@]}" || rc=1
  fi
  local n=$(( STACK_DONE + ${#STACK_FAILED[@]} ))
  if (( ${#STACK_FAILED[@]} > 0 )); then
    # A resource that failed fails the install, whatever its tool's exit said (anfs-p81v: a
    # pcm install that exited 0 with no container), so a provision step stops on it
    rc=1
    anfs_summary "Installed $STACK_DONE of $n resources of ${STACK_TOP[*]}"
    anfs_next "stm install -v ${STACK_TOP[*]}"
  elif (( n > 0 )); then
    anfs_summary "Installed ${STACK_TOP[*]}: $n resources"
  fi
  return $rc
}

# A resource's line, once: what it is now that its tool ran (installed, or present: there
# before; failed). Reads the tool's list again. Usage: _stack_report <kind> <resource>...
_stack_report() {
  local k="$1" r verb
  shift
  [[ $# -gt 0 ]] || return 0
  stack_have_load "$k"
  for r in "$@"; do
    [[ " ${STACK_SAID[*]-} " != *" $k|$r "* ]] || continue
    STACK_SAID+=("$k|$r")
    if stack_actual "$k" "$r"; then
      verb=installed
      [[ "${before[$k|$r]:-false}" != true ]] || verb=present
      anfs_item "$r" "$verb" "${k%s}"
      STACK_DONE=$((STACK_DONE + 1))
    else
      anfs_item "$r" failed "${k%s}"
      STACK_FAILED+=("$r")
    fi
  done
}

# Whether kind <k>'s tool says it can't run on this machine: its declaration's supported: check
# (pcm machine show) is 69 (its reason on stderr). No check, or anything else (an older
# tool's 64 for an unknown command included), is false: install then runs and fails as it would.
_stack_unsupported() {
  local rc=0
  local -a check
  [[ -n "${STACK_K_SUPPORTED[$1]:-}" ]] || return 1
  read -ra check <<< "${STACK_K_SUPPORTED[$1]}"
  anfs_tool_bin "$(stack_tool "$1")"
  "$REPLY" "${check[@]}" </dev/null >/dev/null || rc=$?
  [[ $rc -eq 69 ]]
}

# Whether the packages among <rows> install kind <k>'s tool: the package that declares it, or a
# package of its tool's name, from any source
_stack_provides() {
  local tool line k r s f pkg
  tool=$(stack_tool "$1") || return 1
  _stack_kind_package "$1"; pkg="$REPLY"
  shift
  for line in "$@"; do
    IFS="$_STACK_US" read -r k r s f <<< "$line"
    [[ "$k" == packages ]] || continue
    [[ "$r" == "$tool" || "$r" == */"$tool" || "$r" == "$pkg" || "$r" == "${pkg##*/}" ]] && return 0
  done
  return 1
}

_stack_install_kind() {
  local k="$1" bin
  shift
  bin="$(stack_bin "$k")"
  # -y: a stack may hold a whole source (source/), which each tool asks about; -q: only what
  # failed (anfs says a line per resource). 77 (a step needs sudo nobody can give here): noted
  local trc=0
  "$bin" -q install -y "$@" || trc=$?
  (( trc != 77 )) || STACK_NEEDS_SUDO=true
  return $trc
}

# Install kind <k> (packages, skills) of <rows> for each stack resolved, with the stack's claim
# (--by stack:<q>: ppm and psm record it in by:; ppm --if-missing leaves what is installed as it
# is), each stack's whole closure; what fails gets no
# status (nostatus, the caller's)
_stack_claim_kind() {
  local k="$1" bin q closure line kk r s f rc=0
  shift
  bin="$(stack_bin "$k")"
  local -a items
  for q in "${STACK_ORDER[@]}"; do
    closure=$(_stack_closure_set "$q")
    items=()
    for line in "$@"; do
      IFS="$_STACK_US" read -r kk r s f <<< "$line"
      [[ "$kk" == "$k" && "$closure" == *" $f "* ]] && items+=("$r")
    done
    [[ ${#items[@]} -gt 0 ]] || continue
    local -a how=(--by "stack:$q")
    [[ "$k" != packages ]] || how+=(--if-missing)
    local trc=0
    "$bin" -q install -y "${how[@]}" "${items[@]}" || trc=$?
    if (( trc != 0 )); then
      rc=1
      (( trc != 77 )) || STACK_NEEDS_SUDO=true
      for r in "${items[@]}"; do nostatus[$k|$r]=1; done
    fi
  done
  return $rc
}

# The status: entries: each kind's tool's verb for the value (its declaration's status:; pcm up
# for running, pcm down for stopped), in the kinds' order
_stack_apply_status() {
  local line k r s f rc=0 v verb
  local -A by=()
  local -a cmds=()
  for line in "$@"; do
    IFS="$_STACK_US" read -r k r s f <<< "$line"
    [[ -n "$s" ]] || continue
    for v in ${STACK_K_STATUS[$k]:-}; do
      [[ "${v%%=*}" == "$s" ]] || continue
      verb="$(stack_tool "$k") ${v#*=}"
      [[ -n "${by[$verb]:-}" ]] || cmds+=("$verb")
      by[$verb]+="$r "
    done
  done
  local cmd
  local -a items
  for cmd in "${cmds[@]}"; do
    [[ -n "${by[$cmd]:-}" ]] || continue
    read -ra items <<< "${by[$cmd]}"
    local verb=started one=0
    case "$cmd" in *stop) verb=stopped ;; esac
    # shellcheck disable=SC2086
    anfs_tool_bin "${cmd%% *}"
    "$REPLY" -q ${cmd#* } "${items[@]}" || { one=1; rc=1; }
    for r in "${items[@]}"; do _stack_status_item "$r" "$verb" "$one"; done
  done
  return $rc
}

# A status: entry's line: <resource> <verb> (started, stopped, cloned), or failed
_stack_status_item() {
  if [[ "$3" == 0 ]]; then anfs_item "$1" "$2" status
  else anfs_item "$1" failed status; STACK_FAILED+=("$1")
  fi
}

# The installed stack <spec> names (a record), qualified, into REPLY
_stack_installed_name() {
  local spec="$1" f
  local -a hits=()
  if [[ "$spec" == */* ]]; then
    [[ -f "$(stack_record_file "$spec")" ]] || _stack_fail 1 "stack $spec is not installed (stm list)"
    REPLY="$spec"
    return 0
  fi
  for f in "$ANFS_STACKS_STATE"/*/"$spec".yml; do [[ -f "$f" ]] && hits+=("$f"); done
  [[ ${#hits[@]} -gt 0 ]] || _stack_fail 1 "stack $spec is not installed (stm list)"
  [[ ${#hits[@]} -eq 1 ]] || _stack_fail 64 "more than one stack $spec is installed: name it source/$spec"
  f="${hits[0]#"$ANFS_STACKS_STATE"/}"
  REPLY="${f%.yml}"
}

# `stm remove <stack>...`: what the records say these installed, that was not there before and
# no other record holds; in reverse order. STACK_REMOVE_KEEP ("kind|resource" words) is kept too:
# implode's, for ppm and anfs, which ppm implode removes after. -n (CLI_OPT[dry-run]): the plan,
# then each tool's own plan where its remove takes -n (_stack_tool_dry_run), nothing changed (the
# records' migration is left for a real run).
stack_remove() {
  local yes="$1" target="$2" spec q dry=${CLI_OPT[dry-run]:-false}
  shift 2
  stack_kinds_load
  _stack_target "$target"
  local -a names=()
  for spec in "$@"; do _stack_installed_name "$spec"; names+=("$REPLY"); done

  $dry || _stack_migrate
  local held line k r f b
  held=$(_stack_held_elsewhere "${names[@]}")
  stack_have_load $STACK_KINDS
  local -a rows=() keep=()
  local -A seen=() letgo=()
  for q in "${names[@]}"; do
    while IFS=$'\t' read -r k r f b; do
      [[ -n "$k" ]] || continue
      # Packages and skills: the stack lets go of its claim; the tool removes what nobody else
      # asks for (the person, another stack, a package that depends on it), and says what it keeps
      if _stack_claims "$k"; then
        if [[ " ${STACK_REMOVE_KEEP:-} " == *" $k|$r "* ]]; then keep+=("$k $r: removed last"); continue; fi
        if ! stack_actual "$k" "$r"; then keep+=("$k $r: already gone"); continue; fi
        letgo[$q|$k]="$r ${letgo[$q|$k]:-}"
        continue
      fi
      [[ -z "${seen[$k|$r]:-}" ]] || continue
      seen[$k|$r]=1
      if [[ "$b" == true ]]; then keep+=("$k $r: there before $q"); continue; fi
      if [[ " ${STACK_REMOVE_KEEP:-} " == *" $k|$r "* ]]; then keep+=("$k $r: removed last"); continue; fi
      if _stack_holder "$held" "$k|$r"; then keep+=("$k $r: $REPLY holds it"); continue; fi
      if ! stack_actual "$k" "$r"; then keep+=("$k $r: already gone"); continue; fi
      rows+=("$k"$'\t'"$r")
    done < <(stack_record_resources "$(stack_record_file "$q")")
  done

  echo "stm remove ${names[*]}:"
  local -A todo=()
  for line in "${rows[@]}"; do
    IFS=$'\t' read -r k r <<< "$line"
    todo[$k]="$r ${todo[$k]:-}"
  done
  local rev="" any=false
  for k in $STACK_KINDS; do rev="$k $rev"; done
  for k in $rev; do
    if _stack_claims "$k"; then
      for q in "${names[@]}"; do
        [[ -n "${letgo[$q|$k]:-}" ]] || continue
        printf '  let go %-11s %s %s (stack:%s: each removed once nobody else asks)\n' "$k" "$(stack_tool "$k")" "${letgo[$q|$k]% }" "$q"
        any=true
      done
      continue
    fi
    [[ -n "${todo[$k]:-}" ]] || continue
    printf '  remove %-11s %s %s\n' "$k" "$(stack_tool "$k")" "${todo[$k]% }"
    any=true
  done
  $any || echo "  nothing to remove"
  for line in "${keep[@]}"; do printf '  keep   %s\n' "$line"; done

  local rc=0 bin
  local -a items
  if $dry; then
    for k in $rev; do
      bin="$(stack_bin "$k")"
      _stack_tool_dry_run "$bin" || continue
      if _stack_claims "$k"; then
        for q in "${names[@]}"; do
          [[ -n "${letgo[$q|$k]:-}" ]] || continue
          read -ra items <<< "${letgo[$q|$k]}"
          echo "== $(stack_tool "$k") remove -n --by stack:$q ${items[*]}"
          "$bin" remove -n --by "stack:$q" "${items[@]}" || rc=1
        done
        continue
      fi
      [[ -n "${todo[$k]:-}" ]] || continue
      read -ra items <<< "${todo[$k]}"
      echo "== $(stack_tool "$k") remove -n ${items[*]}"
      "$bin" remove -n "${items[@]}" || rc=1
    done
    echo "Nothing is changed (-n)"
    return $rc
  fi
  if $any && ! $yes; then anfs_confirm "remove changes this machine" "Remove?"; fi

  for k in $rev; do
    bin="$(stack_bin "$k")"
    # Confirmed above: every tool's remove asks. ppm and psm let go of the stack's claim only.
    if _stack_claims "$k"; then
      for q in "${names[@]}"; do
        [[ -n "${letgo[$q|$k]:-}" ]] || continue
        read -ra items <<< "${letgo[$q|$k]}"
        echo "== $(stack_tool "$k") remove --by stack:$q ${items[*]}"
        "$bin" remove -y --by "stack:$q" "${items[@]}" || rc=1
      done
      continue
    fi
    [[ -n "${todo[$k]:-}" ]] || continue
    read -ra items <<< "${todo[$k]}"
    echo "== $(stack_tool "$k") remove ${items[*]}"
    "$bin" remove -y "${items[@]}" || rc=1
  done
  if [[ $rc -eq 0 ]]; then
    for q in "${names[@]}"; do
      rm -f "$(stack_record_file "$q")"
      rmdir "$(dirname "$(stack_record_file "$q")")" 2>/dev/null || true
    done
  else
    echo "${CLI_TOOL:-stm}: a tool failed; the records are kept (remove again once it is fixed)" >&2
  fi
  return $rc
}

# Whether tool <bin>'s remove takes -n (its help lists --dry-run: every cli.sh tool's help is its
# options), so stm remove -n can show that tool's own plan
_stack_tool_dry_run() {
  "$1" help remove 2>/dev/null </dev/null | grep -q -- '--dry-run'
}

# The installed stacks (their records), the last installed first: reverse install order
stack_installed_reverse() {
  local f q
  for f in "$ANFS_STACKS_STATE"/*/*.yml; do
    [[ -f "$f" ]] || continue
    q="${f#"$ANFS_STACKS_STATE"/}" q="${q%.yml}"
    printf '%s\t%s\n' "$(yq -r '.installed_at // ""' "$f")" "$q"
  done | LC_ALL=C sort -r | cut -f2
}

# installed, partial or nothing (not installed: - in the table, null in --json) for stack <q>,
# after stack_have_load
_stack_status() {
  local file k r
  file=$(stack_record_file "$1")
  [[ -f "$file" ]] || return 0
  while IFS=$'\t' read -r k r _ _; do
    [[ -n "$k" ]] || continue
    stack_actual "$k" "$r" || { echo partial; return 0; }
  done < <(stack_record_resources "$file")
  echo installed
}

# `stm list`: STACK STATUS VERSION, every stack in every source, and installed ones whose
# resource is gone
stack_list() {
  local q f v
  stack_kinds_load
  anfs_sources stacks
  # only the kinds an installed stack holds: a status reads no other (anfs-jk1v0)
  if [[ -d "$ANFS_STACKS_STATE" ]]; then
    _stack_record_kinds
    [[ -z "$REPLY" ]] || stack_have_load $REPLY
  fi
  local -A listed=()
  {
    while IFS= read -r q; do
      [[ -n "$q" ]] || continue
      listed[$q]=1
      v="" f=""
      # in whichever of the organisation's sources holds it (resolve.sh)
      f=$(anfs_dir "$q" 2>/dev/null) && f="$f/stack.yml" || f=""
      [[ -z "$f" || ! -f "$f" ]] ||
        v=$(yq -r '.version // ""' "$f" 2>/dev/null) || v=""
      anfs_row "$q" "$(_stack_status "$q")" "$v"
    done < <(anfs_list stacks)
    for f in "$ANFS_STACKS_STATE"/*/*.yml; do
      [[ -f "$f" ]] || continue
      q="${f#"$ANFS_STACKS_STATE"/}" q="${q%.yml}"
      [[ -z "${listed[$q]:-}" ]] || continue
      anfs_row "$q" "$(_stack_status "$q")" "$(yq -r '.version // ""' "$f")"
    done
  } | anfs_table
}

# `stm show <stack>`: its resources through its stacks, in install order, declared vs actual
stack_show() {
  stack_resolve "$1"
  local q="${STACK_TOP[0]}" line k r s f
  local -a rows=()
  mapfile -t rows < <(stack_resources "$q")
  stack_have_load $STACK_KINDS
  if ! anfs_json_on; then
    echo "$q${STACK_VERSION[$q]:+ ${STACK_VERSION[$q]}}${STACK_DESC[$q]:+: ${STACK_DESC[$q]}}"
  fi
  {
    local d
    for d in "${STACK_ORDER[@]}"; do
      [[ "$d" != "$q" ]] || continue
      local by="$q" p
      for p in "${STACK_ORDER[@]}"; do [[ " ${STACK_DEPS[$p]:-} " != *" $d "* ]] || { by="$p"; break; }; done
      local st
      st=$(_stack_status "$d")
      anfs_row "$d" stacks "" "$st" "$by"
    done
    for line in "${rows[@]}"; do
      IFS="$_STACK_US" read -r k r s f <<< "$line"
      stack_actual "$k" "$r" || true
      anfs_row "$r" "$k" "$s" "$REPLY" "$f"
    done
  } | anfs_table
}

# `stm path <stack>`
stack_path() {
  anfs_sources stacks
  stack_find "$1" || _stack_fail 1 "stack '$1' not found (stm list)"
  printf '%s\n' "${REPLY##*$'\t'}"
}
