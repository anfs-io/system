# iso.sh (20-tools) — iso's completion, and with it `iso source cd [source|id]` (core's:
# anfs_complete gives iso its function from its declared cd, to where `iso source path` says;
# none: yours), in either shell (anfs/iso). zsh's noglob alias is anfs/core's zsh/20-tools/anfs.zsh.

command -v iso >/dev/null 2>&1 || return 0

anfs_complete iso
