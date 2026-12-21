#!/usr/bin/env bash
# anfs: masking, a secret kept out of what a tool prints (anfs-atrus)
#
# A tool that passes a secret to a command (an argument, the environment, a file descriptor)
# relays that command's output through anfs_run_masked, never as is: a CLI's hints and errors
# quote its command line, --auth-key=<the secret> included (tailscale's, r-20261219-1).
#
#   anfs_mask [--base64] VAR...     a filter, stdin to stdout: each named variable's value
#                                   replaced by <VAR>
#   anfs_run_masked [--base64] [--stderr-copy FILE] VAR... -- <cmd> [arg...]
#                                   <cmd>'s stdout and stderr, each masked on its own stream; the
#                                   exit status is <cmd>'s. --stderr-copy also appends the masked
#                                   stderr to FILE (to tell one failure from another after it).
#                                   <cmd> keeps the caller's stdin and file descriptors (a key
#                                   handed over on fd 3 reaches it)
#
# What is masked, and how:
#   - VAR is a variable's name (a local of the caller's is seen); its value is replaced by <VAR>.
#     A name a tool's message should show (tsm's <TS_AUTHKEY>) is a local of that name
#   - a value shorter than 8 characters, an empty one or an unset variable is NOT masked: <VAR>
#     would replace common text. A secret is longer than that
#   - pure bash: the secret is never in another process's argv (no sed, grep or awk is given it);
#     --base64 hands it to base64 on stdin
#   - a literal match: a secret with regex or glob characters in it (. * ? [ \ & /) is matched
#     as written
#   - the shapes a secret takes in output: as given; URL-encoded (%XX, upper or lower case, a
#     space as %20 or +); with --base64, base64 too (standard and URL-safe, at any offset in an
#     encoded stream: the characters that are the secret's alone, so an Authorization: Basic
#     header's user:secret is masked). A value of several lines is masked a line at a time (each
#     of 8 characters or more)
#   - the longest first, so a secret that contains another is masked whole
#   - line by line, for text: a line is written when it is read (a long run is shown as it goes);
#     a last line with no newline is written with none; a NUL byte is dropped
#   - a name that is no variable name is the caller's mistake: 2, and nothing is run
#
# With anfs_run: `anfs_run <label> -- anfs_run_masked VAR... -- <cmd>...` masks the child's lines
# in the run's log, and anfs_run masks its own record of the command line (the run's log, anfs.log)

# The forms of the values of VAR... into _ANFS_MASK_FIND (literal text) and _ANFS_MASK_WITH
# (<VAR>), the longest first. 2 on a name that is no variable's.
_anfs_mask_prepare() {
  local _anfs_mask_b64=false _anfs_mask_name _anfs_mask_v _anfs_mask_part _anfs_mask_f _anfs_mask_i _anfs_mask_j _anfs_mask_t
  local -a _anfs_mask_find=() _anfs_mask_with=()
  # every local is _anfs_mask_*: a caller's variable of any other name is the one read
  _ANFS_MASK_FIND=() _ANFS_MASK_WITH=()
  [[ "${1:-}" != --base64 ]] || { _anfs_mask_b64=true; shift; }
  for _anfs_mask_name in "$@"; do
    if [[ ! "$_anfs_mask_name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
      printf 'anfs_mask: not a variable name: %s\n' "$_anfs_mask_name" >&2
      return 2
    fi
    _anfs_mask_v="${!_anfs_mask_name-}"
    while IFS= read -r _anfs_mask_part || [[ -n "$_anfs_mask_part" ]]; do
      (( ${#_anfs_mask_part} >= 8 )) || continue
      _anfs_mask_forms "$_anfs_mask_part" "$_anfs_mask_b64"
      for _anfs_mask_f in "${REPLY_FORMS[@]}"; do
        _anfs_mask_find+=("$_anfs_mask_f") _anfs_mask_with+=("<$_anfs_mask_name>")
      done
    done <<< "$_anfs_mask_v"
  done
  # longest first (an insertion sort: a handful of forms), each form once
  for (( _anfs_mask_i = 1; _anfs_mask_i < ${#_anfs_mask_find[@]}; _anfs_mask_i++ )); do
    for (( _anfs_mask_j = _anfs_mask_i; _anfs_mask_j > 0; _anfs_mask_j-- )); do
      (( ${#_anfs_mask_find[_anfs_mask_j]} > ${#_anfs_mask_find[_anfs_mask_j - 1]} )) || break
      _anfs_mask_t="${_anfs_mask_find[_anfs_mask_j]}"
      _anfs_mask_find[_anfs_mask_j]="${_anfs_mask_find[_anfs_mask_j - 1]}" _anfs_mask_find[_anfs_mask_j - 1]="$_anfs_mask_t"
      _anfs_mask_t="${_anfs_mask_with[_anfs_mask_j]}"
      _anfs_mask_with[_anfs_mask_j]="${_anfs_mask_with[_anfs_mask_j - 1]}" _anfs_mask_with[_anfs_mask_j - 1]="$_anfs_mask_t"
    done
  done
  for _anfs_mask_i in "${!_anfs_mask_find[@]}"; do
    (( _anfs_mask_i == 0 )) || [[ "${_anfs_mask_find[_anfs_mask_i]}" != "${_anfs_mask_find[_anfs_mask_i - 1]}" ]] || continue
    _ANFS_MASK_FIND+=("${_anfs_mask_find[_anfs_mask_i]}") _ANFS_MASK_WITH+=("${_anfs_mask_with[_anfs_mask_i]}")
  done
}

# The shapes one line of a secret takes in output, into REPLY_FORMS: as given, URL-encoded, and
# (when <b64> is true) its base64 at each of the three offsets, of 8 characters or more
_anfs_mask_forms() {
  local s="$1" b64="$2" c up="" low="" i k n enc start len pad="AA"
  REPLY_FORMS=("$s")
  # URL-encoding: unreserved characters as they are, every other byte %XX
  local LC_ALL=C
  for (( i = 0; i < ${#s}; i++ )); do
    c="${s:i:1}"
    case "$c" in
      [A-Za-z0-9._~-]) up+="$c" low+="$c" ;;
      *) printf -v c '%02X' "'$c"; up+="%$c" low+="%${c,,}" ;;
    esac
  done
  if [[ "$up" != "$s" ]]; then
    REPLY_FORMS+=("$up")
    [[ "$low" == "$up" ]] || REPLY_FORMS+=("$low")
    [[ "$s" != *" "* ]] || REPLY_FORMS+=("${up//%20/+}")
  fi
  [[ "$b64" == true ]] || return 0
  # base64 of k bytes then the secret: the first group (k > 0) and a last partial one are not the
  # secret's alone, so only the whole groups between are; at offset 0 the whole encoding too
  for k in 0 1 2; do
    enc=$({ printf '%s' "${pad:0:k}"; printf '%s' "$s"; } | base64 2>/dev/null) || return 0
    enc="${enc//$'\n'/}"
    n=$(( k + ${#s} ))
    (( k == 0 )) && start=0 || start=4
    len=$(( 4 * (n / 3) - start ))
    (( k != 0 )) || REPLY_FORMS+=("$enc")
    (( len >= 8 )) || continue
    enc="${enc:start:len}"
    REPLY_FORMS+=("$enc")
    c="${enc//+/-}"; c="${c//\//_}"
    [[ "$c" == "$enc" ]] || REPLY_FORMS+=("$c")
  done
  return 0
}

# <text> with the prepared forms replaced, into REPLY
_anfs_mask_apply() {
  local i
  REPLY="$1"
  for i in "${!_ANFS_MASK_FIND[@]}"; do
    REPLY="${REPLY//"${_ANFS_MASK_FIND[i]}"/"${_ANFS_MASK_WITH[i]}"}"
  done
}

# anfs_mask [--base64] VAR...: stdin to stdout, each value replaced by <VAR>
anfs_mask() {
  _anfs_mask_prepare "$@" || return 2
  local _anfs_mask_l _anfs_mask_nl
  if [[ ${#_ANFS_MASK_FIND[@]} -eq 0 ]]; then
    # nothing to mask: the text as it came, line by line all the same (no cat: the same stream)
    while :; do
      _anfs_mask_nl=$'\n'
      IFS= read -r _anfs_mask_l || { [[ -n "$_anfs_mask_l" ]] || break; _anfs_mask_nl=""; }
      printf '%s%s' "$_anfs_mask_l" "$_anfs_mask_nl"
      [[ -n "$_anfs_mask_nl" ]] || break
    done
    return 0
  fi
  while :; do
    _anfs_mask_nl=$'\n'
    IFS= read -r _anfs_mask_l || { [[ -n "$_anfs_mask_l" ]] || break; _anfs_mask_nl=""; }
    _anfs_mask_apply "$_anfs_mask_l"
    printf '%s%s' "$REPLY" "$_anfs_mask_nl"
    [[ -n "$_anfs_mask_nl" ]] || break
  done
  return 0
}

# The options and names of an anfs_run_masked line (its words after the function's name, up to
# --): _ANFS_MASK_OPTS (--base64), _ANFS_MASK_VARS, _ANFS_MASK_COPY; the words used in
# _ANFS_MASK_SHIFT. 2 on a usage error.
_anfs_mask_args() {
  _ANFS_MASK_OPTS=() _ANFS_MASK_VARS=() _ANFS_MASK_COPY="" _ANFS_MASK_SHIFT=0
  while [[ $# -gt 0 && "$1" != -- ]]; do
    case "$1" in
      --base64) _ANFS_MASK_OPTS=(--base64) ;;
      --stderr-copy)
        [[ $# -ge 2 && -n "$2" ]] || { printf 'anfs_run_masked: --stderr-copy needs a file\n' >&2; return 2; }
        _ANFS_MASK_COPY="$2"; shift; _ANFS_MASK_SHIFT=$((_ANFS_MASK_SHIFT + 1)) ;;
      -*) printf 'anfs_run_masked: unknown option: %s\n' "$1" >&2; return 2 ;;
      *) _ANFS_MASK_VARS+=("$1") ;;
    esac
    shift
    _ANFS_MASK_SHIFT=$((_ANFS_MASK_SHIFT + 1))
  done
  if [[ "${1:-}" != -- || $# -lt 2 ]]; then
    printf 'anfs_run_masked: usage: anfs_run_masked [--base64] [--stderr-copy FILE] VAR... -- <cmd> [arg...]\n' >&2
    return 2
  fi
  _ANFS_MASK_SHIFT=$((_ANFS_MASK_SHIFT + 1))
}

# The command line an anfs_run_masked line runs, as anfs_run records it ("$*"), its secrets
# masked, into REPLY. <words> are the whole line, anfs_run_masked first.
_anfs_mask_cmdline() {
  REPLY="$*"
  [[ "${1:-}" == anfs_run_masked ]] || return 0
  shift
  _anfs_mask_args "$@" 2>/dev/null || return 0
  _anfs_mask_prepare ${_ANFS_MASK_OPTS[@]+"${_ANFS_MASK_OPTS[@]}"} ${_ANFS_MASK_VARS[@]+"${_ANFS_MASK_VARS[@]}"} 2>/dev/null || return 0
  _anfs_mask_apply "anfs_run_masked $*"
}

# anfs_run_masked [--base64] [--stderr-copy FILE] VAR... -- <cmd> [arg...]
anfs_run_masked() {
  local _anfs_mask_fd _anfs_mask_copy
  local -a _anfs_mask_o _anfs_mask_vars _anfs_mask_ps
  _anfs_mask_args "$@" || return 2
  shift "$_ANFS_MASK_SHIFT"
  _anfs_mask_o=(${_ANFS_MASK_OPTS[@]+"${_ANFS_MASK_OPTS[@]}"})
  _anfs_mask_vars=(${_ANFS_MASK_VARS[@]+"${_ANFS_MASK_VARS[@]}"})
  _anfs_mask_copy="$_ANFS_MASK_COPY"
  # the names checked before anything runs
  _anfs_mask_prepare ${_anfs_mask_o[@]+"${_anfs_mask_o[@]}"} ${_anfs_mask_vars[@]+"${_anfs_mask_vars[@]}"} || return 2
  # <cmd>'s stderr into the inner pipe (masked, to stderr), its stdout to a free descriptor that
  # is the outer pipe (masked, to stdout). The inner group exits with <cmd>'s status, so the outer
  # pipeline's first status is <cmd>'s, pipefail and errexit or not.
  {
    "$@" 2>&1 1>&"$_anfs_mask_fd" {_anfs_mask_fd}>&- |
      if [[ -n "$_anfs_mask_copy" ]]; then
        anfs_mask ${_anfs_mask_o[@]+"${_anfs_mask_o[@]}"} "${_anfs_mask_vars[@]}" | tee -a "$_anfs_mask_copy" >&2
      else
        anfs_mask ${_anfs_mask_o[@]+"${_anfs_mask_o[@]}"} "${_anfs_mask_vars[@]}" >&2
      fi {_anfs_mask_fd}>&- && exit "${PIPESTATUS[0]}" || exit "${PIPESTATUS[0]}"
  } {_anfs_mask_fd}>&1 | anfs_mask ${_anfs_mask_o[@]+"${_anfs_mask_o[@]}"} "${_anfs_mask_vars[@]}" &&
    _anfs_mask_ps=("${PIPESTATUS[@]}") || _anfs_mask_ps=("${PIPESTATUS[@]}")
  return "${_anfs_mask_ps[0]}"
}
