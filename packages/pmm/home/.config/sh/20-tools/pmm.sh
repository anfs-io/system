# pmm.sh — pmm's shell integration (anfs/pmm), in either shell: its completion and `pmm cd`.

command -v pmm >/dev/null 2>&1 || return 0

anfs_complete pmm

# `pmm cd` and `pmm image cd` are core's: anfs_complete above gives pmm its function from its
# declared cd's (where `pmm path` and `pmm image path` say; none: the machines', the images')
