# pcm's part of core's git group (lib/anfs/git.sh; its settings before cli_standard, commands.sh):
# git diff [BASE..HEAD] is the containers a range changed (containers/<name>/, the kind's folder)
# and what each needs here: one running is taken down and up again to run what changed, one the
# range removed is taken down; one not running needs nothing (its next pcm up reads the change)
# and is left out. anfsd's lander reads it (--json) for a merge's next steps.

# The containers pcm has running here, by name (pcm_containers: podman's, its id label's name)
_pcm_git_running() {
  local _cid _cname state pid _status
  REPLY=" "
  while IFS='|' read -r _cid _cname state pid _status; do
    [[ -n "$pid" && "$state" == running ]] || continue
    REPLY+="$(svc_name "$pid") "
  done < <(pcm_containers 2>/dev/null || true)
}

# core's rows (container, status, files) to pcm's: container, what it needs, the note, files
cli_git_diff_needs() {
  local name status files
  _pcm_git_running
  local up="$REPLY"
  while IFS="$ANFS_US" read -r name status files; do
    [[ -n "$name" && "$up" == *" $name "* ]] || continue
    if [[ "$status" == removed ]]; then
      printf '%s\n' "$name${ANFS_US}down${ANFS_US}the range removes it: pcm down $name$ANFS_US$files"
    else
      printf '%s\n' "$name${ANFS_US}down and up${ANFS_US}running: pcm down $name && pcm up $name$ANFS_US$files"
    fi
  done
}

# after the table, on a terminal: the commands
cli_git_diff_end() {
  local name status _
  local -a cmds=()
  anfs_json_on || [[ "${_ANFS_TABLE:-}" == json || ! -t 1 ]] && return 0
  while IFS="$ANFS_US" read -r name status _; do
    [[ -n "$name" ]] || continue
    if [[ "$status" == down ]]; then cmds+=("pcm down $name")
    else cmds+=("pcm down $name && pcm up $name")
    fi
  done <<< "$ANFS_GIT_ROWS"
  [[ ${#cmds[@]} -eq 0 ]] || anfs_next "$(IFS=';'; printf '%s' "${cmds[*]}" | sed 's/;/; /g')"
}
