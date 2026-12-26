#!/usr/bin/env bash

pre_install() {
  local cyan='\033[0;36m' nc='\033[0m'
  echo -e "${cyan}"
  cat << "EOF"
 ____   ____ __  __
|  _ \ / ___|  \/  |
| |_) | |   | |\/| |
|  __/| |___| |  | |
|_|    \____|_|  |_|

EOF
  echo -e "${cyan}Personal Container Manager${nc}"
}

# Nothing in ~/.config/anfs/tools/pcm: containers/ is where you put your own resources and settings, made
# when you do (core AGENTS.md, "Where files go"); nor in ~/.local/share/anfs/tools/pcm: a service's volumes
# are made when it first comes up (runtime.sh), so the install leaves nothing behind outside the
# package root

# Refuse removal while compose containers are running (override with ppm remove -f)
pre_remove() {
  command -v podman &>/dev/null || return 0
  local running
  running=$(podman ps --filter label=com.docker.compose.project --format '{{.Names}}' 2>/dev/null) || return 0
  [[ -z "$running" ]] && return 0
  echo "pcm has running containers:"
  printf '  %s\n' $running
  echo "Stop them first (pcm down <service>) or pass -f to remove anyway."
  return 1
}
