#!/usr/bin/env bash
# pmm library: machine resources across the sources; the list, path and install commands.
# Sourced by ~/.local/bin/pmm; functions only.

# A resource is its id, `source/name`. A machine is its name: its disk, its snapshots, its
# runtime record. A resource's machine is named for it (mach_instance): the local origin's by
# its directory, a source's `<source>-<name>` (`lgat/solana` is `lgat-solana`), so two sources'
# `rails` are two machines; a machine.yml's `name:` names it otherwise, and a directory already
# named `<source>-...` is not prefixed again (`lgat/lgat-solana` stays `lgat-solana`). A name is
# one machine: when two resources give the same name, the higher-priority one has it and the
# other is listed as shadowed and nothing else. A machine `pmm run` made from an image has a
# name and no resource (settings.sh).

# Finding resources is anfs's one lookup library (lib/anfs/resolve.sh); these are pmm's names for it. A machine is
# a directory with a machine.yml, in a source's machines/ or in $_PMM_MACHINES_DIR (a person's own, on this host), which is first.
# machines/ also holds images/ (image-sources.sh), which has no machine.yml and so is never taken
# for a machine. Networks are not in sources (network.sh).
# canon, all_ids and effective_ids answer for the catalog loaded last: this one, or the images'
# (image-sources.sh).
# The project (project.sh) is loaded with them: a pmm.yml here or above, or -f.
load_machines() { anfs_catalog machines machine.yml "$PMM_LOCAL_SOURCE" "$_PMM_MACHINES_DIR"; mach_names_load; project_load; }
mach_name()     { echo "${1#*/}"; }
mach_src()      { echo "${1%%/*}"; }
mach_def_dir()  { if mach_is_file "$1"; then dirname "$(mach_yml "$1")"; else anfs_dir "$1"; fi; }
canon()         { anfs_id "$@"; }
all_ids()       { anfs_ids; }
effective_ids() { anfs_effective_ids; }

# The machine a resource makes: its machine.yml's name:, else the local origin's directory name
# (a checkout's too: .dir<n>, the origin pmm validate DIR and the staged check give a directory,
# validate.sh's pmm_v_dirs, is no source; anfs-8hfoj), else <source>-<name> (once: a name that
# starts with it already is kept)
# Usage: mach_instance <id>
mach_instance() {
  local src="${1%%/*}" name="${1#*/}" n
  n=$(yq -r '.name // "" | select(tag == "!!str")' "$(anfs_dir "$1")/machine.yml" 2>/dev/null) || n=""
  if [[ -n "$n" ]]; then echo "$n"
  elif [[ "$src" == "$PMM_LOCAL_SOURCE" || "$src" == .dir* || "$name" == "$src"-* ]]; then echo "$name"
  else echo "$src-$name"
  fi
}

# Every resource's machine name, and which resource has each name (the first in priority
# order: a name is one machine). Filled by load_machines; read through mach_named and mach_owner.
declare -gA PMM_ID_NAME=() PMM_NAME_ID=()
mach_names_load() {
  local id n
  PMM_ID_NAME=() PMM_NAME_ID=()
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    n=$(mach_instance "$id")
    PMM_ID_NAME[$id]="$n"
    [[ -n "${PMM_NAME_ID[$n]:-}" ]] || PMM_NAME_ID[$n]="$id"
  done < <(all_ids)
}
# The source that defines <id>: its organisation for a source's resource; nothing for a local, a
# checkout's (.dir<n>), a project's or a run machine
mach_source_of() {
  mach_is_run "$1" || mach_is_file "$1" || [[ "${1%%/*}" == "$PMM_LOCAL_SOURCE" || "${1%%/*}" == .dir* || "$1" != */* ]] || echo "${1%%/*}"
}
# The machine name of a catalog resource
mach_named() { echo "${PMM_ID_NAME[$1]:-$(mach_instance "$1")}"; }
# The resource that has the machine name <name>; false for none
mach_owner() { [[ -n "${PMM_NAME_ID[$1]:-}" ]] && echo "${PMM_NAME_ID[$1]}"; }

name_ok() { [[ "$1" =~ ^[a-z0-9][a-z0-9_.-]*$ ]]; }
# A machine's name: not `images` or `networks`, which are the directories beside the machines,
# and not `image-...`: a tart machine is the VM pmm-<name>, and pmm-image-... are the builds
mach_name_ok() { name_ok "$1" && [[ "$1" != images && "$1" != networks && "$1" != image-* ]]; }
PMM_NAME_RULE="lowercase letters, digits, . _ - (not 'images' or 'networks': those are machines/'s own directories; not 'image-...': those are the builds' names)"

# Resolve a machine spec. Sets M_NAME, and M_ID to where its settings are: its resource's id,
# `-/<name>` for a machine run from an image (its record has them), `@/<project>/<name>` for a
# project's (project.sh), or nothing for a machine whose resource is gone (it can still be
# stopped, reached and removed). In a project a plain name is the file's machine first, then the
# catalog's; `<project>/<name>` is a project's machine from anywhere. Dies when there is no such
# machine, or when the spec names a resource a higher-priority source shadows.
mach_find() {
  local spec="$1" id f
  M_ID="" M_NAME="${spec#*/}"
  if [[ -n "$PMM_PROJECT" && "$spec" != */* ]] && project_has "$spec"; then
    M_ID=$(project_mid "$spec") M_NAME="$PMM_PROJECT/$spec"
    anfs_debug "$spec: $PMM_PROJECT_FILE's machine ($M_NAME)"
    return 0
  fi
  # a machine name a resource gives (lgat-solana), then a resource (lgat/solana, or a bare
  # name: the highest-priority source's)
  if [[ "$spec" != */* ]] && id=$(mach_owner "$spec"); then
    M_ID="$id" M_NAME="$spec"
    [[ -z "$PMM_PROJECT" ]] || anfs_debug "$spec: $M_ID, from the catalog"
    return 0
  fi
  if id=$(canon "$spec"); then
    M_NAME=$(mach_named "$id")
    M_ID=$(mach_owner "$M_NAME") || M_ID="$id"
    [[ "$M_ID" == "$id" ]] || die "$id is shadowed by $M_ID: the machine $M_NAME is $M_ID's"
    [[ -z "$PMM_PROJECT" ]] || anfs_debug "$spec: $M_ID, from the catalog"
    return 0
  fi
  if [[ "$spec" == */* ]]; then
    # a project's machine by its full name: made, or the current project's
    if [[ "${spec%%/*}" == "$PMM_PROJECT" ]] && project_has "${spec#*/}"; then
      M_ID="$PMM_FILE_SOURCE/$spec" M_NAME="$spec"
      return 0
    fi
    mach_exists "$spec" || anfs_die_next "pmm list -a" "machine '$spec' not found"
    M_NAME="$spec"
    mach_orphan "$spec" || M_ID="$PMM_FILE_SOURCE/$spec"
    anfs_debug "$spec: a project's machine, ${M_ID:-an orphan} ($(file_of "$spec"))"
    return 0
  fi
  mach_exists "$spec" || anfs_die_next "pmm list" "machine '$spec' not found$(anfs_explicit_hint "$spec")"
  [[ "$(state_get "$spec" '.settings | tag')" != '!!map' ]] || M_ID="$PMM_RUN_SOURCE/$spec"
}

# `pmm list`: MACHINE NAME STATUS IMAGE ADDRESS FROM, by name then priority. MACHINE is
# source/name and NAME the machine's name (mach_instance: lgat/solana is lgat-solana); a
# machine run from an image, or one whose resource is gone, has no source and is its plain name;
# a project's is <project>/<name>. STATUS: running, stopped, defined (not made yet), shadowed (a
# higher-priority source defines the name), orphan (a project's whose file is gone, moved, or no
# longer has it), renamed (a project's made under the project's name before pmm 0.5: the
# project's pmm up adopts it). FROM: source/<org>, local, or the project's file. In a project only its
# machines are listed; -a lists all, the project's first. A tool that wants the names reads
# `pmm list --json` (lib/anfs/table.sh).
cmd_list() {
  local id name d st
  local -A seen=()
  {
    if [[ -n "$PMM_PROJECT" ]]; then
      while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        d="$PMM_PROJECT/$name" id=$(project_mid "$name")
        seen[$d]=1
        anfs_row "0$d" "$d" "$d" "$(mach_state "$d")" "$(mach_image "$d" "$id")" "$(mach_address "$d")" "$PMM_PROJECT_FILE"
      done < <(project_names)
    fi
    while IFS= read -r id; do
      name=$(mach_named "$id")
      mach_in_view "$name" || continue
      if [[ "$(mach_owner "$name")" != "$id" ]]; then
        anfs_row "1$name" "$id" "$name" shadowed "$(mach_get "$id" .image)" "" "$(mach_from "$name" "$id")"
        continue
      fi
      seen[$name]=1
      anfs_row "1$name" "$id" "$name" "$(mach_state "$name")" "$(mach_image "$name" "$id")" "$(mach_address "$name")" "$(mach_from "$name" "$id")"
    done < <(all_ids)
    while IFS= read -r name; do
      [[ -z "${seen[$name]:-}" ]] || continue
      mach_in_view "$name" || continue
      st=$(mach_state "$name")
      if mach_renamed "$name"; then
        [[ "$st" == running ]] && st="running, renamed" || st=renamed
      elif mach_orphan "$name"; then
        [[ "$st" == running ]] && st="running, orphan" || st=orphan
      fi
      [[ "$name" == "$PMM_PROJECT/"* ]] && d=0 || d=1
      anfs_row "$d$name" "$name" "$name" "$st" "$(state_get "$name" .image)" "$(mach_address "$name")" "$(mach_from "$name")"
    done < <(mach_made)
  } | anfs_sorted | anfs_table
  # what pmm made in tart's store and lost the record of (a machine removed by hand, a rename
  # cut short): no command of pmm's reaches them, so they are named
  local stray
  if stray=$(tart_unrecorded); then
    [[ -z "$stray" ]] || warn "tart holds VMs named for machines pmm has no record of: $(paste -sd' ' - <<< "$stray") (tart delete <vm> removes one)"
  fi
  return 0
}

# none: the local machines' directory, where pmm cd goes with none
cmd_path() {
  [[ $# -gt 0 ]] || { printf '%s\n' "$_PMM_MACHINES_DIR"; return 0; }
  mach_find "$1"
  ! mach_is_run "$M_ID" || anfs_die_next "pmm show $M_NAME" "$M_NAME has no resource: it was run from an image (show prints its settings)"
  [[ -n "$M_ID" ]] || die "$M_NAME has no resource any more"
  mach_def_dir "$M_ID"
}

# What `pmm install <machine|source/>...` does, nothing changed: a source's images built (each
# as image build -n plans it), then each machine made, and started unless ANFS_PMM_INSTALL=create
_install_plan() {
  local arg src id
  local -a machines=()
  for arg in "$@"; do
    if [[ "$arg" == */ ]]; then
      src="${arg%/}"
      anfs_source_kdir "$src" >/dev/null || ( load_images; anfs_source_kdir "$src" >/dev/null ) ||
        anfs_die_next "anfs source list" "'$src' is not an organisation with machines/ or images/"
      if [[ "$ANFS_PMM_INSTALL" != validate ]]; then
        (
          load_images
          source_dir "$src" >/dev/null || exit 0
          for id in $(all_ids); do
            [[ "$(img_src "$id")" == "$src" ]] || continue
            a=$(img_pick_arch "$id" "")
            plan_title "Build $id ($a)"
            plan_build "$id" "$a" false
          done
        )
      fi
      for id in $(all_ids); do
        [[ "$(mach_src "$id")" == "$src" ]] && machines+=("$id")
      done
    else
      machines+=("$arg")
    fi
  done
  [[ ${#machines[@]} -gt 0 ]] || { plan_line keep "no machines to install"; return 0; }
  for arg in "${machines[@]}"; do
    case "$ANFS_PMM_INSTALL" in
      validate) mach_find "$arg"; plan_title "Validate $M_NAME"; plan_line keep "$M_NAME: validated only (ANFS_PMM_INSTALL=validate)" ;;
      create) plan_up "$arg" false ;;
      up) plan_up "$arg" true ;;
    esac
  done
}

# `pmm install <machine|source/>...`: create and start (ANFS_PMM_INSTALL=create: only create;
# validate: only validate). source/ is everything that source defines, in the order one needs
# the other: its images are built, then its machines made (with their networks).
cmd_install() {
  local arg id src
  local -a machines=()
  case "$ANFS_PMM_INSTALL" in
    up|create|validate) ;;
    *) die "ANFS_PMM_INSTALL must be up, create or validate, not '$ANFS_PMM_INSTALL'" ;;
  esac
  # the plan: -n's, and before the question (a whole source/ is asked about)
  if plan_dry || { [[ "$ANFS_PMM_INSTALL" != validate && " $* " == *"/ "* ]] && ! ${CLI_OPT[yes]:-false}; }; then
    plan_head "$(plan_cmd "$@")"
    _install_plan "$@"
    if plan_dry; then plan_tail; return 0; fi
  fi
  for arg in "$@"; do
    if [[ "$arg" == */ ]]; then
      src="${arg%/}"
      # machines/ and images/ (or the old machines/images/) are pmm's: a source with either
      anfs_source_kdir "$src" >/dev/null || ( load_images; anfs_source_kdir "$src" >/dev/null ) ||
        anfs_die_next "anfs source list" "'$src' is not an organisation with machines/ or images/"
      [[ "$ANFS_PMM_INSTALL" == validate ]] ||
        anfs_confirm "install $arg builds, installs and makes everything $src defines" "Install it all?"
      # in a subshell: the images' catalog is loaded there, the machines' stays loaded here
      if ( load_images; source_dir "$src" >/dev/null ); then
        # not in an || list: errexit must stay on inside a build
        ( load_images; images_install "$src" )
        [[ $? -eq 0 ]] || return 1
      fi
      for id in $(all_ids); do
        [[ "$(mach_src "$id")" == "$src" ]] && machines+=("$id")
      done
    else
      machines+=("$arg")
    fi
  done
  [[ ${#machines[@]} -gt 0 ]] || { echo "No machines to install"; return 0; }
  case "$ANFS_PMM_INSTALL" in
    validate) cli_run "machine validate" "${machines[@]}" ;;
    create)
      for arg in "${machines[@]}"; do
        mach_find "$arg"
        if ! mach_exists "$M_NAME"; then machine_make "$M_NAME" "$M_ID"
        elif ! mach_running "$M_NAME"; then ifaces_sync "$M_NAME" "$M_ID"; ifaces_dns_sync "$M_ID"
        fi
      done ;;
    up) cli_run up "${machines[@]}" ;;
  esac
}
