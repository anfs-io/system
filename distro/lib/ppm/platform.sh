#!/usr/bin/env bash
# Platform: Homebrew's location and ownership, system packages (platform() and os() are
# lib/anfs/platform.sh's)
#
# BOOTSTRAP SET: install.sh sources this under whatever bash started it, which on a vanilla Mac is
# 3.2. Keep it parseable and runnable there: no bash 4+ syntax (see lib/anfs/bash.sh)
#
# Homebrew supports one owner per installation. The owner installs and upgrades formulas;
# other users run the tools but never write to the prefix.

# Apple silicon macOS and Linux; Intel Macs (/usr/local) are not supported
PPM_BREW_PREFIXES="/opt/homebrew /home/linuxbrew/.linuxbrew"

# platform() is anfs's (lib/anfs/platform.sh), sourced before this file

# First Homebrew prefix that exists; prints nothing if Homebrew is not installed
brew_prefix() {
  local prefix
  for prefix in $PPM_BREW_PREFIXES; do
    if [[ -x "$prefix/bin/brew" ]]; then
      echo "$prefix"
      return 0
    fi
  done
  return 0
}

# Put Homebrew on PATH when ppm runs without the user's shell setup (cron, sudo -iu, env -i)
brew_env() {
  command -v brew >/dev/null 2>&1 && return 0
  local prefix
  prefix=$(brew_prefix)
  [[ -n "$prefix" ]] || return 0
  eval "$("$prefix/bin/brew" shellenv bash)"
}

# User that owns a Homebrew installation (its repository dir; on Apple silicon that is the prefix)
# Usage: brew_owner [prefix]   — returns 1 if Homebrew is not installed
brew_owner() {
  local prefix="${1:-$(brew_prefix)}" dir
  [[ -n "$prefix" ]] || return 1
  dir="$prefix/Homebrew"
  [[ -d "$dir" ]] || dir="$prefix"
  if [[ "$(os)" == "macos" ]]; then
    stat -f %Su "$dir"
  else
    stat -c %U "$dir"
  fi
}

# True when the current user owns the Homebrew installation
brew_is_owner() {
  local owner
  owner=$(brew_owner) || return 1
  [[ "$owner" == "$(id -un)" ]]
}

# Succeeds for the owner; otherwise reports who must run <action> and returns 1
# Usage: brew_require_owner "brew install jq"
brew_require_owner() {
  local action="$1" owner
  brew_is_owner && return 0
  if owner=$(brew_owner); then
    ppm_fail "Homebrew is owned by $owner; ask them to run: $action"
  else
    ppm_fail "Homebrew is not installed; it is needed to run: $action"
  fi
  return 1
}

# Refresh Homebrew's formula index at most every ANFS_PPM_BREW_UPDATE_CACHE_DURATION seconds (owner only)
update_brew_if_needed() {
  if ! command -v brew >/dev/null 2>&1; then
    debug "Homebrew not found; skipping brew update"
    return 0
  fi
  if ! brew_is_owner; then
    debug "Homebrew is owned by $(brew_owner); skipping brew update"
    return 0
  fi

  local cache_duration="${ANFS_PPM_BREW_UPDATE_CACHE_DURATION:-86400}" # default is 24 hours in seconds
  local cache_file="$ANFS_PPM_CACHE_HOME/brew_last_update"

  if [[ ! -f "$cache_file" ]] || [[ $(($(date +%s) - $(cat "$cache_file"))) -gt $cache_duration ]]; then
    [[ ! -d $ANFS_PPM_CACHE_HOME ]] && mkdir -p $ANFS_PPM_CACHE_HOME
    # its output is the run's log's (06's A2); on failure its last lines and the log
    anfs_run "brew update" -- brew update || true
    date +%s > "$cache_file"
  fi
}

# brew's autoremove takes the formulae nothing installed needs any more: after every brew
# uninstall, and in the cleanup a brew install or upgrade runs now and then. ppm never planned or
# showed those (anfs-zcfzt: a remove of anfs/dev took libgit2 and libiconv with bats-core), so every
# brew ppm runs, its hooks' included, runs with it off; what it would take is said instead
# (brew_autoremovable). ANFS_PPM_BREW_AUTOREMOVE=true leaves it to brew.
[[ "${ANFS_PPM_BREW_AUTOREMOVE:-false}" == true ]] || export HOMEBREW_NO_AUTOREMOVE=1

# The formulae brew's autoremove would take, into _PPM_BREW_AUTOREMOVABLE (space separated): now,
# or (with names) once those formulae (--cask: casks) are uninstalled; brew's own dry runs, so
# nothing changes. What brew refuses of them (a formula another needs) is into _PPM_BREW_REFUSED,
# one per line.
# Usage: brew_autoremovable [--cask] [name...]
brew_autoremovable() {
  local out
  _PPM_BREW_AUTOREMOVABLE="" _PPM_BREW_REFUSED=""
  command -v brew >/dev/null 2>&1 || return 0
  if [[ $# -eq 0 ]]; then
    out=$(HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew autoremove --dry-run 2>/dev/null </dev/null) || true
  else
    out=$(env -u HOMEBREW_NO_AUTOREMOVE HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 \
      brew uninstall --dry-run "$@" 2>&1 </dev/null) || true
    _PPM_BREW_REFUSED=$(printf '%s\n' "$out" | sed -n 's/^Error: //p')
  fi
  _PPM_BREW_AUTOREMOVABLE=$(printf '%s\n' "$out" |
    awk '/^==> /{on = ($0 ~ /Would autoremove/); next} on && NF {print $1}' | paste -sd ' ' -)
}

# --- Package managers: install what is missing, never upgrade (ppm upgrade is upgrade.sh) ---

# System packages from the arguments that are not installed, one per line
system_pkg_missing() {
  local pkg
  case "$(platform)" in
    debian)
      for pkg in "$@"; do
        [[ "$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null)" == "install ok installed" ]] || echo "$pkg"
      done
      ;;
    fedora)
      # --whatprovides also counts a package installed under another name that provides it
      # (e.g. zlib-devel, provided by zlib-ng-compat-devel)
      for pkg in "$@"; do
        rpm -q --whatprovides "$pkg" >/dev/null 2>&1 || echo "$pkg"
      done
      ;;
    macos) ;;
    *) printf '%s\n' "$@" ;;
  esac
}

# apt-get's options for every run of it: wait up to ANFS_PPM_APT_LOCK_WAIT seconds (default 600) for
# the dpkg lock a fresh Debian host's unattended-upgrades holds for minutes after its first boot,
# rather than exit 100 at once (anfs-khyn run 8: anfs/system's batched podman install failed, so
# the whole ppm run did). Usage: sudo apt-get "${PPM_APT_OPTS[@]}" <command> ...
PPM_APT_OPTS=(-o "DPkg::Lock::Timeout=${ANFS_PPM_APT_LOCK_WAIT:-600}")

# Install system packages with the distro package manager (prompts for sudo at most once)
system_pkg_install() {
  local what="$*"
  case "$(platform)" in
    debian)
      _system_sudo "$what" || return 1
      sudo DEBIAN_FRONTEND=noninteractive apt-get "${PPM_APT_OPTS[@]}" update -qq </dev/null &&
        sudo DEBIAN_FRONTEND=noninteractive apt-get "${PPM_APT_OPTS[@]}" install -y "$@" </dev/null
      ;;
    fedora)
      _system_sudo "$what" || return 1
      sudo dnf install -y "$@" </dev/null
      ;;
    *)
      ppm_fail "Installing system packages is not supported on $(platform): $what"
      return 1
      ;;
  esac
}

# The system's package manager, as a person names it: apt, dnf (system packages otherwise)
system_pkg_manager() {
  case "$(platform)" in
    debian) echo apt ;;
    fedora) echo dnf ;;
    *) echo "system packages" ;;
  esac
}

# Remove system packages ppm installed (an extension's, installer.sh), and what the distro installed
# only for them: on Debian the packages apt would autoremove after, less those it would before (so
# what was left over already is not taken); dnf removes those itself. Prompts for sudo at most once.
# Usage: system_pkg_remove <package>...
system_pkg_remove() {
  local what="$*" before after extra
  case "$(platform)" in
    debian)
      _system_sudo "$what" "Removing system packages needs sudo; ask an admin to remove: $what" || return 1
      before=$(_system_apt_orphans)
      sudo DEBIAN_FRONTEND=noninteractive apt-get "${PPM_APT_OPTS[@]}" remove -y "$@" </dev/null || return 1
      after=$(_system_apt_orphans)
      extra=$(printf '%s\n' "$after" | grep -vxF -f <(printf '%s\n' "$before" | sed '/^$/d'; echo $'\x01') | sed '/^$/d' || true)
      [[ -z "$extra" ]] || sudo DEBIAN_FRONTEND=noninteractive apt-get "${PPM_APT_OPTS[@]}" remove -y $extra </dev/null
      ;;
    fedora)
      _system_sudo "$what" "Removing system packages needs sudo; ask an admin to remove: $what" || return 1
      sudo dnf remove -y "$@" </dev/null
      ;;
    *)
      ppm_fail "Removing system packages is not supported on $(platform): $what"
      return 1
      ;;
  esac
}

# The system packages installed now, one name per line (Debian; empty elsewhere: dnf removes what
# it installed with a package itself). installer.sh diffs it around an extension's install
system_pkg_installed() {
  case "$(platform)" in
    debian) dpkg-query -W -f '${db:Status-Abbrev} ${Package}\n' 2>/dev/null | awk '$1 == "ii" {print $2}' | sort ;;
  esac
}

# Remove what apt installed along with an extension's system packages (installed_deps.
# system_brought) and is still here, apt's autoremove having left it (a package installed before
# recommends it: Debian's reportbug recommends gnupg). Only a name whose removal takes nothing but
# names of the list goes (apt-get -s says what a remove would take); the rest stay, said.
# Usage: system_pkg_remove_brought <package>...
system_pkg_remove_brought() {
  [[ "$(platform)" == debian ]] || return 0
  local here p takes ok="" kept=""
  here=$(system_pkg_installed)
  for p in "$@"; do
    grep -qxF -- "$p" <<< "$here" || continue
    takes=$(apt-get -s remove "$p" 2>/dev/null | awk '/^Remv /{print $2}')
    if [[ -n "$takes" ]] && ! printf '%s\n' $takes | grep -qvxF -f <(printf '%s\n' "$@"); then
      ok+=" $p"
    else
      kept+=" $p"
    fi
  done
  [[ -z "$kept" ]] || user_message "Left installed (another package needs them):$kept"
  [[ -n "$ok" ]] || return 0
  ppm_say "Uninstalling what $(system_pkg_manager) installed with them:$ok"
  _system_sudo "$ok" "Removing system packages needs sudo; ask an admin to remove:$ok" || return 1
  sudo DEBIAN_FRONTEND=noninteractive apt-get "${PPM_APT_OPTS[@]}" remove -y $ok </dev/null
}

# The packages apt would autoremove now, one per line (a simulation: nothing changes)
_system_apt_orphans() {
  apt-get -s autoremove 2>/dev/null | awk '/^Remv /{print $2}'
}

# Get sudo credentials with a normal prompt; on failure report what an admin has to do. With no
# terminal and no SUDO_ASKPASS it exits 77 instead of prompting.
# Returns 0 with the credential cache primed, so the caller's real command can use `sudo -n` and
# never block an unattended install. $2 overrides the failure message for callers that need root
# for something other than a package install (ppm_login_shell registers a shell in /etc/shells).
_system_sudo() {
  local what="$1"
  local msg="${2:-Installing system packages needs sudo; ask an admin to install: $what}"
  # Not just primed once: every brew command resets sudo's cached credentials, so a hook after the
  # brew phase authenticates again (SUDO_ASKPASS, like Homebrew's own scripts, for unattended runs)
  if command -v sudo >/dev/null 2>&1; then
    sudo -n true 2>/dev/null && return 0
    # Nobody to type a password and no askpass: exit 77, "needs a terminal" (anfs rpc's
    # needs: terminal), rather than a prompt nobody sees
    if [[ -z "${SUDO_ASKPASS:-}" ]] && ! _system_terminal; then
      ppm_fail "$msg (it needs sudo: run it in a terminal, or set SUDO_ASKPASS)"
      exit 77
    fi
    sudo ${SUDO_ASKPASS:+-A} -v && return 0
  fi
  ppm_fail "$msg"
  return 1
}

# True when a person can answer sudo: stdin is a terminal, or there is one to open (sudo asks on
# /dev/tty). A run under `anfs rpc` (ANFS_RPC) never has one.
_system_terminal() {
  [[ -z "${ANFS_RPC:-}" ]] || return 1
  [[ -t 0 ]] || { : </dev/tty; } 2>/dev/null
}

# --- The login shell ---

# The list chpass and chsh accept a login shell from (tests point it at a temp file)
PPM_ETC_SHELLS="/etc/shells"

# Make <path> the login shell, for the shell package <name> (bash, zsh). Does nothing unless <name>
# is ANFS_PPM_LOGIN_SHELL (ppm.env; default zsh, `none`: no package changes it), so installing both
# shell packages never has them fight over it. Every step is a no-op once settled, so a rerun
# costs one grep and one account read and never prompts. Reruns matter: a macOS update rewrites
# /etc/shells, and this is what puts the entry back.
# Usage: ppm_login_shell <name> <path>   (in a package's post_install)
#
# <path> is the caller's to choose, and should be the stable one: for a Homebrew shell the prefix
# path ($(brew_prefix)/bin/bash), never a resolved Cellar path, which breaks login the next time the
# formula is upgraded (brew repoints the prefix symlink on every upgrade).
ppm_login_shell() {
  local name="$1" path="$2" user current current_real path_real prefix
  [[ "$name" == "${ANFS_PPM_LOGIN_SHELL:-zsh}" ]] || return 0
  [[ -n "$path" && -x "$path" ]] || return 0

  # chpass and chsh reject a shell not listed in /etc/shells (Homebrew prints no caveat about it).
  # It is root-owned, the one step here that needs sudo. grep first so the settled case never
  # prompts; -n on the write because _system_sudo has just primed the credential cache, so it
  # cannot block an unattended install (tee reads the pipe, never a terminal).
  if ! grep -qxF "$path" "$PPM_ETC_SHELLS" 2>/dev/null; then
    if _system_sudo "$path" \
        "Adding $path to $PPM_ETC_SHELLS needs sudo; run: echo $path | sudo tee -a $PPM_ETC_SHELLS"
    then
      printf '%s\n' "$path" | sudo -n tee -a "$PPM_ETC_SHELLS" >/dev/null || return 0
    else
      user_message "$name is not your login shell yet. Run:\necho $path | sudo tee -a $PPM_ETC_SHELLS\nchsh -s $path"
      return 0
    fi
  fi

  user=$(id -un)
  # `|| current=""` because ppm runs under set -o pipefail: a dscl or getent failure would
  # otherwise abort the install subshell instead of falling through to the chsh attempt
  if [[ "$(os)" == "macos" ]]; then
    current=$(dscl . -read "/Users/$user" UserShell 2>/dev/null | awk '{print $2}') || current=""
  else
    current=$(getent passwd "$user" 2>/dev/null | cut -d: -f7) || current=""
  fi

  # Compare resolved paths: /bin/zsh and /usr/bin/zsh are the same file on Debian, and a Cellar
  # path someone set by hand counts as already set
  current_real=$(readlink -f "$current" 2>/dev/null || echo "$current")
  path_real=$(readlink -f "$path" 2>/dev/null || echo "$path")
  [[ "$current_real" == "$path_real" ]] && return 0

  # stdin is closed on purpose: chsh asks for the user's password through PAM and would block
  # forever in a non-interactive install. Without a terminal it fails immediately, so fall back
  # to sudo chsh <user> (root changes another account's shell without a password) when the sudo
  # cache is warm, as it is after the /etc/shells step. If that fails too, print the command.
  if chsh -s "$path" </dev/null >/dev/null 2>&1 ||
     { sudo -n true 2>/dev/null && sudo -n chsh -s "$path" "$user" </dev/null >/dev/null 2>&1; }; then
    user_message "Login shell set to $path; it takes effect on your next login"
    # Not a prefix write, so brew ownership does not gate this (chsh touches your own account
    # record, tee touches a root-owned file). But a non-owner cannot reinstall the formula, so
    # say who can take it away. This is an availability note, not a permission problem.
    prefix=$(brew_prefix)
    if [[ -n "$prefix" && "$path" == "$prefix/"* ]] && ! brew_is_owner; then
      user_message "$path belongs to Homebrew owner $(brew_owner); if they uninstall the $name formula your login shell goes with it"
    fi
  else
    user_message "Login shell unchanged (chsh needs your password). Run: chsh -s $path"
  fi
}

# Brew formulas from the arguments that are not installed (tap-qualified names match their last part)
brew_missing() {
  local prefix name
  prefix=$(brew_prefix)
  for name in "$@"; do
    [[ -n "$prefix" && -e "$prefix/opt/${name##*/}" ]] || echo "$name"
  done
}

# Trust the taps of tap-qualified names (user/repo/name): declaring one in package.yml is the
# decision to trust that tap, and Homebrew refuses its other formulas (the declared one's
# dependencies) until it is trusted. No-op on a Homebrew without `brew trust`.
brew_trust_taps() {
  local name tap done=" "
  for name in "$@"; do
    [[ "$name" == */*/* ]] || continue
    tap="${name%/*}"
    [[ "$done" == *" $tap "* ]] && continue
    done+="$tap "
    brew trust "$tap" >/dev/null 2>&1 || debug "brew trust $tap failed (Homebrew without trust?)"
  done
  return 0
}

# Casks from the arguments that are not installed
# Homebrew installs casks on Linux too; a cask that is macOS-only (a GUI app) belongs
# under a platform map in package.yml rather than being skipped here
cask_missing() {
  local prefix name
  prefix=$(brew_prefix)
  for name in "$@"; do
    [[ -n "$prefix" && -d "$prefix/Caskroom/${name##*/}" ]] || echo "$name"
  done
}
