# psm
#
# Installs psm (~/.local/bin/psm), which installs agent skills at the user scope and records
# who asked: a source's skill linked (live), anything else through npx skills. The logic lives in
# psm so skills can be refreshed without reinstalling: see `psm help`.

# --- marketplace plugin cloning: parked until the skills CLI work settles ---
# PLUGINS_DIR="$XDG_CACHE_HOME/agents/plugins"
#
# REPOS=(
#   "git@github.com:rjayroach/marketplace.git"
#   "git@github.com:cnfs-io/marketplace.git"
#   "git@github.com:anfs-io/marketplace.git"
# )
#
# x_install() {
#   mkdir -p "$PLUGINS_DIR"
#
#   for url in "${REPOS[@]}"; do
#     local owner="${url#*:}"
#     owner="${owner%%/*}"
#     local target="$PLUGINS_DIR/$owner"
#
#     if [[ -d "$target/.git" ]]; then
#       user_message "Pulled $owner into $target"
#       git -C "$target" pull --quiet
#     else
#       user_message "Cloned $owner into $target"
#       git clone --quiet "$url" "$target"
#     fi
#   done
# }

pre_install() {
  local cyan='\033[0;36m' nc='\033[0m'
  echo -e "${cyan}"
  cat << "EOF"
 ____  ____  __  __
|  _ \/ ___||  \/  |
| |_) \___ \| |\/| |
|  __/ ___) | |  | |
|_|   |____/|_|  |_|

EOF
  echo -e "${cyan}Personal Skills Manager${nc}"
}

# psm_ppm_changed syncs at the end of this same run (psm is in its package list): every recorded
# skill put in place for the agents and harness folders installed by then
post_install() {
  anfs_callback_register ppm "$_PPM_CURRENT_PACKAGE" psm_ppm_changed
}

post_remove() {
  user_message "Installed skills were left in place: psm's links in ~/.agents/skills, npx's (npx skills list -g)"
}

# ppm calls this after every install/remove run (lib/anfs/callbacks.sh). It records the agent ids
# the installed packages declare ($ANFS_PSM_STATE_HOME/agents), so that when a removed package's
# package.yml is gone (its source dropped it) the agent it took away is still known: one recorded
# that no installed package declares now.
# Usage: psm_ppm_changed <package.installed|package.removed> <repo/pkg>...
psm_ppm_changed() {
  local event="$1" qualified sync=false ids="" id kept gone="" seen
  shift

  case "$event" in
    package.installed)
      for qualified in "$@"; do
        if [[ "$qualified" == "$_PPM_CURRENT_PACKAGE" ]] || [[ -n "$(_psm_package_agents "$qualified")" ]]; then
          sync=true
        fi
      done
      $sync || return 0
      _psm_agents_record "$(_psm_installed_agents)"
      # a sync that failed is this callback's failure, so ppm's run fails (anfs-8fwow)
      psm apply || { ppm_fail "psm apply reported failures — fix and re-run: psm apply" || true; return 1; }
      ;;
    package.removed)
      for qualified in "$@"; do
        if [[ ! -f "$(_psm_package_meta "$qualified")" ]]; then
          gone="$gone${gone:+, }$qualified"
          continue
        fi
        ids="$ids $(_psm_package_agents "$qualified")"
      done
      # An id another installed package still declares keeps its skills
      kept=$(_psm_installed_agents)
      seen=$(_psm_agents_recorded)
      _psm_agents_record "$kept"
      for id in $ids; do
        grep -qxF -- "$id" <<< "$kept" && continue
        psm agent rm -y "$id" || ppm_fail "psm agent rm $id failed — re-run it by hand" || true
      done
      # A package.yml gone: what it declared is unknown, so say only what is left without a
      # package (recorded before, declared by nobody now, and not unlinked above)
      [[ -n "$gone" ]] || return 0
      for id in $seen; do
        grep -qxF -- "$id" <<< "$kept" && continue
        [[ " $ids " == *" $id "* ]] && continue
        user_message "$id: no installed package declares this agent now ($gone is gone); unlink its skills with: psm agent rm $id"
      done
      ;;
  esac
}

# The agent ids the installed packages declare, one per line
_psm_installed_agents() {
  _psm_skill_lib
  anfs_skill_agents | tr ',' '\n' | sed '/^$/d'
}

_psm_agents_file() { echo "${ANFS_PSM_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs/tools/psm}/agents"; }

# What the last callback recorded, one id per line (nothing before the first)
_psm_agents_recorded() {
  local f
  f=$(_psm_agents_file)
  [[ ! -f "$f" ]] || cat "$f"
}

# Record <ids> (one per line), atomically
_psm_agents_record() {
  local f
  f=$(_psm_agents_file)
  mkdir -p "${f%/*}" || return 0
  printf '%s\n' "$1" | sed '/^$/d' > "$f.tmp.$$" && mv -f "$f.tmp.$$" "$f"
}

# The package.yml of package <org>/<name>: in whichever of the organisation's sources holds it
# (lib/anfs/skill.sh); empty for none
_psm_package_meta() {
  _psm_skill_lib
  _anfs_skill_package_meta "$1"
  echo "$REPLY"
}

# Agent ids a package declares under meta.agent, one per line (lib/anfs/skill.sh)
_psm_package_agents() {
  _psm_skill_lib
  anfs_skill_package_agents "$1"
}

_psm_skill_lib() {
  # shellcheck source=/dev/null
  declare -F anfs_skill_package_agents >/dev/null || source "$_ANFS_LIB_DIR/skill.sh"
}
