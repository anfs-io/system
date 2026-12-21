#!/usr/bin/env bash
# pcm library: working inside a service and saving its state — exec, shell, snapshot (list,
# create, remove), reset
# Sourced by ~/.local/bin/pcm; defines functions only.
#
# A snapshot is what a service is right now: every compose service's container committed to an
# image, and a copy of its data (${PCM_VOLUMES_HOME}/<name>/), saved by `pcm snapshot create`.
# `pcm reset <service> <snapshot>` brings it back — the data copied in again, the containers
# recreated from the snapshot's images — and the service keeps running from that snapshot until a
# plain `pcm reset <service>`, which recreates it from its definition with fresh data. A dev
# database before a risky migration, or a test box with Homebrew already installed, are both the
# same thing:
#
#   $PCM_STATE_HOME/snapshots/<name>/<snapshot>   "<compose-service> <image>" lines
#   $PCM_STATE_HOME/snapshots/<name>/active       the snapshot it runs from, if any
#   $PCM_DATA_HOME/snapshots/<name>/<snapshot>/   the data, as it was
# Snapshot images are localhost/pcm-snapshot/<name>-<compose-service>:<snapshot>, labelled
# io.pcm.snapshot=<name>/<snapshot> so remove and implode find them.

PCM_LABEL_SNAPSHOT=io.pcm.snapshot

_snapshot_dir() { echo "$PCM_STATE_HOME/snapshots/$(svc_name "$1")"; }
_snapshot_data() { echo "$PCM_DATA_HOME/snapshots/$(svc_name "$1")/$2"; }

# The image the active snapshot saved for compose service $2 of service $1; false when none
snapshot_active_image() {
  local dir active image
  dir=$(_snapshot_dir "$1")
  [[ -f "$dir/active" ]] || return 1
  active=$(cat "$dir/active")
  image=$(awk -v k="$2" '$1 == k { print $2; exit }' "$dir/$active" 2>/dev/null)
  [[ -n "$image" ]] && echo "$image"
}

# The container of compose service $2 (or the first one) of service $1; never a one-off (run.sh)
_box_container() {
  local filter=()
  [[ -n "${2:-}" ]] && filter=(--filter "label=com.docker.compose.service=$2")
  podman ps --filter "label=$PCM_LABEL_NAME=$(svc_name "$1")" ${filter[@]+"${filter[@]}"} \
    --filter "label!=$PCM_LABEL_ONEOFF" --format '{{.Names}}' | head -n1
}

# Copy a data dir, keeping ownership: rootless podman's subuid-owned files need podman unshare
_copy_data() {
  local from="$1" to="$2"
  mkdir -p "$(dirname "$to")"
  if [[ "$OSTYPE" != darwin* ]]; then
    podman unshare cp -a "$from" "$to"
  else
    cp -a "$from" "$to"
  fi
}

# `pcm exec <service> [-u USER] [-s COMPOSE-SERVICE] [--] <command>...`
cmd_exec() {
  local id user="" csvc="" ctr
  id=$(svc_find "${1:-}") || return 1
  user="${CLI_OPT[user]:-}" csvc="${CLI_OPT[service]:-}"
  [[ -n "$csvc" ]] || csvc=$(project_svc "$1")
  shift
  [[ "${1:-}" != -- ]] || shift
  [[ $# -gt 0 ]] || cli_usage_err "a command to run: pcm exec $(svc_name "$id") -- <cmd>... (pcm shell $(svc_name "$id") logs in)"
  ctr=$(_box_container "$id" "$csvc")
  [[ -n "$ctr" ]] || { anfs_warn "$id is not running"; anfs_next --err "pcm up $(svc_name "$id")"; return 1; }
  local tty=() as=()
  [[ -t 0 && -t 1 ]] && tty=(-t)
  [[ -n "$user" ]] && as=(-u "$user" -w "$(_box_home "$ctr" "$user")")
  podman exec -i ${tty[@]+"${tty[@]}"} -e TERM="${TERM:-xterm-256color}" ${as[@]+"${as[@]}"} "$ctr" "$@"
}

_box_home() {
  podman exec "$1" getent passwd "$2" 2>/dev/null | cut -d: -f6 | grep . || echo /
}

# `pcm shell <service> [-u USER] [-s COMPOSE-SERVICE] [-- <cmd>...]`: a login shell, the user's
# own. With a command it is `pcm exec`, as `pmm shell <machine> -- <cmd>` is pmm's.
cmd_shell() {
  local id user="" csvc="" ctr shell
  id=$(svc_find "${1:-}") || return 1
  user="${CLI_OPT[user]:-}" csvc="${CLI_OPT[service]:-}"
  [[ -n "$csvc" ]] || csvc=$(project_svc "$1")
  shift
  [[ "${1:-}" != -- ]] || shift
  local args=()
  [[ -n "$user" ]] && args+=(-u "$user")
  [[ -n "$csvc" ]] && args+=(-s "$csvc")
  if [[ $# -gt 0 ]]; then
    cli_call exec "$id" ${args[@]+"${args[@]}"} -- "$@"
    return
  fi
  ctr=$(_box_container "$id" "$csvc")
  [[ -n "$ctr" ]] || { anfs_warn "$id is not running"; anfs_next --err "pcm up $(svc_name "$id")"; return 1; }
  shell=$(podman exec "$ctr" getent passwd "${user:-root}" 2>/dev/null | cut -d: -f7)
  cli_call exec "$id" ${args[@]+"${args[@]}"} -- "${shell:-/bin/sh}" -l
}

# The snapshots of service $1, one per line (not the active marker, nor one being written)
svc_snapshots() {
  local dir f
  dir=$(_snapshot_dir "$1")
  for f in "$dir"/*; do
    [[ -f "$f" && "$(basename "$f")" != active && "$f" != *.new ]] && basename "$f"
  done
  return 0
}

# The snapshot service $1 runs from; empty when it runs from its definition
svc_snapshot_active() {
  local dir
  dir=$(_snapshot_dir "$1")
  [[ ! -f "$dir/active" ]] || cat "$dir/active"
}

# `pcm snapshot <service> [name]`, the form before the group (pmm's: list, create, remove): an
# error naming the new one. bin/pcm asks before the line is read; a sub-command passes.
snapshot_old_form() {
  local w
  for w in "$@"; do
    [[ "$w" != -h && "$w" != --help ]] || return 0
    [[ "$w" == -* ]] || break
  done
  [[ -n "${w:-}" && "$w" != -* ]] || return 0
  w="${CLI_ALIAS_TO[snapshot $w]:-snapshot $w}"
  [[ -z "${CLI_KIND[$w]:-}" ]] || return 0
  anfs_fail 64 "'pcm snapshot <service> [name]' is now 'pcm snapshot create <service> [name]'; 'pcm snapshot list <service>' lists them"
}

# `pcm snapshot list <service>`: SNAPSHOT STATUS (active: the one it runs from, until a plain reset)
cmd_snapshot_list() {
  local id snap active
  id=$(svc_find "${1:-}") || return 1
  active=$(svc_snapshot_active "$id")
  while IFS= read -r snap; do
    [[ -n "$snap" ]] || continue
    anfs_row "$snap" "$([[ "$snap" == "$active" ]] && echo active)"
  done < <(svc_snapshots "$id") | anfs_table
}

# A project's data is in podman's named volumes, which a snapshot does not copy: snapshots and
# reset are the catalog's for now
_snapshot_catalog_only() {
  ! is_project "$1" || anfs_fail 1 "$(svc_name "$1") is a project: its volumes are podman's (<project>_<name>), which snapshots do not copy; snapshots and reset are the catalog's"
}

# `pcm snapshot create [-y] <service> [name]`: save the service as it is. With no name it is
# named for the time, as pmm's is.
cmd_snapshot_create() {
  local id snap dir key ctr image
  id=$(svc_find "${1:-}") || return 1
  _snapshot_catalog_only "$id"
  snap="${2:-}"
  [[ -n "$snap" ]] || snap=$(date +%Y%m%d-%H%M%S)
  dir=$(_snapshot_dir "$id")
  [[ "$snap" =~ ^[a-z0-9][a-z0-9_.-]*$ && "$snap" != active ]] ||
    { anfs_warn "snapshot names are lowercase letters, digits, . _ - (and not 'active')"; return 1; }
  [[ ! -f "$dir/$snap" ]] || anfs_confirm "snapshot $snap of $id exists; this replaces it" "Replace snapshot $snap?"
  [[ -n "$(project_containers "$id" -a)" ]] || { anfs_warn "$id has no containers to snapshot"; anfs_next --err "pcm up $(svc_name "$id")"; return 1; }

  mkdir -p "$dir"
  : > "$dir/$snap.new"
  while IFS= read -r key; do
    [[ -n "$key" ]] || continue
    ctr=$(podman ps -a --filter "label=$PCM_LABEL_NAME=$(svc_name "$id")" \
      --filter "label=com.docker.compose.service=$key" --filter "label!=$PCM_LABEL_ONEOFF" \
      --format '{{.Names}}' | head -n1)
    [[ -n "$ctr" ]] || continue
    image="localhost/pcm-snapshot/$(svc_name "$id")-$key:$snap"
    anfs_warn "committing $ctr -> $image"
    podman commit -q --change "LABEL $PCM_LABEL_SNAPSHOT=$(svc_name "$id")/$snap" "$ctr" "$image" >/dev/null ||
      { rm -f "$dir/$snap.new"; anfs_warn "commit of $ctr failed"; return 1; }
    echo "$key $image" >> "$dir/$snap.new"
  done < <(yq eval '.services | keys | .[]' "$(compose_file "$id")")
  mv "$dir/$snap.new" "$dir/$snap"

  local data saved
  data=$(svc_volumes "$id")
  saved=$(_snapshot_data "$id" "$snap")
  remove_data_dir "$saved"
  if [[ -d "$data" ]]; then
    anfs_warn "saving $(tilde "$data")"
    _copy_data "$data" "$saved"
  fi
  echo "Saved snapshot $snap of $id (pcm reset $(svc_name "$id") $snap)"
}

# `pcm snapshot remove [-y] <service> <snapshot>`: delete one: its images, its data, its record.
# Not the one the service runs from: its containers are made from that snapshot's images.
cmd_snapshot_remove() {
  local id snap="${2:-}" name images
  id=$(svc_find "${1:-}") || return 1
  name=$(svc_name "$id")
  grep -qxF -- "$snap" <<< "$(svc_snapshots "$id")" ||
    anfs_fail_next 1 "pcm snapshot list $name" "$id has no snapshot '$snap'"
  [[ "$(svc_snapshot_active "$id")" != "$snap" ]] ||
    anfs_fail 1 "$id runs from snapshot $snap: pcm reset $name (to its definition) or to another snapshot first"
  anfs_confirm "remove deletes the snapshot" "Delete $id's snapshot $snap?"
  images=$(podman images --filter "label=$PCM_LABEL_SNAPSHOT=$name/$snap" --format '{{.Repository}}:{{.Tag}}' 2>/dev/null) || true
  # shellcheck disable=SC2086 # one image per word
  [[ -z "$images" ]] || podman rmi -f $images >/dev/null 2>&1 || true
  remove_data_dir "$(_snapshot_data "$id" "$snap")"
  rm -f "$(_snapshot_dir "$id")/$snap"
  echo "Removed snapshot $snap of $id"
}

# `pcm reset [-y] <service> [snapshot]`: recreate the service from a snapshot, or (with none)
# from its definition with fresh data. The data it has now is replaced, so it asks unless -y.
cmd_reset() {
  local id snap="${2:-}"
  id=$(svc_find "${1:-}") || return 1
  _snapshot_catalog_only "$id"
  local dir data
  dir=$(_snapshot_dir "$id")
  data=$(svc_volumes "$id")
  [[ -z "$snap" || -f "$dir/$snap" ]] ||
    anfs_fail_next 1 "pcm snapshot list $(svc_name "$id")" "$id has no snapshot '$snap'"
  anfs_confirm "reset replaces $id's data" "Reset $id to ${snap:-its definition, with fresh data}?"

  if [[ -n "$(project_containers "$id" -a)" ]]; then
    compose_flags "$id" || return 1
    compose_run "$id" "${FLAGS[@]}" down >&2 || { anfs_warn "could not stop $id"; return 1; }
  fi
  remove_data_dir "$data"
  if [[ -n "$snap" ]]; then
    [[ -d "$(_snapshot_data "$id" "$snap")" ]] && _copy_data "$(_snapshot_data "$id" "$snap")" "$data"
    echo "$snap" > "$dir/active"
  else
    rm -f "$dir/active"
  fi
  cmd_up "$id"
}

# Delete service $1's snapshots: images, data and records (remove and implode)
snapshot_forget() {
  local name images
  name=$(svc_name "$1")
  images=$(podman images --filter "label=$PCM_LABEL_SNAPSHOT" --format '{{.Repository}}:{{.Tag}} {{.Labels}}' 2>/dev/null |
    awk -v n="$PCM_LABEL_SNAPSHOT:$name/" 'index($0, n) { print $1 }') || true
  [[ -z "$images" ]] || podman rmi -f $images >/dev/null 2>&1 || true
  remove_data_dir "$PCM_DATA_HOME/snapshots/$name"
  rm -rf "${PCM_STATE_HOME:?}/snapshots/$name"
}
