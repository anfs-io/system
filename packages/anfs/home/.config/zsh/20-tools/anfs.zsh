# anfs.zsh — zsh-only anfs integration (core/anfs): noglob, which bash has no equivalent of. The
# anfs() wrapper is .config/sh/10-lib/anfs.sh; the completions are .config/sh/20-tools/anfs.sh.

command -v anfs >/dev/null 2>&1 || return

# A tool whose lists take patterns (a cli_cmd --table, lib/anfs/cli.sh) runs under noglob, so zsh
# leaves a glob for the tool (cim device ls node*, iso pull fedora*) rather than failing with "no
# matches found": its completion script, which anfs_complete keeps in $PPM_FPATH, says so with the line
# "# anfs: noglob". Once, before the first prompt, when every snippet has run its anfs_complete.
_anfs_noglob() {
  local f t
  for f in ${PPM_FPATH:-/nonexistent}/_*(N.); do
    t=${${f:t}#_}
    [[ $t == [a-z]* && $'\n'"$(<$f)" == *$'\n# anfs: noglob'$'\n'* ]] || continue
    alias $t="noglob $t"
  done
  add-zsh-hook -d precmd _anfs_noglob
}
autoload -Uz add-zsh-hook && add-zsh-hook precmd _anfs_noglob
