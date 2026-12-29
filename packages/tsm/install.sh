# anfs/tsm — this host's Tailscale client, and `tsm`, which joins and serves it from config
#
# Linux keeps the vendor installer: it adds Tailscale's own repo and signing key and sets
# up the tailscaled systemd service, none of which ppm's brew/cask/system vocabulary can
# express. macOS gets the cask, declared in package.yml.

_TSM_CONFIG="${ANFS_TSM_TAILSCALE_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/tailscale}/config.yml"

pre_install() {
  local cyan='\033[0;36m' nc='\033[0m'
  echo -e "${cyan}"
  cat << "EOF"
 _____ ____  __  __
|_   _/ ___||  \/  |
  | | \___ \| |\/| |
  | |  ___) | |  | |
  |_| |____/|_|  |_|

EOF
  echo -e "${cyan}Tailscale Manager${nc}"
}

# Gate on the binary, not on the service.
#
# The old check was `systemctl is-active --quiet tailscaled`, which re-ran the vendor
# installer every time the daemon merely happened to be stopped — a reinstall to fix a
# stopped service. Installing and enabling are separate concerns, so they are separate
# steps: install only when the binary is absent, then always make sure the unit is up.
install_linux() {
  if ! command -v tailscale >/dev/null 2>&1; then
    curl -fsSL https://tailscale.com/install.sh | sh || {
      ppm_fail "the Tailscale vendor installer failed; see https://tailscale.com/kb/1031/install-linux"
      return
    }
  fi

  # A container has no systemd; that is not a failure, it just means no unit to enable.
  command -v systemctl >/dev/null 2>&1 || {
    user_message "No systemd here, so tailscaled was not enabled.\nStart it by hand: sudo tailscaled --tun=userspace-networking &"
    return 0
  }

  systemctl is-enabled --quiet tailscaled 2>/dev/null && systemctl is-active --quiet tailscaled && return 0

  _system_sudo "enable and start tailscaled" \
    "tailscaled is installed but not running. Start it with:\n  sudo systemctl enable --now tailscaled" || return 0
  sudo -n systemctl enable --now tailscaled 2>/dev/null \
    || user_message "Could not enable tailscaled. Run: sudo systemctl enable --now tailscaled"
}

# The install only installs (anfs-zob9x Q3): joining and serving change how this host is reached,
# so they are commands a person runs at a terminal (or fleet's step on a node), never a side
# effect of an install no plan shows. It says the two commands.
post_install() {
  local serve="${ANFS_TSM_TAILSCALE_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/tailscale}/serve.yml"
  if [[ ! -f "$_TSM_CONFIG" ]]; then
    user_message "Tailscale is installed. No tailnet config at $_TSM_CONFIG: this host has not joined.\nCopy the example to start:\n  cp ~/.config/tailscale/config.example.yml $_TSM_CONFIG\nThen: tsm help prereqs && tsm join"
  else
    user_message "Tailscale is installed. Join this host with:\n  tsm join"
  fi
  [[ ! -f "$serve" ]] || user_message "Serve what $serve declares with:\n  tsm serve apply"
  return 0
}

post_remove() {
  user_message "tailscaled was left installed and this node is still on the tailnet.\nTo leave: sudo tailscale logout && sudo systemctl disable --now tailscaled\nYour config in ~/.config/tailscale/ was left in place."
}
