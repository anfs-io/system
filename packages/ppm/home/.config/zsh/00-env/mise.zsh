# mise activation for zsh (core/ppm; ppm installs mise as a core component). In 00-env/ because
# activating puts every mise-installed tool on PATH at once, which the 20-tools/ files' command -v
# guards need. Its completion and mconf are 20-tools/mise.zsh; its aliases .config/sh/20-tools/mise.sh.

command -v mise >/dev/null 2>&1 || return

eval "$(mise activate zsh)"
