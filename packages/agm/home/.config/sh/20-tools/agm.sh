# agm.sh — agm's shell integration, in either shell: its completion (anfs/core's
# anfs_complete asks `agm __complete`, so nothing here goes stale), `agm job cd`, and the
# person's job sandbox (agm help sandboxes).

command -v agm >/dev/null 2>&1 || return 0

anfs_complete agm

# agm's own function: `agm job cd <job> [repo]` is core's (_anfs_cd_try: where `agm job path`
# says); `agm sandbox ...` in a sandboxed shell runs in the environment the shell had before it
# (the installed agm, the real homes), told the sandbox's; anything else is agm's.
agm() {
  if _anfs_cd_try agm "$@"; then
    return "$_anfs_cd_rc"
  elif [ "${1:-}" = sandbox ] && [ -n "${ANFS_AGM_SANDBOX_CHANGED:-}" ]; then
    (_agm_sb_restore is && export _AGM_SANDBOX_REAL=1 && command agm "$@")
  else
    command agm "$@"
  fi
}

# --- the job sandbox (anfs-1v8a2) ----------------------------------------------------------------
# An interactive shell that goes into a job (organizations/<org>/jobs/<job>/..., or its scratch) turns the job's
# sandbox on: `agm sandbox __env <job>` makes it and prints its variables, a line each (NAME
# TAB value: set; -NAME: unset; +PATH TAB dirs: put first), which are set here and recorded in this
# shell's own environment (ANFS_AGM_SANDBOX_CHANGED: the names; ANFS_SANDBOX_WAS_<NAME>: s<value>, or u
# when it was unset; ANFS_AGM_SANDBOX_DIR: the entries put first), so leaving the job puts each back
# and `agm sandbox show` can say what changed. Nothing is written but the sandbox (in the
# job's scratch). An agent working in the job: agm says so, in one line, and it stays off until
# the shell leaves the job. Never in a shell that is not interactive, nor in an agent's
# (ANFS_ACTOR). The roots (the organisations', the cache's: <root>/<org>/jobs/<job>/ and
# <root>/<org>/jobs/<job>/scratch/) are agm's, asked once a shell, when the
# shell first leaves its home directory, or starts elsewhere. zsh: chpwd (add-zsh-hook); bash: core's
# _anfs_cd runs chpwd_functions, and
# PROMPT_COMMAND, when the directory changed. Portable sh between bash 5 and zsh (no arrays).

# <name>'s value as the record keeps it (s<value>, or u: unset), into _agm_sb_v
_agm_sb_get() {
  eval "_agm_sb_v=\${$1+s}"
  if [ -n "$_agm_sb_v" ]; then eval "_agm_sb_v=s\$$1"; else _agm_sb_v=u; fi
}

# Put <name> back to a record's value (s<value> or u)
_agm_sb_put() {
  case "$2" in
    s*) export "$1=${2#s}" ;;
    *) unset "$1" ;;
  esac
}

# Restore every variable the sandbox changed. With `is`, first record each one's value in the
# sandbox (ANFS_SANDBOX_IS_<NAME>) and keep the record (the wrapper's subshell, for show); else drop it
_agm_sb_restore() {
  local _agm_sb_rest _agm_sb_n _agm_sb_v _agm_sb_p _agm_sb_e _agm_sb_add
  _agm_sb_rest="${ANFS_AGM_SANDBOX_CHANGED:-} "
  while [ -n "${_agm_sb_rest# }" ]; do
    _agm_sb_rest="${_agm_sb_rest# }"
    _agm_sb_n="${_agm_sb_rest%% *}"
    _agm_sb_rest="${_agm_sb_rest#* }"
    case "$_agm_sb_n" in '' | *[!A-Za-z0-9_]* | [0-9]* | PATH) continue ;; esac
    if [ "${1:-}" = is ]; then
      _agm_sb_get "$_agm_sb_n"
      export "ANFS_SANDBOX_IS_$_agm_sb_n=$_agm_sb_v"
    fi
    eval "_agm_sb_v=\${ANFS_SANDBOX_WAS_$_agm_sb_n-u}"
    _agm_sb_put "$_agm_sb_n" "$_agm_sb_v"
    [ "${1:-}" = is ] || unset "ANFS_SANDBOX_WAS_$_agm_sb_n"
  done
  # PATH: the entries the sandbox put first taken out, wherever they are now (mise's own changes
  # since are kept)
  _agm_sb_add=":${ANFS_AGM_SANDBOX_DIR:-}:" _agm_sb_rest="$PATH:" _agm_sb_p=""
  while [ -n "$_agm_sb_rest" ]; do
    _agm_sb_e="${_agm_sb_rest%%:*}"
    _agm_sb_rest="${_agm_sb_rest#*:}"
    case "$_agm_sb_add" in *":$_agm_sb_e:"*) [ -n "${ANFS_AGM_SANDBOX_DIR:-}" ] && continue ;; esac
    _agm_sb_p="${_agm_sb_p:+$_agm_sb_p:}$_agm_sb_e"
  done
  export PATH="$_agm_sb_p"
  [ "${1:-}" = is ] || unset ANFS_AGM_SANDBOX_CHANGED ANFS_AGM_SANDBOX_DIR
}

# Record <name>'s value before the sandbox changes it, once (PATH: its entries, ANFS_AGM_SANDBOX_DIR)
_agm_sb_keep() {
  case " ${ANFS_AGM_SANDBOX_CHANGED:-} " in *" $1 "*) return 0 ;; esac
  if [ "$1" != PATH ]; then
    _agm_sb_get "$1"
    export "ANFS_SANDBOX_WAS_$1=$_agm_sb_v"
  fi
  export ANFS_AGM_SANDBOX_CHANGED="${ANFS_AGM_SANDBOX_CHANGED:+$ANFS_AGM_SANDBOX_CHANGED }$1"
}

# Turn <job>'s sandbox on, from what `agm sandbox __env` prints; 1 (and _AGM_SB_OFF=<job>, so
# it is not asked again until the shell leaves the job) when agm keeps it off
_agm_sb_on() {
  local _agm_sb_out _agm_sb_rc=0 _agm_sb_l _agm_sb_n _agm_sb_val _agm_sb_v
  _agm_sb_out=$(command agm sandbox __env "$1" </dev/null) || _agm_sb_rc=$?
  if [ "$_agm_sb_rc" -ne 0 ] || [ -z "$_agm_sb_out" ]; then
    _AGM_SB_OFF="$1"
    return 1
  fi
  while IFS= read -r _agm_sb_l; do
    case "$_agm_sb_l" in
      +PATH"	"*)
        _agm_sb_val="${_agm_sb_l#*	}"
        [ -n "$_agm_sb_val" ] || continue
        _agm_sb_keep PATH
        export ANFS_AGM_SANDBOX_DIR="${ANFS_AGM_SANDBOX_DIR:+$ANFS_AGM_SANDBOX_DIR:}$_agm_sb_val"
        export PATH="$_agm_sb_val:$PATH"
        ;;
      -*)
        _agm_sb_n="${_agm_sb_l#-}"
        case "$_agm_sb_n" in '' | *[!A-Za-z0-9_]* | [0-9]*) continue ;; esac
        _agm_sb_get "$_agm_sb_n"
        [ "$_agm_sb_v" != u ] || continue
        _agm_sb_keep "$_agm_sb_n"
        unset "$_agm_sb_n"
        ;;
      *"	"*)
        _agm_sb_n="${_agm_sb_l%%	*}"
        _agm_sb_val="${_agm_sb_l#*	}"
        case "$_agm_sb_n" in '' | *[!A-Za-z0-9_]* | [0-9]* | PATH) continue ;; esac
        _agm_sb_keep "$_agm_sb_n"
        export "$_agm_sb_n=$_agm_sb_val"
        ;;
    esac
  done <<EOF
$_agm_sb_out
EOF
  _AGM_SB_OFF=""
}

# The directory hook: the job the current directory is in, against the sandbox on now
_agm_sb_chpwd() {
  local _agm_sb_job="" _agm_sb_rest _agm_sb_r
  case $- in *i*) ;; *) return 0 ;; esac
  case "${ANFS_ACTOR:-}" in ""|shell|shell:*|human|human:*) ;; *) return 0 ;; esac
  if [ -z "${_AGM_SB_ROOTS+x}" ]; then
    # nothing to ask yet in the home directory (a new shell's): no job is there
    [ "$PWD" != "$HOME" ] || [ -n "${ANFS_AGM_SANDBOX:-}" ] || return 0
    _AGM_SB_ROOTS=$(command agm sandbox __roots 2>/dev/null </dev/null) || _AGM_SB_ROOTS=""
    _AGM_SB_JOBS="" _AGM_SB_SCRATCH=""
    case "$_AGM_SB_ROOTS" in
      ?*) _AGM_SB_JOBS="${_AGM_SB_ROOTS%%
*}"
        case "$_AGM_SB_ROOTS" in *"
"*) _AGM_SB_SCRATCH="${_AGM_SB_ROOTS#*
}" ;; esac
        ;;
    esac
  fi
  _agm_sb_r="$_AGM_SB_JOBS"
  if [ -n "$_agm_sb_r" ]; then
    case "$PWD/" in "$_agm_sb_r"/*/jobs/*/*)
      _agm_sb_rest="${PWD#"$_agm_sb_r"/}"
      _agm_sb_rest="${_agm_sb_rest#*/jobs/}"
      _agm_sb_job="${_agm_sb_rest%%/*}" ;;
    esac
  fi
  _agm_sb_r="$_AGM_SB_SCRATCH"
  if [ -z "$_agm_sb_job" ] && [ -n "$_agm_sb_r" ]; then
    case "$PWD/" in "$_agm_sb_r"/*/jobs/*/scratch/*)
      _agm_sb_rest="${PWD#"$_agm_sb_r"/}"
      _agm_sb_rest="${_agm_sb_rest#*/jobs/}"
      _agm_sb_job="${_agm_sb_rest%%/*}" ;;
    esac
  fi
  case "$_agm_sb_job" in .*) _agm_sb_job="" ;; esac
  [ "$_agm_sb_job" = "${ANFS_AGM_SANDBOX:-}" ] && [ -n "${ANFS_AGM_SANDBOX_CHANGED:-}" ] && return 0
  [ -z "$_agm_sb_job" ] || [ "$_agm_sb_job" != "${_AGM_SB_OFF:-}" ] || return 0
  _AGM_SB_OFF=""
  [ -z "${ANFS_AGM_SANDBOX_CHANGED:-}" ] || _agm_sb_restore
  [ -z "$_agm_sb_job" ] || _agm_sb_on "$_agm_sb_job" || :
  return 0
}

# bash: before each prompt, when the directory changed since the last
_agm_sb_prompt() {
  [ "$PWD" != "${_AGM_SB_PWD:-}" ] || return 0
  _AGM_SB_PWD="$PWD"
  _agm_sb_chpwd
}

case $- in *i*)
  if [ -n "${ZSH_VERSION:-}" ]; then
    autoload -Uz add-zsh-hook 2>/dev/null && add-zsh-hook chpwd _agm_sb_chpwd
    # a shell that starts in a job: its first prompt (once)
    _agm_sb_first() { add-zsh-hook -d precmd _agm_sb_first; _agm_sb_chpwd; }
    [ "$PWD" = "$HOME" ] || add-zsh-hook precmd _agm_sb_first
  elif [ -n "${BASH_VERSION:-}" ]; then
    case " ${PROMPT_COMMAND[*]:-} " in
      *" _agm_sb_prompt "*) ;;
      *) PROMPT_COMMAND+=(_agm_sb_prompt) ;;
    esac
    # core's _anfs_cd runs bash's chpwd_functions at once (anfs-glxb9 Q5): agm job cd x && cmd runs
    # cmd in the sandbox; the prompt's check then finds the directory unchanged
    case " ${chpwd_functions[*]:-} " in
      *" _agm_sb_prompt "*) ;;
      *) chpwd_functions+=(_agm_sb_prompt) ;;
    esac
  fi
  ;;
esac
