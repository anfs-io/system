# varlock.sh (20-tools) — varlock's completion, in either shell (anfs/varlock). Its export is
# 00-env/varlock.sh.

# `varlock complete <shell>`, not `completion`. In bash the generated script calls
# bash-completion's _get_comp_words_by_ref (anfs/bash's .bashrc loads it when it is installed),
# and declares readonly variables: anfs_complete sources it once per shell, never on a reload.
if [ "${ANFS_CLI_SHELL:-}" != bash ] || declare -F _get_comp_words_by_ref >/dev/null 2>&1; then
  anfs_complete varlock complete
fi
