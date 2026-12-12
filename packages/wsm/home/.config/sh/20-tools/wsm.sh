# wsm.sh — wsm's shell integration (core/wsm), in either shell: the spaces root, its completion
# (`zsrc -c wsm` regenerates it in zsh) and `wsm cd`.

command -v wsm >/dev/null 2>&1 || return 0

anfs_complete wsm

# The spaces root, exported once per shell for what runs from it: a coding agent's hooks (Claude
# Code's: stack/claude's ~/.local/lib/wsm.d/claude/hook) inherit it and exit at once outside it.
# wsm's setting (wsm.env, wsm config); a value the environment already has wins, as in wsm's own
# precedence. A config change reaches new shells.
if [ -z "${WSM_SPACES_HOME:-}" ]; then
  _wsm_root=$(command wsm config get WSM_SPACES_HOME 2>/dev/null </dev/null) || _wsm_root=""
  [ -z "$_wsm_root" ] || export WSM_SPACES_HOME="$_wsm_root"
  unset _wsm_root
fi

# Wrapper to handle `wsm cd` through _anfs_cd (core/anfs's sh/10-lib/anfs.sh). No argument: what `wsm path` says, the
# deepest installed space containing the current directory.
wsm() {
  if [ "${1:-}" = "cd" ]; then
    shift
    _anfs_cd wsm "" "$@"
  else
    command wsm "$@"
  fi
}
