# wim.sh — wim's shell integration (anfs/wim), in either shell: its completion.

command -v wim >/dev/null 2>&1 || return 0

anfs_complete wim
