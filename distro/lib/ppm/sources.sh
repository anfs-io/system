#!/usr/bin/env bash
# Sources: the source repos that hold packages/
#
# Sources belong to anfs (`anfs organization`, `anfs source`): one list, one clone per source (sources.sh's gitsrc_subdir:
# an organisation's default source at <org>/anfs, any other at <org>/<label>). ppm sees the
# ones that have a packages/ directory, in priority order; the machinery is lib/anfs/sources.sh
# (gitsrc_*) and lib/anfs/resolve.sh (anfs_sources), which every anfs tool uses. A package's id is
# <org>/<pkg>: its origin is its organisation, whichever of the organisation's sources holds it.

source "$_ANFS_LIB_DIR/sources.sh"
source "$_ANFS_LIB_DIR/resolve.sh"

# Point gitsrc at anfs's lists and directories
_ppm_gitsrc_env() {
  anfs_gitsrc_env
}

# Read the sources holding packages/ into REPO_URLS and REPO_NAMES (array order is priority
# order; REPO_NAMES are organisations, one entry per source of one, so a name may repeat).
# REPO_URLS is kept only as the index set the package lookups iterate. A package is a directory
# holding a package.yml: a leftover packages/<name>/ without one (a removed package's untracked
# __pycache__) is none, in every lookup, list and completion.
collect_repos() {
  _ppm_gitsrc_env
  _ANFS_RESOLVE_MARKER=package.yml _ANFS_NAME_NEST=false
  anfs_sources packages
  REPO_NAMES=("${ANFS_SRC_NAMES[@]}")
  REPO_URLS=("${ANFS_SRC_DIRS[@]}")
}

# True when <org> is an organisation one of whose sources holds packages/
is_repo_name() {
  _ppm_repos_loaded
  anfs_is_source "$1"
}

# Check if entry is a git URL (not a local path)
is_git_url() {
  gitsrc_is_git_url "$1"
}

# Position of a repo among the package sources (lower is higher priority)
_repo_index() {
  local i
  for i in "${!REPO_NAMES[@]}"; do
    [[ "${REPO_NAMES[$i]}" == "$1" ]] && { echo "$i"; return; }
  done
  echo 9999
}

# Auto-update (run by install): pull only the repos that are stale — never updated, or not within
# ANFS_UPDATE_CACHE_DURATION seconds. Fresh repos aren't touched. _PPM_PULL=off (the environment's
# only) pulls none: anfs setup's base install, before your repo is placed and the sources updated
update_ppm_if_needed() {
  [[ "${_PPM_PULL:-}" != off ]] || return 0
  _ppm_gitsrc_env
  gitsrc_update_stale
}
