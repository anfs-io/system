#!/usr/bin/env bash
#
# anfs install script: the dependencies, the anfs formula, then `anfs setup`
#
# BOOTSTRAP SET: this runs under whatever bash started it, which on a vanilla Mac is 3.2, before
# Homebrew's bash exists. It and the libraries it sources (PPM_BOOTSTRAP_LIBS, ANFS_BOOTSTRAP_LIBS)
# must stay parseable and runnable there. Everything else is written for bash 5.2 (lib/anfs/bash.sh)
#
# WHAT THIS SCRIPT DOES:
#   1. Sources anfs's and ppm's bootstrap libraries (distro/lib: os()/platform(), the brew_*
#      helpers, system packages): from the checkout it runs from, or a download (curl ... | bash)
#   2. Installs Homebrew's prerequisites (Debian: apt, Fedora: dnf packages, including git;
#      macOS: Xcode Command Line Tools), asking for sudo only when something is missing
#   3. Installs Homebrew if the machine has none (this user becomes its owner), or uses
#      the existing installation without writing to it when another user owns it
#   4. Installs the base tools from Homebrew: yq, mise (and bash on macOS)
#   5. Installs anfs itself, the formula: brew install anfs-io/tap/anfs (the anfs command, the
#      library every tool shares and the package installer, ppm: core's distro/). --tap <path>
#      taps a local checkout of the tap instead (a test machine's, unpushed work)
#   6. Runs `anfs setup` (anfs help setup): the source core at the formula's release, its base
#      packages, your repo (--repo), the other sources, the toolkit (anfs install system), then
#      any packages named
#   7. Writes nothing into your shell's config (~/.zshrc, ~/.bashrc, ~/.profile: they are yours).
#      anfs setup prints the one optional line, eval "$(anfs shell init <shell>)"
#
# FILES CREATED: Homebrew's (the formulas), ~/.local/state/anfs/bootstrap (what this found and
# added, for anfs implode --all); the rest is anfs setup's (anfs help setup)
#
# EXTERNAL FETCHES:
#   https://raw.githubusercontent.com/anfs-io/system/...                  the bootstrap libraries,
#                                                                      only when piped
#   https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh  only when Homebrew is missing
#   https://github.com/anfs-io/homebrew-tap                             the tap (not with --tap)
#
# SUDO USAGE:
#   One password prompt to install missing prerequisites or to create the Homebrew prefix, and
#   on Linux one more for the distro's podman. Passwordless sudo is not required.
#
# SUPPORTED PLATFORMS: macOS, Debian 13 (and derivatives that declare ID_LIKE=debian),
#                      Fedora (and derivatives that declare ID_LIKE=fedora)
#
# OPTIONS (the rest go to anfs setup):
#   --tap <path>    tap anfs-io/tap from a local checkout (or set ANFS_INSTALL_TAP)
#   --repo <url>    your customization repo (anfs setup --repo; or set ANFS_INSTALL_REPO)
#   --as <alias>    --repo's alias (anfs setup --as; or set ANFS_INSTALL_AS)
#   --sources DIR   local checkouts for the sources, one directory per alias (anfs setup
#                   --sources; or set ANFS_INSTALL_SOURCES)
#   --skip-deps     skip prerequisites and Homebrew's setup (you manage them)
#   <package...>    packages to install too (or set ANFS_INSTALL_PACKAGES; none by default)
#
# Everything runs from main() on the last line, so a partially downloaded script does nothing.
#
set -euo pipefail

RED='\033[0;31m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
GREEN='\033[0;32m'
NC='\033[0m'

XDG_STATE_HOME=${XDG_STATE_HOME:-$HOME/.local/state}
ANFS_RAW_URL=https://raw.githubusercontent.com/anfs-io/system/refs/heads/main
ANFS_TAP=anfs-io/tap
ANFS_FORMULA=anfs-io/tap/anfs

# What this installer found and what it added, so `anfs implode --all` removes exactly that much
ANFS_BOOTSTRAP_RECORD=$XDG_STATE_HOME/anfs/bootstrap
# Homes the toolkit's software creates outside its own dirs (mise and the tools it installs, the
# podman storage). One that already existed before the first install is never removed.
# The bare XDG dirs are listed too: when the toolkit made them, --all removes them once empty.
ANFS_TOOL_HOMES=".ssh .local/share/mise .local/state/mise .cache/mise .config/mise .rustup .cargo .npm
.cache/aube .cache/sigstore-rust .config/ruby .local/share/containers .config/containers .cache/containers
.cache/Homebrew .homebrew .local/share .local/state .local/bin .local/lib .local .config .cache"

# The bootstrap libraries: anfs's platform, and ppm's brew and system-package helpers
ANFS_LIB_SUBDIR=distro/lib/anfs
ANFS_BOOTSTRAP_LIBS="platform.sh"
PPM_LIB_SUBDIR=distro/lib/ppm
PPM_BOOTSTRAP_LIBS="core.sh platform.sh"

# This script's own path; empty when piped (curl ... | bash), a file when run from a checkout
INSTALLER_PATH="${BASH_SOURCE[0]:-}"

info() { echo -e "${CYAN}==>${NC} $*"; }
warn() { echo -e "${YELLOW}Warning:${NC} $*" >&2; }
die()  { echo -e "${RED}Error:${NC} $*" >&2; exit 1; }

# Download a URL to a file with curl or wget (a fresh machine may have only one)
fetch() {
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$1" -o "$2"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$2" "$1"
  else
    die "curl or wget is required"
  fi
}


# The libraries this bootstrap reuses (os()/platform(), the brew_* helpers, system packages,
# sudo): from the checkout it runs from, else downloaded (curl ... | bash)
source_libs() {
  local root="" tmp f
  [[ -f "$INSTALLER_PATH" ]] && root="$(cd "$(dirname "$INSTALLER_PATH")" && pwd)"
  if [[ -n "$root" && -f "$root/$PPM_LIB_SUBDIR/core.sh" ]]; then
    for f in $ANFS_BOOTSTRAP_LIBS; do source "$root/$ANFS_LIB_SUBDIR/$f"; done
    for f in $PPM_BOOTSTRAP_LIBS; do source "$root/$PPM_LIB_SUBDIR/$f"; done
    return
  fi
  tmp=$(mktemp -d)
  mkdir -p "$tmp/anfs" "$tmp/ppm"
  for f in $ANFS_BOOTSTRAP_LIBS; do
    fetch "$ANFS_RAW_URL/$ANFS_LIB_SUBDIR/$f" "$tmp/anfs/$f" || die "Could not download anfs's $f"
  done
  for f in $PPM_BOOTSTRAP_LIBS; do
    fetch "$ANFS_RAW_URL/$PPM_LIB_SUBDIR/$f" "$tmp/ppm/$f" || die "Could not download ppm's $f"
  done
  for f in $ANFS_BOOTSTRAP_LIBS; do source "$tmp/anfs/$f"; done
  for f in $PPM_BOOTSTRAP_LIBS; do source "$tmp/ppm/$f"; done
  rm -rf "$tmp"   # sourcing has read them
}


# Homebrew base tools that ppm itself needs before it can run
base_formulas() {
  if [[ "$(os)" == "macos" ]]; then
    echo "yq mise bash"
  else
    echo "yq mise"
  fi
}


# Homebrew's prerequisites per Linux distro family (docs.brew.sh/Homebrew-on-Linux#requirements):
# a compiler toolchain, procps, curl, file and git. For Fedora these are individual packages (the
# equivalents of Debian's build-essential) rather than the development-tools group, so each one
# can be checked with rpm.
linux_prereqs() {
  case "$(platform)" in
    debian) echo "build-essential procps curl file git" ;;
    fedora) echo "gcc gcc-c++ make procps-ng curl file git" ;;
  esac
}


setup_prereqs() {
  case "$(platform)" in
    macos)
      # Without Homebrew, its installer installs the Command Line Tools itself
      if [[ -n "$(brew_prefix)" ]] && ! xcode-select -p >/dev/null 2>&1; then
        die "Xcode Command Line Tools are missing. Run: xcode-select --install, then re-run."
      fi
      ;;
    *)
      local missing
      missing=$(system_pkg_missing $(linux_prereqs) | tr '\n' ' ')
      missing="${missing%% }"; missing="${missing## }"
      [[ -z "$missing" ]] && return 0
      info "Installing prerequisites: $missing"
      system_pkg_install $missing || die "Failed to install prerequisites: $missing"
      ;;
  esac
}


# The bootstrap record: KEY=value lines in $ANFS_BOOTSTRAP_RECORD. A value set once is never
# overwritten (a re-run must not turn "installed" into "existing"); bootstrap_add appends words.
bootstrap_get() {
  [[ -f "$ANFS_BOOTSTRAP_RECORD" ]] || return 0
  sed -n "s/^$1=//p" "$ANFS_BOOTSTRAP_RECORD" | head -n1
}

bootstrap_set() {
  mkdir -p "$(dirname "$ANFS_BOOTSTRAP_RECORD")"
  [[ -n "$(bootstrap_get "$1")" ]] && return 0
  echo "$1=$2" >> "$ANFS_BOOTSTRAP_RECORD"
}

bootstrap_add() {
  local key="$1" word current tmp
  shift
  current=$(bootstrap_get "$key")
  for word in "$@"; do
    [[ " $current " == *" $word "* ]] || current="${current:+$current }$word"
  done
  mkdir -p "$(dirname "$ANFS_BOOTSTRAP_RECORD")"
  tmp=$(grep -v "^$key=" "$ANFS_BOOTSTRAP_RECORD" 2>/dev/null || true)
  { [[ -z "$tmp" ]] || printf '%s\n' "$tmp"; echo "$key=$current"; } > "$ANFS_BOOTSTRAP_RECORD"
}

# On the first run only: which of the tool homes are already there, i.e. not ours to remove
record_existing_homes() {
  [[ -n "$(bootstrap_get existing_homes)" ]] && return 0
  local rel found=""
  for rel in $ANFS_TOOL_HOMES; do
    [[ -e "$HOME/$rel" ]] && found="$found $rel"
  done
  # "-" for none, so the first run still counts as recorded
  found="${found# }"
  bootstrap_set existing_homes "${found:--}"
  bootstrap_set checked_homes "$(echo $ANFS_TOOL_HOMES)"
}

# Linux: a Homebrew prefix with no Homebrew in it that this user can write (a person made it for
# them, as brew_prefix_ask says). Homebrew's installer needs no sudo for that prefix, so it counts
# as created. macOS's installer needs sudo whatever is there.
brew_prefix_writable() {
  [[ "$(platform)" != macos ]] || return 1
  local p
  for p in $PPM_BREW_PREFIXES; do
    [[ "$p" != */opt/homebrew ]] || continue
    [[ -d "$p" && -w "$p" ]] && return 0
  done
  return 1
}

# What to ask an admin when the prefix needs sudo: on Linux, what makes it done (the prefix, owned
# by this user; a rerun then installs Homebrew into it with no sudo). Empty on macOS (the default).
brew_prefix_ask() {
  [[ "$(platform)" != macos ]] || return 0
  local p user
  for p in $PPM_BREW_PREFIXES; do [[ "$p" == */opt/homebrew ]] || break; done
  user=$(id -un)
  echo "Installing Homebrew needs sudo; ask an admin to create the Homebrew prefix for $user: sudo mkdir -p $p && sudo chown -R $user ${p%/*} (then run this again)"
}

# Install Homebrew if needed, load its environment, and make sure the base tools are present.
# Only the owner of the installation installs anything; other users are told what to ask for.
setup_brew() {
  local prefix
  prefix=$(brew_prefix)

  if [[ -z "$prefix" ]]; then
    if ! brew_prefix_writable; then
      _system_sudo "create the Homebrew prefix" "$(brew_prefix_ask)" || die "sudo is required to install Homebrew"
    fi
    info "Installing Homebrew; $(id -un) will own it"
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" </dev/null
    prefix=$(brew_prefix)
    [[ -n "$prefix" ]] || die "Homebrew was installed but none of these prefixes exist: $PPM_BREW_PREFIXES"
    bootstrap_set homebrew installed
    bootstrap_set homebrew_prefix "$prefix"
  else
    bootstrap_set homebrew existing
  fi

  brew_env

  local missing
  missing=$(brew_missing $(base_formulas) | tr '\n' ' ')
  missing="${missing%% }"; missing="${missing## }"
  [[ -z "$missing" ]] && return 0

  if brew_is_owner; then
    info "Installing base tools: $missing"
    brew install $missing </dev/null
    bootstrap_add formulas $missing
  else
    local owner
    owner=$(brew_owner)
    die "Homebrew at $prefix is owned by $owner and is missing: $missing
       Ask $owner to run: brew install $missing"
  fi
}


# The formula: tapped (a local checkout with --tap), installed, recorded
install_anfs() {
  local tap="$1"
  command -v brew >/dev/null 2>&1 || die "Homebrew is needed to install anfs (drop --skip-deps)"
  if [[ -n "$tap" ]]; then
    [[ -d "$tap" ]] || die "--tap: $tap is not a directory"
    tap="$(cd "$tap" && pwd)"
    if brew tap | grep -qx "$ANFS_TAP"; then
      [[ "$(git -C "$(brew --repository "$ANFS_TAP")" remote get-url origin 2>/dev/null)" == "$tap" ]] ||
        die "$ANFS_TAP is tapped already from elsewhere: brew untap $ANFS_TAP, then run this again"
    else
      info "Tapping $ANFS_TAP from $tap"
      brew tap "$ANFS_TAP" "$tap" </dev/null
      bootstrap_add taps "$ANFS_TAP"
    fi
  fi
  if brew list --formula "$ANFS_FORMULA" >/dev/null 2>&1; then
    info "anfs is installed: $(brew list --versions "$ANFS_FORMULA")"
    return 0
  fi
  brew_is_owner || die "Homebrew is owned by $(brew_owner); ask them to run: brew install $ANFS_FORMULA"
  info "Installing anfs ($ANFS_FORMULA)"
  brew install "$ANFS_FORMULA" </dev/null
  bootstrap_add formulas anfs
}


main() {
  local skip_deps=false tap="${ANFS_INSTALL_TAP:-}" anfs
  local -a setup=() packages=()
  [[ -z "${ANFS_INSTALL_REPO:-}" ]] || setup+=(--repo "$ANFS_INSTALL_REPO")
  [[ -z "${ANFS_INSTALL_AS:-}" ]] || setup+=(--as "$ANFS_INSTALL_AS")
  [[ -z "${ANFS_INSTALL_SOURCES:-}" ]] || setup+=(--sources "$ANFS_INSTALL_SOURCES")

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --skip-deps) skip_deps=true ;;
      --tap)
        [[ $# -ge 2 ]] || die "--tap requires a path"
        tap="$2"
        shift
        ;;
      --repo|--as|--sources)
        [[ $# -ge 2 ]] || die "$1 requires a value"
        setup+=("$1" "$2")
        shift
        ;;
      -*) die "Unknown option: $1" ;;
      *) packages+=("$1") ;;
    esac
    shift
  done
  if [[ ${#packages[@]} -eq 0 && -n "${ANFS_INSTALL_PACKAGES:-}" ]]; then
    read -ra packages <<< "$ANFS_INSTALL_PACKAGES"
  fi

  echo -e "${CYAN}"
  cat << "BANNER"
    _    _   _ _____ ____
   / \  | \ | |  ___/ ___|
  / _ \ |  \| | |_  \___ \
 / ___ \| |\  |  _|  ___) |
/_/   \_\_| \_|_|   |____/

BANNER
  echo -e "Agent Native Full Stack${NC}"

  [[ "$(id -u)" -ne 0 ]] || die "Run as your normal user, not root (Homebrew refuses to run as root)"
  source_libs
  [[ "$(platform)" != "unsupported" ]] || die "Unsupported platform. Supported: macOS, Debian 13, Fedora"

  record_existing_homes
  if $skip_deps; then
    brew_env
  else
    setup_prereqs
    setup_brew
    command -v yq >/dev/null 2>&1 || die "anfs needs yq on PATH after setup; check the Homebrew install above"
  fi
  install_anfs "$tap"
  hash -r
  anfs=$(command -v anfs) || die "anfs is installed but not on PATH (brew --prefix: $(brew --prefix))"

  "$anfs" setup ${setup[@]+"${setup[@]}"} ${packages[@]+"${packages[@]}"} </dev/null
  echo -e "\n${GREEN}Installation complete!${NC}"
}

main "$@"
