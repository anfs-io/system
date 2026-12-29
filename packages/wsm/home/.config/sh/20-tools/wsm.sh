# wsm.sh — wsm's shell integration (anfs/wsm), in either shell: its completion (`zsrc -c wsm`
# regenerates it in zsh) and `wsm cd`.

command -v wsm >/dev/null 2>&1 || return 0

anfs_complete wsm

# wsm's own function: its cd's are core's (_anfs_cd_try: `wsm cd` and `wsm repo cd` go where their
# path says; no argument: what `wsm path` says, the deepest installed space containing the
# current directory). Once there, entering it completes it
# as its wsm.on_enter says (wsm help entering); not into a source's directory (-s)
# `wsm space use SPACE` (anfs-0zvi6) sets ANFS_SPACE, the active space every tool acts in, in this
# shell (the space's path, as `wsm __use` resolves it); `-` clears it; none: the binary says the
# active space and where it comes from
wsm() {
  local _wsm_cd=""
  [ "${1:-}" = cd ] || { [ "${1:-}" = space ] && [ "${2:-}" = cd ]; } && _wsm_cd=1
  if _anfs_cd_try wsm "$@"; then
    [ "$_anfs_cd_rc" -eq 0 ] || return "$_anfs_cd_rc"
    # a space entered (not its source's directory, not a repository's) is completed as it says
    [ -n "$_wsm_cd" ] || return 0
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
