# podman.sh (core/podman), in either shell. Nothing without podman on PATH.

# podman the program, not core/pcm's podman() wrapper (command -v would find that function)
if [ "${ANFS_SHELL:-}" = zsh ]; then
  whence -p podman >/dev/null 2>&1 || return 0
else
  type -P podman >/dev/null 2>&1 || return 0
fi

# disables podman compose notification
export PODMAN_COMPOSE_WARNING_LOGS=false

anfs_complete podman

# On macOS, start the machine when it is not running. This asks `podman machine inspect` on every
# interactive start. command: core/pcm's podman() wrapper (20-tools/pcm.sh) need not be defined yet
if [ "$(os)" = "macos" ] && [ "$(command podman machine inspect --format '{{.State}}' 2>/dev/null)" != "running" ]; then
  command podman machine start
fi

# podman
alias pps="podman ps"
alias ppsa="pps --all"
alias prm="podman rm"

# podman compose
alias pc="podman compose $@"
alias pcd="pc down $@"
alias pcu="pc \up $@"
alias pcud="pc \up - $@"

# docker
alias docker=podman

# export DOCKER_HOST="unix://$HOME/.local/share/containers/podman/machine/podman.sock"
