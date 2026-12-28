# wsm
#
# Installs wsm (~/.local/bin/wsm), which puts the spaces anfs sources define (spaces/**/space.yml)
# in place, each under its organisation's spaces/ ($XDG_DATA_HOME/anfs/organizations/<org>/spaces,
# the paths register's space).
# wsm keeps no record: what is installed is read off the links.

post_install() {
  anfs_callback_register ppm "$_PPM_CURRENT_PACKAGE" wsm_ppm_changed
  user_message "List the spaces your sources define: wsm ls\n" \
               "Install them: wsm install <source>/, then jump around with: wsm cd <space>"
}

# What install put in the spaces besides its links (clones, your files) is never removed
post_remove() {
  local home="the organisations' spaces/"
  if declare -F anfs_root >/dev/null; then anfs_root data.organizations; home="$(anfs_display "$REPLY")/<org>/spaces"; fi
  user_message "Left in place: the spaces' links, clones and files in $home (yours: nothing moved back).\n" \
               "Run 'wsm implode' before removing wsm to unlink them."
}

# ppm calls this after every install/remove run (lib/anfs/callbacks.sh), as psm's: a space's skills
# go to the agents ppm installed, so an agent coming installs them in every installed space, and
# one going (that no installed package still declares) is unlinked from them. wsm's own: psm need
# not know wsm, and wsm does not need psm.
# Usage: wsm_ppm_changed <package.installed|package.removed> <repo/pkg>...
wsm_ppm_changed() {
  local event="$1" qualified any=false ids="" id kept
  shift
  # shellcheck source=/dev/null
  declare -F anfs_skill_package_agents >/dev/null || source "$_ANFS_LIB_DIR/skill.sh"
  case "$event" in
    package.installed)
      for qualified in "$@"; do
        [[ -z "$(anfs_skill_package_agents "$qualified")" ]] || any=true
      done
      $any || return 0
      wsm skill install || ppm_fail "wsm skill install reported failures — fix and re-run it" || true
      ;;
    package.removed)
      for qualified in "$@"; do ids="$ids $(anfs_skill_package_agents "$qualified")"; done
      kept=",$(anfs_skill_agents),"
      local -a gone=()
      for id in $ids; do
        [[ "$kept" != *",$id,"* ]] && gone+=("$id")
      done
      [[ ${#gone[@]} -gt 0 ]] || return 0
      wsm __agents_rm "${gone[@]}" || ppm_fail "wsm could not unlink ${gone[*]} from the spaces' skills" || true
      ;;
  esac
}
