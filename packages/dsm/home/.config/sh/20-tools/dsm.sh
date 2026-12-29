# dsm.sh — dsm's shell integration (anfs/dsm), in either shell: its completion, and with it
# `dsm store cd` (core's: anfs_complete gives dsm its function from its declared cd, to where
# `dsm store path` says; no store: the current directory's).

command -v dsm >/dev/null 2>&1 || return 0

anfs_complete dsm
