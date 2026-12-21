#!/usr/bin/env bash
# anfs: `anfs setup`, what makes an installed anfs yours (core's distro/: the anfs command, this
# library and the package installer, from Homebrew or a checkout). install.sh runs it once the
# formula is installed; running it again is safe.
#
#   1. GitHub's published SSH host keys into ~/.ssh/known_hosts (a source may be an ssh URL)
#   2. core, the source: linked from --sources DIR/core when DIR has it, else cloned. A release
#      anfs follows its own tag (the source's ref: v<version>, `anfs src set-ref`), so the
#      packages and the formula are in step; a pre-release (X.Y.Z-dev.N) or --dev follows the
#      default branch (main)
#   3. core's base packages: core/ppm and core/anfs (the settings, system.yml, the shell helpers),
#      under the package root: on a new machine anfs's own, ~/.local/share/anfs/extensions
#      (ANFS_PACKAGE_ROOT, written into anfs.local.env), so no package is linked into the rest of
#      the home; a machine whose packages are in the home already (the old layout) keeps it
#   4. --repo: your customization repo, highest priority, and its anfs package (its user.yml)
#   5. the other sources (`anfs src update`; with --sources, DIR's linked first)
#   6. the toolkit: `anfs install system` (the stack core/system), then any packages named
#   7. --dev: a developer's machine runs core's checkout: ~/.local/bin/{anfs,ppm} link to
#      <core>/distro/bin, and ANFS_LIB (anfs.local.env) is <core>/distro/lib/anfs, so the
#      services use it too. An installed formula is then ignored
#
# Writes nothing into your shell's config. Functions only, like everything in lib/anfs/.

# core's repo: anfs's own, cloned before any source list exists (its system.yml is in it)
: "${ANFS_SETUP_CORE_URL:=https://github.com/anfs-io/system.git}"

# GitHub's published SSH host key fingerprints (docs.github.com, "GitHub's SSH key fingerprints";
# verified against api.github.com/meta), written directly instead of trusting ssh-keyscan
ANFS_SETUP_GITHUB_KEYS='github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg=
github.com ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk='

# A line of what install.sh found and added (ANFS_BOOTSTRAP_RECORD: anfs implode --all), once
_setup_record() {
  mkdir -p "${ANFS_BOOTSTRAP_RECORD%/*}"
  grep -q "^$1=" "$ANFS_BOOTSTRAP_RECORD" 2>/dev/null || printf '%s=%s\n' "$1" "$2" >> "$ANFS_BOOTSTRAP_RECORD"
}

# 1. GitHub's host keys, unless known_hosts has github.com already
anfs_setup_known_hosts() {
  local file="$HOME/.ssh/known_hosts"
  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"
  if [[ -f "$file" ]]; then
    if command -v ssh-keygen >/dev/null 2>&1; then
      ssh-keygen -F github.com -f "$file" >/dev/null 2>&1 && return 0
    elif grep -q '^github\.com ' "$file"; then
      return 0
    fi
    [[ ! -s "$file" || -z "$(tail -c1 "$file")" ]] || echo >> "$file"
  fi
  echo "$ANFS_SETUP_GITHUB_KEYS" >> "$file"
  chmod 600 "$file"
  mkdir -p "${ANFS_BOOTSTRAP_RECORD%/*}"
  echo "$ANFS_SETUP_GITHUB_KEYS" > "${ANFS_BOOTSTRAP_RECORD%/*}/known_hosts"
  _setup_record known_hosts added
}

# --sources DIR: source <alias> linked from DIR/<alias> when DIR has it and the source is not there
# yet. One already there (a re-run, a clone) is left, said when it is not DIR's. `anfs src update`
# never clones or pulls a linked source (sources.sh, gitsrc_linked).
_setup_link_source() {
  local alias="$1" from dest
  [[ -n "${ANFS_SETUP_SOURCES:-}" ]] || return 0
  from="$ANFS_SETUP_SOURCES/$alias"
  dest="$ANFS_SOURCES_HOME/$alias"
  [[ -d "$from" ]] || return 0
  if [[ -e "$dest" || -L "$dest" ]]; then
    [[ -L "$dest" && "$(readlink "$dest")" == "$from" ]] ||
      anfs_warn "$(anfs_display "$dest") is already there; not linking $from (remove it to use DIR's)"
    return 0
  fi
  mkdir -p "$ANFS_SOURCES_HOME"
  ln -s "$from" "$dest"
  anfs_item "$alias" linked "$from"
}

# Every source the lists name (inactive ones too: they are cloned like the rest) that DIR has
_setup_link_sources() {
  local alias
  [[ -n "${ANFS_SETUP_SOURCES:-}" ]] || return 0
  while IFS= read -r alias; do
    [[ -z "$alias" ]] || _setup_link_source "$alias"
  done < <("$ANFS_DISTRO_BIN/anfs" src list --json </dev/null | yq -p json -o yaml -r '.[].source')
}

# The ref core follows, into REPLY: v<version> for a release anfs, empty (the default branch) for
# a pre-release, an unknown version, or --dev
_setup_core_ref() {
  REPLY=""
  [[ "${ANFS_SETUP_DEV:-false}" != true ]] || return 0
  anfs_installed_version
  [[ -n "$REPLY" && "$REPLY" != *-* ]] || { REPLY=""; return 0; }
  REPLY="v${REPLY#v}"
}

# 2. core: linked (--sources), cloned at its ref, or there already
_setup_core() {
  local dir="$ANFS_SOURCES_HOME/core" ref
  mkdir -p "$ANFS_SOURCES_HOME" "$ANFS_CONFIG_HOME"
  _setup_link_source core
  _setup_core_ref; ref="$REPLY"
  if [[ ! -e "$dir" ]]; then
    command -v git >/dev/null 2>&1 || anfs_die "git is needed to clone core (install.sh installs it)"
    git clone -q ${ref:+--branch "$ref"} "$ANFS_SETUP_CORE_URL" "$dir" </dev/null ||
      anfs_die "could not clone core from $ANFS_SETUP_CORE_URL${ref:+ at $ref}"
    anfs_item core cloned "$ANFS_SETUP_CORE_URL${ref:+ at $ref}"
  fi
  # a release's packages are its own: core follows the tag (src update keeps it there)
  if [[ -n "$ref" && ! -L "$dir" ]]; then
    "$ANFS_DISTRO_BIN/anfs" src set-ref core "$ref" </dev/null >/dev/null ||
      anfs_warn "could not set core's ref to $ref (anfs src set-ref core $ref)"
  fi
}

# The package root for this machine (ANFS_PACKAGE_ROOT, lib/anfs/paths.sh): one set already (the
# environment, anfs.local.env; ~ is the old layout, chosen) is kept; a machine with packages in the
# home (ppm's records there: the old layout) stays as it is; otherwise anfs's own,
# $ANFS_DATA_HOME/extensions, exported for this run and written once core/anfs (which declares the
# setting) is installed (_setup_root_save)
_setup_root() {
  ANFS_SETUP_ROOT_NEW=false
  [[ -z "${ANFS_PACKAGE_ROOT_GIVEN:-}" ]] || return 0
  if compgen -G "$XDG_STATE_HOME/ppm/installed/*/*.yml" >/dev/null; then
    anfs_note "this machine's packages are linked into your home (the old layout): they stay there"
    return 0
  fi
  export ANFS_PACKAGE_ROOT="$ANFS_DATA_HOME/extensions"
  ANFS_SETUP_ROOT_NEW=true
}

_setup_root_save() {
  local v="$ANFS_PACKAGE_ROOT"
  [[ "$ANFS_SETUP_ROOT_NEW" == true ]] || return 0
  [[ "$v" != "$HOME"/* ]] || v="~/${v#"$HOME"/}"
  # (its warning that the environment, this run's export, wins is no news here)
  local err
  err=$("$ANFS_DISTRO_BIN/anfs" config set "ANFS_PACKAGE_ROOT=$v" 2>&1 </dev/null >/dev/null) ||
    anfs_die "could not set ANFS_PACKAGE_ROOT (anfs config set ANFS_PACKAGE_ROOT=$v): $err"
  anfs_item packages root "$(anfs_display "$ANFS_PACKAGE_ROOT")"
}

# 3. core's base packages, through the installer beside this anfs
_setup_base() {
  PPM_PULL=off "$ANFS_DISTRO_BIN/ppm" install -y core/ppm core/anfs </dev/null ||
    anfs_die "installing core's base packages failed (ppm install core/ppm core/anfs)"
}

# 4. --repo <url> [--as <alias>]: your repo, highest priority, and its anfs package (user.yml)
_setup_repo() {
  local url="$1" as="${2:-}" alias pkg_dir
  alias=$("$ANFS_DISTRO_BIN/anfs" src __own "$url" ${as:+"$as"} </dev/null) || anfs_die "could not add $url as your repo"
  pkg_dir="$ANFS_SOURCES_HOME/$alias/packages/anfs"
  if [[ ! -d "$pkg_dir" ]]; then
    if [[ -L "$ANFS_USER_LIST" ]]; then
      anfs_warn "$url has no anfs package; ~/.config/anfs/user.yml stays a link (to $(readlink "$ANFS_USER_LIST"))"
    else
      anfs_warn "$url has no anfs package; ~/.config/anfs/user.yml stays a plain file"
    fi
    return 0
  fi
  # your own layer is your home's, whatever the package root (a later step's personal package
  # manager installs the rest of it): its user.yml is where anfs reads it
  ANFS_PACKAGE_ROOT="$HOME" "$ANFS_DISTRO_BIN/ppm" install -y -f -s "$alias/anfs" </dev/null ||
    anfs_die "installing $alias/anfs failed"
  if [[ -e "$pkg_dir/home/.config/anfs/user.yml" && ! -L "$ANFS_USER_LIST" ]]; then
    anfs_warn "$ANFS_USER_LIST is not a link into your repo; edits there won't be saved in it"
  fi
}

# 6. the toolkit (the stack core/system), then the packages named. 77 (a step needs sudo nobody
# here can give) is setup's 77, said
_setup_toolkit() {
  local rc=0 pkg
  "$ANFS_DISTRO_BIN/anfs" install system -y </dev/null || rc=$?
  if (( rc == 77 )); then
    anfs_warn "the toolkit needs sudo for a step (said above): once an admin has done it, or in a terminal, run anfs setup again"
    exit 77
  fi
  (( rc == 0 )) || exit "$rc"
  "$ANFS_DISTRO_BIN/ppm" __tidy </dev/null || anfs_warn "clearing what an old install left failed: run ppm upgrade"
  for pkg in "$@"; do
    "$ANFS_DISTRO_BIN/ppm" install -y "$pkg" </dev/null || rc=1
  done
  return "$rc"
}

# 7. --dev: this machine runs core's checkout (the source core): its commands on ~/.local/bin and
# its library as ANFS_LIB, for the services too
_setup_dev() {
  local core="$ANFS_SOURCES_HOME/core" t
  [[ -x "$core/distro/bin/anfs" ]] || anfs_die "--dev: $(anfs_display "$core") has no distro/bin/anfs"
  mkdir -p "$ANFS_BIN_DIR"
  for t in anfs ppm; do
    ln -sfn "$core/distro/bin/$t" "$ANFS_BIN_DIR/$t"
  done
  "$core/distro/bin/anfs" config set "ANFS_LIB=$core/distro/lib/anfs" </dev/null >/dev/null ||
    anfs_die "--dev: could not set ANFS_LIB (anfs config set ANFS_LIB=$core/distro/lib/anfs)"
  anfs_item dev linked "$(anfs_display "$ANFS_BIN_DIR")/{anfs,ppm} and ANFS_LIB: $(anfs_display "$core/distro")"
}

# The login shell's name (zsh, bash, ...), for the line setup prints
_setup_login_shell() {
  local shell=""
  if [[ "$(uname -s)" == Darwin ]]; then
    shell=$(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{print $2}') || true
  elif command -v getent >/dev/null 2>&1; then
    shell=$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7) || true
  fi
  [[ -n "$shell" ]] || shell="${SHELL:-}"
  REPLY="${shell##*/}"
}

# anfs setup [--base] [--dev] [--sources DIR] [--repo URL [--as ALIAS]] [package...]
anfs_setup() {
  local base="${ANFS_SETUP_BASE:-false}" repo="${ANFS_SETUP_REPO:-}" as="${ANFS_SETUP_AS:-}"
  [[ -z "$as" || -n "$repo" ]] || cli_usage_err "--as names --repo's alias: give --repo too"
  if [[ -n "${ANFS_SETUP_SOURCES:-}" ]]; then
    [[ -d "$ANFS_SETUP_SOURCES" ]] || cli_usage_err "--sources: $ANFS_SETUP_SOURCES is not a directory"
    ANFS_SETUP_SOURCES="$(cd "$ANFS_SETUP_SOURCES" && pwd)"
  fi
  command -v yq >/dev/null 2>&1 || anfs_die "anfs needs yq on PATH (install.sh, or brew install yq)"
  # the tools the packages put in ~/.local/bin run from the hooks (psm's sync, ...): on PATH for
  # this run, as a new shell has it (anfs shell init)
  case ":$PATH:" in *":$ANFS_BIN_DIR:"*) ;; *) export PATH="$ANFS_BIN_DIR:$PATH" ;; esac
  # (and the package root's, once it is chosen: ppm puts it on its own runs' PATH)
  _setup_root
  _setup_core
  # before anything that may clone them: the installer updates stale sources first
  _setup_link_sources
  _setup_base
  _setup_root_save
  if [[ "$base" != true ]]; then
    anfs_setup_known_hosts
    if [[ -n "$repo" ]]; then
      _setup_repo "$repo" "$as"
      _setup_link_sources
    fi
    "$ANFS_DISTRO_BIN/anfs" src update </dev/null || anfs_warn "anfs src update skipped or failed for one or more sources"
    _setup_toolkit "$@"
  fi
  [[ "${ANFS_SETUP_DEV:-false}" != true ]] || _setup_dev
  _setup_login_shell
  case "$REPLY" in zsh|bash) ;; *) REPLY="<zsh|bash>" ;; esac
  anfs_summary "anfs is set up. Your shell's config is yours: nothing was written into it"
  anfs_note "For Homebrew, ~/.local/bin and the tools' completion and helpers in a new shell, add to your rc:"
  anfs_note "  eval \"\$(anfs shell init $REPLY)\""
}
