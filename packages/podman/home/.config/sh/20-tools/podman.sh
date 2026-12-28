# podman.sh (anfs/podman), in either shell. Nothing without podman on PATH.

# podman the program, not anfs/pcm's podman() wrapper (command -v would find that function)
if [ "${ANFS_CLI_SHELL:-}" = zsh ]; then
  whence -p podman >/dev/null 2>&1 || return 0
else
  type -P podman >/dev/null 2>&1 || return 0
fi

# disables podman compose notification
export PODMAN_COMPOSE_WARNING_LOGS=false

anfs_complete podman

# The podman machine (macOS) is not started here: `pcm up` creates and starts it when a container
# needs it (and says so on a Mac without hardware virtualization); by hand, `podman machine start`.

# podman
alias pps="podman ps"
alias ppsa="pps --all"
alias prm="podman rm"

# podman compose
alias pc="podman compose"
alias pcd="pc down"
alias pcu="pc \up"
alias pcud="pc \up -"

# docker
alias docker=podman

# export DOCKER_HOST="unix://$HOME/.local/share/containers/podman/machine/podman.sock"
