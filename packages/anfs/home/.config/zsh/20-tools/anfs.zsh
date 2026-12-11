# anfs.zsh — zsh-specific anfs integration (core/anfs). The anfs() wrapper is portable and lives
# in .config/sh/10-lib/anfs.sh. zcomp comes from stack/zsh; anfs doesn't depend on that package.

command -v anfs >/dev/null 2>&1 || return

(( $+functions[zcomp] )) && { zcomp anfs; zcomp iso; }

# A tool whose lists take patterns (a cli_cmd --table, lib/anfs/cli.sh) runs under noglob, so zsh
# leaves a glob for the tool (cim device ls node*, iso pull fedora*) rather than failing with "no
# matches found": its completion script, which zcomp keeps in $PPM_FPATH, says so with the line
# "# anfs: noglob". Once, before the first prompt, when every rc file has run its zcomp.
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
