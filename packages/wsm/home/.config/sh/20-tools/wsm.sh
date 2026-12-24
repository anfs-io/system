# wsm.sh — wsm's shell integration (anfs/wsm), in either shell: its completion (`zsrc -c wsm`
# regenerates it in zsh) and `wsm cd`.

command -v wsm >/dev/null 2>&1 || return 0

anfs_complete wsm

# Wrapper to handle `wsm cd` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh). No argument: what `wsm path` says, the
# deepest installed space containing the current directory. Once there, entering it completes it
# as its wsm.on_enter says (wsm help entering); not into a source's directory (-s)
wsm() {
  if [ "${1:-}" = "cd" ]; then
    shift
    _anfs_cd wsm "" "$@" || return
    case " $* " in *" -s "*|*" --source "*) ;; *) command wsm exec || true ;; esac
  else
    command wsm "$@"
  fi
}
