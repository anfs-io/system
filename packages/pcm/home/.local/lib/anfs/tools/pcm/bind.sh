#!/usr/bin/env bash
# pcm library: the bind and unbind commands, a service's hooks for a consumer that is not a pcm
# resource (a Rails app run on the host, partitia's `pt services`). Service binding is the term
# of Cloud Foundry, the Open Service Broker and Kubernetes' Service Binding spec; `provision` is
# pmm's (configuring inside a guest). Until pcm 0.11 they were `pcm provision`/`deprovision` and
# the hooks `provision`/`deprovision`: the old names are an error naming the new.
# Sourced by ~/.local/bin/pcm; defines functions only.
#
#   pcm bind   <service> [--as NAME] [key=value...]   (--json: {"result":{the pairs}})
#   pcm unbind <service> [--as NAME] [key=value...]
#
# The hook runs as `up` and `remove` run it for a dependent (hook_run, deps.sh): from the service's
# directory under varlock, with ANFS_PCM_SERVICE, ANFS_PCM_PROJECT and ANFS_PCM_DEPENDENT (NAME, default
# `external`), and the key=value settings as its arguments, as a dependent's depends_on map gives
# them, each checked first against what its container.yml's bind: declares (bind_check: a
# setting it does not take, or a value it refuses, is a field error, 64, before anything
# starts). bind starts the service first as `pcm up` does when it is not running, and waits for
# it to be healthy; unbind never starts it. bind's stdout is only the hook's KEY=VALUE lines. They are secrets: nothing logs them; the log names the keys.

PCM_EXTERNAL_DEPENDENT=external

# The checks both commands make: the service, the hook, --as and the settings. Leaves the id in
# HOOK_ID, the dependent's name in HOOK_AS and the settings in HOOK_SETTINGS.
_hook_command_args() {
  local hook_name="$1" arg
  shift
  HOOK_ID=$(canon "${1:-}") || anfs_fail_next 64 "pcm list" "unknown service '${1:-}'"
  shift
  HOOK_AS="${CLI_OPT[as]:-$PCM_EXTERNAL_DEPENDENT}"
  [[ "$HOOK_AS" =~ ^[A-Za-z0-9][A-Za-z0-9._/:@-]*$ ]] ||
    cli_usage_err "--as is a name of letters, digits and ._/:@- (e.g. partitia/shop), not '$HOOK_AS'"
  HOOK_SETTINGS=()
  for arg in "$@"; do
    [[ "$arg" =~ ^[A-Za-z_][A-Za-z0-9_.-]*= ]] || cli_usage_err "not a key=value setting: '$arg'"
    HOOK_SETTINGS+=("$arg")
  done
  if ! has_hook "$hook_name" "$HOOK_ID"; then
    anfs_warn "$HOOK_ID has no $hook_name hook (nothing to $hook_name for $HOOK_AS)"
    return 1
  fi
  # what container.yml's bind: declares, before anything starts (manifest.sh)
  bind_check "$HOOK_ID" "$hook_name" "${HOOK_SETTINGS[@]}" ||
    cli_field_err "$BIND_CHECK_FIELD" "$BIND_CHECK_CODE" "$BIND_CHECK_ERR"
}

cmd_bind() {
  local output pairs line keys=""
  _hook_command_args bind "$@" || return 1
  if ${CLI_OPT[dry-run]:-false}; then
    _pcm_plan_show "bind $HOOK_ID --as $HOOK_AS${HOOK_SETTINGS[*]+ ${HOOK_SETTINGS[*]}}" _bind_plan
    return
  fi

  if [[ -n "$(project_containers "$HOOK_ID")" ]]; then
    check_not_running_elsewhere "$HOOK_ID" || return 1
  else
    anfs_note "starting $HOOK_ID (to bind it for $HOOK_AS)"
    compose_command up "$HOOK_ID" >&2 || { anfs_warn "could not start $HOOK_ID"; return 1; }
  fi
  wait_healthy "$HOOK_ID" || return 1

  PROVISIONED=()
  output=$(hook_run bind "$HOOK_ID" "$HOOK_AS" "${HOOK_SETTINGS[@]}") || {
    anfs_warn "binding $HOOK_ID for $HOOK_AS failed"
    return 1
  }
  pairs=$(hook_pairs <<< "$output")
  while IFS= read -r line; do
    [[ -n "$line" ]] && keys+=" ${line%%=*}"
  done <<< "$pairs"
  # The key names only: the values are secrets, and anfs_warn logs
  anfs_note "bound $HOOK_ID for $HOOK_AS:${keys:- (it printed no KEY=VALUE)}"

  if anfs_json_on; then
    local -a kv=()
    while IFS= read -r line; do
      [[ -n "$line" ]] && kv+=("${line%%=*}" "${line#*=}")
    done <<< "$pairs"
    anfs_result "${kv[@]}"
  elif [[ -n "$pairs" ]]; then
    printf '%s\n' "$pairs"
  fi
}

cmd_unbind() {
  _hook_command_args unbind "$@" || return 1

  if [[ -z "$(project_containers "$HOOK_ID")" ]]; then
    anfs_warn "$HOOK_ID is not running; what it bound for $HOOK_AS${HOOK_SETTINGS[*]+ (${HOOK_SETTINGS[*]})} is left in place"
    return 1
  fi
  check_not_running_elsewhere "$HOOK_ID" || return 1
  if ${CLI_OPT[dry-run]:-false}; then
    _pcm_plan_show "unbind $HOOK_ID --as $HOOK_AS${HOOK_SETTINGS[*]+ ${HOOK_SETTINGS[*]}}" \
      pcm_plan unbind "$HOOK_ID for $HOOK_AS (its unbind hook${HOOK_SETTINGS[*]+: ${HOOK_SETTINGS[*]}}): what it bound is taken away"
    return
  fi

  PROVISIONED=()
  hook_run unbind "$HOOK_ID" "$HOOK_AS" "${HOOK_SETTINGS[@]}" >&2 || {
    anfs_warn "unbinding $HOOK_ID for $HOOK_AS failed"
    return 1
  }
  anfs_note "unbound $HOOK_ID for $HOOK_AS"
}

# What `pcm bind` would do: start the service as up does (up's plan) when it is not running, then
# run its bind hook once it is healthy
_bind_plan() {
  if [[ -n "$(project_containers "$HOOK_ID")" ]]; then
    check_not_running_elsewhere "$HOOK_ID" || return 1
    pcm_plan keep "$HOOK_ID (running)"
  else
    compose_command up "$HOOK_ID" || return 1
  fi
  pcm_plan bind "$HOOK_ID for $HOOK_AS, once healthy (its bind hook${HOOK_SETTINGS[*]+: ${HOOK_SETTINGS[*]}}): it prints its KEY=VALUE lines"
}

# The names before pcm 0.11: `pcm provision`/`deprovision` are an error naming the new command
# (bin/pcm), and a resource's `provision`/`deprovision` hook files a validate error
# (check_old_hooks). No alias: the rename is clean.
PCM_OLD_HOOKS="provision:bind deprovision:unbind"
bind_old_form() {
  local p
  for p in $PCM_OLD_HOOKS; do
    [[ "$1" != "${p%%:*}" ]] || anfs_fail_next 64 "pcm help dependencies" "'pcm $1' is now 'pcm ${p#*:}'"
  done
}

# validate: a resource that still ships a hook under its old name; it would never run
check_old_hooks() {
  local p
  for p in $PCM_OLD_HOOKS; do
    [[ ! -e "$(svc_dir "$1")/${p%%:*}" ]] ||
      v_error "$1" "its '${p%%:*}' hook is now '${p#*:}' (rename the file: pcm help dependencies)"
  done
  return 0
}
