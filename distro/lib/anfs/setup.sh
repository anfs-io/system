#!/usr/bin/env bash
# anfs: `anfs setup`, what makes an installed anfs yours (core's distro/: the anfs command, this
# library and the package installer, from Homebrew or a checkout). install.sh runs it once the
# formula is installed; running it again is safe.
#
#   1. GitHub's published SSH host keys into ~/.ssh/known_hosts (a source may be an ssh URL)
#   2. core, the source (anfs/kernel, at sources/anfs/kernel): linked from --sources DIR/anfs/kernel when
#      DIR has it, else cloned. A release
#      anfs follows its own tag (the source's ref: v<version>, `anfs source update <id> ref=`), so the
#      packages and the formula are in step; a pre-release (X.Y.Z-dev.N) or --dev follows the
#      default branch (main)
#   3. core's base packages: anfs/ppm and anfs/core (the settings, the shell helpers), then
#      anfs/linger, anfs/updater and anfs/updates (every install upgradable, whatever its door),
#      under the package root: on a new machine anfs's own, ~/.local/share/anfs/extensions
#      (ANFS_PACKAGE_ROOT, written into anfs.local.env), so no package is linked into the rest of
#      the home; a machine whose packages are in the home already (the old layout) keeps it
#   4. --repo: your customization repo, your own organisation (priority 1 in the machine's
#      machine.yml), and its layer of core's package (<org>/core: anfs_own_layer, sources.sh)
#   5. the other sources (`anfs source pull`; with --sources, DIR's linked first). DIR is laid out
#      like the sources' directory: DIR/<org>/anfs for an organisation's default source,
#      DIR/<org>/<label> for any other (sources.sh's gitsrc_subdir)
#   6. the toolkit: each installed layer's stacks and packages (its setup file, below: the
#      anfs-agents formula's names the stack anfs/system and anfs/herdr, anfs-fleet's anfs/fleet), then
#      any packages named; anfs-core alone has no layer: the base only (step 3). --door <name>
#      takes that layer's file alone (core: none), as install.sh --dev does on a checkout, which
#      has every layer's
#   7. --dev: a developer's machine runs core's checkout: ~/.local/bin/{anfs,ppm} link to
#      <core>/distro/bin, and ANFS_LIB (anfs.local.env) is <core>/distro/lib/anfs, so the
#      services use it too. An installed formula is then ignored
#
# Writes nothing into your shell's config: install.sh puts anfs's line in the login shell's rc after
# it (anfs-ly8tf). Functions only, like everything in lib/anfs/.

# core's repo: anfs's own, cloned before any source is (the tool's own list's anfs/kernel)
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

# --sources DIR: source <id> linked from DIR/<its directory> (gitsrc_subdir: <org>/anfs,
# <org>/<name>) when DIR has it and the source is not there yet. One already there (a re-run, a
# clone) is left, said when it is not DIR's. `anfs source pull` never clones or pulls a linked
# source (sources.sh, gitsrc_linked).
_setup_link_source() {
  local id="$1" from dest
  [[ -n "${_ANFS_SETUP_SOURCES:-}" ]] || return 0
  gitsrc_subdir "$id"
  from="$_ANFS_SETUP_SOURCES/$REPLY"
  dest="$_ANFS_SOURCES_DIR/$REPLY"
  [[ -d "$from" ]] || return 0
  if [[ -e "$dest" || -L "$dest" ]]; then
    [[ -L "$dest" && "$(readlink "$dest")" == "$from" ]] ||
      anfs_warn "$(anfs_display "$dest") is already there; not linking $from (remove it to use DIR's)"
    return 0
  fi
  mkdir -p "${dest%/*}"
  ln -s "$from" "$dest"
  anfs_item "$id" linked "$from"
}

# core's source id (anfs/kernel: the tool's own organisation's), into REPLY: _ANFS_CORE_DIR's path in
# the sources' directory (paths.sh)
_setup_core_id() {
  REPLY="${_ANFS_CORE_DIR#"$_ANFS_SOURCES_DIR"/}"
}

# Every source the lists name (explicit ones too: they are cloned like the rest) that DIR has
_setup_link_sources() {
  local id
  [[ -n "${_ANFS_SETUP_SOURCES:-}" ]] || return 0
  while IFS= read -r id; do
    [[ -z "$id" ]] || _setup_link_source "$id"
  done < <("$_ANFS_DISTRO_BIN/anfs" source list --json </dev/null | yq -p json -o yaml -r '.[].source')
}

# The ref core follows, into REPLY: v<version> for a release anfs, empty (the default branch) for
# a pre-release, an unknown version, or --dev
_setup_core_ref() {
  REPLY=""
  [[ "${_ANFS_SETUP_DEV:-false}" != true ]] || return 0
  anfs_installed_version
  [[ -n "$REPLY" && "$REPLY" != *-* ]] || { REPLY=""; return 0; }
  REPLY="v${REPLY#v}"
}

# 2. core: linked (--sources), cloned at its ref, or there already
_setup_core() {
  local dir="$_ANFS_CORE_DIR" ref id
  _setup_core_id; id="$REPLY"
  mkdir -p "${dir%/*}" "$ANFS_CONFIG_HOME"
  _setup_link_source "$id"
  _setup_core_ref; ref="$REPLY"
  if [[ ! -e "$dir" ]]; then
    command -v git >/dev/null 2>&1 || anfs_die "git is needed to clone core (install.sh installs it)"
    git clone -q ${ref:+--branch "$ref"} "$ANFS_SETUP_CORE_URL" "$dir" </dev/null ||
      anfs_die "could not clone core from $ANFS_SETUP_CORE_URL${ref:+ at $ref}"
    anfs_item "$id" cloned "$ANFS_SETUP_CORE_URL${ref:+ at $ref}"
  fi
  # a release's packages are its own: core follows the tag (source pull keeps it there)
  if [[ -n "$ref" && ! -L "$dir" ]]; then
    "$_ANFS_DISTRO_BIN/anfs" source update "$id" "ref=$ref" </dev/null >/dev/null ||
      anfs_warn "could not set core's ref to $ref (anfs source update $id ref=$ref)"
  fi
}

# The package root for this machine (ANFS_PACKAGE_ROOT, lib/anfs/paths.sh): one set already (the
# environment, anfs.local.env; ~ is the old layout, chosen) is kept; a machine with packages in the
# home (ppm's records there: the old layout) stays as it is; otherwise anfs's own,
# $ANFS_DATA_HOME/extensions, exported for this run and written once anfs/core (which declares the
# setting) is installed (_setup_root_save)
_setup_root() {
  ANFS_SETUP_ROOT_NEW=false
  [[ -z "${_ANFS_PACKAGE_ROOT_GIVEN:-}" ]] || return 0
  # what ppm installed into the home (lib/ppm/installed.sh: the home's records, not a root's)
  declare -F ppm_installed >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh"
  ANFS_PACKAGE_ROOT="$HOME" ppm_installed_names
  if [[ -n "$REPLY" ]]; then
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
  err=$("$_ANFS_DISTRO_BIN/anfs" config set "ANFS_PACKAGE_ROOT=$v" 2>&1 </dev/null >/dev/null) ||
    anfs_die "could not set ANFS_PACKAGE_ROOT (anfs config set ANFS_PACKAGE_ROOT=$v): $err"
  anfs_item packages root "$(anfs_display "$ANFS_PACKAGE_ROOT")"
}

# 3. core's base packages, through the installer beside this anfs: ppm and core, then what keeps
# every install up to date whatever its door (anfs-3zpg1: the agents door, the fleet door and
# anfs-core alone alike): linger first (systemd's, for the user units without a login on Linux;
# nothing on macOS, launchd's agents need none), the updater (its own user service) and the
# updates timer
ANFS_SETUP_BASE=(anfs/ppm anfs/core anfs/linger anfs/updater anfs/updates)
_setup_base() {
  _PPM_PULL=off "$_ANFS_DISTRO_BIN/ppm" install -y "${ANFS_SETUP_BASE[@]}" </dev/null ||
    anfs_die "installing core's base packages failed (ppm install ${ANFS_SETUP_BASE[*]})"
}

# 4. --repo <url> [--as <label>]: your repo (an organisation's default source, priority 1), and its
# layer of core's package, when it has one (<org>/core: your anfs.env)
_setup_repo() {
  local url="$1" as="${2:-}" org name
  org=$("$_ANFS_DISTRO_BIN/anfs" organization __own "$url" ${as:+"$as"} </dev/null) || anfs_die "could not add $url as your repo"
  gitsrc_dir_reply "$org/anfs"
  anfs_own_layer "$REPLY" || return 0
  name="$REPLY"
  # your own layer is your home's, whatever the package root (a later step's personal package
  # manager installs the rest of it): its anfs.env is where anfs reads it
  ANFS_PACKAGE_ROOT="$HOME" "$_ANFS_DISTRO_BIN/ppm" install -y -f -s "$org/$name" </dev/null ||
    anfs_die "installing $org/$name failed"
}


# The layers installed with this anfs (anfs-k61py): a formula above anfs-core (anfs-agents,
# anfs-fleet: the doors; anfs-core alone is the third) puts its setup file in <prefix>/share/anfs/setup.d/<layer>.yml,
# beside the bin/ and lib/ of anfs-core's (Homebrew links them into its prefix); a checkout's distro/share/anfs/setup.d has
# every layer's. A file says what setup installs for the layer: stacks: (stm install, in order)
# and packages: (ppm install). _ANFS_SETUP_LAYERS names another directory. Into SETUP_STACKS and
# SETUP_PACKAGES, the files in name order; none (anfs-core alone): both empty. --door
# (_ANFS_SETUP_DOOR): that layer's file alone (<door>.yml, which must be there), core none
_setup_layers() {
  local dir="${_ANFS_SETUP_LAYERS:-${_ANFS_DISTRO_BIN%/bin}/share/anfs/setup.d}" f out kind name door="${_ANFS_SETUP_DOOR:-}"
  local -a files=()
  SETUP_STACKS=() SETUP_PACKAGES=()
  [[ "$door" != core ]] || return 0
  if [[ -n "$door" ]]; then
    [[ -f "$dir/$door.yml" ]] || anfs_die "--door $door: no such layer here ($(anfs_display "$dir") has: $(cd "$dir" 2>/dev/null && ls -- *.yml 2>/dev/null | sed 's/\.yml$//' | paste -sd ' ' -) core)"
    files=("$dir/$door.yml")
  else
    [[ -d "$dir" ]] || return 0
    files=("$dir"/*.yml)
  fi
  for f in "${files[@]}"; do
    [[ -f "$f" ]] || continue
    out=$(yq -r '((.stacks // [])[] | "stack " + .), ((.packages // [])[] | "package " + .)' "$f" 2>/dev/null) ||
      anfs_die "$(anfs_display "$f"): not a layer's setup file (stacks: [...], packages: [...])"
    while read -r kind name; do
      # each once: two layers may name one (the agents door and the fleet door both the fleet tool)
      case "$kind" in
        stack) [[ " ${SETUP_STACKS[*]} " == *" $name "* ]] || SETUP_STACKS+=("$name") ;;
        package) [[ " ${SETUP_PACKAGES[*]} " == *" $name "* ]] || SETUP_PACKAGES+=("$name") ;;
      esac
    done <<< "$out"
  done
}

# 6. the toolkit: the installed layers' stacks, then their packages and the packages named. 77 (a
# step needs sudo nobody here can give) is setup's 77, said; any other failure is setup's failure,
# the step named (anfs-8fwow: never "set up" after one). The dashboard (anfs/ui, the agents
# layer's), when here, is restarted last: its menu is read at its start, and the packages after it
# bring their plugins and collections (anfs-9hqnm: install.sh opens it next)
_setup_toolkit() {
  local rc=0 pkg stack
  _setup_layers
  for stack in "${SETUP_STACKS[@]}"; do
    "$_ANFS_DISTRO_BIN/stm" install "$stack" -y </dev/null || rc=$?
    if (( rc == 77 )); then
      anfs_warn "the toolkit needs sudo for a step (said above): once an admin has done it, or in a terminal, run anfs setup again"
      exit 77
    fi
    (( rc == 0 )) || { anfs_warn "setup's toolkit step failed: stm install $stack (exit $rc, said above)"; exit "$rc"; }
  done
  "$_ANFS_DISTRO_BIN/ppm" __tidy </dev/null || anfs_warn "clearing what an old install left failed: run ppm upgrade"
  for pkg in "${SETUP_PACKAGES[@]}" "$@"; do
    "$_ANFS_DISTRO_BIN/ppm" install -y "$pkg" </dev/null ||
      { rc=1; anfs_warn "setup's toolkit step failed: ppm install $pkg (said above)"; }
  done
  # (the package root's bin as _setup_root chose it: this run's _ANFS_PACKAGE_BIN predates it)
  if [[ -x "$_ANFS_BIN_DIR/anfs-ui" || -x "$ANFS_PACKAGE_ROOT/.local/bin/anfs-ui" ]]; then
    "$_ANFS_DISTRO_BIN/anfs" ui restart </dev/null >/dev/null ||
      anfs_warn "the dashboard could not be restarted with what was installed: anfs ui restart"
  fi
  return "$rc"
}

# 7. --dev: this machine runs core's checkout (the source anfs/kernel): its commands on ~/.local/bin and
# its library as ANFS_LIB, for the services too
_setup_dev() {
  local core="$_ANFS_CORE_DIR" t
  [[ -x "$core/distro/bin/anfs" ]] || anfs_die "--dev: $(anfs_display "$core") has no distro/bin/anfs"
  mkdir -p "$_ANFS_BIN_DIR"
  for t in anfs ppm stm; do
    ln -sfn "$core/distro/bin/$t" "$_ANFS_BIN_DIR/$t"
  done
  "$core/distro/bin/anfs" config set "ANFS_LIB=$core/distro/lib/anfs" </dev/null >/dev/null ||
    anfs_die "--dev: could not set ANFS_LIB (anfs config set ANFS_LIB=$core/distro/lib/anfs)"
  anfs_item dev linked "$(anfs_display "$_ANFS_BIN_DIR")/{anfs,ppm} and ANFS_LIB: $(anfs_display "$core/distro")"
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

# anfs setup [--base] [--dev] [--door NAME] [--sources DIR] [--repo URL [--as NAME]] [package...]
anfs_setup() {
  local base="${_ANFS_SETUP_BASE:-false}" repo="${_ANFS_SETUP_REPO:-}" as="${_ANFS_SETUP_AS:-}"
  [[ -z "$as" || -n "$repo" ]] || cli_usage_err "--as names --repo's organisation: give --repo too"
  if [[ -n "${_ANFS_SETUP_SOURCES:-}" ]]; then
    [[ -d "$_ANFS_SETUP_SOURCES" ]] || cli_usage_err "--sources: $_ANFS_SETUP_SOURCES is not a directory"
    _ANFS_SETUP_SOURCES="$(cd "$_ANFS_SETUP_SOURCES" && pwd)"
  fi
  command -v yq >/dev/null 2>&1 || anfs_die "anfs needs yq on PATH (install.sh, or brew install yq)"
  # the layers read now, so a --door that names none stops before anything is done
  _setup_layers
  # the tools the packages put in ~/.local/bin run from the hooks (psm's sync, ...): on PATH for
  # this run, as a new shell has it (anfs shell init); and this anfs's own bin after it, for the
  # tools to find anfs and its library by (their `command -v anfs`) on a host with none on PATH
  # yet: a clone's setup --dev links ~/.local/bin/anfs only at its end (report 9b14d9a3)
  case ":$PATH:" in *":$_ANFS_DISTRO_BIN:"*) ;; *) export PATH="$_ANFS_DISTRO_BIN:$PATH" ;; esac
  case ":$PATH:" in *":$_ANFS_BIN_DIR:"*) ;; *) export PATH="$_ANFS_BIN_DIR:$PATH" ;; esac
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
    "$_ANFS_DISTRO_BIN/anfs" source pull </dev/null || anfs_warn "anfs source pull skipped or failed for one or more sources"
    _setup_toolkit "$@"
  fi
  [[ "${_ANFS_SETUP_DEV:-false}" != true ]] || _setup_dev
  _setup_login_shell
  case "$REPLY" in zsh|bash) ;; *) REPLY="<zsh|bash>" ;; esac
  # install.sh puts the line in the rc itself, after this (_ANFS_SETUP_RC_LINE=off; anfs-ly8tf)
  if [[ "${_ANFS_SETUP_RC_LINE:-}" == off ]]; then
    anfs_summary "anfs is set up"
    return 0
  fi
  anfs_summary "anfs is set up. Your shell's config is yours: nothing was written into it"
  anfs_note "For Homebrew, ~/.local/bin and the tools' completion and helpers in a new shell, add to your rc:"
  anfs_note "  eval \"\$(anfs shell init $REPLY)\""
}
