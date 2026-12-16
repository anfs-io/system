#!/usr/bin/env bash
#
# anfs install script — bootstraps the anfs toolkit (the stack core/system: ppm, pcm, psm, wsm and
# the anfs command)
#
# BOOTSTRAP SET: this runs under whatever bash started it, which on a vanilla Mac is 3.2, before
# Homebrew's bash exists. It and the libraries it sources (PPM_BOOTSTRAP_LIBS, ANFS_BOOTSTRAP_LIBS)
# must stay parseable and runnable there. Everything else is written for bash 5.2 (lib/anfs/bash.sh)
#
# WHAT THIS SCRIPT DOES:
#   1. Sources ppm's libraries and anfs's (lib/anfs/platform.sh, link.sh, manifest.sh, files.sh),
#      so this bootstrap reuses os()/platform(), ppm's brew_* helpers and the way it links instead
#      of copies: from the checkout it runs from, an existing clone, or a download (curl ... | bash)
#   2. Installs Homebrew's prerequisites (Debian: apt, Fedora: dnf packages, including git;
#      macOS: Xcode Command Line Tools), asking for sudo only when something is missing
#   3. Installs Homebrew if the machine has none (this user becomes its owner), or uses
#      the existing installation without writing to it when another user owns it
#   4. Installs the base tools from Homebrew: yq, mise (and bash on macOS) — ppm cannot parse a
#      package.yml (yq) until these exist, so they stay an imperative bootstrap. core/ppm also
#      declares them (brew:) so `ppm upgrade` keeps them current; ppm never records them as its
#      own, so they are never removed with it. ppm links files itself (lib/anfs/link.sh): no GNU stow
#   5. Clones anfs to ~/.local/share/anfs/sources/core (git is available now) and links its two
#      base packages into $HOME as their package.yml says: anfs (the anfs command, the libraries
#      every tool shares — ~/.local/lib/anfs, one directory link — anfs's settings, anfs.env,
#      and system.yml) and ppm (the ppm command, its libraries, its settings, ppm.env, and shell
#      integration).
#      That is what puts ~/.local/bin/{anfs,ppm} on PATH. Files protected with `ppm file protect`
#      are left alone.
#   6. Adds GitHub's published SSH host keys to ~/.ssh/known_hosts
#   7. Writes nothing into ~/.config but those links (core AGENTS.md, "Where files go"): no
#      user.yml (`anfs src add` makes it) and no settings file (a machine's own values are yours
#      to put in ~/.config/<tool>/<tool>.local.env)
#   8. With --repo: adds your customization repo (highest priority) under its name (--as, else the
#      alias its own user.yml gives it, else the repo's name; never "user", which is the layer:
#      an old host's "user" source is renamed to its name) and installs its anfs package, whose
#      user.yml (a link into the repo) is your source list
#   9. With --sources DIR: every source it would clone (core, the lists') that DIR has is linked
#      from DIR/<alias> instead, before anything would clone it; `anfs src update` never pulls a
#      linked source (a checkout elsewhere: unpushed work, read-only is fine)
#  10. Runs 'anfs src update', installs your login shell's package from stack (bash or zsh:
#      without it nothing puts Homebrew on an interactive shell's PATH), then 'anfs install
#      system': the stack core/system, the whole toolkit — pcm, psm, wsm and the software they
#      run on (podman, varlock, node) — tracked like any package and recorded as a stack, so
#      `anfs implode` can take it all out again. The base starts no background process: the bus,
#      the dashboard and chorus are the stack `chorus` (anfs install chorus), never installed
#      here. Then any requested packages
#
# FILES CREATED:
#   ~/.local/share/anfs/sources/<alias>/  one clone per source; anfs/ is the toolkit's own repo
#                                         (with --sources, a link to DIR/<alias> where DIR has it)
#   ~/.local/bin/{anfs,ppm,pcm,psm,wsm}   the commands (linked)
#   ~/.local/lib/{anfs,ppm,pcm}/          their libraries; lib/anfs (one link) is what every tool shares
#   ~/.config/anfs/system.yml             default sources (linked from core/anfs)
#   ~/.config/anfs/user.yml               with --repo only: your sources (a link into your repo)
#   ~/.config/anfs/anfs.env               anfs's settings, documented (linked from core/anfs); each
#                                         tool links its own ~/.config/<tool>/<tool>.env
#   ~/.local/state/ppm/installed/         what ppm installed
#
# EXTERNAL FETCHES:
#   https://github.com/anfs-io/system.git                                  the anfs repo (not
#                                                                      with --sources DIR/core)
#   https://raw.githubusercontent.com/anfs-io/system/...                  ppm's libraries and anfs's
#                                                                      bootstrap set, only when piped
#                                                                      (no checkout to read)
#   https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh  only when Homebrew is missing
#
# SUDO USAGE:
#   One password prompt to install missing prerequisites or to create the Homebrew prefix, and
#   on Linux one more for the distro's podman. Passwordless sudo is not required.
#
# SUPPORTED PLATFORMS: macOS, Debian 13 (and derivatives that declare ID_LIKE=debian),
#                      Fedora (and derivatives that declare ID_LIKE=fedora)
#
# OPTIONS:
#   --repo <url>    your customization repo (see `anfs onboard`), a git URL or a local path, added
#                   under the alias its own user.yml gives it, else the repo's name (lcuser for
#                   .../lcuser.git); never "user" (or set ANFS_INSTALL_REPO)
#   --as <alias>    --repo's alias, whatever its user.yml says (its entry there renamed to it)
#                   (or set ANFS_INSTALL_AS)
#   --sources DIR   local checkouts for the sources, one directory per alias (DIR/core, DIR/stack,
#                   ...): each source it would clone that DIR has is linked from there instead,
#                   and never pulled; the rest are cloned as usual. For unpushed work: a test
#                   machine's mounted working trees (or set ANFS_INSTALL_SOURCES)
#   --script-only   only clone anfs and link the base packages (needs yq: the
#                   base packages' package.yml says how they are linked)
#   --skip-deps     skip prerequisites and Homebrew setup (you manage them)
#   --no-shell      do not install your login shell's package (or set ANFS_INSTALL_SHELL=false)
#   <package...>    packages to install (or set ANFS_INSTALL_PACKAGES; none by default)
#
# Everything runs from main() on the last line, so a partially downloaded script does nothing.
#
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

BIN_DIR=$HOME/.local/bin
export PATH="$BIN_DIR:$PATH"

XDG_CONFIG_HOME=$HOME/.config
XDG_DATA_HOME=$HOME/.local/share
XDG_STATE_HOME=$HOME/.local/state

ANFS_CONFIG_HOME=$XDG_CONFIG_HOME/anfs
ANFS_SOURCES_HOME=$XDG_DATA_HOME/anfs/sources

ANFS_REPO_URL=https://github.com/anfs-io/system.git
ANFS_RAW_URL=https://raw.githubusercontent.com/anfs-io/system/refs/heads/main
ANFS_REPO_DIR=$ANFS_SOURCES_HOME/core
# The packages linked by hand before ppm can run: anfs (what every tool sources) and ppm itself
ANFS_BASE_PACKAGES="anfs ppm"
PPM_LIB_SUBDIR=packages/ppm/home/.local/lib/ppm
PPM_INSTALLED_DIR=$XDG_STATE_HOME/ppm/installed   # read by file.sh (protected.yml)

# What this installer found and what it added, so `anfs implode --all` removes exactly that much
ANFS_BOOTSTRAP_RECORD=$XDG_STATE_HOME/anfs/bootstrap
# Homes the toolkit's software creates outside its own dirs (mise and the tools it installs, the
# podman storage). One that already existed before the first install is never removed.
# The bare XDG dirs are listed too: when the toolkit made them, --all removes them once empty.
ANFS_TOOL_HOMES=".ssh .local/share/mise .local/state/mise .cache/mise .config/mise .rustup .cargo .npm
.cache/aube .cache/sigstore-rust .config/ruby .local/share/containers .config/containers .cache/containers
.cache/Homebrew .homebrew .local/share .local/state .local/bin .local/lib .local .config .cache"

# ppm's libraries this bootstrap reuses: platform/brew helpers, and how it links (protected files)
PPM_BOOTSTRAP_LIBS="core.sh platform.sh file.sh installer.sh"
# and anfs's: the platform, and what ppm's installer.sh links and copies with
ANFS_LIB_SUBDIR=packages/anfs/home/.local/lib/anfs
ANFS_BOOTSTRAP_LIBS="platform.sh link.sh manifest.sh files.sh"

# This script's own path; empty when piped (curl ... | bash), a file when run from a checkout
PPM_INSTALLER_PATH="${BASH_SOURCE[0]:-}"
ANFS_USER_LIST=$ANFS_CONFIG_HOME/user.yml

# From https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints
# (verified against api.github.com/meta); written directly instead of trusting ssh-keyscan
GITHUB_KNOWN_HOSTS='github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg=
github.com ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk='


info() { echo -e "${CYAN}==>${NC} $*"; }
warn() { echo -e "${YELLOW}Warning:${NC} $*" >&2; }
die()  { echo -e "${RED}Error:${NC} $*" >&2; exit 1; }


# Clone the anfs repo (which contains the base packages). No linking here — the commands land on
# PATH when the base packages are linked (stow_base).
clone_anfs() {
  mkdir -p "$BIN_DIR" "$ANFS_SOURCES_HOME" "$ANFS_CONFIG_HOME"
  link_source core
  if [[ ! -e "$ANFS_REPO_DIR" ]]; then
    command -v git >/dev/null 2>&1 || die "git is required to clone anfs (drop --skip-deps to install it)"
    git clone "$ANFS_REPO_URL" "$ANFS_REPO_DIR"
  fi
}


# --sources DIR: link source <alias> from DIR/<alias> when DIR has it and the source is not there
# yet. One already there (a re-run, a clone) is left, with a warning when it is not DIR's.
# `anfs src update` never clones or pulls a linked source (lib/anfs/sources.sh, gitsrc_linked).
link_source() {
  local alias="$1" from dest
  [[ -n "$sources_dir" ]] || return 0
  from="$sources_dir/$alias"
  dest="$ANFS_SOURCES_HOME/$alias"
  [[ -d "$from" ]] || return 0
  if [[ -e "$dest" || -L "$dest" ]]; then
    [[ -L "$dest" && "$(readlink "$dest")" == "$from" ]] ||
      warn "$dest is already there; not linking $from (remove it to use DIR's)"
    return 0
  fi
  mkdir -p "$ANFS_SOURCES_HOME"
  ln -s "$from" "$dest"
  info "Linked source $alias: $from"
}


# --sources DIR: link every source the lists name (system.yml, and user.yml once --repo put it
# there; inactive ones too: they are cloned like the rest) that DIR has, before `anfs src update` (or ppm's automatic update) would clone it
link_sources() {
  local alias
  [[ -n "$sources_dir" ]] || return 0
  for alias in $(anfs src list --json | yq -p json -o yaml -r '.[].source'); do
    link_source "$alias"
  done
}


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


# Source ppm's own libraries so this bootstrap reuses brew_prefix(), brew_owner(), brew_env(),
# system_pkg_*(), brew_missing(), brew_is_owner() instead of keeping copies here, and anfs's
# bootstrap set: os() and platform() (platform.sh), and link.sh, manifest.sh and files.sh, which
# ppm's installer.sh links and copies with. This runs before
# the clone: the prerequisites it installs are what provide git. The libraries come from, in order:
#   1. the checkout this script is running from (./install.sh, bash /src/core/install.sh)
#   2. --sources DIR's core (curl ... | bash -s -- --sources DIR)
#   3. an existing clone (a re-run)
#   4. a download from GitHub (curl ... | bash has no checkout)
source_libs() {
  local root="" tmp f
  [[ -f "$PPM_INSTALLER_PATH" ]] && root="$(cd "$(dirname "$PPM_INSTALLER_PATH")" && pwd)"
  if [[ -z "$root" || ! -f "$root/$PPM_LIB_SUBDIR/core.sh" ]]; then
    root="$ANFS_REPO_DIR"
    [[ -z "$sources_dir" || ! -f "$sources_dir/core/$PPM_LIB_SUBDIR/core.sh" ]] || root="$sources_dir/core"
  fi

  # installer.sh defines functions named install and remove; install.sh never runs those
  # commands itself, and child processes (the Homebrew installer) don't inherit them
  if [[ -f "$root/$PPM_LIB_SUBDIR/core.sh" ]]; then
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


# Add GitHub's host keys unless known_hosts already has an entry for github.com
setup_known_hosts() {
  local file="$HOME/.ssh/known_hosts"
  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"

  if [[ -f "$file" ]]; then
    if command -v ssh-keygen >/dev/null 2>&1; then
      # -F also matches hashed entries
      ssh-keygen -F github.com -f "$file" >/dev/null 2>&1 && return 0
    elif grep -q '^github\.com ' "$file"; then
      return 0
    fi
    # Don't join our first line onto a last line without a newline
    [[ -s "$file" && -n "$(tail -c1 "$file")" ]] && echo >> "$file"
  fi

  echo "$GITHUB_KNOWN_HOSTS" >> "$file"
  chmod 600 "$file"
  # The exact lines, so implode --all can take back what was added and nothing else
  mkdir -p "$(dirname "$ANFS_BOOTSTRAP_RECORD")"
  echo "$GITHUB_KNOWN_HOSTS" > "$(dirname "$ANFS_BOOTSTRAP_RECORD")/known_hosts"
  bootstrap_set known_hosts added
}


# Link the base packages, anfs and ppm, into $HOME: this is what puts ~/.local/bin/{anfs,ppm} on
# PATH and ~/.local/lib/{anfs,ppm} in place, so `anfs` and `ppm` become runnable. Idempotent. Uses
# ppm's own stow_package (their package.yml's links:, lib/anfs/link.sh), seeded with the files
# `ppm file protect` detached, so
# a re-run leaves protected files alone exactly as `ppm install` does. The plan keeps what is
# already linked and replaces a dangling link into the sources (a file that moved out of a
# package). A live link of the same path of an installed layer of the package (ppm's tracker holds
# it: your repo's anfs, whose anfs.env is linked over core's) is that layer's and left, so a rerun
# after --repo is idempotent (anfs-d7ro). Any other live link into another package stops the run
# as a conflict, as do plain files: the bootstrap never force-removes.
stow_base() {
  local pkg dir
  local force=false   # read by stow_package
  # where stow_package records the directories it makes (ppm_dirs_made), as ppm's own runs do
  local PPM_STATE_HOME="${PPM_STATE_HOME:-$XDG_STATE_HOME/ppm}"
  for pkg in $ANFS_BASE_PACKAGES; do
    dir="$ANFS_REPO_DIR/packages/$pkg"
    _reset_skip_file
    PPM_CURRENT_PACKAGE="core/$pkg" stow_package "$dir"
  done
}


# --repo: your customization repo (see `anfs onboard`), a git URL or a local path, registered at
# the top of your list (highest priority) under its name (`anfs src __own`): --as, else the alias
# its own user.yml gives it (the entry naming its URL or origin, GitHub's ssh and https forms
# alike, or its path), else the repo's name, with a warning when its list names none. There is no
# `user` alias (anfs-xyil): an old host's `user` source (old install.sh's) is renamed to its name
# first, records and links with it (anfs src rename), in one line. Its anfs package is a layer of
# core/anfs; installing it with -f replaces the user.yml `anfs src add` wrote with the repo's copy,
# which lists the repo itself under that same alias, and puts its anfs.env (if it ships one) over
# the default.
install_repo() {
  local alias pkg_dir
  alias=$(anfs src __own "$repo_url" ${repo_as:+"$repo_as"}) || die "could not add $repo_url as your repo"
  pkg_dir="$ANFS_SOURCES_HOME/$alias/packages/anfs"

  if [[ ! -d "$pkg_dir" ]]; then
    if [[ -L "$ANFS_USER_LIST" ]]; then
      warn "$repo_url has no anfs package; ~/.config/anfs/user.yml stays a link (to $(readlink "$ANFS_USER_LIST"))"
    else
      warn "$repo_url has no anfs package; ~/.config/anfs/user.yml stays a plain file"
    fi
    return 0
  fi

  ppm install -f "$alias/anfs"

  if [[ -e "$pkg_dir/home/.config/anfs/user.yml" && ! -L "$ANFS_USER_LIST" ]]; then
    warn "$ANFS_USER_LIST is not a link into your repo; edits there won't be saved in it"
  fi
}


# The user's login shell, by name (bash, zsh, ...): from the account record, which is what the
# next login starts, then $SHELL. Empty when neither says (a container with no passwd entry).
login_shell() {
  local user shell=""
  user=$(id -un)
  if [[ "$(os)" == "macos" ]]; then
    shell=$(dscl . -read "/Users/$user" UserShell 2>/dev/null | awk '{print $2}') || true
  elif command -v getent >/dev/null 2>&1; then
    shell=$(getent passwd "$user" 2>/dev/null | cut -d: -f7) || true
  fi
  [[ -n "$shell" ]] || shell="${SHELL:-}"
  echo "${shell##*/}"
}


# Install the login shell's package from stack. Homebrew, mise and the tools they install are on
# PATH only where a shell package's rc file runs `brew shellenv`: a stock ~/.profile (Debian) adds
# ~/.local/bin, so anfs and ppm resolve after a fresh install but brew and yq do not.
# Never fatal: a shell stack has no package for, or a failed install, leaves a hint instead.
# Sets installed_shell for the closing message.
install_shell() {
  local shell prefix
  shell=$(login_shell)

  if [[ -n "$shell" && -d "$ANFS_SOURCES_HOME/stack/packages/$shell" ]]; then
    if ppm install "stack/$shell"; then
      installed_shell="$shell"
      return 0
    fi
    warn "stack/$shell did not install; fix what it reported and run: ppm install stack/$shell"
  else
    warn "no shell package for your login shell (${shell:-unknown}); anfs ships bash and zsh"
  fi
  prefix=$(brew --prefix 2>/dev/null) || prefix=""
  [[ -z "$prefix" ]] ||
    warn "until then, add Homebrew to your shell's startup file: eval \"\$($prefix/bin/brew shellenv)\""
}


install_packages() {
  # The toolkit is the stack core/system: ppm, pcm, psm, wsm and the software they run on, each
  # tracked by ppm (re-linking the base packages) and recorded by anfs, so implode reverses it
  # 77: a step needs sudo and nobody here can give it (no terminal, no SUDO_ASKPASS); the tool said
  # what. Passed on as 77, so a remote caller knows to have it done and run this again (anfs-d29d)
  local rc=0
  anfs install system -y || rc=$?
  if (( rc == 77 )); then
    warn "the toolkit needs sudo for a step (said above): once an admin has done it, or in a terminal, run install.sh again"
    exit 77
  fi
  (( rc == 0 )) || exit "$rc"
  # What an old host left, as an upgrade clears it (ppm upgrade's first step; anfs-k1hm): the
  # packages no source has any more, the skill directories from before psm. A line each
  ppm __tidy || warn "clearing what the old install left failed: run ppm upgrade"
  local pkg
  for pkg in "$@"; do
    ppm install "$pkg"
  done
}


main() {
  local skip_deps=false script_only=false want_shell="${ANFS_INSTALL_SHELL:-true}"
  installed_shell=""
  repo_url="${ANFS_INSTALL_REPO:-}"
  repo_as="${ANFS_INSTALL_AS:-}"
  sources_dir="${ANFS_INSTALL_SOURCES:-}"
  local packages=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --skip-deps) skip_deps=true ;;
      --script-only) script_only=true ;;
      --no-shell) want_shell=false ;;
      --repo)
        [[ $# -ge 2 ]] || die "--repo requires a URL"
        repo_url="$2"
        shift
        ;;
      --as)
        [[ $# -ge 2 ]] || die "--as requires an alias"
        repo_as="$2"
        shift
        ;;
      --sources)
        [[ $# -ge 2 ]] || die "--sources requires a directory"
        sources_dir="$2"
        shift
        ;;
      -*) die "Unknown option: $1" ;;
      *) packages+=("$1") ;;
    esac
    shift
  done
  [[ -z "$repo_as" || -n "$repo_url" ]] || die "--as names --repo's alias: give --repo too"

  echo -e "${CYAN}"
  cat << "EOF"
    _    _   _ _____ ____
   / \  | \ | |  ___/ ___|
  / _ \ |  \| | |_  \___ \
 / ___ \| |\  |  _|  ___) |
/_/   \_\_| \_|_|   |____/

EOF
  echo -e "Agent Native Full Stack${NC}"

  [[ "$(id -u)" -ne 0 ]] || die "Run as your normal user, not root (Homebrew refuses to run as root)"
  if [[ -n "$sources_dir" ]]; then
    [[ -d "$sources_dir" ]] || die "--sources: $sources_dir is not a directory"
    sources_dir="$(cd "$sources_dir" && pwd)"
  fi

  source_libs

  if $script_only; then
    clone_anfs
    brew_env   # put an existing Homebrew (hence yq) on PATH if there is one
    stow_base
    exit 0
  fi

  [[ "$(platform)" != "unsupported" ]] || die "Unsupported platform. Supported: macOS, Debian 13, Fedora"

  if [[ ${#packages[@]} -eq 0 && -n "${ANFS_INSTALL_PACKAGES:-}" ]]; then
    read -ra packages <<< "$ANFS_INSTALL_PACKAGES"
  fi

  record_existing_homes
  if $skip_deps; then
    brew_env
  else
    setup_prereqs
    setup_brew
    command -v yq >/dev/null 2>&1 ||
      die "ppm needs yq on PATH after setup; check the Homebrew install above"
  fi

  clone_anfs   # after the prerequisites: they are what provide git
  stow_base
  setup_known_hosts
  link_sources   # before anything that may clone them: --repo's ppm install updates stale ones
  if [[ -n "$repo_url" ]]; then
    install_repo
    link_sources   # the repo's user.yml may name more
  fi
  anfs src update || warn "anfs src update skipped or failed for one or more sources"
  [[ "$want_shell" != true ]] || install_shell
  install_packages ${packages[@]+"${packages[@]}"}

  echo -e "\n${GREEN}Installation complete!${NC}"
  if [[ -n "$installed_shell" ]]; then
    echo -e "Installed stack/$installed_shell. Log out and back in, or run: ${CYAN}exec $installed_shell -l${NC}"
  fi
}

main "$@"
