#!/usr/bin/env bash
# pmm library: a project's machines — a pmm.yml in the current directory or the nearest parent
# (or named by -f / PMM_FILE), several machines in it, each with the keys a source's machine.yml
# has. Sourced by ~/.local/bin/pmm; functions only.
#
#   machines:
#     mac: {image: anfs-test-macos, shares: [".:work"], gui: window, provision: [{sh: setup.sh}]}
#
# A source's machines are the catalog; a file's are the project's. A file's machine is
# <project>/<name>, where <project> is the directory's name and a hash of its path, so two
# projects named app differ. That full name is the machine everywhere a name is a place: its disk
# and record ($PMM_DATA_HOME/machines/<project>/<name>/), its runtime record, its snapshots. Where
# a name must be one word (a tart VM, a socket, an ssh Host) it is <name>.<project> (mach_flat).
# Its id, for mach_q and the rest of settings.sh, is @/<project>/<name>: the source that is a file.
#
# Moving or deleting the directory leaves the machine an orphan: `pmm list` says so, and `pmm
# remove <project>/<name>` still removes it. Its record keeps the file it came from (file:).

PMM_FILE_SOURCE=@
PMM_PROJECT="" PMM_PROJECT_FILE="" PMM_PROJECT_DIR=""

# True for the id of a file's machine
mach_is_file() { [[ "$1" == "$PMM_FILE_SOURCE/"* ]]; }

# The project of a directory: its name, lowercased and cut to what a machine name allows, and
# the first 8 hex of the sha256 of its physical path
# Usage: project_id <dir>
project_id() {
  local d base
  d=$(anfs_canon "$1") || d="$1"
  base=$(basename "$d" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9_.\n-' '-')
  base="${base#"${base%%[a-z0-9]*}"}"
  base="${base:0:24}"
  echo "${base:-project}-$(printf '%s' "$d" | _sha256 | cut -c1-8)"
}

# The pmm.yml for <dir>: there or in the nearest parent, short of $HOME and /. Fails for none.
# One fork (where $HOME really is: /var is /private/var on macOS): completion asks it on a tab press.
project_find() {
  local d="$1" home="${HOME%/}" real
  real=$(cd -P "$home" 2>/dev/null && pwd -P) || real="$home"
  while [[ -n "$d" && "$d" != / && "$d" != "$home" && "$d" != "$real" ]]; do
    [[ -f "$d/pmm.yml" ]] && { echo "$d/pmm.yml"; return 0; }
    d="${d%/*}"
  done
  return 1
}

# The project, if there is one: PMM_FILE (-f) names its file (or its directory), else the
# nearest pmm.yml. Sets PMM_PROJECT, PMM_PROJECT_FILE, PMM_PROJECT_DIR; none found leaves them
# empty and pmm is what it is without one.
project_load() {
  local f="${PMM_FILE:-}" d
  PMM_PROJECT="" PMM_PROJECT_FILE="" PMM_PROJECT_DIR=""
  if [[ -n "$f" ]]; then
    [[ ! -d "$f" ]] || f="${f%/}/pmm.yml"
    [[ -f "$f" ]] || anfs_fail 1 "$f: no such file (-f, PMM_FILE)"
  else
    f=$(project_find "$(pwd -P)") || return 0
  fi
  d=$(anfs_canon "$(dirname "$f")")
  PMM_PROJECT_DIR="$d" PMM_PROJECT_FILE="$d/$(basename "$f")"
  PMM_PROJECT=$(project_id "$d")
  anfs_debug "project $PMM_PROJECT: $PMM_PROJECT_FILE"
}

# The names a pmm.yml defines, one per line (the current project's when no file is given)
project_names() {
  local f="${1:-$PMM_PROJECT_FILE}"
  [[ -n "$f" && -f "$f" ]] || return 0
  yq -r '.machines // {} | select(tag == "!!map") | keys | .[]' "$f" 2>/dev/null || true
}

# True when <file> defines the machine <name>
project_has() {
  local f="${2:-$PMM_PROJECT_FILE}"
  [[ -n "$f" && -f "$f" ]] || return 1
  [[ "$(N="$1" yq -r '.machines // {} | select(tag == "!!map") | has(strenv(N))' "$f" 2>/dev/null)" == true ]]
}

# The id of the current project's machine <name>
project_mid() { echo "$PMM_FILE_SOURCE/$PMM_PROJECT/$1"; }

# The file a file's machine is read from: the current project's, else the one its record names
# Usage: file_of <project>/<name>
file_of() {
  if [[ -n "$PMM_PROJECT" && "${1%%/*}" == "$PMM_PROJECT" ]]; then echo "$PMM_PROJECT_FILE"
  else state_get "$1" .file
  fi
}

# True when a file's machine has lost its definition: its file is gone or moved (the
# directory's project is another now), or no longer defines it
# Usage: mach_orphan <project>/<name>
mach_orphan() {
  local f
  [[ "$1" == */* ]] || return 1
  f=$(file_of "$1")
  [[ -n "$f" && -f "$f" ]] || return 0
  project_has "${1#*/}" "$f" || return 0
  [[ "$(project_id "$(dirname "$f")")" == "${1%%/*}" ]] || return 0
  return 1
}

# The one word for a machine: <name>.<project> for a file's, the name for the catalog's
mach_flat() {
  if [[ "$1" == */* ]]; then echo "${1#*/}.${1%%/*}"; else echo "$1"; fi
}

# Where a machine came from, for list and ps: source/<alias>, local, or its file's path.
# Nothing for a machine run from an image, or a catalog machine whose definition is gone.
# Usage: mach_from <name> [id]
mach_from() {
  local name="$1" id="${2-}"
  if [[ "$name" == */* ]]; then file_of "$name"; return 0; fi
  [[ $# -ge 2 ]] || id=$(canon "$name" 2>/dev/null) || id=""
  case "$id" in
    "") ;;
    "$PMM_RUN_SOURCE"/*) ;;
    "$PMM_LOCAL_SOURCE"/*) echo "$PMM_LOCAL_SOURCE" ;;
    *) echo "source/${id%%/*}" ;;
  esac
}

# True when <name> belongs in a list without -a: everything outside a project, the project's
# own inside one
mach_in_view() {
  [[ -z "$PMM_PROJECT" || "${CLI_OPT[all]:-false}" == true || "$1" == "$PMM_PROJECT/"* ]]
}

# The machines a command with none named acts on: the project's, into PROJECT_SPECS; outside a
# project a usage error naming <what> the command wants
# Usage: project_specs <what>
project_specs() {
  PROJECT_SPECS=()
  [[ -n "$PMM_PROJECT" ]] || cli_usage_err "$1; or run it where a pmm.yml is"
  mapfile -t PROJECT_SPECS < <(project_names)
  [[ ${#PROJECT_SPECS[@]} -gt 0 ]] || anfs_fail 1 "$(tilde "$PMM_PROJECT_FILE") defines no machines"
}

# The file's own checks, beside each machine's: it parses, and machines: is a map of names
validate_project_file() {
  local f="$1" k
  yq -e 'true' "$f" >/dev/null 2>&1 || { _v_err "it does not parse"; return; }
  [[ "$(yq -r 'tag' "$f")" == "!!map" ]] || { _v_err "it is not a map"; return; }
  while IFS= read -r k; do
    [[ -z "$k" || "$k" == machines ]] || _v_err "$k: is not a pmm.yml key (machines)"
  done < <(yq -r 'keys | .[]' "$f" 2>/dev/null)
  case "$(yq -r '.machines | tag' "$f")" in
    '!!map') ;;
    '!!null') _v_err "machines: is empty or missing" ;;
    *) _v_err "machines: is not a map of names to settings" ;;
  esac
}

# `pmm init [image] [--name NAME]`: a starter pmm.yml here (or at -f), one machine, every other
# key there commented. It only creates: a file there already is 73.
cmd_init() {
  local image="${1:-debian-13}" name="${CLI_OPT[name]:-}" f="${PMM_FILE:-pmm.yml}"
  [[ ! -d "$f" ]] || f="${f%/}/pmm.yml"
  [[ -n "$name" ]] || name="${image##*/}"
  mach_name_ok "$name" || cli_usage_err "machine names are $PMM_NAME_RULE (--name)"
  [[ ! -e "$f" ]] || anfs_fail 73 "$f exists"
  image_def_dir "$image" >/dev/null 2>&1 || warn "image '$image' is not defined here (pmm image list): pmm validate will say so"
  cat > "$f" <<EOF
# pmm.yml: the machines of this directory (pmm help). pmm up starts them, pmm ps and pmm list
# show them, pmm down stops them; a machine here is <name> in this directory and below.
machines:
  $name:
    image: $image
    # profile: medium            a named shape (machines/profiles.yml): small, medium, large, xlarge
    # cpus: 4                    each of these overrides the profile
    # memory: 8G
    # disk: 40G
    # shares: [".:work"]         PATH[:tag][:ro], a PATH relative to this file; /mnt/<tag> on qemu,
    #                            "/Volumes/My Shared Files/<tag>" on tart
    # ports: ["8080:80"]         host:guest, on 127.0.0.1 (qemu)
    # user: admin                who pmm shell logs in as (default: the image's user)
    # gui: window                a screen: window | vnc | none (the default); up --gui / --vnc
    # provision:                 run once, after the first up; pmm provision runs them again
    #   - sh: provision.sh       <provisioner>: <path relative to this file>
EOF
  echo "Wrote $(tilde "$(anfs_canon "$(dirname "$f")")/$(basename "$f")"): $name from $image; pmm up $name"
}
