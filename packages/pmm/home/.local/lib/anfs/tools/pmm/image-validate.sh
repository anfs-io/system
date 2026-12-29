#!/usr/bin/env bash
# pmm library: checking image resources; pmm image validate (cli_validate_image, the validate
# group's: validate.sh's rows). Sourced by ~/.local/bin/pmm; functions only. _v_err and _v_warn,
# and their counters, are validate.sh's.
#
# The ISO rule reads iso's catalog itself (anfs_iso_known, iso_sha256: lib/anfs/iso.sh), as it did:
# asking iso (`iso validate <id>`) instead is a later step of anfs-g2buy. So are the rows that read
# this host, not the image (a provisioner's or an installer's check, a proxmox or tart build's
# host): they are warnings or fails of what a build here needs. A provisioner's or an installer's
# missing or failing check is a fail of a work tree's image and a warn of a tree's (_v_host:
# --staged, --at, the pre-commit hook), so a source's commit never waits on this host's packages.

# The ISO a root image names for <arch>: a release (<id>@<version>) in the catalog, whose entry
# pins its sha256 (releases:, or a fixed entry's checksum)
_validate_iso() {
  local id="$1" arch="$2" iso
  if [[ "$(yq -r ".iso.$arch | tag" "$(img_yml "$id")" 2>/dev/null)" == "!!map" ]]; then
    _v_err "iso.$arch: an inline url and sha256 are gone; name a release in the ISO catalog (iso: {$arch: <id>@<version>}; iso catalog ls, iso catalog create)"
    return 0
  fi
  iso=$(img_iso_id "$id" "$arch")
  if [[ -z "$iso" ]]; then
    _v_err "iso.$arch is missing: an id in the ISO catalog (iso catalog ls)"
  elif ! anfs_iso_known "$iso"; then
    _v_err "iso.$arch: no ISO '$iso' in the catalog (iso catalog ls)"
  elif [[ -z "$(iso_sha256 "$iso" "$arch")" ]]; then
    _v_err "iso.$arch: the catalog pins no sha256 for '$iso' on $arch (a fixed entry's checksum: sha256:<hex>, a product's releases: {<version>: {sha256: {$arch: <hex>}}}; a checksum_url is not enough: the sum is part of the build's key)"
  fi
  return 0
}

# The cloud image a root names for <arch> (cloud_image:): a release in the catalog with a pinned
# sha256, as an ISO is
_validate_cloud() {
  local id="$1" arch="$2" ref
  ref=$(img_cloud_id "$id" "$arch")
  if [[ -z "$ref" ]]; then
    _v_err "cloud_image.$arch is missing: an id in the ISO catalog (iso catalog ls), the distro's cloud qcow2"
  elif ! anfs_iso_known "$ref"; then
    _v_err "cloud_image.$arch: no image '$ref' in the catalog (iso catalog ls)"
  elif [[ -z "$(iso_sha256 "$ref" "$arch")" ]]; then
    _v_err "cloud_image.$arch: the catalog pins no sha256 for '$ref' on $arch (a product's releases: {<version>: {sha256: {$arch: <hex>}}}: the sum is part of the build's key)"
  fi
  return 0
}

# A Proxmox VE root (proxmox.sh): amd64 only; answer.toml's [first-boot] runs pmm's script from
# the ISO (else nothing gives pmm its login); what a build needs on this host, said as warnings
_validate_proxmox() {
  local id="$1" dir a fb
  dir=$(img_dir "$id")
  while IFS= read -r a; do
    [[ "$(arch_norm "$a")" == amd64 ]] || _v_err "arch '$a': pmm builds proxmox for amd64 only"
  done < <(img_list "$id" .arch)
  if [[ -f "$dir/answer.toml" ]]; then
    if ! yq -p toml -o json '.' "$dir/answer.toml" >/dev/null 2>&1; then
      _v_err "answer.toml does not parse as TOML"
    else
      fb=$(yq -p toml -o yaml -r '.["first-boot"].source // ""' "$dir/answer.toml" 2>/dev/null)
      [[ "$fb" == from-iso ]] ||
        _v_err "answer.toml: [first-boot] source = \"from-iso\" is required: it runs pmm's login (the user, its key, sudo) on the installed system"
    fi
  fi
  [[ "$(host_arch)" == amd64 ]] || _v_warn "a proxmox image builds on an amd64 host only (this one is $(host_arch))"
  command -v proxmox-auto-install-assistant >/dev/null || command -v podman >/dev/null || command -v docker >/dev/null ||
    _v_warn "a build needs proxmox-auto-install-assistant (Proxmox's apt repo), or podman or docker to run it in a container"
  return 0
}

# Check one image, saying its problems (_v_err, _v_warn); its scratch files in a temp directory,
# gone after: a validate writes nothing
validate_image() {
  local _vt rc=0
  _vt=$(mktemp -d "${TMPDIR:-/tmp}/pmm-validate.XXXXXX")
  _validate_image "$1" "$_vt" || rc=$?
  rm -rf -- "$_vt"
  return "$rc"
}

_validate_image() {
  local id="$1" vt="$2" dir yml backend from distro arch a f
  dir=$(img_dir "$id")
  yml="$dir/image.yml"
  # yq missing is not the file's fault (anfs-5if9): "does not parse" would say it is
  anfs_require yq "not on PATH: anfs/system installs it with Homebrew; is Homebrew's bin on your PATH?"
  yq -e '.' "$yml" >/dev/null 2>&1 || yq -e 'true' "$yml" >/dev/null 2>&1 || { _v_err "image.yml does not parse"; return; }
  [[ "$(yq -r 'tag' "$yml")" == "!!map" ]] || { _v_err "image.yml is not a map"; return; }

  backend=$(img_backend "$id")
  case "$backend" in qemu|tart) ;; *) _v_err "backend '$backend' (qemu or tart)"; return ;; esac

  from=$(img_get "$id" .from)
  if [[ -n "$from" ]]; then
    img_chain "$id" >/dev/null 2>"$vt/chain.err" || { _v_err "$(cat "$vt/chain.err")"; return; }
    for f in distro iso cloud_image base arch vars user installer; do
      [[ "$(yq -r "has(\"$f\")" "$yml")" != true ]] || _v_warn "$f: is ignored on a from: image (its root's applies)"
    done
    [[ "$(img_backend "$(img_root "$id")")" == "$backend" ]] || _v_err "backend $backend differs from its root's"
    # its build would boot its parent's over ssh, and an installer image has no login of pmm's
    [[ -z "$(img_installer "$id")" ]] ||
      _v_err "from: $(img_root "$id") is installed by the $(img_installer "$id") installer and has no pmm login: nothing can be built on it"
  else
    distro=$(img_get "$id" .distro)
    # the name reaches a root shell in the guest as it is (~<user>): an account's name only
    [[ "$(yq -r 'has("installer")' "$yml")" == true || "$(img_user "$id")" =~ ^[a-z_][a-z0-9_-]*$ ]] || _v_err "user.name '$(img_user "$id")' is not an account's name (a letter or _, then letters, digits, _ and -)"
    while IFS= read -r a; do
      case "$(arch_norm "$a")" in arm64|amd64) ;; *) _v_err "arch '$a' (arm64 or amd64)" ;; esac
    done < <(img_list "$id" .arch)
    if [[ "$backend" == qemu && "$(yq -r 'has("installer")' "$yml")" == true ]]; then
      # installed by a kind of its own (install.sh)
      _validate_installer "$id"
    elif [[ "$backend" == qemu && "$(yq -r 'has("cloud_image")' "$yml")" == true ]]; then
      # a distro's cloud image: no installer, no answer file; cloud-init and a seed at first boot
      [[ -n "$distro" ]] || _v_err "distro: is required (debian, fedora: what the cloud image is)"
      [[ "$(yq -r 'has("iso")' "$yml")" != true ]] || _v_err "iso: and cloud_image: are two kinds of root: one of them"
      [[ "$(yq -r '.cloud_image | tag' "$yml")" == "!!map" ]] || _v_err "cloud_image: is a map of arch to a release in the catalog ({arm64: <id>@<version>})"
      while IFS= read -r arch; do
        _validate_cloud "$id" "$arch"
      done < <(img_arches "$id")
      for f in preseed.cfg kickstart.ks answer.toml; do
        [[ ! -f "$dir/$f" ]] || _v_warn "$f is ignored: a cloud image is not installed (cloud_image:)"
      done
      [[ "$(yq -r 'has("vars")' "$yml")" != true ]] || _v_warn "vars: are an answer file's, and a cloud image has none"
    elif [[ "$backend" == qemu ]]; then
      case "$distro" in
        debian|fedora) ;;
        proxmox) _validate_proxmox "$id" ;;
        "") _v_err "distro: is required (debian, fedora or proxmox)" ;;
        *) _v_err "distro '$distro' has no installer (debian, fedora or proxmox)" ;;
      esac
      while IFS= read -r arch; do
        _validate_iso "$id" "$arch"
      done < <(img_arches "$id")
      if f=$(answer_name "$distro"); then
        if [[ ! -f "$dir/$f" ]]; then
          _v_err "no answer file: a $distro image installs with its own $f (pmm image create --copy copies a shipped image's)"
        else
          local pub="$vt/validate.pub"
          echo "ssh-ed25519 AAAA validate" > "$pub"
          tpl_load "$id" "$(img_arches "$id" | head -n1)" "$pub"
          render "$dir/$f" > /dev/null 2>"$vt/render.err" ||
            _v_err "$(sed 's/^pmm: //' "$vt/render.err") (image.yml's vars: sets none of that name)"
        fi
      fi
    else
      [[ "$distro" == macos || -z "$distro" ]] || _v_err "distro '$distro': the tart backend builds macos"
      [[ "$(yq -r 'has("installer")' "$yml")" != true ]] || _v_err "installer: is the qemu backend's (an ISO installed by a kind)"
      [[ -n "$(img_get "$id" .base)" ]] || _v_err "base: is required for a tart image (an OCI image)"
      [[ "$(host_os)" == darwin && "$(host_arch)" == arm64 ]] || _v_warn "tart images build only on Apple silicon macOS"
    fi
  fi

  [[ -z "$from" ]] || for f in preseed.cfg kickstart.ks answer.toml; do
    [[ ! -f "$dir/$f" ]] || _v_warn "$f is ignored on a from: image (its root's installed it)"
  done
  # Every file in provision/ is a step, and something has to run it: its provisioner is there,
  # has what it needs on this host (check), and can say what the step depends on (fingerprint),
  # all of which is there
  local ext bin out seen=" "
  prov_image_env "$id" "$(img_arches "$id" 2>/dev/null | head -n1)"
  for f in "$dir"/provision/*; do
    [[ -f "$f" ]] || continue   # a directory is not a step: a provisioner's own tree may be one
    [[ -z "$from" && -n "$(img_installer "$id")" ]] && break   # refused above (_validate_installer)
    ext=$(prov_ext "$f") || { _v_err "provision/$(basename "$f") has no extension: a step's provisioner is its extension (10-base.sh)"; continue; }
    bin=$(prov_bin "$ext") || { _v_host "provision/$(basename "$f"): nothing provides .$ext steps: install the package that does"; continue; }
    [[ -s "$f" ]] || _v_warn "provision/$(basename "$f") is empty"
    if [[ "$seen" != *" $ext "* ]]; then
      seen+="$ext "
      out=$(prov_call check "$f" 2>&1) && [[ -z "$out" ]] || { _v_host ".$ext steps: ${out:-its check failed}"; continue; }
    fi
    # as the build key reads it: what it names is there too
    out=$(key_step "$bin" "$f" 2>&1 >/dev/null) || _v_err "provision/$(basename "$f"): $(paste -sd' ' - <<< "${out:-its fingerprint failed}")"
  done
  # What the image directory used to be: said, not silently ignored
  [[ ! -d "$dir/scripts" ]] || _v_err "scripts/ is never run: the steps are in provision/ now"
  [[ "$(yq -r 'has("scripts")' "$yml")" != true ]] || _v_err "scripts: is gone: an image runs its own provision/ and nothing else"
  for f in cpus memory disk; do
    [[ -z "$(img_get "$id" ".$f")" ]] || _v_err "$f: is build.$f now (build: {cpus, memory, disk}: what the build runs with)"
  done
  # build: what the build runs with. A key nothing reads, or a value qemu or tart would choke on
  # mid-build, is said here
  if [[ "$(yq -r 'has("build")' "$yml")" == true ]]; then
    if [[ "$(yq -r '.build | tag' "$yml")" != "!!map" ]]; then
      _v_err "build: is a map (build: {cpus, memory, disk})"
    else
      while IFS='=' read -r f a; do
        case "$f" in
          cpus)   [[ "$a" =~ ^[1-9][0-9]*$ ]] || _v_err "build.cpus '$a' is not a number" ;;
          memory) [[ "$a" =~ ^[1-9][0-9]*$ ]] || _v_err "build.memory '$a' is not a number of MB (4096)" ;;
          disk)   if [[ "$backend" == tart ]]; then [[ "$a" =~ ^[1-9][0-9]*G$ ]] || _v_err "build.disk '$a' is not a size in G (80G)"
                  else [[ "$a" =~ ^[1-9][0-9]*[MG]$ ]] || _v_err "build.disk '$a' is not a size (20G)"
                  fi ;;
          *)      _v_err "build.$f is not a setting (cpus, memory, disk)" ;;
        esac
      done < <(yq -r '.build | to_entries | .[] | .key + "=" + (.value | tostring)' "$yml")
    fi
  fi
  [[ "$(yq -r '.machine | has("profile")' "$yml" 2>/dev/null)" != true ]] || _v_err "machine.profile: is now machine.size (a named size: machines/sizes.yml)"
  [[ "$(yq -r 'has("anfs")' "$yml")" != true ]] || _v_err "anfs: is gone: a step holds it now (provision/50-toolkit.anfs, with the same keys)"
  return 0
}

# One image's rows. Usage: _pmm_v_image <id>
_pmm_v_image() {
  _v_begin "${_pmm_v_dir[$1]:-$1}" image "$(img_dir "$1" 2>/dev/null)/image.yml"
  validate_image "$1" || true
  _v_end
}

# image build's, image new's: image <id> in this process (the images' catalog loaded), the rows not
# ok on stderr; 1 on a fail
validate_image_quiet() {
  _pmm_v_lib
  _ANFS_V_ROWS=() _ANFS_V_N=()
  _pmm_v_image "$1"
  _pmm_v_said "image validate"
  (( ${_ANFS_V_N[fail]:-0} == 0 ))
}

# `pmm image validate [image|DIR...]`: those named, or every one; the images' catalog loaded for
# it (a git hook runs each kind in one process: machine validate loads the machines' again)
cli_validate_image() {
  local spec id
  local -a ids=() dirs=()
  [[ "${_ANFS_SRC_KIND:-}" == images ]] || load_images
  for spec in "$@"; do ! pmm_v_is_path "$spec" || dirs+=("${spec/#\~/$HOME}"); done
  (( ${#dirs[@]} == 0 )) || pmm_v_dirs image.yml "${dirs[@]}"
  if [[ $# -eq 0 ]]; then
    while IFS= read -r id; do ids+=("$id"); done < <(effective_ids)
  else
    for spec in "$@"; do
      if pmm_v_is_path "$spec"; then id="${REPLY_IDS[0]}"; REPLY_IDS=("${REPLY_IDS[@]:1}")
      else id=$(img_canon_or_die "$spec")
      fi
      ids+=("$id")
    done
  fi
  for id in "${ids[@]}"; do _pmm_v_image "$id"; done
  return 0
}
