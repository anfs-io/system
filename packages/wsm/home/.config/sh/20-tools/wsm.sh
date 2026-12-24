# wsm.sh — wsm's shell integration (anfs/wsm), in either shell: the spaces root, its completion
# (`zsrc -c wsm` regenerates it in zsh) and `wsm cd`.

command -v wsm >/dev/null 2>&1 || return 0

anfs_complete wsm

# The spaces root, exported once per shell for what runs from it: a coding agent's hooks (Claude
# Code's: anfs/claude's ~/.local/lib/wsm.d/claude/hook) inherit it and exit at once outside it.
# wsm's setting (wsm.env, wsm config); a value the environment already has wins, as in wsm's own
# precedence. A config change reaches new shells.
# The export is marked (WSM_SPACES_HOME_SHELL, the same value): the tools read a marked one as no
# setting, so after `wsm home move` a shell opened before it still finds the spaces; this shell's
# wrapper exports the new place at once.
_wsm_root_export() {
  _wsm_root=$(command wsm home path spaces 2>/dev/null </dev/null) || _wsm_root=""
  if [ -n "$_wsm_root" ]; then
    export WSM_SPACES_HOME="$_wsm_root" WSM_SPACES_HOME_SHELL="$_wsm_root"
  fi
  unset _wsm_root
}
# The old default, ~/spaces, exported before the spaces moved to their default (a terminal
# multiplexer keeps what its first shell had): the same as none
if [ -z "${WSM_SPACES_HOME:-}" ] || [ "${WSM_SPACES_HOME:-}" = "${WSM_SPACES_HOME_SHELL:-}" ] ||
   { [ "${WSM_SPACES_HOME%/}" = "$HOME/spaces" ] && [ ! -e "$HOME/spaces" ] &&
     [ -d "${XDG_DATA_HOME:-$HOME/.local/share}/anfs/spaces" ]; }; then
  _wsm_root_export
fi

# Wrapper to handle `wsm cd` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh). No argument: what `wsm path` says, the
# deepest installed space containing the current directory. Once there, entering it completes it
# as its wsm.on_enter says (wsm help entering); not into a source's directory (-s)
wsm() {
  if [ "${1:-}" = "cd" ]; then
    shift
    _anfs_cd wsm "" "$@" || return
    case " $* " in *" -s "*|*" --source "*) ;; *) command wsm run || true ;; esac
  elif [ "${1:-}" = "home" ] && [ "${2:-}" = "move" ]; then
    # this shell's export follows the move (one it did not make, the person's own, stays)
    command wsm "$@" || return
    if [ -z "${WSM_SPACES_HOME:-}" ] || [ "${WSM_SPACES_HOME:-}" = "${WSM_SPACES_HOME_SHELL:-}" ]; then
      _wsm_root_export
    fi
  else
    command wsm "$@"
  fi
}
