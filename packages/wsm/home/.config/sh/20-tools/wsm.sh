# wsm.sh — wsm's shell integration (anfs/wsm), in either shell: its completion (`zsrc -c wsm`
# regenerates it in zsh) and `wsm cd`.

command -v wsm >/dev/null 2>&1 || return 0

anfs_complete wsm

# Wrapper to handle `wsm cd` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh). No argument: what `wsm path` says, the
# deepest installed space containing the current directory. Once there, entering it completes it
# as its wsm.on_enter says (wsm help entering); not into a source's directory (-s)
# `wsm space use SPACE` (anfs-0zvi6) sets ANFS_SPACE, the active space every tool acts in, in this
# shell (the space's path, as `wsm __use` resolves it); `-` clears it; none: the binary says the
# active space and where it comes from
wsm() {
  if [ "${1:-}" = "cd" ]; then
    shift
    _anfs_cd wsm "" "$@" || return
    case " $* " in *" -s "*|*" --source "*) ;; *) command wsm exec || true ;; esac
  elif [ "${1:-}" = "space" ] && [ "${2:-}" = "use" ] || [ "${1:-}" = "use" ]; then
    [ "${1:-}" = "use" ] && shift || shift 2
    case "${1:-}" in
      ""|-*[!-]*|-h|--help|--json) command wsm space use "$@" ;;
      -) unset ANFS_SPACE; echo "wsm: ANFS_SPACE cleared: the active space is the directory's" ;;
      *)
        _wsm_use=$(command wsm __use "$1") || { unset _wsm_use; return 1; }
        export ANFS_SPACE="$_wsm_use"
        echo "wsm: $_wsm_use is the active space (ANFS_SPACE)"
        unset _wsm_use
        ;;
    esac
  else
    command wsm "$@"
  fi
}
