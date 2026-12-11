# wsm.zsh — the zsh-only half of wsm's shell integration.
#
# The `wsm cd` wrapper is portable and lives in ~/.config/sh/20-tools/wsm.sh. Only the completion is here.
# zcomp is stack/zsh's (10-lib/aliases.zsh), which loads before any 20-tools/ file, so no guard is needed.
# `zsrc -c wsm` regenerates the cached completion.

zcomp wsm
