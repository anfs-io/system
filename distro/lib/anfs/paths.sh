#!/usr/bin/env bash
# anfs: where everything lives, and the tools' settings. The one place that sets ANFS_* and each
# tool's ANFS_<TOOL>_{CONFIG,DATA,STATE,CACHE}_HOME, so no tool resolves XDG on its own, and the one
# reader of the settings files (anfs_load_conf).
#
# Like everything in lib/anfs/ (the libraries every tool sources): functions and variables only,
# nothing from any tool, safe under `set -euo pipefail`. Written for the bash floor (5.2), which
# bash.sh guarantees: a tool sources that first.
#
# Every tool, anfs included, gets <dir>/<tool> and nothing else:
#   ~/.local/bin/<tool>                 the commands
#   ~/.local/lib/anfs/tools/<tool>/     their libraries (the register's lib base, ANFS_LIB_HOME);
#                                       lib/anfs is this directory
#   ~/.config/anfs/machine.yml    this machine's organisations and their sources (anfs
#                                       organization, anfs source); organizations/<org>.yml each
#                                       organisation's organization.yml, linked
#   ~/.config/anfs/tools/<tool>/<tool>.env  a tool's settings, shipped (linked) by its package;
#                                       anfs's own (ANFS_*, HOMEBREW_*) are ~/.config/anfs/anfs.env
#   ~/.config/anfs/tools/<tool>/<tool>.local.env  this machine's values (yours, never shipped)
#   ~/.local/share/anfs/sources/<org>/<label>  one clone per source (an organisation's default
#                                       source at <org>/anfs); each tool reads its own top-level
#                                       dir from it (packages/ containers/ skills/ spaces/)
#   ~/.cache/anfs/updated/<org>/<label> each source's last clone or pull
#   ~/.local/state/anfs/bootstrap       what install.sh found on the machine and what it added
#   lib/anfs/paths                      the paths register (roots.sh): where every activity's
#                                       files go (a tool's, a source's, a space's, a job's, its
#                                       scratch and VMs), each under a root this machine may move
#                                       (machine.yml's paths:, anfs path update); anfs path list
#   $XDG_{CONFIG,DATA,STATE,CACHE}_HOME/anfs/tools/<tool>  each tool's own files, under anfs's
#                                       directory in each base, each kind in its place
#                                       (core AGENTS.md, "Where files go"): CONFIG only what the
#                                       person declares, never a side effect; STATE what a tool
#                                       records; DATA what it manages; CACHE what it can rebuild;
#                                       sockets in $XDG_RUNTIME_DIR (Linux) or /tmp (macOS)

# The one place the installed library paths are found: a tool's library is the paths register's
# (the tool activity's lib base: ~/.local/lib/anfs/tools/<tool>, ANFS_LIB_HOME the base, anfs-3bcqh;
# anfs_lib_dir), lib/anfs this file's own.
#
# lib/anfs itself, this directory, is found one way by every tool, core's and stack's, its
# hooks and the services: ANFS_LIB when it is set (as RUBYLIB is: a checkout's distro/lib/anfs,
# for live changes), else the installed anfs's, beside the anfs on PATH (<prefix>/bin/anfs, links
# followed, and <prefix>/lib/anfs: Homebrew's, or a checkout's distro/). The anfs command itself
# takes its own. ANFS_LIB comes from the environment: a tool chooses its library before it reads
# any setting. anfs's settings file may carry it too (anfs.local.env): the services' unit files
# and `anfs shell init` export it from there, so the daemons and the shell use the same library
# (core AGENTS.md, "Where the library is"). ~/.local/lib/anfs holds the other tools' libraries.
# The tools' adapters (<tool>.d/<package>) and core's git hook runner are still in ~/.local/lib
# itself, _ANFS_LIB_LOCAL (weasel, anfs-3bcqh: where the adapters go waits on the person).
_ANFS_LIB_LOCAL="$HOME/.local/lib"
# The library this run started with, before a job's copy takes over (below): the one a repo's hook
# runner and `anfs shell init` name, never a job's
_ANFS_LIB_INSTALLED="${_ANFS_LIB_FROM:-${BASH_SOURCE[0]%/*}}"
case "$_ANFS_LIB_INSTALLED" in */../*|*/./*) _ANFS_LIB_INSTALLED=$(cd "$_ANFS_LIB_INSTALLED" && pwd) ;; esac
# core's git hook runner at one fixed place, the path a repo's core.hooksPath names (core AGENTS.md,
# "Git hooks"): anfs/core's link to the installed library's git-hooks/, which ppm makes and a move
# of core makes again (lib/anfs/rename.sh moves every link into a checkout), so a hooks path never
# names core's checkout and cannot go stale when core moves (anfs-3ba3w). Not ~/.local/lib/anfs:
# that was the library's own directory link before the library was found from the anfs on PATH,
# and one left on a machine would put this link inside core's checkout
_ANFS_GIT_HOOKS="$_ANFS_LIB_LOCAL/anfs-git-hooks"

# ANFS_JOB=<job> (job.sh): the installed paths.sh hands over to the job's, which then is the
# lib/anfs every tool sources the rest from (_ANFS_LIB_DIR). Not set: nothing here runs.
_ANFS_JOB_DIR=""
if [[ -n "${ANFS_JOB:-}" ]]; then
  _ANFS_JOB_LOAD_ONLY=1
  # shellcheck source=/dev/null
  source "${BASH_SOURCE[0]%/*}/job.sh"
  unset _ANFS_JOB_LOAD_ONLY
  # only a library in the sources hands over (a checkout's distro/lib/anfs): the job's copy is
  # the same path in its worktree of that source
  if anfs_job_find && _anfs_job_lib "${BASH_SOURCE[0]%/*}" && [[ -f "$REPLY/paths.sh" ]]; then
    # shellcheck source=/dev/null
    _ANFS_LIB_FROM="$_ANFS_LIB_INSTALLED" source "$REPLY/paths.sh"
    return
  fi
fi
# A job's directory (anfs_job_dir) is job.sh's, which the preamble reads before this file
if ! declare -F anfs_job_dir >/dev/null; then
  _ANFS_JOB_LOAD_ONLY=1
  # shellcheck source=/dev/null
  source "${BASH_SOURCE[0]%/*}/job.sh"
  unset _ANFS_JOB_LOAD_ONLY
fi

# An XDG variable that is set but empty counts as unset
[[ -n "${XDG_CONFIG_HOME:-}" ]] || XDG_CONFIG_HOME="$HOME/.config"
[[ -n "${XDG_DATA_HOME:-}" ]]   || XDG_DATA_HOME="$HOME/.local/share"
[[ -n "${XDG_STATE_HOME:-}" ]]  || XDG_STATE_HOME="$HOME/.local/state"
[[ -n "${XDG_CACHE_HOME:-}" ]]  || XDG_CACHE_HOME="$HOME/.cache"
# The user's runtime directory when no login set it (su -l, sudo -u, a provision step: anfs-2y2l):
# systemd's /run/user/<uid>, when it is there and ours, as a login session sets it. systemctl
# --user and rootless podman find the user's manager and D-Bus through it; exported, so the tools
# and hooks a tool runs find them too
if [[ -z "${XDG_RUNTIME_DIR:-}" && -d "${_ANFS_RUNTIME_PARENT:-/run/user}/$UID" && -O "${_ANFS_RUNTIME_PARENT:-/run/user}/$UID" ]]; then
  export XDG_RUNTIME_DIR="${_ANFS_RUNTIME_PARENT:-/run/user}/$UID"
fi

: "${ANFS_CONFIG_HOME:=$XDG_CONFIG_HOME/anfs}"
: "${ANFS_DATA_HOME:=$XDG_DATA_HOME/anfs}"
: "${ANFS_CACHE_HOME:=$XDG_CACHE_HOME/anfs}"
: "${ANFS_STATE_HOME:=$XDG_STATE_HOME/anfs}"
# The paths register (lib/anfs/paths, read by roots.sh; anfs-61j5z): where every activity's files
# go, and the roots this machine moved (machine.yml's paths:). This file's own reader: a job's
# paths.sh reads the job's register, not the installed one job.sh found first
[[ "${_ANFS_PATHS_FILE+$_ANFS_PATHS_FILE}" == "${BASH_SOURCE[0]%/*}/paths" ]] && declare -F anfs_root >/dev/null ||
  source "${BASH_SOURCE[0]%/*}/roots.sh"
anfs_root data.sources
_ANFS_SOURCES_DIR="$REPLY"
# The machine's organisations and roots (machine.yml, written by anfs organization, anfs source
# and anfs path update only) and the organisations' declarations (organizations/<org>.yml, links to each one's
# organization.yml): lib/anfs/sources.sh
_ANFS_MACHINE_FILE="$ANFS_CONFIG_HOME/machine.yml"
ANFS_ORGS_DIR="$ANFS_CONFIG_HOME/organizations"
# The lib/anfs the rest is sourced from: this file's directory (the job's, after a hand-over);
# a path found through links (bin/../..) said plainly
_ANFS_LIB_DIR="${BASH_SOURCE[0]%/*}"
case "$_ANFS_LIB_DIR" in */../*|*/./*) _ANFS_LIB_DIR=$(cd "$_ANFS_LIB_DIR" && pwd) ;; esac
# The tool's own organisations (anfs-io's), read-only, inside the installed tool: the lowest
# layer (lib/anfs/sources.sh). The environment may name another, or none (empty: a test, a host
# that reads only its own lists)
_ANFS_MACHINE_DEFAULT="${_ANFS_MACHINE_DEFAULT-$_ANFS_LIB_DIR/machine.yml}"
# The kernel's directory, the one way the library reaches the rest of the kernel's tree (its
# packages' shipped files, the vocabulary, anfs's own package.yml), never by a path relative to
# itself: the tool's own organisation's source kernel, sources/<org>/kernel (<org> the first key
# under organizations: in the tool's own list, read without yq), or a job's worktree of it under
# ANFS_JOB. The environment's _ANFS_CORE_DIR wins (a test, a tree run in place)
if [[ -z "${_ANFS_CORE_DIR:-}" ]]; then
  _anfs_def_org=anfs
  if [[ -n "$_ANFS_MACHINE_DEFAULT" && -f "$_ANFS_MACHINE_DEFAULT" ]]; then
    _anfs_in=false
    while IFS= read -r _anfs_l; do
      if [[ "$_anfs_l" == organizations:* ]]; then _anfs_in=true; continue; fi
      $_anfs_in && [[ "$_anfs_l" =~ ^\ \ ([A-Za-z0-9_][A-Za-z0-9._-]*): ]] || continue
      _anfs_def_org="${BASH_REMATCH[1]}"
      break
    done < "$_ANFS_MACHINE_DEFAULT"
  fi
  _ANFS_CORE_DIR="$_ANFS_SOURCES_DIR/$_anfs_def_org/kernel"
  unset _anfs_def_org _anfs_l _anfs_in
  if [[ -n "$_ANFS_JOB_DIR" && -d "$_ANFS_JOB_DIR/kernel/packages/core" ]]; then _ANFS_CORE_DIR="$_ANFS_JOB_DIR/kernel"; fi
fi
_ANFS_BIN_DIR="$HOME/.local/bin"
# The package root (ANFS_PACKAGE_ROOT, a setting: the environment or anfs.local.env; `anfs setup`
# writes it on a new machine): where `anfs package` (ppm) installs, a directory laid out like a
# home (<root>/.local/bin, .local/lib, .config, .local/state/anfs/tools/ppm for its records), so a package's
# home/ is placed under it as it would be under $HOME. anfs's own, by default
# ~/.local/share/anfs/extensions: the packages' files stay in it and nothing is linked into the
# rest of the home. Not set: $HOME, the old layout (every package linked into the home). The
# lookups below read the root after the home (a tool's executable, its library, its shipped
# settings), so both layouts work; set after the settings are read (the end of this file).
# The installed anfs's own commands (anfs, ppm): bin/ beside this lib/anfs (Homebrew's prefix, or a
# checkout's distro/); the other tools are packages', linked into _ANFS_BIN_DIR
_ANFS_DISTRO_BIN="${_ANFS_LIB_DIR%/lib/anfs}/bin"
# What install.sh found and what it added (Homebrew, base formulas, ...), for anfs implode --all
ANFS_BOOTSTRAP_RECORD="$ANFS_STATE_HOME/bootstrap"

# A tool's executable into REPLY: anfs's own commands from _ANFS_DISTRO_BIN, the rest from _ANFS_BIN_DIR
# (~/.local/bin's, else the package root's: _ANFS_PACKAGE_BIN), the home's path when neither has it
anfs_tool_bin() {
  case "$1" in
    anfs|ppm|stm) REPLY="$_ANFS_DISTRO_BIN/$1" ;;
    *)
      REPLY="$_ANFS_BIN_DIR/$1"
      [[ -x "$REPLY" || "${_ANFS_PACKAGE_BIN:-$_ANFS_BIN_DIR}" == "$_ANFS_BIN_DIR" || ! -x "$_ANFS_PACKAGE_BIN/$1" ]] ||
        REPLY="$_ANFS_PACKAGE_BIN/$1"
      ;;
  esac
}

# The package root when it is another than the home, into REPLY (ANFS_PACKAGE_ROOT as it is now:
# the environment's, or anfs.local.env's once that is read; a trailing / dropped); 1 when it is the
# home or none is set. The one place that knows it: every lookup below of what a package places
# (its library, its adapters, its shipped settings, a ~/ path) asks it.
_anfs_package_root() {
  local root="${ANFS_PACKAGE_ROOT:-$HOME}"
  [[ "$root" == / ]] || root="${root%/}"
  [[ "$root" != "$HOME" ]] || return 1
  REPLY="$root"
}

# A path a package places in the home, as a manifest names it (~/<rest>: a migrate step's, a
# service's save hook), into REPLY: $HOME/<rest> when it is there (the person's, or a package's
# linked into the home), else the package root's <root>/<rest> when that has it (the packages'
# files placed there); else $HOME/<rest>, and 1. <rest>: the path after ~/.
# Usage: anfs_home_path <rest>
anfs_home_path() {
  if [[ -e "$HOME/$1" || -L "$HOME/$1" ]]; then REPLY="$HOME/$1"; return 0; fi
  if _anfs_package_root && [[ -e "$REPLY/$1" ]]; then REPLY="$REPLY/$1"; return 0; fi
  REPLY="$HOME/$1"
  return 1
}

# PATH as a service's unit writes it (service.sh, rpc.sh), into REPLY (anfs-k61py): never this
# run's PATH, which is whatever shell installed the unit (mise's installs, an agent session's own
# directories). The base is the setting ANFS_SERVICE_PATH (anfs.env) when set, else the fixed one:
# the package root's bin (when it is not the home's), ~/.local/bin, the installed anfs's bin,
# Homebrew's bin and sbin, the system's. Then the directories the installed packages declare
# (package.yml meta: {service_path: [<dir>...]}, a leading ~/ is the home: a harness installed by
# mise, its shims), each directory once, in that order.
anfs_service_path() {
  local base="" d out="" brew="${HOMEBREW_PREFIX:-}"
  local -a dirs=()
  if anfs_conf_value anfs ANFS_SERVICE_PATH 2>/dev/null && [[ -n "$REPLY" ]]; then base="$REPLY"; fi
  if [[ -z "$base" ]]; then
    if [[ -z "$brew" ]]; then
      for d in /opt/homebrew /home/linuxbrew/.linuxbrew /usr/local; do
        [[ ! -x "$d/bin/brew" ]] || { brew="$d"; break; }
      done
    fi
    [[ "${_ANFS_PACKAGE_BIN:-$_ANFS_BIN_DIR}" == "$_ANFS_BIN_DIR" ]] || dirs+=("$_ANFS_PACKAGE_BIN")
    dirs+=("$_ANFS_BIN_DIR" "$_ANFS_DISTRO_BIN")
    [[ -z "$brew" ]] || dirs+=("$brew/bin" "$brew/sbin")
    dirs+=(/usr/local/bin /usr/bin /bin /usr/sbin /sbin)
  else
    IFS=: read -ra dirs <<< "$base"
  fi
  _anfs_service_path_declared
  dirs+=("${_ANFS_SERVICE_PATH_DECLARED[@]}")
  for d in "${dirs[@]}"; do
    [[ -n "$d" && ":$out:" != *":$d:"* ]] || continue
    out+="${out:+:}$d"
  done
  REPLY="$out"
}

# The directories installed packages declare for the services' PATH (meta: service_path), into
# _ANFS_SERVICE_PATH_DECLARED; asked of ppm once a process (a unit is written at install, not on
# every start). _ANFS_SERVICE_PATH_DECLARED set already (a test, a caller that knows): kept
_anfs_service_path_declared() {
  [[ -z "${_ANFS_SERVICE_PATH_DECLARED+x}" ]] || return 0
  _ANFS_SERVICE_PATH_DECLARED=()
  local json d
  [[ -x "${_ANFS_DISTRO_BIN:-}/ppm" ]] || return 0
  json=$(ANFS_LOG=off ANFS_JSON= "$_ANFS_DISTRO_BIN/ppm" list --meta service_path --json </dev/null 2>/dev/null) || return 0
  [[ "$json" == *[![:space:]]* && "$json" != "[]" ]] || return 0
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    case "$d" in "~") d="$HOME" ;; "~/"*) d="$HOME/${d#\~/}" ;; esac
    [[ "$d" == /* ]] && _ANFS_SERVICE_PATH_DECLARED+=("$d")
  done < <(printf '%s' "$json" | yq -p json -r '.[] | select(.status == "installed" or .status == "outdated")
    | (.value | from_json) as $v | ([$v] | flatten | .[]) | select(tag == "!!str")' 2>/dev/null)
}

# The yq floor: every tool reads YAML with mikefarah's yq, and the library's expressions use
# if/then/else, which yq has from 4.54.1 (report 70c5f942: under 4.52.4 every yq call with one
# failed, its stderr dropped, and a tool exited 1 saying nothing). Checked once a command: the yq
# first on PATH (`hash`, no fork) asked its --version (about 9 ms) unless _ANFS_YQ_CHECKED, which a
# pass exports, names it already: what the command starts (a tool calling another, a hook) is not
# asked again. Nothing is written (a dry run writes nothing). Below the floor: `<tool>: needs yq
# >= X, found Y`, exit 69 (EX_UNAVAILABLE, as bash.sh's floor). No yq on PATH is left to the
# commands that need it (they say so). ppm's package.yml declares yq (brew) with this minimum.
ANFS_YQ_MIN=4.54.1
# Usage: anfs_yq_require   (paths.sh calls it once, when it is sourced)
anfs_yq_require() {
  local yq out v
  hash yq 2>/dev/null || return 0
  yq="${BASH_CMDS[yq]:-}"
  [[ -n "$yq" && "${_ANFS_YQ_CHECKED:-}" != "$yq" ]] || return 0
  out=$("$yq" --version 2>&1 </dev/null) || true
  if [[ "$out" =~ version\ v?([0-9]+\.[0-9]+\.[0-9]+) ]]; then
    v="${BASH_REMATCH[1]}"
    if _anfs_version_ge "$v" "$ANFS_YQ_MIN"; then
      export _ANFS_YQ_CHECKED="$yq"
      return 0
    fi
  else
    out="${out%%$'\n'*}"
    v="${out:-nothing from yq --version}"
  fi
  echo "${0##*/}: needs yq >= $ANFS_YQ_MIN, found $v (${yq/#"$HOME"/\~}): brew upgrade yq" >&2
  exit 69
}

# Whether dotted version <have> is <need> or newer, field by field as numbers (4.54.1, 5.2)
# Usage: _anfs_version_ge <have> <need>
_anfs_version_ge() {
  local -a a b
  local i
  IFS=. read -r -a a <<< "$1"
  IFS=. read -r -a b <<< "$2"
  for i in 0 1 2; do
    (( 10#${a[i]:-0} > 10#${b[i]:-0} )) && return 0
    (( 10#${a[i]:-0} < 10#${b[i]:-0} )) && return 1
  done
  return 0
}

anfs_yq_require

# The tools, in install order: ppm brings the software the others run on, then the tools that
# install a declared kind (the kinds register's order: kinds.sh sets this when it loads), and stm,
# whose stacks apply the others, last of all (anfs source install and implode leave it out: a stack
# is installed by its name). Implode runs them in reverse. Core names only its own two
# (anfs-k61py): the others are their packages' declarations (meta: kinds)
ANFS_TOOLS="ppm stm"

# The kinds register (lib/anfs/kinds.sh): anfs_kinds_load, anfs_kinds, anfs_tool_dir
# shellcheck source=/dev/null
source "${BASH_SOURCE[0]%/*}/kinds.sh"

# The prefix of a tool's public variables, into REPLY (anfs-5q0ek): ANFS_ and the tool's settings
# name upper-cased, - as _, a leading anfs- dropped: pcm is ANFS_PCM, acme-tool ANFS_ACME_TOOL,
# anfs-ui ANFS_UI, anfsd ANFS_ANFSD; anfs's own is ANFS. Its settings are <prefix>_<NAME>, its
# directories <prefix>_<BASE>_HOME, its library <prefix>_LIB_HOME.
anfs_tool_prefix() {
  if [[ "$1" == anfs ]]; then REPLY=ANFS; return 0; fi
  REPLY="${1^^}"; REPLY="${REPLY//-/_}"; REPLY="ANFS_${REPLY#ANFS_}"
}

# Set ANFS_<TOOL>_CONFIG_HOME, _DATA_HOME, _STATE_HOME and _CACHE_HOME (anfs_tool_prefix), keeping values already set (the
# environment's: a test's override, never a settings file's), then load the tool's settings
# (anfs_load_conf <tool>). A tool calls it once, after paths.sh. Each is the paths register's
# tool activity in that base (lib/anfs/paths: tools/<tool> under the base's tools root,
# ~/.local/share/anfs/tools/pcm), so every base holds one anfs and nothing else of anfs's.
# Usage: anfs_tool_paths <tool>
anfs_tool_paths() {
  local tool="$1" upper var kind
  anfs_tool_prefix "$tool"; upper="$REPLY"
  for kind in CONFIG DATA STATE CACHE; do
    var="${upper}_${kind}_HOME"
    [[ -n "${!var:-}" ]] && continue
    if ! anfs_path_reply tool "${kind,,}" "tool=$tool"; then
      echo "anfs: $tool: $ANFS_PATH_ERROR (the paths register, $_ANFS_PATHS_FILE)" >&2
      return 70
    fi
    printf -v "$var" '%s' "$REPLY"
  done
  anfs_load_conf "$tool"
}

# --- Library directories ------------------------------------------------------------------------
# Installed, a tool's is the register's lib.tools directory, ~/.local/lib/anfs/tools/<tool>: one
# link into a source (ppm's links:). A tool other packages extend has <tool>.d in ~/.local/lib, a
# real directory of one link per contributing package (<tool>.d/<package>: ppm.d, wsm.d). Under
# ANFS_JOB the job's copy is used where the job has that source's worktree (job.sh's anfs_job_map).

# A library directory: the job's copy of the installed one, else the installed one; the package
# root's when the home has none. <name> is a tool (its library) or <tool>.d[/<package>] (adapters).
# Usage: anfs_lib_dir <name>
anfs_lib_dir() {
  local d rel
  case "$1" in
    *.d|*.d/*) d="$_ANFS_LIB_LOCAL/$1" rel=".local/lib/$1" ;;
    *) anfs_path_reply tool lib "tool=$1" || return 70
       d="$REPLY" rel=".local/lib/anfs/tools/$1" ;;
  esac
  [[ -e "$d" ]] || ! _anfs_package_root || [[ ! -e "$REPLY/$rel" ]] || d="$REPLY/$rel"
  if [[ -n "$_ANFS_JOB_DIR" ]] && anfs_job_map "$d" && [[ -d "$REPLY" ]]; then
    printf '%s\n' "$REPLY"
  else
    printf '%s\n' "$d"
  fi
}

# The extensions of a tool: each contributor's directory in ~/.local/lib/<name>.d (and the package
# root's), by package name, one per line, as anfs_lib_dir gives it (the job's copy where the job
# has it; the home's where both have a name).
# Usage: anfs_lib_ext <name>   (ppm)
anfs_lib_ext() {
  local d
  local -a dirs=("$_ANFS_LIB_LOCAL/$1.d"/*)
  ! _anfs_package_root || dirs+=("$REPLY/.local/lib/$1.d"/*)
  for d in $(for d in "${dirs[@]}"; do [[ -d "$d" ]] && printf '%s\n' "${d##*/}"; done | sort -u); do
    anfs_lib_dir "$1.d/$d"
  done
}

# --- Settings -------------------------------------------------------------------------------------
# Each tool's settings are two files in its config directory, ${ANFS_<TOOL>_CONFIG_HOME:-
# $ANFS_CONFIG_HOME/tools/<tool>} (anfs's: $ANFS_CONFIG_HOME):
#   <tool>.env        shipped by the tool's package (linked): every setting the tool reads, as a
#                     commented default (#NAME=value) with a line saying what it does; a line the
#                     package wants on is active (NAME=value)
#   <tool>.local.env  this machine's values, beside it: the person's, never shipped
# Precedence: the environment, then <tool>.local.env, then <tool>.env, then the tool's built-in
# default. A tool not installed has no files and contributes nothing.
#
# Format: NAME=value, one per line; blanks and # comments skipped; a leading `export ` allowed; one
# pair of matching quotes around the value stripped. The loader expands one thing: a value that is
# exactly ~, or starts with ~/, has that ~ replaced by $HOME (quoted or not). Nothing else: no
# $VAR, no ~user, no globbing, no ~ past the start. Read, never sourced: a setting cannot run code.
#
# The API (plan 02's `config` command and pcm's per-container settings build on it):
#   anfs_conf_files <tool>     the two paths, local first (they need not exist)
#   anfs_conf_read <file>      NAME<TAB>value per setting line, in file order, as written (~ kept);
#                              nothing exported
#   anfs_conf_expand <value>   the value as the loader exports it (~ and ~/ to $HOME), into REPLY
#   anfs_conf_env_only <name>  0 for a name only the environment may set (anfs_load_conf skips it)
#   anfs_load_conf [tool]      export the tool's settings (no tool, or anfs: anfs's own)
#   anfs_conf_value <tool> <name>  one setting of a tool not loaded here, as the tool would have it,
#                              into REPLY (no fork, nothing exported)
#   anfs_conf_file <tool> <file>   a file a package ships in the tool's config directory, the
#                              home's or the package root's, into REPLY
#   anfs_conf_dirs <tool> [<sub>]  the config directories a package's files are in, the home's
#                              then the package root's, into ANFS_CONF_DIRS
#   _ANFS_CONF_LOADED           the names anfs_load_conf exported in this process, space-separated
#                              (not exported): config.sh tells the environment's from the files'

# Into REPLY: the config directory of a tool's settings
_anfs_conf_dir() {
  local var
  anfs_tool_prefix "$1"; var="${REPLY}_CONFIG_HOME"
  REPLY="${!var:-$ANFS_CONFIG_HOME/tools/$1}"
}

# The package root's config directory of a tool, into REPLY: <root>/.config/anfs/tools/<tool>
# (anfs's: <root>/.config/anfs), where ppm places what a package ships in its
# home/.config/anfs/tools/<tool>/; 1 when the root is the home (the config directory is the only
# one; _anfs_package_root). _anfs_conf_shipped, anfs_conf_file and anfs_conf_dirs ask it.
_anfs_conf_root_dir() {
  _anfs_package_root || return 1
  if [[ "$1" == anfs ]]; then REPLY="$REPLY/.config/anfs"; else REPLY="$REPLY/.config/anfs/tools/$1"; fi
}

# A file shipped into the config directory <dir> of a tool, into REPLY: <dir>/<file> when it is
# there (the person's, or a package's linked into the home), else the package root's copy
# (_anfs_conf_root_dir) when that is there, else <dir>/<file>. <file>: <tool>.env, the shipped
# settings (anfs's <root>/.config/anfs/anfs.env), when not given.
# Usage: _anfs_conf_shipped <dir> <tool> [<file>]
_anfs_conf_shipped() {
  local f="${3:-$2.env}"
  if [[ ! -e "$1/$f" ]] && _anfs_conf_root_dir "$2" && [[ -e "$REPLY/$f" ]]; then
    REPLY="$REPLY/$f"
  else
    REPLY="$1/$f"
  fi
}

# A file a tool's package ships in its config directory (agm's hooks.yml), into REPLY: the tool's
# config directory's when it is there, else the package root's (_anfs_conf_shipped).
# Usage: anfs_conf_file <tool> <file>
anfs_conf_file() {
  _anfs_conf_dir "$1"
  _anfs_conf_shipped "$REPLY" "$1" "$2"
}

# The directories a tool finds what packages ship in its config directory, into the array
# ANFS_CONF_DIRS, the first winning: its config directory (the person's own, and a package's
# linked into the home), then the package root's (_anfs_conf_root_dir) when it is another. <sub>:
# a directory in each (pmm's installers and provisioners, pcm's edges: a kind the person writes,
# or a package stows there). A tool's lookup goes through here, never a list of its own.
# Usage: anfs_conf_dirs <tool> [<sub>]
anfs_conf_dirs() {
  local sub="${2:+/$2}"
  _anfs_conf_dir "$1"; ANFS_CONF_DIRS=("$REPLY$sub")
  if _anfs_conf_root_dir "$1"; then ANFS_CONF_DIRS+=("$REPLY$sub"); fi
}

# Usage: anfs_conf_files <tool>   (anfs: ~/.config/anfs/anfs.local.env, ~/.config/anfs/anfs.env)
anfs_conf_files() {
  local tool="${1:-anfs}" dir
  _anfs_conf_dir "$tool"; dir="$REPLY"
  _anfs_conf_shipped "$dir" "$tool"
  printf '%s\n' "$dir/$tool.local.env" "$REPLY"
}

# Names a settings file never sets: what locates the files and the trees (every *_HOME of the
# XDG kinds, which paths.sh and anfs_tool_paths set) and the job switch with its two paths
# (ANFS_JOB, ANFS_JOB_TMP_DIR: read before any file is)
anfs_conf_env_only() {
  case "$1" in
    ANFS_JOB|ANFS_JOB_TMP_DIR|ANFS_SCOPE_RUN) return 0 ;;
    *_CONFIG_HOME|*_DATA_HOME|*_STATE_HOME|*_CACHE_HOME) return 0 ;;
  esac
  return 1
}

# Parse one settings file into _ANFS_CONF_NAMES and _ANFS_CONF_VALUES (no fork). A missing file
# is no lines; a line that is not NAME=value is skipped.
_anfs_conf_parse() {
  local line value
  _ANFS_CONF_NAMES=() _ANFS_CONF_VALUES=()
  [[ -f "$1" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    [[ "$line" =~ ^export[[:space:]]+(.*)$ ]] && line="${BASH_REMATCH[1]}"
    [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
    value="${BASH_REMATCH[2]}"
    case "$value" in
      \"*\") value="${value#\"}"; value="${value%\"}" ;;
      \'*\') value="${value#\'}"; value="${value%\'}" ;;
    esac
    _ANFS_CONF_NAMES+=("${BASH_REMATCH[1]}") _ANFS_CONF_VALUES+=("$value")
  done < "$1"
}

# A leading ~ (the whole value, or ~/...) to $HOME; nothing else. Into REPLY (no fork).
# Usage: anfs_conf_expand <value>
anfs_conf_expand() {
  case "$1" in
    "~")   REPLY="$HOME" ;;
    "~/"*) REPLY="$HOME/${1#\~/}" ;;
    *)     REPLY="$1" ;;
  esac
}

# Usage: anfs_conf_read <file>
anfs_conf_read() {
  local i
  _anfs_conf_parse "$1"
  for i in "${!_ANFS_CONF_NAMES[@]}"; do
    printf '%s\t%s\n' "${_ANFS_CONF_NAMES[$i]}" "${_ANFS_CONF_VALUES[$i]}"
  done
}

# Export a tool's settings: <tool>.local.env, then <tool>.env, each name only where nothing has
# set it yet, so the environment wins over this machine's file, which wins over the shipped one;
# a leading ~ expanded (anfs_conf_expand).
# paths.sh runs it for anfs when sourced; anfs_tool_paths <tool> for the tool. A second call loads
# nothing new. A line naming an environment-only variable is skipped with one warning.
# A package hook that needs its tool's setting calls it itself: hooks run inside ppm, which has
# loaded only anfs's and ppm's (anfs/tsm's ANFS_TSM_AUTOJOIN: anfs_load_conf tsm).
# Usage: anfs_load_conf [tool]
anfs_load_conf() {
  local tool="${1:-anfs}" file name i dir
  _anfs_conf_dir "$tool"; dir="$REPLY"
  for file in "$dir/$tool.local.env" shipped; do
    # the shipped file is found once the local one is read (it may set ANFS_PACKAGE_ROOT)
    [[ "$file" != shipped ]] || { _anfs_conf_shipped "$dir" "$tool"; file="$REPLY"; }
    _anfs_conf_parse "$file"
    for i in "${!_ANFS_CONF_NAMES[@]}"; do
      name="${_ANFS_CONF_NAMES[$i]}"
      # the library is chosen before any setting is read: the file's ANFS_LIB is for the
      # services and the shell (anfs_conf_value), never exported into a tool's run
      [[ "$name" != ANFS_LIB ]] || continue
      if anfs_conf_env_only "$name"; then
        printf 'anfs: %s: %s is read from the environment only; the line is ignored\n' \
          "$(anfs_display "$file")" "$name" >&2
        continue
      fi
      [[ -n "${!name+x}" ]] && continue
      anfs_conf_expand "${_ANFS_CONF_VALUES[$i]}"
      export "$name=$REPLY"
      _ANFS_CONF_LOADED+=" $name"
    done
  done
}

# One setting of another tool, read where that tool's settings are not loaded (a library on the
# tool's behalf: lease.sh's anfs_space_enabled reads wsm's ANFS_WSM_ANFS): the environment when it is set and not empty, else <tool>.local.env's line,
# else <tool>.env's active line, its leading ~ expanded (anfs_conf_expand), into REPLY. 1 and ""
# when none sets it (a commented default is the caller's to apply). No fork, nothing exported.
# Usage: anfs_conf_value <tool> <name>
anfs_conf_value() {
  local tool="$1" name="$2" file i dir
  REPLY="${!name:-}"
  [[ -z "$REPLY" ]] || return 0
  _anfs_conf_dir "$tool"; dir="$REPLY"
  for file in "$dir/$tool.local.env" shipped; do
    [[ "$file" != shipped ]] || { _anfs_conf_shipped "$dir" "$tool"; file="$REPLY"; }
    _anfs_conf_parse "$file"
    for i in "${!_ANFS_CONF_NAMES[@]}"; do
      [[ "${_ANFS_CONF_NAMES[$i]}" == "$name" ]] || continue
      anfs_conf_expand "${_ANFS_CONF_VALUES[$i]}"
      return 0
    done
  done
  REPLY=""
  return 1
}

# Where the spaces are (anfs-46eb9, anfs-61j5z, anfs-384f5): each organisation's spaces/ under the
# paths register's data.organizations root (organizations/<org>/spaces: its root space's
# directory, its subspaces below), a space's path <org>[/<rest>] its place there. Read only:
# nothing is made; no fork.
#   anfs_space_dir <path>     a space's directory, into REPLY: organizations/<org>/spaces[/<rest>]
#   anfs_space_path <dir>     the space path of a directory at or below an organisation's spaces/,
#                             into REPLY (<org>[/<rest>]); 1 (REPLY empty) for one outside them.
#                             Canonical paths compare too (a link above the root)
#   anfs_spaces_dirs          each organisation's spaces/ there is, one a line: <org> TAB <dir>
# Usage: anfs_space_dir <path>
anfs_space_dir() {
  local p="${1%/}" org rest=""
  org="${p%%/*}"
  [[ "$p" != */* ]] || rest="${p#*/}"
  anfs_root data.organizations
  REPLY="$REPLY/$org/spaces${rest:+/$rest}"
}

# Usage: anfs_space_path <dir>
anfs_space_path() {
  local d="${1%/}" root org rest c
  anfs_root data.organizations; root="$REPLY"
  for c in 1 2; do
    if [[ "$d" == "$root"/*/spaces || "$d" == "$root"/*/spaces/* ]]; then
      rest="${d#"$root"/}" org="${rest%%/*}" rest="${rest#*/spaces}"
      [[ -n "$org" && "$org" != */* ]] || break
      REPLY="$org$rest"
      return 0
    fi
    [[ "$c" == 1 ]] || break
    # through links: both sides canonical
    anfs_canon_reply "$root"; root="$REPLY"
    anfs_canon_reply "$d"; d="$REPLY"
  done
  REPLY=""
  return 1
}

# Usage: anfs_spaces_dirs
anfs_spaces_dirs() {
  local org d
  while IFS=$'\t' read -r org d; do
    [[ -d "$d/spaces" ]] && printf '%s\t%s\n' "$org" "$d/spaces"
  done < <(anfs_orgs_dirs data)
  return 0
}

# A path as a person reads it: the home directory is ~, whether the path spells it as $HOME or
# as what $HOME resolves to (the tools store canonical paths, and on some machines the two
# differ). For display only; what is stored is always whole.
_ANFS_HOME_REAL=$(cd -P -- "$HOME" 2>/dev/null && pwd -P) || _ANFS_HOME_REAL="$HOME"
anfs_display() { local REPLY; anfs_display_reply "$1"; printf '%s\n' "$REPLY"; }

# anfs_display's, into REPLY (no fork: for a hot path)
anfs_display_reply() {
  case "$1" in
    "$HOME"|"$_ANFS_HOME_REAL") REPLY="~" ;;
    "$HOME"/*)           REPLY="~/${1#"$HOME"/}" ;;
    "$_ANFS_HOME_REAL"/*) REPLY="~/${1#"$_ANFS_HOME_REAL"/}" ;;
    *)                   REPLY="$1" ;;
  esac
}

# The canonical path of an existing directory: no symlinks, no dots. Returns 1 when there is none.
anfs_canon() { (cd -P -- "$1" 2>/dev/null && pwd -P); }

# anfs_canon's, into REPLY (no fork): <path> itself when it is no directory; always 0
anfs_canon_reply() {
  local here="$PWD"
  REPLY="$1"
  if cd -P -- "$1" 2>/dev/null; then REPLY="$PWD"; cd -- "$here" || true; fi
  return 0
}

# Whether HOME is the user's own home (the password database's; _ANFS_UNIT_USER_HOME in tests): 0
# yes, and when it cannot be told; 1 no, the user's own home in _ANFS_OWN_HOME. REPLY is left as
# it was (the callers' unit file)
_anfs_home_own() {
  local user own here
  _ANFS_OWN_HOME=""
  own="${_ANFS_UNIT_USER_HOME:-}"
  if [[ -z "$own" ]]; then
    user=$(id -un 2>/dev/null) && [[ "$user" =~ ^[A-Za-z0-9._][A-Za-z0-9._-]*$ ]] || return 0
    eval "own=~$user"
    [[ "$own" == /* ]] || return 0
  fi
  here=$(anfs_canon "$HOME") || here="$HOME"
  [[ "$(anfs_canon "$own" || printf %s "$own")" != "$here" ]] || return 0
  _ANFS_OWN_HOME="$own"
  return 1
}

# Whether this HOME may load, unload, restart or signal the user's launchd agents or systemd user
# units with <tool> (launchctl, systemctl): launchd's gui/<uid> domain and systemd's user manager
# are the user's, not a HOME's, so a temp HOME's install would replace the person's own (a test's
# HOME on a Mac bootstrapped io.anfs.rpc: anfs-k61py, task 7). Yes in the user's own home (the
# password database's); yes when <tool> is not the system's (a test's stub on PATH) or there is
# none; else no, saying why on stderr (<what>: the label or unit). Tests: _ANFS_UNIT_SYSTEM_DIRS
# (where the system's tools are; /bin /usr/bin /sbin /usr/sbin) and _ANFS_UNIT_USER_HOME (the
# user's own home). Usage: anfs_unit_home_ok <tool> <what>
anfs_unit_home_ok() {
  local bin dir sys=0
  bin=$(type -P "$1") || return 0
  for dir in ${_ANFS_UNIT_SYSTEM_DIRS:-/bin /usr/bin /sbin /usr/sbin}; do
    [[ "${bin%/*}" != "$dir" ]] || sys=1
  done
  ((sys)) || return 0
  ! _anfs_home_own || return 0
  echo "anfs: $2 left alone: HOME is $HOME, not $(id -un)'s own home ($_ANFS_OWN_HOME), and $1's agents and units are the user's, not a HOME's (this would replace theirs); a test stubs $1" >&2
  return 1
}

# Whether this process may change <what>, a host service or a host-wide resource (a launchd agent
# or systemd unit, podman's containers, tart's VMs, the tailnet node, HOME's links): yes, unless
# it runs in a job's sandbox (ANFS_AGM_SANDBOX=<job>, agm's dowel, anfs-1v8a2) in the user's own HOME.
# The sandbox moves the XDG and ANFS homes into the job, not HOME nor the host, so a change there
# would replace the live one with the sandbox's environment and the job's code (anfs-xdfw1). A
# HOME of its own (a test's, under a harness a sandboxed shell started) is no sandbox's: its
# files are not the live ones, and anfs_unit_home_ok keeps launchd and systemd from it. Refused:
# the one message on stderr, 1. Reads (status, show, logs, lists) and -n never ask. No override:
# a job's own instances are tailor's (anfs-f0rz0). Usage: anfs_host_ok <what>
anfs_host_ok() {
  [[ -n "${ANFS_AGM_SANDBOX:-}" ]] || return 0
  _anfs_home_own || return 0
  echo "anfs: $1 left alone: this shell is in job $ANFS_AGM_SANDBOX's sandbox, and that would change the live one, the host's, not the job's. A job's own instances come with tailor (anfs-f0rz0: a job's environment by contribution, ports by the job's number); to change the live one, leave the job first (cd)" >&2
  return 1
}

# An act the host's anfsd must see (anfs-1e99h Q11): an event it acts on, which in a job's
# sandbox goes to the job's event log, never shipped, or a key on the bus, whose NATS the sandbox
# does not reach. A tool calls it before the act, as anfs_host_ok before a service's change: 1,
# said in one line, in a job's sandbox in the user's own HOME; 0 anywhere else.
# Usage: anfs_bus_ok <what> || exit 1
anfs_bus_ok() {
  [[ -n "${ANFS_AGM_SANDBOX:-}" ]] || return 0
  _anfs_home_own || return 0
  echo "anfs: $1 refused: this shell is in job $ANFS_AGM_SANDBOX's sandbox, whose event log and bus are the job's, so the host's anfsd would never see it; leave the job first (cd)" >&2
  return 1
}

# A systemd user unit directory (~/.config/systemd/user) after its units are removed: the empty
# *.wants and *.requires directories `systemctl enable` made in it (only empty ones: another
# unit's links keep theirs), then it and each parent while empty, up to but never $XDG_CONFIG_HOME
# (~/.config/systemd/user, then ~/.config/systemd); a dir not under $XDG_CONFIG_HOME, only itself.
# A bare rmdir left ~/.config/systemd/user/default.target.wants behind after implode (anfs-khyn's
# run 4); one parent only, and only from anfs's units, left the empty ~/.config/systemd/user and
# ~/.config/systemd when podman.socket went last (run 5). Usage: anfs_unit_dir_prune <dir>
anfs_unit_dir_prune() {
  local d="${1%/}" w top="${XDG_CONFIG_HOME:-$HOME/.config}"
  top="${top%/}"
  [[ -n "$d" && -d "$d" && ! -L "$d" && "$d" != "$top" ]] || return 0
  for w in "$d"/*.wants "$d"/*.requires; do
    [[ -d "$w" && ! -L "$w" ]] || continue
    rmdir -- "$w" 2>/dev/null || true
  done
  rmdir -- "$d" 2>/dev/null || return 0
  [[ -n "$top" && "$d" == "$top"/* ]] || return 0
  d="${d%/*}"
  while [[ "$d" == "$top"/* && ! -L "$d" ]]; do
    rmdir -- "$d" 2>/dev/null || break
    d="${d%/*}"
  done
  return 0
}

# anfs's own settings, for every tool (ANFS_*, HOMEBREW_*); the tool's own come with anfs_tool_paths
[[ -v _ANFS_CONF_LOADED ]] || _ANFS_CONF_LOADED=""
export -n _ANFS_CONF_LOADED
anfs_load_conf

# The package root, now that anfs's settings are read (above, at _ANFS_BIN_DIR): $HOME when none is
# set. Under another root the packages' records are the root's: ppm's to say (lib/ppm/installed.sh,
# ppm_homes). (_ANFS_PACKAGE_ROOT_GIVEN: 1 when the environment or a settings file named one, $HOME
# included: the old layout chosen, which anfs setup keeps)
_ANFS_PACKAGE_ROOT_GIVEN="${ANFS_PACKAGE_ROOT:+1}"
ANFS_PACKAGE_ROOT="${ANFS_PACKAGE_ROOT:-$HOME}"
[[ "$ANFS_PACKAGE_ROOT" == / ]] || ANFS_PACKAGE_ROOT="${ANFS_PACKAGE_ROOT%/}"
_ANFS_PACKAGE_BIN="$ANFS_PACKAGE_ROOT/.local/bin"
