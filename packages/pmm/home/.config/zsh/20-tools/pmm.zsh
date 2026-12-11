# pmm.zsh — pmm's zsh-only integration: its completion. The `pmm cd` and `pmm image cd` wrapper is
# portable and lives in ~/.config/sh/20-tools/pmm.sh.

(( $+functions[zcomp] )) && zcomp pmm
