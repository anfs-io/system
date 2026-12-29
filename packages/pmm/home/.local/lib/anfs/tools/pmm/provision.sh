#!/usr/bin/env bash
# pmm library: provisioners — what runs a provision step. Sourced by ~/.local/bin/pmm; functions only.
#
# The provisioner of provision/<NN>-<name>.<ext> is <ext>: an executable,
# $ANFS_PMM_CONFIG_HOME/provisioners/<ext> (yours, or one another package stows there; under a
# package root, the root's: core's anfs_conf_dirs) or pmm's own provisioners/<ext>, called with a
# verb:
#   check                prints what is missing on the host (a binary, a version) and fails;
#                        nothing printed is ready. Run by validate
#   fingerprint <step>   prints, one per line, the files the step's result depends on, the step
#                        first; a directory is the tree under it (a link there is its target's
#                        name, not what it points at). pmm hashes them into the build key.
#                        Failing, naming what is not there, or not naming the step first
#                        fails validate and the build. The provisioner itself is not in the
#                        key: one whose change is another build prints its own path too
#   run <step>           runs the step against the guest. Its output is the step's log; a
#                        non-zero exit fails the build
# pmm ships sh and anfs. Every verb runs in the image's directory with what is being built:
#   ANFS_PMM_IMAGE_NAME, _ARCH, _BACKEND, _DISTRO, _USER (the image's user), _DIR (the resource)
#   ANFS_PMM_IMAGE_WORK_DIR         an empty directory for the call's own files; deleted after it
# and run with the guest, as a way to run something in it rather than an ssh session, so the same
# provisioner works wherever the guest is:
#   ANFS_PMM_IMAGE_GUEST_EXEC   a command line that runs its arguments as root in the guest, stdin
#                           passed through (unquoted: $ANFS_PMM_IMAGE_GUEST_EXEC id -u)
#   ANFS_PMM_IMAGE_GUEST_PUSH   a command line that copies a local path to an absolute guest path, as
#                           root: a file, or a directory's contents into that directory
#   ANFS_PMM_IMAGE_GUEST_TRANSPORT   ssh, and with it ANFS_PMM_IMAGE_GUEST_HOST, _PORT, _USER and _KEY,
#                           for a provisioner that brings its own connection
#   ANFS_PMM_IMAGE_FILES        where files/ is in the guest; empty when the image has none
#   ANFS_PMM_IMAGE_SSH_PUBKEY   the image's public key
# The two command lines are scripts pmm writes for the build (guest_ssh, ssh.sh). They hide what
# differs between backends: a qemu guest's user has passwordless sudo, a tart guest's stock
# account needs its password (tart.sh), and a provisioner sees neither.
#
# pmm keeps the order of the steps, pushing files/, the log (_provision) and finalize.

# The provisioner a step file names: its extension. Fails for a file with none
prov_ext() {
  local b
  b=$(basename "$1")
  [[ "$b" == *.* && -n "${b##*.}" ]] && echo "${b##*.}"
}

# Path of provisioner $1: the config directories' (the home's, then the package root's:
# anfs_conf_dirs), then pmm's own
prov_bin() {
  local dir
  anfs_conf_dirs pmm provisioners
  for dir in "${ANFS_CONF_DIRS[@]}" "$ANFS_PMM_LIB_HOME/provisioners"; do
    [[ -f "$dir/$1" && -x "$dir/$1" ]] && { echo "$dir/$1"; return 0; }
  done
  return 1
}

# The provisioner of <step>, as a path; says why not on stderr
prov_for() {
  local ext
  ext=$(prov_ext "$1") || { warn "provision/$(basename "$1") has no extension: a step's provisioner is its extension (10-base.sh)"; return 1; }
  prov_bin "$ext" || { warn "provision/$(basename "$1"): nothing provides .$ext steps: install the package that does"; return 1; }
}

# What is being built, as a provisioner is told: sets PROV_ENV (NAME=value...) and PROV_DIR, the
# image's directory
# Usage: prov_image_env <id> <arch>
prov_image_env() {
  local id="$1" arch="$2" distro user
  distro=$(img_distro "$id" 2>/dev/null) || distro=""
  user=$(img_user "$id" 2>/dev/null) || user=""
  PROV_DIR=$(img_dir "$id")
  PROV_ENV=("ANFS_PMM_IMAGE_NAME=$(img_name "$id")" "ANFS_PMM_IMAGE_ARCH=$arch" "ANFS_PMM_IMAGE_BACKEND=$(img_backend "$id")"
            "ANFS_PMM_IMAGE_DISTRO=$distro" "ANFS_PMM_IMAGE_USER=$user" "ANFS_PMM_IMAGE_DIR=$PROV_DIR")
}

# Call <step>'s provisioner with <verb> (PROV_BIN, when set, is the provisioner: a machine's step
# names its own), as PROV_ENV says, in the image's directory. Its stdin is
# empty: a build reads its list of steps from its own
# Usage: prov_call <verb> <step>
prov_call() {
  local verb="$1" step="$2" bin="${PROV_BIN:-}" work rc=0
  [[ -n "$bin" ]] || bin=$(prov_for "$step") || return 1
  work=$(mktemp -d "${TMPDIR:-/tmp}/pmm-step.XXXXXX")
  ( cd "$PROV_DIR" &&
    env "${PROV_ENV[@]}" ANFS_PMM_IMAGE_WORK_DIR="$work" "$bin" "$verb" "$step" < /dev/null ) || rc=$?
  rm -rf "$work"
  return $rc
}

# Run <step> against the guest (PROV_ENV with the guest's part: guest_ssh); its output prefixed,
# a line at a time (sed would hold it back in blocks from build -v)
# Usage: prov_run <step>
prov_run() {
  local l
  prov_call run "$1" 2>&1 | while IFS= read -r l || [[ -n "$l" ]]; do printf '  | %s\n' "$l"; done
  return "${PIPESTATUS[0]}"
}

# The build key's lines for what <step>'s fingerprint names (PROV_ENV and PROV_DIR are set): the
# sha256 of each file, and for a directory of each file under it with its path there (a link
# there is its target's name, not followed). The names it printed are not in the key, so a file
# it wrote for the purpose may be anywhere. Fails with the reason on stderr, the provisioner's
# own when its fingerprint failed: it names what is not there, or not the step first. This is
# all validate and the build know of a step, so both go through it.
# Usage: key_step <provisioner> <step>
key_step() {
  local bin="$1" s="$2" work out p f first=true rc=0
  work=$(mktemp -d "${TMPDIR:-/tmp}/pmm-step.XXXXXX")
  if out=$(cd "$PROV_DIR" && env "${PROV_ENV[@]}" ANFS_PMM_IMAGE_WORK_DIR="$work" "$bin" fingerprint "$s" < /dev/null); then
    while IFS= read -r p; do
      [[ -n "$p" ]] || continue
      [[ "$p" == /* ]] || p="$PROV_DIR/$p"
      if $first && [[ ! "$p" -ef "$s" ]]; then
        break
      elif [[ -d "$p" ]]; then
        (cd "$p" && find . \( -type f -o -type l \) | LC_ALL=C sort | while IFS= read -r f; do
          if [[ -L "$f" ]]; then echo "$f -> $(readlink "$f")"; else echo "$f $(_sha256 < "$f")"; fi
        done)
      elif [[ -f "$p" ]]; then
        _sha256 < "$p"
      else
        echo "its fingerprint names $p, which is not there" >&2; rc=2; break
      fi
      first=false
    done <<< "$out"
    if $first && [[ $rc -eq 0 ]]; then
      echo "its fingerprint does not name the step first (the .$(prov_ext "$s") provisioner's)" >&2; rc=2
    fi
  else
    rc=2
  fi
  rm -rf "$work"
  return $rc
}

# The build key's lines for <id>'s steps, in order: the step and its provisioner, then what its
# fingerprint names (key_step). The provisioner's own file is not in the key: one whose change is
# another build names itself. Fails, saying why, for a step nothing provides or whose
# fingerprint fails.
# Usage: key_steps <id> <arch>
key_steps() {
  local id="$1" arch="$2" s bin lines err
  prov_image_env "$id" "$arch"
  err=$(mktemp "${TMPDIR:-/tmp}/pmm-step.XXXXXX")
  while IFS= read -r s; do
    bin=$(prov_for "$s") || { rm -f "$err"; return 2; }
    echo "step $(basename "$s") $(prov_ext "$s")"
    if lines=$(key_step "$bin" "$s" 2>"$err"); then
      printf '%s\n' "$lines"
      [[ ! -s "$err" ]] || cat "$err" >&2
    else
      warn "provision/$(basename "$s"): $(paste -sd' ' - < "$err" | grep . || echo "the .$(prov_ext "$s") provisioner's fingerprint failed")"
      rm -f "$err"
      return 2
    fi
  done < <(img_steps "$id")
  rm -f "$err"
  return 0
}

# Run <id>'s own steps in the guest, in name order, after copying its files/ there. PROV_ENV has
# what is being built and the guest (prov_image_env, guest_ssh).
# Usage: provision_steps <id> <log>
provision_steps() {
  local id="$1" log="$2" files="" s
  local -a steps=()
  if [[ -d "$(img_dir "$id")/files" ]]; then
    files=/tmp/pmm-files
    "$GUEST_DIR/push" "$(img_dir "$id")/files" "$files" || die "copying files/ into the guest failed"
  fi
  PROV_ENV+=("ANFS_PMM_IMAGE_FILES=$files")
  mapfile -t steps < <(img_steps "$id")
  for s in "${steps[@]}"; do
    _provision "$log" "$(basename "$s")" prov_run "$s"
  done
}

# --- a machine's steps --------------------------------------------------------------------------
# A machine's provision: is a list of steps, each `<provisioner>: <path>` (`sh: setup.sh`), the
# path from its file's directory (a project's) or its resource's. They run once, after the
# machine's first up (state.yml's provisioned: says when), and again with `pmm apply` or
# `up --provision`: in the running machine, through the same provisioners and contract as an
# image's steps. A provisioner is told what the machine is on (ANFS_PMM_IMAGE_*, ANFS_PMM_IMAGE_DIR being
# the machine's directory), ANFS_PMM_MACHINE_NAME, and ANFS_PMM_MACHINE_SOURCE: the source that defines
# it (lgat for lgat/solana; empty for a local, a project's or a run machine). The anfs provisioner
# installs that source in the guest by default (anfs-j9p7).

# <id>'s steps, one per line: <provisioner> TAB <path as written> TAB <path>. A step that is not
# a one-key map is <error> TAB <what it is>.
mach_steps() {
  local base line prov path re='^\{"([A-Za-z0-9_.-]+)":"([^"\\]*)"\}$'
  base=$(mach_base "$1")
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    if [[ ! "$line" =~ $re ]]; then printf '<error>\t%s\t\n' "$line"; continue; fi
    prov="${BASH_REMATCH[1]}" path="${BASH_REMATCH[2]}"
    if [[ "$path" == /* || -z "$base" ]]; then printf '%s\t%s\t%s\n' "$prov" "$path" "$path"
    else printf '%s\t%s\t%s\n' "$prov" "$path" "$base/${path#./}"
    fi
  done < <(mach_q "$1" '.provision // [] | .[] | to_json(0)' 2>/dev/null || true)
}

# The problems of <id>'s provision:, one per line, for validate
mach_steps_problems() {
  local id="$1" prov path full bin out
  local -A checked=()
  case "$(mach_q "$id" '.provision | tag' 2>/dev/null)" in
    '!!null'|'') return 0 ;;
    '!!seq') ;;
    *) echo "provision: is a list of steps (- sh: setup.sh)"; return 0 ;;
  esac
  while IFS=$'\t' read -r prov path full; do
    if [[ "$prov" == "<error>" ]]; then echo "provision: $path is not a step (<provisioner>: <path>)"; continue; fi
    if ! bin=$(prov_bin "$prov"); then echo "provision: nothing provides $prov steps (a provisioner: \$ANFS_PMM_CONFIG_HOME/provisioners/$prov)"; continue; fi
    [[ -f "$full" ]] || echo "provision: $path is not a file here ($full)"
    [[ -z "${checked[$prov]:-}" ]] || continue
    checked[$prov]=1
    out=$("$bin" check < /dev/null 2>&1) || echo "provision: the $prov provisioner is not ready: $(paste -sd' ' - <<< "$out" | grep . || echo "its check failed")"
  done < <(mach_steps "$id")
}

# Run <id>'s steps in the running machine <name>, in order; record when, once they all succeed.
# Usage: mach_provision <name> <id>
mach_provision() {
  local name="$1" id="$2" r key backend ip image dir log prov path full rc=0 distro
  local -a steps=()
  [[ -n "$id" ]] || die "$name's resource is gone: it has no steps to run"
  mapfile -t steps < <(mach_steps "$id")
  [[ ${#steps[@]} -gt 0 ]] || return 0
  mach_running "$name" || anfs_die_next "pmm up --provision $name" "$name is not running"
  r=$(run_dir "$name")
  key=$(cat "$r/key" 2>/dev/null) || key=""
  [[ -n "$key" ]] || die "$name has no login of pmm's: its steps cannot run"
  backend=$(cat "$r/backend")
  image=$(state_get "$name" .image)
  dir="$r/guest"
  if [[ "$backend" == tart ]]; then
    BOOT_USER=$(state_get "$name" .boot.user) BOOT_PW=$(state_get "$name" .boot.password)
    ip=$(cat "$r/ip")
    _tart_guest "$dir" "$key" "$ip" || die "could not install the askpass helper in $name"
  else
    _PMM_SSH_HOST=$(mach_ssh_host "$name") guest_ssh_qemu "$dir" "$key" "$(cat "$r/port")" "$(state_get "$name" .user)"
  fi
  distro=$( (load_images; i=$(canon "$image") && img_distro "$i") 2>/dev/null) || distro=""
  PROV_DIR=$(mach_base "$id")
  PROV_ENV=("ANFS_PMM_IMAGE_NAME=${image#*/}" "ANFS_PMM_IMAGE_ARCH=$(state_get "$name" .arch)" "ANFS_PMM_IMAGE_BACKEND=$backend"
            "ANFS_PMM_IMAGE_DISTRO=$distro" "ANFS_PMM_IMAGE_USER=$(state_get "$name" .user)" "ANFS_PMM_IMAGE_DIR=$PROV_DIR"
            "ANFS_PMM_IMAGE_FILES=" "ANFS_PMM_MACHINE_NAME=${name##*/}" "ANFS_PMM_MACHINE_SOURCE=$(mach_source_of "$id")"
            "${GUEST_ENV[@]}")
  # the machine's environment: (Compose's), after pmm's own so it cannot hide them
  local e
  while IFS= read -r e; do
    [[ -z "$e" || " ${PROV_ENV[*]%%=*} " == *" ${e%%=*} "* ]] || PROV_ENV+=("$e")
  done < <(mach_env "$id")
  # the names of the machine's own environment:, for a provisioner that passes it on to the guest
  # (sh): it cannot tell them from the host's environment otherwise
  local envnames=""
  while IFS= read -r e; do [[ -z "$e" ]] || envnames+="${envnames:+ }${e%%=*}"; done < <(mach_env "$id")
  PROV_ENV+=("ANFS_PMM_MACHINE_ENV=$envnames")
  log=$(mach_log_dir "$name")
  mkdir -p "$log"
  log="$log/provision.log"
  : > "$log"
  echo "Provisioning $name ($(tilde "$log"))"
  # in a subshell, so that what pmm put in the guest goes whichever way the steps end
  set +e
  (
    set -e
    for s in "${steps[@]}"; do
      IFS=$'\t' read -r prov path full <<< "$s"
      PROV_BIN=$(prov_bin "$prov") || die "provision: nothing provides $prov steps"
      _provision "$log" "$prov: $path" prov_run "$full"
    done
  )
  rc=$?
  set -e
  [[ "$backend" != tart ]] || _tart_guest_close "$key" "$ip" >/dev/null 2>&1 || true
  rm -rf "$dir"
  [[ $rc -eq 0 ]] || return "$rc"
  AT="$(now_iso)" yq -i '.provisioned = strenv(AT)' "$(state_file "$name")"
  echo "Provisioned $name"
}

# `pmm apply [machine...]`: run a running machine's steps again. In a project, none named is
# every machine of its file that has steps.
cmd_apply() {
  local spec
  local -a specs=("$@")
  if [[ ${#specs[@]} -eq 0 ]]; then project_specs "a machine (pmm ps)"; specs=("${PROJECT_SPECS[@]}"); fi
  ! plan_dry || plan_head "$(plan_cmd "$@")"
  for spec in "${specs[@]}"; do
    mach_find "$spec"
    if [[ -z "$M_ID" || -z "$(mach_steps "$M_ID")" ]]; then
      echo "$M_NAME has no provision: steps"
      continue
    fi
    if plan_dry; then
      mach_running "$M_NAME" || anfs_die_next "pmm up --provision $M_NAME" "$M_NAME is not running"
      plan_provision "$M_NAME" "$M_ID"
      continue
    fi
    mach_provision "$M_NAME" "$M_ID"
  done
  ! plan_dry || plan_tail
}
