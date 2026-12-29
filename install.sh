#!/usr/bin/env bash
#
# anfs install script: Homebrew, a front door's formula (anfs-agents; anfs-fleet with --fleet;
# anfs-core alone with --core: each door brings what anfs runs on, anfs-core), then `anfs setup`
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
#   4. Installs a front door, its formula (anfs-k61py; the names, anfs-mku3m): by default the
#      agents door, brew install anfs-io/tap/anfs-agents; with --fleet the fleet door,
#      anfs-io/tap/anfs-fleet instead; with --core core alone, anfs-io/tap/anfs-core: just the
#      package manager, for your own machines. The doors depend on anfs-io/tap/anfs-core (the anfs
#      command, the library every tool shares and the package and stack installers, ppm and stm:
#      core's distro/) and git, and add their layer's setup file. The formulas declare what anfs
#      runs on (yq, jq, and bash on macOS; mise comes with the packages that need it, through
#      anfs/mise), so Homebrew installs those with it. Another door is a package later (ppm install
#      anfs/fleet, or anfs/agents): any order ends with the same machine. --tap <path> taps a
#      local checkout of the tap instead (a test machine's, unpushed work)
#   5. Runs `anfs setup` (anfs help setup): the source anfs/kernel at the formula's release,
#      its base packages, your repo (--repo), the other sources, the door's layer (agents: stm
#      install anfs/system, then its session host; fleet: ppm install anfs/fleet; core alone: none), then any
#      packages named
#   6. Writes nothing into your shell's config (~/.zshrc, ~/.bashrc, ~/.profile: they are yours).
#      It ends with the line your rc needs, eval "$(anfs shell init <shell>)", unless it has it
#
# FILES CREATED: Homebrew's (the door's formula and its dependencies), ~/.local/state/anfs/bootstrap (what this found and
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
# SUPPORTED PLATFORMS: macOS, Debian 13 (and derivatives that declare ID_LIKE=debian: Ubuntu,
#                      Raspbian), Fedora (and derivatives that declare ID_LIKE=fedora); on Linux a
#                      64-bit system, x86_64 or arm64 (aarch64), as Homebrew needs
#
# OPTIONS (the rest go to anfs setup):
#   --fleet         the fleet door: anfs-fleet instead of anfs-agents (or set _ANFS_INSTALL_FLEET=1)
#   --core          core alone: anfs-core, the package manager, no door (or set _ANFS_INSTALL_CORE=1)
#   --tap <path>    tap anfs-io/tap from a local checkout (or set _ANFS_INSTALL_TAP)
#   --repo <url>    your customization repo (anfs setup --repo; or set _ANFS_INSTALL_REPO)
#   --as <name>     --repo's organisation name, when not its GitHub owner (anfs setup --as; or set ANFS_INSTALL_AS)
#   --sources DIR   local checkouts for the sources, laid out as ~/.local/share/anfs/sources is:
#                   DIR/<org>/anfs, DIR/<org>/<name> (anfs setup --sources; or set
#                   _ANFS_INSTALL_SOURCES)
#   --skip-deps     skip prerequisites and Homebrew's setup (you manage them)
#   <package...>    packages to install too (or set _ANFS_INSTALL_PACKAGES; none by default)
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
# the front doors' formulas (anfs-k61py; their names, anfs-mku3m): the agents door's, the default,
# the fleet door's (--fleet), both on anfs-io/tap/anfs-core, and anfs-core itself, core alone (--core)
ANFS_FORMULA=anfs-io/tap/anfs-agents
ANFS_FLEET_FORMULA=anfs-io/tap/anfs-fleet
ANFS_CORE_FORMULA=anfs-io/tap/anfs-core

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


# Linux: Homebrew runs on a 64-bit system only, x86_64 or arm64 (aarch64). A single-board
# computer's 64-bit kernel may run a 32-bit system (Raspbian, the 32-bit edition: uname says
# aarch64, getconf LONG_BIT 32), where Homebrew's installer starts and its Ruby cannot run: said first, with what to
# install instead. _ANFS_INSTALL_ARCH and _ANFS_INSTALL_BITS stand in for uname -m and getconf (tests).
linux_arch_check() {
  [[ "$(platform)" != macos ]] || return 0
  local arch bits
  arch="${_ANFS_INSTALL_ARCH:-$(uname -m)}"
  bits="${_ANFS_INSTALL_BITS:-$(getconf LONG_BIT 2>/dev/null || echo 64)}"
  case "$arch" in
    x86_64|aarch64|arm64) ;;
    *) die "Homebrew runs on x86_64 or arm64 (aarch64) Linux only; this machine is $arch" ;;
  esac
  [[ "$bits" == 64 ]] ||
    die "this is a ${bits}-bit system on a 64-bit ($arch) processor, and Homebrew needs a 64-bit one: install its 64-bit edition (arm64: Debian, or the board maker's 64-bit system), then run this again"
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


# macOS: Homebrew's installer installs the Command Line Tools, and on a disk too full for them
# it shows only "xcode-select: error: invalid developer directory"; PackageKit's reason is in the
# install log (_ANFS_CLT_LOG). clt_log_lines is where the log ends before the installer runs;
# clt_space_check <that> dies naming the disk space when a line written since says so.
_ANFS_CLT_LOG=${_ANFS_CLT_LOG:-/var/log/install.log}
clt_log_lines() {
  [[ "$(platform)" == macos && -r "$_ANFS_CLT_LOG" ]] || { echo 0; return 0; }
  wc -l < "$_ANFS_CLT_LOG" | tr -d ' '
}

clt_space_check() {
  [[ "$(platform)" == macos && -r "$_ANFS_CLT_LOG" ]] || return 0
  ! xcode-select -p >/dev/null 2>&1 || return 0
  tail -n +"$(( ${1:-0} + 1 ))" "$_ANFS_CLT_LOG" | grep -q 'not enough space' || return 0
  local free
  free=$(df -g / 2>/dev/null | awk 'NR == 2 { print $4 }')
  die "not enough disk space for the Xcode Command Line Tools (${free:-?} GB free on /; Homebrew installs them): free some, or give the machine a bigger disk, then run this again"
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

# Install Homebrew if needed and load its environment. What anfs runs on comes with the formula
# (its depends_on), not from here.
setup_brew() {
  local prefix
  prefix=$(brew_prefix)

  if [[ -z "$prefix" ]]; then
    if ! brew_prefix_writable; then
      _system_sudo "create the Homebrew prefix" "$(brew_prefix_ask)" || die "sudo is required to install Homebrew"
    fi
    info "Installing Homebrew; $(id -un) will own it"
    local log_at
    log_at=$(clt_log_lines)
    if ! NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" </dev/null; then
      clt_space_check "$log_at"
      die "Homebrew's installer failed (its output is above)"
    fi
    prefix=$(brew_prefix)
    [[ -n "$prefix" ]] || die "Homebrew was installed but none of these prefixes exist: $PPM_BREW_PREFIXES"
    bootstrap_set homebrew installed
    bootstrap_set homebrew_prefix "$prefix"
  else
    bootstrap_set homebrew existing
  fi

  brew_env
}


# A door's formula (ANFS_FORMULA, ANFS_FLEET_FORMULA or ANFS_CORE_FORMULA: the second argument):
# tapped (a local checkout with --tap), installed with its dependencies, recorded
install_anfs() {
  local tap="$1" formula="${2:-$ANFS_FORMULA}" name
  name="${formula##*/}"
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
  if brew list --formula "$formula" >/dev/null 2>&1; then
    info "$name is installed: $(brew list --versions "$formula")"
    return 0
  fi
  brew_is_owner || die "Homebrew is owned by $(brew_owner); ask them to run: brew install $formula"
  info "Installing $name ($formula)"
  # the tap trusted (ppm's platform.sh): Homebrew trusts only the formula named, and refuses
  # anfs-core, its dependency from the same tap, until the tap is (anfs-k61py, task 7)
  brew_trust_taps "$formula"
  brew install "$formula" </dev/null
  # anfs-core too: a door's dependency, which an uninstall of the door's formula alone would leave
  if [[ "$name" == anfs-core ]]; then bootstrap_add formulas anfs-core
  else bootstrap_add formulas "$name" anfs-core
  fi
}


usage() {
  cat << "USAGE"
Usage: install.sh [--fleet | --core] [--tap <path>] [--repo <url> [--as <name>]] [--sources DIR] [--skip-deps] [package...]

Installs Homebrew (when missing), a front door's formula, then runs `anfs setup`.

  (default)       the agents door: anfs-io/tap/anfs-agents (spaces, document stores, agents)
  --fleet         the fleet door: anfs-io/tap/anfs-fleet (a fleet's machines; or _ANFS_INSTALL_FLEET=1)
  --core          core alone: anfs-io/tap/anfs-core, just the package manager, for your own
                  machines (or _ANFS_INSTALL_CORE=1)
                  Another door later is a package: ppm install anfs/fleet,
                  ppm install anfs/agents
  --tap <path>    tap anfs-io/tap from a local checkout (or _ANFS_INSTALL_TAP)
  --repo <url>    your customization repo (anfs setup --repo; or _ANFS_INSTALL_REPO)
  --as <name>     --repo's organisation name, when not its GitHub owner (or ANFS_INSTALL_AS)
  --sources DIR   local checkouts for the sources (anfs setup --sources; or _ANFS_INSTALL_SOURCES)
  --skip-deps     skip prerequisites and Homebrew's setup (you manage them)
  <package...>    packages to install too (or _ANFS_INSTALL_PACKAGES)
  -h, --help      this help
USAGE
}


main() {
  local skip_deps=false tap="${_ANFS_INSTALL_TAP:-}" anfs formula="$ANFS_FORMULA"
  [[ -z "${_ANFS_INSTALL_FLEET:-}" || "${_ANFS_INSTALL_FLEET}" == 0 ]] || formula="$ANFS_FLEET_FORMULA"
  [[ -z "${_ANFS_INSTALL_CORE:-}" || "${_ANFS_INSTALL_CORE}" == 0 ]] || formula="$ANFS_CORE_FORMULA"
  local -a setup=() packages=()
  [[ -z "${_ANFS_INSTALL_REPO:-}" ]] || setup+=(--repo "$_ANFS_INSTALL_REPO")
  [[ -z "${ANFS_INSTALL_AS:-}" ]] || setup+=(--as "$ANFS_INSTALL_AS")
  [[ -z "${_ANFS_INSTALL_SOURCES:-}" ]] || setup+=(--sources "$_ANFS_INSTALL_SOURCES")

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --skip-deps) skip_deps=true ;;
      --fleet) formula="$ANFS_FLEET_FORMULA" ;;
      --core) formula="$ANFS_CORE_FORMULA" ;;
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
      -h|--help) usage; exit 0 ;;
      -*) die "Unknown option: $1 (install.sh --help)" ;;
      *) packages+=("$1") ;;
    esac
    shift
  done
  if [[ ${#packages[@]} -eq 0 && -n "${_ANFS_INSTALL_PACKAGES:-}" ]]; then
    read -ra packages <<< "$_ANFS_INSTALL_PACKAGES"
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

  linux_arch_check
  record_existing_homes
  if $skip_deps; then
    brew_env
  else
    setup_prereqs
    setup_brew
  fi
  install_anfs "$tap" "$formula"
  hash -r
  anfs=$(command -v anfs) || die "anfs is installed but not on PATH (brew --prefix: $(brew --prefix))"

  # (the rc's line is said last, here: setup leaves it to this, _ANFS_SETUP_RC_LINE)
  _ANFS_SETUP_RC_LINE=off "$anfs" setup ${setup[@]+"${setup[@]}"} ${packages[@]+"${packages[@]}"} </dev/null
  echo -e "\n${GREEN}Installation complete!${NC}"
  rc_line_say "$anfs"
}

# rc_line_say <anfs>: the last thing said, the line a new shell needs in your rc (anfs writes
# into none), unless your rc has it already. The packages are linked into the package root, so no
# rc of theirs reaches your home: without it a new shell has no Homebrew, ~/.local/bin, XDG or the
# tools' snippets. anfs by the path this found it at: a new shell has no Homebrew on PATH before it
rc_line_say() {
  local anfs="$1" sh="${SHELL##*/}" rc="" shown="your shell's rc"
  case "$sh" in
    zsh) rc="${ZDOTDIR:-$HOME}/.zshrc" ;;
    bash) rc="$HOME/.bashrc" ;;
    *) sh="<zsh|bash>" ;;
  esac
  if [[ -n "$rc" ]]; then
    if [[ -f "$rc" ]] && grep -qE '^[^#]*anfs shell init' "$rc"; then return 0; fi
    shown="$rc"
    [[ "$rc" != "$HOME"/* ]] || shown="~/${rc#"$HOME"/}"
  fi
  echo -e "\n${CYAN}==>${NC} Add this line to $shown, then open a new shell:"
  echo "  eval \"\$($anfs shell init $sh)\""
}

main "$@"
