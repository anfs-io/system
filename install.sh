#!/usr/bin/env bash
#
# anfs install script: Homebrew, a front door's formula (anfs-agents; anfs-fleet with --fleet;
# anfs-core alone with --core: each door brings what anfs runs on, anfs-core), then `anfs setup`;
# with --dev the kernel at main instead of a formula, for developers and testers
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
#      packages named (setup's --install)
#   6. Your login shell's rc gets anfs's line, eval "$(<anfs> shell init <shell>)" (Homebrew,
#      ~/.local/bin, the XDG directories and the tools' snippets: anfs-ly8tf), in a marked block
#      (# >>> anfs >>> ... # <<< anfs <<<) at its end: zsh's ~/.zshrc; bash's ~/.bashrc, and the
#      file a login bash reads (~/.bash_profile, ~/.bash_login or ~/.profile; none: macOS
#      ~/.bash_profile, Linux ~/.profile) sources ~/.bashrc when it does not. Created when missing;
#      skipped when the rc has the line already (a rerun writes nothing twice); never through a
#      link; recorded, so anfs implode --all takes out exactly the block (and a file it created,
#      once empty). --no-modify-rc: nothing written, the line said instead
#   7. anfs's PATH (anfs-h8y1b): a second block (# >>> anfs path >>> ... # <<< anfs path <<<), PATH
#      only (anfs shell path's directories: ~/.local/bin, the package root's bin, Homebrew's; no shell
#      start, no eval), at the top of the file a non-interactive shell reads, so ssh <host>
#      <command>, zsh -c, zsh -lc and bash -lc find the tools: zsh's ~/.zshenv; bash's ~/.bashrc,
#      above a distro's interactive-only guard (Debian's returns early), and the file a login bash
#      reads. As the rc's block: never twice, never through a link, recorded (rc_path_blocks), so
#      anfs implode --all takes it out, each file as it was; --no-modify-rc: said instead
#   8. --shell (anfs-h8y1b Q3): anfs's whole shell, opted into: the login shell's package,
#      anfs/<shell> (zsh's or bash's), installed with the rest (setup's --install; ppm install
#      anfs/<shell> any time after). It takes over the shell: its prompt, aliases, completion and
#      command-line tools, and where packages are linked into the home its rc files (yours kept
#      aside, <file>.pre-anfs; ppm remove puts them back). Without it nothing of your shell but the
#      two blocks is touched
#
# --dev (anfs-qu6ti): a developer's or tester's machine, on main. Steps 1-3 as above (the
#   libraries from main, with the paths register and its reader, roots.sh); then, instead of 4 and 5:
#   4. What anfs runs on, from the tap's formulas, never a list of its own: the door's formula and
#      the anfs-io/tap formulas it depends on (anfs-core) are read (--tap's checkout, else the tap
#      on GitHub) for their depends_on, the OS's block (on_macos, on_linux) included; those
#      Homebrew has not are installed and recorded. None of anfs's formulas is installed, no tap
#      tapped
#   5. The kernel (the source anfs/kernel) cloned at main into its source path (the paths
#      register's: anfs path show source); one there is used as it is (anfs source pull updates
#      it); --sources DIR's anfs/kernel instead, linked by setup
#   6. The clone's `anfs setup --dev --door <door>`: ~/.local/bin/{anfs,ppm,stm} and ANFS_LIB are
#      the clone's distro/, the packages link from the sources' clones, so a pull is live; the
#      door's layer only (agents by default, --fleet, --core: none); --repo, --as, --sources and
#      the packages passed on. anfs --version and anfs validate say "dev, on main at <sha>"; anfs
#      implode --all removes what the record says this added, as for a formula's install
#   7. The rc's line and the PATH block as above (6, 7), naming ~/.local/bin/anfs
#
# LAST (anfs-9hqnm): the dashboard (anfs/ui, the agents door's) in the browser at its first page,
#   where a new person is onboarded, once it answers (anfs ui status, at most
#   _ANFS_INSTALL_UI_WAIT seconds, 60; never a dead page: it says how to start it instead); its
#   URL is said always. Only where there is a desktop (macOS's GUI session, Linux's DISPLAY or
#   WAYLAND_DISPLAY), never headless: over SSH (SSH_CONNECTION, SSH_TTY), CI, no display, or
#   --no-ui. An install whose setup failed opens nothing (anfs-8fwow)
#
# FILES CREATED: Homebrew's (the door's formula and its dependencies; --dev: the prerequisites it
# installed), ~/.local/state/anfs/bootstrap (what this found and added, for anfs implode --all);
# the rc's block and the PATH block (and their files, when there were none); --dev: the kernel's clone; the rest is anfs
# setup's (anfs help setup)
#
# EXTERNAL FETCHES:
#   https://raw.githubusercontent.com/anfs-io/system/...                  the bootstrap libraries,
#                                                                      only when piped
#   https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh  only when Homebrew is missing
#   https://github.com/anfs-io/homebrew-tap                             the tap (not with --tap)
#   https://raw.githubusercontent.com/anfs-io/homebrew-tap/...          --dev: the formulas it reads
#                                                                      (not with --tap)
#   https://github.com/anfs-io/system.git                               --dev: the kernel, cloned
#                                                                      (ANFS_SETUP_CORE_URL)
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
#   --dev           the kernel at main, its tools run from the clone, none of anfs's formulas, no tap
#                   (above; or set _ANFS_INSTALL_DEV=1)
#   --skip-deps     skip prerequisites and Homebrew's setup (you manage them; --dev: what anfs
#                   runs on too)
#   --no-modify-rc  write nothing into your shell's files (the rc's line, the PATH block): they
#                   are said instead (or set _ANFS_INSTALL_NO_MODIFY_RC=1)
#   --shell         anfs's whole shell: the login shell's package, anfs/<shell> (or set
#                   _ANFS_INSTALL_SHELL_PKG=1)
#   --no-ui         never open the dashboard in a browser, its URL said only (or set
#                   _ANFS_INSTALL_NO_UI=1); headless (SSH, CI, no display) is the same by itself
#   <package...>    packages to install too (or set _ANFS_INSTALL_PACKAGES; none by default):
#                   anfs setup --install a,b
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
# --dev: the tap's formulas, read for what anfs runs on (not with --tap), and the kernel's repo,
# cloned at main (anfs setup's ANFS_SETUP_CORE_URL, the same setting)
ANFS_TAP_RAW_URL=https://raw.githubusercontent.com/anfs-io/homebrew-tap/refs/heads/main
ANFS_CORE_URL=${ANFS_SETUP_CORE_URL:-https://github.com/anfs-io/system.git}
# the front doors' formulas (anfs-k61py; their names, anfs-mku3m): the agents door's, the default,
# the fleet door's (--fleet), both on anfs-io/tap/anfs-core, and anfs-core itself, core alone (--core)
ANFS_FORMULA=anfs-io/tap/anfs-agents
ANFS_FLEET_FORMULA=anfs-io/tap/anfs-fleet
ANFS_CORE_FORMULA=anfs-io/tap/anfs-core

# What this installer found and what it added, so `anfs implode --all` removes exactly that much
ANFS_BOOTSTRAP_RECORD=$XDG_STATE_HOME/anfs/bootstrap
# Homes the toolkit's software creates outside its own dirs (mise and the tools it installs, the
# podman storage, the updater's logs, the libraries' links). One that already existed before the
# first install is never removed.
# The bare XDG dirs are listed too: when the toolkit made them, --all removes them once empty.
ANFS_TOOL_HOMES=".ssh .local/share/mise .local/state/mise .cache/mise .config/mise .rustup .cargo .npm
.cache/aube .cache/sigstore-rust .config/ruby .local/share/containers .config/containers .cache/containers
.cache/Homebrew .homebrew .local/state/anfs-updater .local/lib/anfs
.local/share .local/state .local/bin .local/lib .local .config .cache"

# The bootstrap libraries: anfs's platform, and ppm's brew and system-package helpers
ANFS_LIB_SUBDIR=distro/lib/anfs
ANFS_BOOTSTRAP_LIBS="platform.sh"
# --dev: the paths register and its reader (where the kernel is cloned), read before the clone
ANFS_DEV_LIBS="roots.sh paths"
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
# sudo; --dev: the paths register, read here, before the files go): from the checkout it runs
# from, else downloaded (curl ... | bash). Usage: source_libs [true: --dev]
source_libs() {
  local dev="${1:-false}" root="" tmp f anfs_libs="$ANFS_BOOTSTRAP_LIBS"
  [[ "$dev" != true ]] || anfs_libs="$anfs_libs $ANFS_DEV_LIBS"
  [[ -f "$INSTALLER_PATH" ]] && root="$(cd "$(dirname "$INSTALLER_PATH")" && pwd)"
  if [[ -n "$root" && -f "$root/$PPM_LIB_SUBDIR/core.sh" ]]; then
    for f in $anfs_libs; do [[ "$f" != *.sh ]] || source "$root/$ANFS_LIB_SUBDIR/$f"; done
    for f in $PPM_BOOTSTRAP_LIBS; do source "$root/$PPM_LIB_SUBDIR/$f"; done
    [[ "$dev" != true ]] || anfs_paths_load
    return
  fi
  tmp=$(mktemp -d)
  mkdir -p "$tmp/anfs" "$tmp/ppm"
  for f in $anfs_libs; do
    fetch "$ANFS_RAW_URL/$ANFS_LIB_SUBDIR/$f" "$tmp/anfs/$f" || die "Could not download anfs's $f"
  done
  for f in $PPM_BOOTSTRAP_LIBS; do
    fetch "$ANFS_RAW_URL/$PPM_LIB_SUBDIR/$f" "$tmp/ppm/$f" || die "Could not download ppm's $f"
  done
  for f in $anfs_libs; do [[ "$f" != *.sh ]] || source "$tmp/anfs/$f"; done
  for f in $PPM_BOOTSTRAP_LIBS; do source "$tmp/ppm/$f"; done
  # (roots.sh reads the register beside it: now, while it is there)
  [[ "$dev" != true ]] || anfs_paths_load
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


# --- --dev ----------------------------------------------------------------------------------------

# A formula's runtime dependencies on this OS, one a line: its depends_on "<name>" lines, those in
# the other OS's block (on_macos, on_linux) and build or test ones left out. The formula file is
# --tap's checkout's (<tap>/Formula/<name>.rb), else the tap's on GitHub, fetched into <tmp>.
# Usage: formula_deps <tap dir or ""> <name> <tmp>
formula_deps() {
  local tap="$1" name="$2" file
  if [[ -n "$tap" ]]; then
    file="$tap/Formula/$name.rb"
    [[ -f "$file" ]] || die "--tap: $tap has no Formula/$name.rb"
  else
    file="$3/$name.rb"
    fetch "$ANFS_TAP_RAW_URL/Formula/$name.rb" "$file" || die "Could not download the tap's $name.rb ($ANFS_TAP_RAW_URL)"
  fi
  awk -v os="$(os)" '
    /^[[:space:]]*on_macos[[:space:]]+do/ { blk = "macos"; next }
    /^[[:space:]]*on_linux[[:space:]]+do/ { blk = "linux"; next }
    blk != "" && /^[[:space:]]*end[[:space:]]*$/ { blk = ""; next }
    /^[[:space:]]*depends_on[[:space:]]+"[^"]+"/ {
      if (blk != "" && blk != os) next
      if ($0 ~ /=>[[:space:]]*\[?[[:space:]]*:(build|test)/) next
      match($0, /"[^"]+"/)
      print substr($0, RSTART + 1, RLENGTH - 2)
    }' "$file"
}

# What anfs runs on, from the formulas (never a list of this script's), into REPLY: the door's
# formula's dependencies and, through each anfs-io/tap formula it depends on (anfs-core), theirs,
# in the order found, once each; anfs's own formulas are not in it.
# Usage: prereq_formulas <tap dir or ""> <formula>
prereq_formulas() {
  local tap="$1" queue="${2##*/}" seen=" " out="" name dep deps tmp
  tmp=$(mktemp -d)
  while [[ -n "$queue" ]]; do
    name="${queue%% *}"
    if [[ "$queue" == *" "* ]]; then queue="${queue#* }"; else queue=""; fi
    case "$seen" in *" $name "*) continue ;; esac
    seen="$seen$name "
    deps=$(formula_deps "$tap" "$name" "$tmp") || { rm -rf "$tmp"; exit 1; }
    for dep in $deps; do
      case "$dep" in
        "$ANFS_TAP"/*) queue="${queue:+$queue }${dep##*/}" ;;
        *) [[ " $out " == *" $dep "* ]] || out="${out:+$out }$dep" ;;
      esac
    done
  done
  rm -rf "$tmp"
  REPLY="$out"
}

# --dev's Homebrew step: what anfs runs on that Homebrew has not, installed and recorded (so anfs
# implode --all takes those, and nothing that was here before); none of anfs's formulas, no tap.
# Usage: install_prereqs <tap dir or ""> <formula>
install_prereqs() {
  local tap="$1" formula="$2" name have="" missing=""
  command -v brew >/dev/null 2>&1 || die "Homebrew is needed for what anfs runs on (drop --skip-deps)"
  if [[ -n "$tap" ]]; then
    [[ -d "$tap" ]] || die "--tap: $tap is not a directory"
    tap="$(cd "$tap" && pwd)"
  fi
  prereq_formulas "$tap" "$formula"
  for name in $REPLY; do
    if brew list --formula "$name" >/dev/null 2>&1; then have="$have $name"; else missing="$missing $name"; fi
  done
  [[ -z "$have" ]] || info "What anfs runs on, here already:$have"
  [[ -n "$missing" ]] || return 0
  brew_is_owner || die "Homebrew is owned by $(brew_owner); ask them to run: brew install$missing"
  info "Installing what anfs runs on (${formula##*/}'s dependencies):$missing"
  # shellcheck disable=SC2086
  brew install $missing </dev/null || die "Homebrew could not install:$missing"
  # shellcheck disable=SC2086
  bootstrap_add formulas $missing
}

# --dev: the kernel (the source anfs/kernel) at main, its directory into REPLY: --sources DIR's
# anfs/kernel when it has one (setup links it); else its source path, the paths register's (anfs
# path show source), cloned at main, or used as it is when there (a rerun: anfs source pull
# updates it). Usage: clone_core [sources DIR]
clone_core() {
  local sources="${1:-}" dir
  if [[ -n "$sources" && -x "$sources/anfs/kernel/distro/bin/anfs" ]]; then
    REPLY="$(cd "$sources/anfs/kernel" && pwd)"
    info "The kernel from --sources: $REPLY"
    return 0
  fi
  anfs_path_reply source data org=anfs label=kernel || die "the paths register has no source path: ${ANFS_PATH_ERROR:-}"
  dir="$REPLY"
  if [[ -e "$dir" || -L "$dir" ]]; then
    [[ -x "$dir/distro/bin/anfs" ]] || die "$dir is there and is not anfs's kernel: move it away, then run this again"
    info "The kernel is cloned already: $dir (anfs source pull brings what is pushed)"
    return 0
  fi
  command -v git >/dev/null 2>&1 || die "git is needed to clone the kernel (drop --skip-deps)"
  info "Cloning the kernel at main into $dir"
  mkdir -p "${dir%/*}"
  git clone -q --branch main "$ANFS_CORE_URL" "$dir" </dev/null || die "Could not clone the kernel from $ANFS_CORE_URL"
  REPLY="$dir"
}


# setup_failed <exit> <setup's command...>: anfs setup failed (anfs-8fwow): its step said above
# (setup names it), the command that finishes it, never "complete"; no rc line, no dashboard;
# this script exits with setup's status (77: a step needs sudo, anfs-d29d)
setup_failed() {
  local rc="$1" cmd="" a
  shift
  for a in "$@"; do cmd="${cmd:+$cmd }$(printf '%q' "$a")"; done
  [[ "$1" != "$HOME"/* ]] || cmd="~/${cmd#"$(printf '%q' "$HOME")"/}"
  echo -e "\n${RED}Installation not complete:${NC} anfs setup failed (exit $rc); the step that failed is said above." >&2
  echo "Once it is fixed, finish the install with (or run this installer again):" >&2
  echo "  $cmd" >&2
  exit "$rc"
}


usage() {
  cat << "USAGE"
Usage: install.sh [--fleet | --core] [--dev] [--tap <path>] [--repo <url> [--as <name>]] [--sources DIR] [--skip-deps] [--no-modify-rc] [--shell] [--no-ui] [package...]

Installs Homebrew (when missing), a front door's formula, runs `anfs setup`,
puts anfs's line into your login shell's rc and anfs's PATH where a
non-interactive shell reads it (ssh <host> <command>), then opens the
dashboard (anfs ui) in your browser, where a new person starts, once it
answers. Its URL is said always; it is opened only where there is a desktop
(never over SSH, in CI or with no display). Nothing else of your shell is
touched unless you opt into anfs's own (--shell).

  A developer's machine, on main (the line to copy-paste):
    curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash -s -- --dev

  (default)       the agents door: anfs-io/tap/anfs-agents (spaces, document stores, agents)
  --fleet         the fleet door: anfs-io/tap/anfs-fleet (a fleet's machines; or _ANFS_INSTALL_FLEET=1)
  --core          core alone: anfs-io/tap/anfs-core, just the package manager, for your own
                  machines (or _ANFS_INSTALL_CORE=1)
                  Another door later is a package: ppm install anfs/fleet,
                  ppm install anfs/agents
  --dev           developers and testers: the kernel at main instead of a formula,
                  cloned into its source path, its tools run from the clone (anfs
                  source pull brings what is pushed); Homebrew only for what the
                  door's formulas depend on (or _ANFS_INSTALL_DEV=1)
  --tap <path>    tap anfs-io/tap from a local checkout (or _ANFS_INSTALL_TAP;
                  --dev: the formulas read from it)
  --repo <url>    your customization repo (anfs setup --repo; or _ANFS_INSTALL_REPO)
  --as <name>     --repo's organisation name, when not its GitHub owner (or ANFS_INSTALL_AS)
  --sources DIR   local checkouts for the sources (anfs setup --sources; or _ANFS_INSTALL_SOURCES)
  --skip-deps     skip prerequisites and Homebrew's setup (you manage them)
  --no-modify-rc  write nothing into your shell's files (anfs's line, a marked
                  block at the end of its rc; anfs's PATH, a marked block at
                  the top of ~/.zshenv, or of ~/.bashrc and bash's login file;
                  anfs implode --all takes both out): they are said instead
                  (or _ANFS_INSTALL_NO_MODIFY_RC=1)
  --shell         anfs's whole shell: your login shell's package, anfs/<shell>
                  (zsh's or bash's). It takes over your shell: its prompt,
                  aliases, completion and command-line tools, and where
                  packages are linked into your home its rc files (yours kept
                  aside as <file>.pre-anfs; ppm remove puts them back). Later:
                  ppm install anfs/<shell> (or _ANFS_INSTALL_SHELL_PKG=1)
  --no-ui         never open the dashboard in a browser: its URL is said only
                  (or _ANFS_INSTALL_NO_UI=1); over SSH, in CI or with no
                  display it is not opened anyway
  <package...>    packages to install too (anfs setup --install; or
                  _ANFS_INSTALL_PACKAGES)
  -h, --help      this help
USAGE
}


main() {
  local skip_deps=false dev=false tap="${_ANFS_INSTALL_TAP:-}" anfs formula="$ANFS_FORMULA" sources="${_ANFS_INSTALL_SOURCES:-}"
  local modify_rc=true rc open_ui=true shell_pkg=false
  [[ -z "${_ANFS_INSTALL_NO_MODIFY_RC:-}" || "${_ANFS_INSTALL_NO_MODIFY_RC}" == 0 ]] || modify_rc=false
  [[ -z "${_ANFS_INSTALL_SHELL_PKG:-}" || "${_ANFS_INSTALL_SHELL_PKG}" == 0 ]] || shell_pkg=true
  [[ -z "${_ANFS_INSTALL_NO_UI:-}" || "${_ANFS_INSTALL_NO_UI}" == 0 ]] || open_ui=false
  [[ -z "${_ANFS_INSTALL_FLEET:-}" || "${_ANFS_INSTALL_FLEET}" == 0 ]] || formula="$ANFS_FLEET_FORMULA"
  [[ -z "${_ANFS_INSTALL_CORE:-}" || "${_ANFS_INSTALL_CORE}" == 0 ]] || formula="$ANFS_CORE_FORMULA"
  [[ -z "${_ANFS_INSTALL_DEV:-}" || "${_ANFS_INSTALL_DEV}" == 0 ]] || dev=true
  local -a setup=() packages=()
  [[ -z "${_ANFS_INSTALL_REPO:-}" ]] || setup+=(--repo "$_ANFS_INSTALL_REPO")
  [[ -z "${ANFS_INSTALL_AS:-}" ]] || setup+=(--as "$ANFS_INSTALL_AS")

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --skip-deps) skip_deps=true ;;
      --no-modify-rc) modify_rc=false ;;
      --shell) shell_pkg=true ;;
      --no-ui) open_ui=false ;;
      --dev) dev=true ;;
      --fleet) formula="$ANFS_FLEET_FORMULA" ;;
      --core) formula="$ANFS_CORE_FORMULA" ;;
      --tap)
        [[ $# -ge 2 ]] || die "--tap requires a path"
        tap="$2"
        shift
        ;;
      --sources)
        [[ $# -ge 2 ]] || die "$1 requires a value"
        sources="$2"
        shift
        ;;
      --repo|--as)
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
  [[ -z "$sources" ]] || setup+=(--sources "$sources")
  if [[ ${#packages[@]} -eq 0 && -n "${_ANFS_INSTALL_PACKAGES:-}" ]]; then
    read -ra packages <<< "$_ANFS_INSTALL_PACKAGES"
  fi
  # --shell: the login shell's package with the rest (anfs-h8y1b Q3)
  if $shell_pkg; then
    local sh
    sh=$(login_shell)
    case "$sh" in
      zsh|bash) packages+=("anfs/$sh") ;;
      *) warn "--shell: your login shell is ${sh:-unknown}: anfs's shell packages are zsh's and bash's, so none is installed" ;;
    esac
  fi
  # the packages named are setup's --install, comma-separated: its arguments are its steps, which
  # install nothing (anfs-01kgg)
  if [[ ${#packages[@]} -gt 0 ]]; then
    local joined="" p
    for p in "${packages[@]}"; do joined="${joined:+$joined,}$p"; done
    setup+=(--install "$joined")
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
  source_libs "$dev"
  [[ "$(platform)" != "unsupported" ]] || die "Unsupported platform. Supported: macOS, Debian 13, Fedora"

  linux_arch_check
  record_existing_homes
  if $skip_deps; then
    brew_env
  else
    setup_prereqs
    setup_brew
  fi
  if $dev; then
    $skip_deps || install_prereqs "$tap" "$formula"
    hash -r
    clone_core "$sources"
    # the clone's own setup, its --dev: the door's layer only (anfs-agents: agents)
    rc=0
    _ANFS_SETUP_RC_LINE=off "$REPLY/distro/bin/anfs" setup --dev --door "${formula##*/anfs-}" ${setup[@]+"${setup[@]}"} </dev/null || rc=$?
    (( rc == 0 )) || setup_failed "$rc" "$REPLY/distro/bin/anfs" setup --dev --door "${formula##*/anfs-}" ${setup[@]+"${setup[@]}"}
    # (setup --dev linked it there; a new shell has no ~/.local/bin on PATH before the line)
    rc_setup "$HOME/.local/bin/anfs" "$modify_rc"
    ui_open "$HOME/.local/bin/anfs" "$open_ui"
    echo -e "\n${GREEN}Installation complete (dev: the kernel at main)!${NC} Open a new shell to use it."
    return 0
  fi
  install_anfs "$tap" "$formula"
  hash -r
  anfs=$(command -v anfs) || die "anfs is installed but not on PATH (brew --prefix: $(brew --prefix))"

  # (the rc's line is this script's, after setup: _ANFS_SETUP_RC_LINE)
  rc=0
  _ANFS_SETUP_RC_LINE=off "$anfs" setup ${setup[@]+"${setup[@]}"} </dev/null || rc=$?
  (( rc == 0 )) || setup_failed "$rc" "$anfs" setup ${setup[@]+"${setup[@]}"}
  rc_setup "$anfs" "$modify_rc"
  ui_open "$anfs" "$open_ui"
  echo -e "\n${GREEN}Installation complete!${NC} Open a new shell to use it."
}

# --- the dashboard in the browser (anfs-9hqnm) ----------------------------------------------------
#
# Once the install is complete (setup failed: nothing opened, setup_failed), the dashboard (anfs/ui,
# which the agents door's setup installs and starts) opens at its first page, where a new person is
# onboarded (an organisation, a space, an agent). Its URL is said always; it is opened only where a
# browser can be (ui_desktop), once it answers, never a dead page.

# True when this machine has a desktop to open a browser on: macOS's GUI session (launchd's Aqua
# manager), Linux's DISPLAY or WAYLAND_DISPLAY; never over SSH (SSH_CONNECTION, SSH_TTY) or in CI.
# Otherwise REPLY says why not
ui_desktop() {
  REPLY=""
  if [[ -n "${CI:-}" ]]; then REPLY="CI"
  elif [[ -n "${SSH_CONNECTION:-}" || -n "${SSH_TTY:-}" ]]; then REPLY="over SSH"
  elif [[ "$(os)" == macos ]]; then
    [[ "$(launchctl managername 2>/dev/null)" == Aqua ]] || REPLY="no GUI session"
  elif [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then REPLY="no display"
  fi
  [[ -z "$REPLY" ]]
}

# ui_open <anfs> <true|false: open>: the dashboard's URL said (anfs ui status's, when it is here);
# with true, on a desktop, it is opened in the browser once it answers (anfs ui status is 0: running
# and answering), waiting at most _ANFS_INSTALL_UI_WAIT seconds (60); never answering, that is said
# with how to start it, and nothing is opened. Never fails the install
ui_open() {
  local anfs="$1" want="$2" out url wait="${_ANFS_INSTALL_UI_WAIT:-60}" start opener
  out=$("$anfs" ui status --json </dev/null 2>/dev/null) || true
  url=$(printf '%s' "$out" | sed -n 's/.*"url":"\([^"]*\)".*/\1/p')
  if [[ -z "$url" ]]; then
    info "No dashboard on this machine (ppm install anfs/ui brings it)"
    return 0
  fi
  if ! $want; then
    info "The dashboard: $url (not opened: --no-ui)"
    return 0
  fi
  if ! ui_desktop; then
    info "The dashboard: $url (not opened: $REPLY)"
    return 0
  fi
  if [[ "$(os)" == macos ]]; then opener=open; else opener=xdg-open; fi
  if ! command -v "$opener" >/dev/null 2>&1; then
    info "The dashboard: $url (not opened: no $opener here)"
    return 0
  fi
  info "The dashboard: $url (opening it in your browser once it answers)"
  start=$SECONDS
  until "$anfs" ui status </dev/null >/dev/null 2>&1; do
    if (( SECONDS - start >= wait )); then
      warn "the dashboard is not answering after ${wait}s, so it was not opened: start it with anfs ui up (anfs ui status says its state, anfs ui logs why), then open $url"
      return 0
    fi
    sleep "${_ANFS_INSTALL_UI_TICK:-2}"
  done
  "$opener" "$url" </dev/null >/dev/null 2>&1 || warn "$opener could not open $url: open it in your browser"
}

# --- the shell's rc (anfs-ly8tf) ------------------------------------------------------------------
#
# A new shell has Homebrew, ~/.local/bin, the XDG directories and the tools' snippets only through
# anfs's line, eval "$(<anfs> shell init <shell>)": the packages are linked into the package root,
# so no package's rc reaches the home. The installer puts the line at the end of the login shell's
# rc itself, in a marked block (rustup's and mise's way), after whatever the rc sets up (a
# framework's prompt: anfs's snippets load after it and leave it). Recorded (rc_blocks,
# rc_created) for anfs implode --all, which takes out exactly the block, and a file this created
# once it is empty.
#
# That line runs in an interactive shell only (the rc), so a second block (anfs-h8y1b), PATH alone,
# goes at the top of the file a non-interactive shell reads: anfs's bin directories (anfs shell
# path's), written as they are now, no shell start, no eval. zsh reads ~/.zshenv in every shell;
# sshd's bash reads ~/.bashrc for a command, where a distro's guard (Debian's case $- in *i*)
# returns early, so the block goes above it; a login bash reads its login file. Recorded
# (rc_path_blocks) for anfs implode --all, which takes it out and leaves the file as it was.

ANFS_RC_BEGIN='# >>> anfs >>>'
ANFS_RC_END='# <<< anfs <<<'
ANFS_PATH_BEGIN='# >>> anfs path >>>'
ANFS_PATH_END='# <<< anfs path <<<'

# The login shell's name (zsh, bash, ...): the account's (dscl, getent), else $SHELL.
# _ANFS_INSTALL_SHELL stands in for it (tests)
login_shell() {
  local sh="${_ANFS_INSTALL_SHELL:-}"
  if [[ -z "$sh" ]]; then
    if [[ "$(uname -s)" == Darwin ]]; then
      sh=$(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{print $2}') || sh=""
    elif command -v getent >/dev/null 2>&1; then
      sh=$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7) || sh=""
    fi
  fi
  [[ -n "$sh" ]] || sh="${SHELL:-}"
  echo "${sh##*/}"
}

# The rc an interactive <shell> reads: zsh's .zshrc (in ZDOTDIR when that is in the home: never a
# file outside it), bash's ~/.bashrc; nothing for another shell
rc_file() {
  case "$1" in
    zsh)
      if [[ -n "${ZDOTDIR:-}" && "$ZDOTDIR" == "$HOME"/* ]]; then echo "$ZDOTDIR/.zshrc"
      else echo "$HOME/.zshrc"; fi
      ;;
    bash) echo "$HOME/.bashrc" ;;
  esac
}

# The file a login bash reads: the first of ~/.bash_profile, ~/.bash_login and ~/.profile that is
# there; none: ~/.bash_profile on macOS (Terminal's shells are login shells), ~/.profile on Linux
bash_login_file() {
  local f
  for f in .bash_profile .bash_login .profile; do
    if [[ -e "$HOME/$f" || -L "$HOME/$f" ]]; then echo "$HOME/$f"; return 0; fi
  done
  if [[ "$(os)" == macos ]]; then echo "$HOME/.bash_profile"; else echo "$HOME/.profile"; fi
}

# ~ for the home in a path, as a message shows it
tilde() { if [[ "$1" == "$HOME"/* ]]; then echo "~/${1#"$HOME"/}"; else echo "$1"; fi; }

# True when <file> has <pattern> on a line that is not a comment, or anfs's block
rc_has() {
  [[ -f "$1" ]] || return 1
  grep -qxF "$ANFS_RC_BEGIN" "$1" && return 0
  grep -qE "^[^#]*$2" "$1"
}

# rc_block_write <file> <line>...: the block, <line>s between the markers, at the end of <file>
# (created when missing), after a blank line; recorded (rc_blocks; rc_created when this made it)
rc_block_write() {
  local file="$1" rel created=false
  shift
  rel="${file#"$HOME"/}"
  [[ -e "$file" ]] || created=true
  mkdir -p "$(dirname "$file")"
  # (a file with no final newline gets one: recorded, so implode takes it out again)
  if [[ -s "$file" && -n "$(tail -c1 "$file")" ]]; then bootstrap_add rc_newline "$rel"; fi
  {
    if [[ -s "$file" ]]; then
      [[ -z "$(tail -c1 "$file")" ]] || echo
      echo
    fi
    echo "$ANFS_RC_BEGIN"
    printf '%s\n' "$@"
    echo "$ANFS_RC_END"
  } >> "$file"
  bootstrap_add rc_blocks "$rel"
  ! $created || bootstrap_add rc_created "$rel"
}

# <path> as a word of a POSIX shell's: "$HOME/..." under the home (no character there a double
# quote expands), else single-quoted
sh_word() {
  local rest q="'\\''"
  rest="${1#"$HOME"/}"
  if [[ "$1" == "$HOME"/* && "$rest" != *[\"\$\`\\]* ]]; then
    printf '"$HOME/%s"' "$rest"
  else
    printf "'%s'" "${1//\'/$q}"
  fi
}

# path_block_lines <dir>...: the PATH block's lines, the markers' included, for <dir>s in PATH's
# order (the first first: each is put first in turn, so the list is walked from its end). A
# directory already on PATH stays where it is; one not there is skipped as the shell starts. POSIX
# sh, so zsh, bash and a login sh read it alike
path_block_lines() {
  local words="" d
  for d in "$@"; do words="$(sh_word "$d")${words:+ $words}"; done
  printf '%s\n' "$ANFS_PATH_BEGIN" \
    "# anfs's tools on PATH in every shell, a non-interactive one too (ssh <host> <command>, zsh -c):" \
    "# anfs's installer wrote this block; anfs implode --all takes it out" \
    "for _anfs_d in $words; do" \
    '  case ":${PATH:-}:" in *":$_anfs_d:"*) ;; *) if [ -d "$_anfs_d" ]; then PATH="$_anfs_d${PATH:+:$PATH}"; fi ;; esac' \
    'done' 'unset _anfs_d' 'export PATH' "$ANFS_PATH_END"
}

# path_block_write <file> <dir>...: the PATH block at the top of <file> (created when missing), a
# blank line between it and what was there; recorded (rc_path_blocks; rc_created when this made
# it). Its inode, mode and owner kept
path_block_write() {
  local file="$1" rel created=false tmp
  shift
  rel="${file#"$HOME"/}"
  [[ -e "$file" ]] || created=true
  mkdir -p "$(dirname "$file")"
  tmp=$(mktemp "${TMPDIR:-/tmp}/anfs-path.XXXXXX")
  {
    path_block_lines "$@"
    if [[ -s "$file" ]]; then echo; cat "$file"; fi
  } > "$tmp"
  cat "$tmp" > "$file"
  rm -f "$tmp"
  bootstrap_add rc_path_blocks "$rel"
  ! $created || bootstrap_add rc_created "$rel"
}

# rc_path_setup <anfs> <true|false: write> <shell>: anfs's PATH block at the top of the files a
# non-interactive <shell> reads (zsh: ~/.zshenv; bash: ~/.bashrc and its login file); with false
# (--no-modify-rc), or a file that is a link, the block said instead. The directories are anfs
# shell path's; an anfs that gives none (it failed) is said, and nothing written
rc_path_setup() {
  local anfs="$1" modify="$2" sh="$3" out d f
  local -a dirs=() files=()
  case "$sh" in
    zsh) files=("$HOME/.zshenv") ;;
    bash) files=("$HOME/.bashrc" "$(bash_login_file)") ;;
    *) return 0 ;;
  esac
  out=$("$anfs" shell path </dev/null 2>/dev/null) || out=""
  while IFS= read -r d; do
    [[ "$d" != /* ]] || dirs+=("$d")
  done <<< "$out"
  if [[ ${#dirs[@]} -eq 0 ]]; then
    warn "anfs shell path gave no directories: no PATH block for a non-interactive shell (run install.sh again once anfs works)"
    return 0
  fi
  for f in "${files[@]}"; do
    if [[ -f "$f" ]] && grep -qxF "$ANFS_PATH_BEGIN" "$f"; then
      info "$(tilde "$f") has anfs's PATH block already"
    elif ! $modify || [[ -L "$f" ]]; then
      [[ ! -L "$f" ]] || warn "$(tilde "$f") is a link: nothing written through it"
      echo -e "\n${CYAN}==>${NC} For anfs's tools in a non-interactive shell too (ssh <host> <command>), add these lines at the top of $(tilde "$f"):"
      path_block_lines "${dirs[@]}" | sed 's/^/  /'
    else
      path_block_write "$f" "${dirs[@]}"
      info "Added anfs's PATH to the top of $(tilde "$f") (a block marked $ANFS_PATH_BEGIN, for a non-interactive shell; anfs implode --all takes it out)"
    fi
  done
}

# rc_setup <anfs> <true|false: write>: anfs's PATH block (rc_path_setup), anfs's line in the login
# shell's rc, and for bash the login file sourcing ~/.bashrc; with false (--no-modify-rc), or a
# shell other than zsh and bash, or an rc that is a link (its target is a package's or a source's
# file), the line said instead
rc_setup() {
  local anfs="$1" modify="$2" sh rc line login q
  sh=$(login_shell)
  rc=$(rc_file "$sh")
  q=$(printf '%q' "$anfs")
  if [[ -z "$rc" ]]; then
    echo -e "\n${CYAN}==>${NC} Your login shell is ${sh:-unknown}: anfs's line is for zsh and bash. In zsh's or bash's rc:"
    echo "  eval \"\$($q shell init <zsh|bash>)\""
    return 0
  fi
  rc_path_setup "$anfs" "$modify" "$sh"
  line="eval \"\$($q shell init $sh)\""
  if rc_has "$rc" 'anfs shell init'; then
    info "$(tilde "$rc") has anfs's line already"
  elif ! $modify || [[ -L "$rc" ]]; then
    [[ ! -L "$rc" ]] || warn "$(tilde "$rc") is a link: nothing written through it"
    echo -e "\n${CYAN}==>${NC} Add this line to $(tilde "$rc"), then open a new shell:"
    echo "  $line"
  else
    rc_block_write "$rc" \
      "# Homebrew, ~/.local/bin and the tools' snippets in every new shell (anfs's installer wrote" \
      "# this block; anfs implode --all takes it out)" \
      "if [ -x $q ]; then $line; fi"
    info "Added anfs's line to $(tilde "$rc") (a block marked $ANFS_RC_BEGIN; anfs implode --all takes it out)"
  fi
  [[ "$sh" == bash ]] || return 0
  # a login bash (macOS's Terminal, ssh, su -l) reads its login file, not ~/.bashrc
  login=$(bash_login_file)
  rc_has "$login" '\.bashrc' && return 0
  if ! $modify || [[ -L "$login" ]]; then
    echo -e "\n${CYAN}==>${NC} A login bash reads $(tilde "$login"), not ~/.bashrc: add this line to it:"
    echo '  if [ -f "$HOME/.bashrc" ]; then . "$HOME/.bashrc"; fi'
    return 0
  fi
  rc_block_write "$login" \
    "# A login bash reads this file, not ~/.bashrc, where anfs's line is (anfs's installer wrote" \
    "# this block; anfs implode --all takes it out)" \
    'if [ -n "${BASH_VERSION:-}" ] && [ -f "$HOME/.bashrc" ]; then . "$HOME/.bashrc"; fi'
  info "Added to $(tilde "$login"): a login bash sources ~/.bashrc (a block marked $ANFS_RC_BEGIN)"
}

main "$@"
