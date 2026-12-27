#!/usr/bin/env bash
# pmm library: what has been built — each build's meta.yml; the image list, show (with what a
# build reads), remove and prune commands, and what is on a build. Sourced by ~/.local/bin/pmm;
# functions only.
#
# There is no central registry file: $PMM_IMAGE_BUILDS/<org>/<name>/<arch>/meta.yml describes the
# current build of one image for one arch, next to its disk (<key>.qcow2) and UEFI vars. Older
# disks stay until `pmm image prune`, since another image's build, or a machine, may be an
# overlay on them.
#
# A name is one image, and one meta.yml. A resource a higher-priority source shadows can still
# be built: it is what an image whose from: is its own name is built on (user/debian-13 on
# anfs/debian-13). Its record is meta@<source>.yml in its own organisation's directory, its disk
# beside it, so the two builds do not replace each other. img_bname is the name such a record is
# asked for by, and what meta_dir, meta_file and everything over them take. It is a record's name
# only: the image is still <name>, in a machine's state.yml and to holders_of.
#
# Which record a resource has therefore changes when a higher source starts or stops defining
# the name. Its build does not: a disk is found by its key (build_one), and build_adopt gives the
# resource's record what the other one said about it.

img_bname() {
  local name
  name=$(img_name "$1")
  if [[ "$(canon "$name" 2>/dev/null)" == "$1" ]]; then echo "$name"; else echo "$name@$(img_src "$1")"; fi
}
meta_dir()  { echo "$(img_build_dir "$1")/$2"; }

# A record's builds' directory, by its definition (the paths register's image, anfs-384f5):
# $PMM_IMAGE_BUILDS/<org>/<name>, <org> the definition's: a record <name>@<org>'s, that one; a
# name's, the resource it reaches (a local resource's: this host's own organisation, pmm_org).
# A name whose organisation has no build yet keeps one of the name's that is its resource's, or,
# with no directory there at all, one whose resource no source defines any more (a source's
# relocation: the build is still the name's). Every arch's build in it, and the root image's key (.key/)
# Usage: img_build_dir <name>[@<org>]
img_build_dir() {
  local b="$1" name="${1%@*}" org="" d id="" did want
  if [[ "$b" == *@* ]]; then org="${b#*@}"
  else
    id=$(canon "$name" 2>/dev/null) || id=""
    [[ "$id" != */* ]] || org="${id%%/*}"
  fi
  [[ -n "$org" && "$org" != "$PMM_LOCAL_SOURCE" ]] || { pmm_org; org="$REPLY"; }
  want="$PMM_IMAGE_BUILDS/$org/$name"
  if [[ "$b" != *@* ]] && ! compgen -G "$want/*/meta.yml" >/dev/null; then
    for d in "$PMM_IMAGE_BUILDS"/*/"$name"/*/meta.yml; do
      [[ -f "$d" ]] || continue
      did=$(yq -r '.id // ""' "$d" 2>/dev/null) || did=""
      if [[ -n "$id" && "$did" == "$id" ]] || { [[ ! -d "$want" ]] && ! anfs_dir "$did" >/dev/null 2>&1; }; then
        echo "${d%/*/meta.yml}"; return 0
      fi
    done
  fi
  echo "$want"
}

# An image's build directories there are (one per definition's organisation), one a line
# Usage: img_build_dirs <name>
img_build_dirs() {
  local d
  for d in "$PMM_IMAGE_BUILDS"/*/"$1"; do [[ -d "$d" ]] && printf '%s\n' "$d"; done
  return 0
}

# The root image <id>'s ssh key directory: beside its builds
# Usage: img_key_dir <id>
img_key_dir() {
  local org="${1%%/*}"
  [[ "$1" == */* && "$org" != "$PMM_LOCAL_SOURCE" ]] || { pmm_org; org="$REPLY"; }
  echo "$PMM_IMAGE_BUILDS/$org/$(img_name "$1")/.key"
}
meta_file() {
  local m=meta.yml
  [[ "$1" != *@* ]] || m="meta@${1#*@}.yml"
  echo "$(meta_dir "$1" "$2")/$m"
}

# A value from a build's meta.yml, or nothing
# Usage: meta_get <name> <arch> <yq path>
meta_get() {
  local f
  f=$(meta_file "$1" "$2")
  [[ -f "$f" ]] || return 0
  yq -r "($3) | select(. != null)" "$f" 2>/dev/null || true
}

# The current build's disk for <name> <arch>; fails when there is none
build_disk() {
  local key d
  key=$(meta_get "$1" "$2" .cache_key)
  d="$(meta_dir "$1" "$2")/$key.qcow2"
  [[ -n "$key" && -f "$d" ]] && echo "$d"
}

# True when the build <key> of <name> <arch> exists: a qcow2, or for tart a VM in tart's store
build_present() {
  case "$4" in
    tart) tart_exists "$(tart_vm_build "${1%@*}" "$3")" ;;
    *) [[ -f "$(meta_dir "$1" "$2")/$3.qcow2" ]] ;;
  esac
}

# The current build of <name> for <arch>, with what a machine made from it needs. Sets B_NAME
# (the image's name: never the record's, <name>@<source>), B_ID (the resource it was built from), B_BACKEND, B_KEY, B_DISK (a tart build: its VM's name),
# B_USER, B_AT, B_TESTED (true|false), and from the root image's resource, when it is still
# there, B_SSHKEY, B_BOOT_USER and B_BOOT_PW (tart: the stock image's account). Fails when there
# is no build, or its disk is gone.
build_read() {
  local name="$1" arch="$2" f tested root
  B_NAME="${name%@*}" B_ID="" B_BACKEND="" B_KEY="" B_DISK="" B_USER="" B_AT="" B_TESTED=false
  B_SSHKEY="" B_BOOT_USER="" B_BOOT_PW=""
  f=$(meta_file "$name" "$arch")
  [[ -f "$f" ]] || return 1
  IFS='|' read -r B_ID B_BACKEND B_KEY B_DISK B_USER B_AT tested < <(
    yq -r '[.id, .backend, .cache_key, .disk, .user, .built_at // "", .tested_key // ""] | join("|")' "$f" 2>/dev/null) || return 1
  [[ -n "$B_KEY" ]] || return 1
  if [[ "$B_BACKEND" == tart ]]; then
    tart_exists "$B_DISK" || return 1
  else
    B_DISK="$(dirname "$f")/$B_KEY.qcow2"
    [[ -f "$B_DISK" ]] || return 1
  fi
  [[ "$tested" != "$B_KEY" ]] || B_TESTED=true
  if root=$(img_root "$B_ID" 2>/dev/null) && [[ -n "$root" && -f "$(img_yml "$root")" ]]; then
    # an installer image has none: pmm has no login in it (install.sh)
    [[ -n "$(img_get "$root" .installer)" ]] || B_SSHKEY="$(img_key_dir "$root")/id_ed25519"
    [[ "$B_BACKEND" != tart ]] || { _tart_boot "$B_ID"; B_BOOT_USER="$BOOT_USER" B_BOOT_PW="$BOOT_PW"; }
  fi
  return 0
}

# Record a finished build
# Usage: meta_write_build <id> <arch> <key> <parent id|"">
meta_write_build() {
  local id="$1" arch="$2" key="$3" parent="$4" name pdisk="" pkey=""
  name=$(img_bname "$id")
  if [[ -n "$parent" ]]; then
    pdisk=$(build_disk "$(img_bname "$parent")" "$arch")
    pkey=$(meta_get "$(img_bname "$parent")" "$arch" .cache_key)
  fi
  ID="$id" NAME="$(img_name "$id")" ARCH="$arch" KEY="$key" BACKEND="$(img_backend "$id")" \
  PARENT="$parent" PKEY="$pkey" PDISK="$pdisk" USER_="$(img_user "$id")" AT="$(now_iso)" \
  ISO="$( [[ -z "$parent" && "$(img_backend "$id")" == qemu ]] && ! img_cloud "$id" && img_iso_id "$id" "$arch")" \
  CLOUD="$( [[ -z "$parent" ]] && img_cloud "$id" && img_cloud_id "$id" "$arch")" \
    yq -n '.id = strenv(ID) | .name = strenv(NAME) | .arch = strenv(ARCH) | .backend = strenv(BACKEND)
           | .cache_key = strenv(KEY) | .disk = strenv(KEY) + ".qcow2" | .user = strenv(USER_)
           | .built_at = strenv(AT)
           | .parent = (strenv(PARENT) | select(. != "") | {"id": ., "cache_key": strenv(PKEY), "disk": strenv(PDISK)})
           | .iso = (strenv(ISO) | select(. != ""))
           | .cloud_image = (strenv(CLOUD) | select(. != ""))
           | .tested_key = null | .exports = []' > "$(meta_file "$name" "$arch").tmp"
  mv "$(meta_file "$name" "$arch").tmp" "$(meta_file "$name" "$arch")"
  _meta_settle "$id" "$arch"
}

# Which record is a resource's changes when a higher source starts or stops defining the name
# (img_bname). Once <id> has the name's own record, the one it had while it was shadowed goes.
_meta_settle() {
  local name f
  name=$(img_bname "$1")
  if [[ "$name" != *@* ]]; then rm -f "$(meta_file "$name@$(img_src "$1")" "$2")"; return 0; fi
  # shadowed: the name's record it had in its own organisation's directory is this one now
  f="$(meta_dir "$name" "$2")/meta.yml"
  [[ ! -f "$f" || "$(yq -r '.id // ""' "$f" 2>/dev/null)" != "$1" ]] || rm -f "$f"
}

# Record <id>'s build <key> when it is there and <id>'s record does not say so: the name's other
# record has it (a higher source began, or stopped, defining the name), the resource moved to
# another source, or it is an earlier build the resource is back at. Never built again: machines
# and other images' builds are overlays on that disk. The record that names the key is taken
# whole (when it was built, tested, its exports); with none, a new one is written.
# Usage: build_adopt <id> <arch> <key> <parent id|"">
build_adopt() {
  local id="$1" arch="$2" key="$3" parent="$4" name f to
  name=$(img_bname "$id")
  to=$(meta_file "$name" "$arch")
  for f in "$(meta_dir "$name" "$arch")"/meta*.yml; do
    [[ -f "$f" && "$(yq -r '.cache_key // ""' "$f" 2>/dev/null)" == "$key" ]] || continue
    ID="$id" yq '.id = strenv(ID)' "$f" > "$to.tmp"
    mv "$to.tmp" "$to"
    _meta_settle "$id" "$arch"
    return 0
  done
  meta_write_build "$id" "$arch" "$key" "$parent"
  [[ "$(img_backend "$id")" != tart ]] || meta_set "$name" "$arch" '.disk = strenv(v)' "$(tart_vm_build "$(img_name "$id")" "$key")"
}

# Set one field of a build's meta.yml: meta_set <name> <arch> <yq assignment using $v> <value>
meta_set() {
  local f
  f=$(meta_file "$1" "$2")
  v="$4" yq -i "$3" "$f"
}

# Every built image name (that has a meta.yml for some arch)
built_names() {
  local d
  for d in "$PMM_IMAGE_BUILDS"/*/*/; do
    ls "$d"*/meta*.yml >/dev/null 2>&1 && basename "$d"
  done | awk '!seen[$0]++'
  return 0
}

# Builds (name/arch) whose meta.yml names <disk> as their parent disk
dependents_of_disk() {
  local f
  for f in "$PMM_IMAGE_BUILDS"/*/*/*/meta*.yml; do
    [[ -f "$f" ]] || continue
    [[ "$(yq -r '.parent.disk // ""' "$f")" == "$1" ]] && echo "$(yq -r .name "$f")/$(yq -r .arch "$f")"
  done
  return 0
}

# What is on <name> <arch>'s builds (on the build <key>, when one is given), one per line: each
# qemu machine whose disk is an overlay on one, as <machine>, and each of their snapshots, as
# <machine>@<snapshot>. Nothing records this: it is read from the machines' and the snapshots'
# own state.yml whenever it is asked, so it cannot disagree with them. A tart machine is a clone
# and is on nothing.
holders_of() {
  local name="$1" arch="$2" key="${3:-}" f image a k backend
  local -a files=()
  # a project's machine is a level deeper (<project>/<name>), and so are its snapshots
  while IFS= read -r f; do files+=("$f"); done < <(mach_state_files; snap_state_files)
  [[ ${#files[@]} -gt 0 ]] || return 0
  while IFS='|' read -r f image a k backend; do
    [[ "$backend" == qemu && -n "$k" && "${image#*/}" == "$name" && "$a" == "$arch" ]] || continue
    [[ -z "$key" || "$k" == "$key" ]] || continue
    f="${f%/state.yml}"
    case "$f" in
      */snapshots/*) echo "$(mach_dir_name "${f%/snapshots/*}")@${f##*/}" ;;
      *) mach_dir_name "$f" ;;
    esac
  done < <(yq -r '[filename, .image // "", .arch // "", .key // "", .backend // ""] | join("|")' "${files[@]}" 2>/dev/null) |
    LC_ALL=C sort -u
  return 0
}

# built | stale for <id>'s <arch> build, which is B_KEY, built from B_ID (build_read): stale when
# the resource has changed since, or another source's resource of the name is what was built
_build_state() {
  if [[ "$B_ID" == "$1" ]] && build_is_current "$1" "$2" "$B_KEY"; then echo built
  else echo stale
  fi
}

# True when the build <key> is what <id>'s resource makes for <arch> now: its build key is
# <key>, or <key> was imported (image import) for the resource key <id> has now
build_is_current() {
  local current
  if current=$(build_key "$1" "$2" 2>/dev/null) && [[ "$current" == "$3" ]]; then return 0; fi
  [[ "$(meta_get "$(img_bname "$1")" "$2" .cache_key)" == "$3" ]] && build_imported_current "$1" "$2"
}

# True when <id>'s current <arch> build was imported, is there, and its resource key is the one
# <id> has now: then it is current though its parents are not built here
build_imported_current() {
  local name ik key current
  name=$(img_bname "$1")
  ik=$(meta_get "$name" "$2" .imported.resource_key)
  [[ -n "$ik" && "$(meta_get "$name" "$2" .id)" == "$1" ]] || return 1
  key=$(meta_get "$name" "$2" .cache_key)
  [[ -n "$key" && -f "$(meta_dir "$name" "$2")/$key.qcow2" ]] || return 1
  current=$(def_key "$1" "$2" 2>/dev/null) && [[ "$current" == "$ik" ]]
}

# `pmm image list [pattern...]`: every image, one row per built arch, IMAGE (source/name) first.
# STATUS: built, stale (the resource changed since the build), unbuilt, shadowed (a
# higher-priority source defines the name). An unbuilt or shadowed image is one row with no arch.
# A build whose resource is gone is listed by its plain name, as stale. The columns are the
# command's declaration (cli_cmd --table), and so are the patterns and filters (a pattern with no
# / matches the name: debian-13 is anfs/debian-13). Read with --json (lib/anfs/table.sh); the keys
# are the interface.
cmd_image_list() {
  local id name arch f n
  local -a ids=()
  local -A seen=()
  while IFS= read -r id; do ids+=("$id"); done < <(all_ids)
  if [[ ${#ids[@]} -eq 0 && -z "$(built_names)" ]]; then
    echo "No images found; add one with: anfs organization create <name> [<origin>], or anfs source create <org>/<label> [<origin>]" >&2
    ! anfs_json_on || echo '[]'
    return 0
  fi

  _image_row() {  # <source> <state>: the build in B_*
    anfs_row "$B_NAME" "${1:+$1/}$B_NAME" "$2" "$arch" "$B_AT" "$(holders_of "$B_NAME" "$arch" "$B_KEY" | paste -sd' ' -)" \
      "$B_KEY" "$B_DISK" "$B_BACKEND" "$B_USER" "$B_SSHKEY" "$B_TESTED"
  }
  {
    for id in ${ids[@]+"${ids[@]}"}; do
      name=$(img_name "$id")
      if [[ "$(canon "$name")" != "$id" ]]; then
        anfs_row "$name" "$id" shadowed "" "" "" "" "" "$(img_backend "$id")" "" "" ""
        continue
      fi
      seen[$name]=1
      n=0
      for arch in arm64 amd64; do
        build_read "$name" "$arch" || continue
        _image_row "$(img_src "$id")" "$(_build_state "$id" "$arch")"
        n=$((n + 1))
      done
      [[ $n -gt 0 ]] || anfs_row "$name" "$id" unbuilt "" "" "" "" "" "$(img_backend "$id")" "$(img_user "$id" 2>/dev/null || true)" "" ""
    done
    for f in "$PMM_IMAGE_BUILDS"/*/*/*/meta.yml; do
      [[ -f "$f" ]] || continue
      arch=$(basename "$(dirname "$f")") name=$(basename "$(dirname "$(dirname "$f")")")
      [[ -z "${seen[$name]:-}" ]] || continue
      build_read "$name" "$arch" || continue
      _image_row "" stale
    done
  } | anfs_sorted | anfs_table
}

# What a build of <id> reads, one record per line, fields joined by $ANFS_US. `image show` prints
# them and gives them as --json, so the two cannot differ:
#   answer <file>                    the root's answer file (qemu), there or not
#   var <name> <value> <base64>      the root's vars:; <value> has \n for a newline, to be one line
#   iso <arch> <id> <file> <state>   the ISO each arch installs from: present | missing | unknown
#   cloud <arch> <id> <file> <state> the cloud image each arch starts from (cloud_image:), the same
#   base <oci image>                 tart
#   step <label> <image> <file> <provisioner>   the provision steps, the root's first; then
#                                    finalize, pmm's (no image; qemu)
#   test <file>                      test.sh: the image's, or the nearest up its chain
#   logs <dir>                       where a build's logs go, for the arch this host builds
_image_plan() {
  local id="$1" root cid f arch iso file state line i
  local -a chain=()
  mapfile -t chain < <(img_chain "$id" 2>/dev/null)
  [[ ${#chain[@]} -gt 0 ]] || chain=("$id")
  root="${chain[-1]}"
  if [[ "$(img_backend "$root")" == tart ]]; then
    anfs_row base "$(img_get "$root" .base)"
  else
    f=$(img_answer_file "$id") && anfs_row answer "$f"
    f=$(img_installer "$id")
    [[ -z "$f" ]] || anfs_row installer "$f" "$(inst_bin "$f" || true)"
    while IFS= read -r line; do
      [[ "$line" == *=* ]] || continue
      file=$(var_value "$line")
      anfs_row var "${line%%=*}" "${file//$'\n'/\\n}" "${line#*=}"
    done < <(img_vars "$id")
    local kind=iso
    ! img_cloud "$root" || kind=cloud
    while IFS= read -r arch; do
      if [[ "$kind" == cloud ]]; then iso=$(img_cloud_id "$id" "$arch"); else iso=$(img_iso_id "$id" "$arch"); fi
      file="" state=unknown
      if [[ -n "$iso" ]] && anfs_iso_known "$iso" && file=$(anfs_iso_file --offline --arch "$arch" "$iso" 2>/dev/null); then
        [[ -f "$file" ]] && state=present || state=missing
      fi
      anfs_row "$kind" "$arch" "$iso" "$file" "$state"
    done < <(img_arches "$id")
  fi
  for (( i = ${#chain[@]} - 1; i >= 0; i-- )); do
    cid="${chain[$i]}"
    while IFS= read -r f; do anfs_row step "$(basename "$f")" "$cid" "$f" "$(prov_ext "$f" || true)"; done < <(img_steps "$cid")
  done
  # a tart build ends with a reboot instead (tart_build); an installer image's with its install
  [[ "$(img_backend "$root")" == tart || -n "$(img_installer "$id")" ]] || anfs_row step finalize "" "$(img_finalize)" sh
  f=$(img_test_script "$id" 2>/dev/null) || f=""
  [[ -z "$f" ]] || anfs_row test "$f"
  arch=$(host_arch)
  grep -qx "$arch" <<< "$(img_arches "$id")" || arch=$(img_arches "$id" | head -n1)
  anfs_row logs "$PMM_STATE_HOME/logs/$(img_bname "$id")-$arch/"
}

# `pmm image show <image>` (lib/anfs/detail.sh): the resource, everything a build of it reads,
# then its builds. --json is _image_show_json's object (its keys are read: pmm's e2e reads
# .provision[]), from the same plan records: --detail-json records
_pmm_image_build_keys() {
  local a
  for a in arm64 amd64; do
    printf ' build_%s{}:Build_%s build_%s.key build_%s.built build_%s.vm build_%s.disk build_%s.tested build_%s.parent build_%s.held[]:Held_by build_%s.imported build_%s.stale' \
      "$a" "$a" "$a" "$a" "$a" "$a" "$a" "$a" "$a" "$a" "$a"
  done
}
PMM_IMAGE_SHOW_DETAIL="image:Name resource backend distro user answer installer base test logs from[] arch[] \
vars[] isos[]:ISOs cloud_images[]:Cloud_images provision[]$(_pmm_image_build_keys)"
! declare -F anfs_detail_declare >/dev/null || anfs_detail_declare "image show" "$PMM_IMAGE_SHOW_DETAIL" records

cmd_image_show() {
  local id name bname arch f key held current plan kind a b c d w=16 hastest=false
  local -a items=()
  id=$(img_canon_or_die "$1")
  name=$(img_name "$id") bname=$(img_bname "$id")
  plan=$(_image_plan "$id")
  if anfs_json_on; then _image_show_json "$id" "$plan"; return; fi
  anfs_field image "$id"
  anfs_field resource "$(img_dir "$id")"
  anfs_field backend "$(img_backend "$id")"
  anfs_field distro "$(img_distro "$id")"
  anfs_field user "$(img_user "$id")"
  grep -q "^test$ANFS_US" <<< "$plan" && hastest=true
  while IFS="$ANFS_US" read -r kind a b c d; do
    case "$kind" in
      answer) anfs_field answer "$a" "$([[ -f "$a" ]] || echo missing)" ;;
      installer) anfs_field installer "$a" "$(if [[ -n "$b" ]]; then tilde "$b"; else echo "nothing provides it"; fi)" ;;
      base)   anfs_field base "$a" ;;
      test)   anfs_field test "$a" ;;
      logs)   $hastest || anfs_field --text "(none: image test has nothing to run)" test ""
              anfs_field logs "$a" ;;
    esac
  done <<< "$plan"
  mapfile -t items < <(img_chain "$id" 2>/dev/null | tail -n +2)
  anfs_items from ${items[@]+"${items[@]}"}
  mapfile -t items < <(img_arches "$id")
  anfs_items arch ${items[@]+"${items[@]}"}
  # the steps' paths line up after the longest name
  while IFS="$ANFS_US" read -r kind a b; do
    [[ "$kind" != step || ${#a} -le $w ]] || w=${#a}
  done <<< "$plan"
  while IFS="$ANFS_US" read -r kind a b c d; do
    case "$kind" in
      var) anfs_entry vars "$a=$b" ;;
      iso) anfs_entry --text "$a: ${b:-(none)}" isos "$a" \
             "$([[ -z "$c" ]] || echo "$(tilde "$c"), $d")$([[ -z "$b" || "$d" != unknown ]] || echo "not in the catalog")" ;;
      cloud) anfs_entry --text "$a: ${b:-(none)}" cloud_images "$a" \
             "$([[ -z "$c" ]] || echo "$(tilde "$c"), $d")$([[ -z "$b" || "$d" != unknown ]] || echo "not in the catalog")" ;;
    esac
  done <<< "$plan"
  while IFS="$ANFS_US" read -r kind a b c d; do
    [[ "$kind" == step ]] || continue
    if [[ -z "$b" ]]; then
      anfs_entry --text "$(printf '%-*s (pmm) %s' "$w" "$a" "$(tilde "$c")")" provision "$a"
    else
      anfs_entry --text "$(printf '%-*s %s' "$w" "$a" "$(tilde "$c")")" provision "$a" \
        "$([[ -z "$d" ]] || prov_bin "$d" >/dev/null || echo "nothing provides .$d steps")"
    fi
  done <<< "$plan"
  for arch in arm64 amd64; do
    f=$(meta_file "$bname" "$arch")
    [[ -f "$f" ]] || continue
    key=$(meta_get "$bname" "$arch" .cache_key)
    anfs_group "build_$arch"
    a=$(meta_get "$bname" "$arch" .id)
    anfs_field key "$key" "$([[ "$a" == "$id" ]] || echo "built from $a")"
    anfs_field built "$(meta_get "$bname" "$arch" .built_at)"
    if [[ "$(meta_get "$bname" "$arch" .backend)" == tart ]]; then
      anfs_field vm "$(meta_get "$bname" "$arch" .disk)" tart
    else
      anfs_field disk "$(meta_dir "$bname" "$arch")/$key.qcow2" "$(file_size "$(meta_dir "$bname" "$arch")/$key.qcow2")"
    fi
    [[ "$(meta_get "$bname" "$arch" .tested_key)" == "$key" ]] && anfs_field tested yes || anfs_field tested no
    a=$(meta_get "$bname" "$arch" .parent.id)
    [[ -z "$a" ]] || anfs_field parent "$a" "$(meta_get "$bname" "$arch" .parent.cache_key)"
    mapfile -t items < <(holders_of "$name" "$arch")
    anfs_items held ${items[@]+"${items[@]}"}
    a=$(meta_get "$bname" "$arch" .imported.at)
    [[ -z "$a" ]] || anfs_field imported "$a" "$(meta_get "$bname" "$arch" .imported.from)"
    if ! build_is_current "$id" "$arch" "$key"; then
      anfs_field stale "the resource changed since (pmm image build $name)"
    fi
    anfs_group_end
  done
  anfs_detail
}

# The same as one JSON object. Values are strings, null for what is not there; lists are lists
_image_show_json() {
  local id="$1" plan="$2" name arch kind a b c d sep h
  local answer=null installer=null base=null test=null logs=null vars="" isos="" clouds="" steps="" builds="" chain="" arches=""
  _js() { if [[ -n "$1" ]]; then _anfs_json_str "$1"; else printf 'null'; fi; }
  name=$(img_name "$id")
  while IFS="$ANFS_US" read -r kind a b c d; do
    case "$kind" in
      answer) answer=$(_js "$a") ;;
      installer) installer="{\"kind\":$(_js "$a"),\"file\":$(_js "$b")}" ;;
      base)   base=$(_js "$a") ;;
      test)   test=$(_js "$a") ;;
      logs)   logs=$(_js "$a") ;;
      var)    vars+="${vars:+,}$(_anfs_json_str "$a"):$(_anfs_json_str "$(var_value "=$c")")" ;;
      iso)    isos+="${isos:+,}$(_anfs_json_str "$a"):{\"id\":$(_js "$b"),\"file\":$(_js "$c"),\"state\":$(_js "$d")}" ;;
      cloud)  clouds+="${clouds:+,}$(_anfs_json_str "$a"):{\"id\":$(_js "$b"),\"file\":$(_js "$c"),\"state\":$(_js "$d")}" ;;
      step)   steps+="${steps:+,}{\"step\":$(_js "$a"),\"image\":$(_js "$b"),\"file\":$(_js "$c"),\"provisioner\":$(_js "$d")}" ;;
    esac
  done <<< "$plan"
  while IFS= read -r a; do chain+="${chain:+,}$(_anfs_json_str "$a")"; done < <(img_chain "$id" 2>/dev/null | tail -n +2)
  while IFS= read -r a; do arches+="${arches:+,}$(_anfs_json_str "$a")"; done < <(img_arches "$id")
  for arch in arm64 amd64; do
    build_read "$(img_bname "$id")" "$arch" || continue
    h="" sep=""
    while IFS= read -r a; do [[ -z "$a" ]] || { h+="$sep$(_anfs_json_str "$a")"; sep=,; }; done < <(holders_of "$name" "$arch")
    builds+="${builds:+,}{\"arch\":\"$arch\",\"state\":\"$(_build_state "$id" "$arch")\",\"key\":$(_js "$B_KEY"),\"disk\":$(_js "$B_DISK"),\"built\":$(_js "$B_AT"),\"tested\":\"$B_TESTED\",\"held\":[$h]}"
  done
  printf '{"id":%s,"resource":%s,"from":[%s],"backend":%s,"distro":%s,"arch":[%s],"user":%s,' \
    "$(_js "$id")" "$(_js "$(img_dir "$id")")" "$chain" "$(_js "$(img_backend "$id")")" "$(_js "$(img_distro "$id")")" "$arches" "$(_js "$(img_user "$id")")"
  printf '"answer":%s,"installer":%s,"vars":{%s},"iso":{%s},"cloud_image":{%s},"base":%s,"provision":[%s],"test":%s,"logs":%s,"builds":[%s]}\n' \
    "$answer" "$installer" "$vars" "$isos" "$clouds" "$base" "$steps" "$test" "$logs" "$builds"
}

# `pmm image remove [-y] [-f] <image>...`: delete every build; the resource stays. A build a
# machine or a snapshot is on is refused, like one another image is built on
cmd_image_remove() {
  local yes=${CLI_OPT[yes]:-false} force=${CLI_OPT[force]:-false} arg name d dep arch f
  local -a names=()
  for arg in "$@"; do names+=("$(img_name "$(canon "$arg" || echo "x/$arg")")"); done
  for name in "${names[@]}"; do
    for d in $(img_build_dirs "$name" | sed 's|$|/*/*.qcow2|'); do
      [[ -f "$d" ]] || continue
      for dep in $(dependents_of_disk "$d"); do
        [[ "${dep%%/*}" == "$name" ]] && continue
        $force || die "$dep is built on $name; remove it first, or pass -f"
      done
    done
    for d in $(img_build_dirs "$name" | sed 's|$|/*/|'); do
      [[ -d "$d" ]] || continue
      arch=$(basename "$d")
      dep=$(holders_of "$name" "$arch" | paste -sd' ' -)
      [[ -z "$dep" ]] || $force || die "$name ($arch) has machines on it: $dep; pmm remove them first, or pass -f"
    done
  done
  # the plan: -n's, and before the question
  if plan_dry || ! $yes; then
    plan_head "$(plan_cmd "$@")"
    for name in "${names[@]}"; do
      plan_title "Remove $name's builds"
      for d in $(img_build_dirs "$name" | sed 's|$|/*/|'); do
        [[ -d "$d" ]] || continue
        arch=$(basename "$d")
        dep=$( { holders_of "$name" "$arch"; for f in "$d"*.qcow2; do [[ ! -f "$f" ]] || dependents_of_disk "$f"; done; } | grep -v "^$name/" | paste -sd' ' -)
        plan_line delete "$(tilde "${d%/}") ($arch: $(cd "$d" && ls *.qcow2 2>/dev/null | sed 's/\.qcow2$//' | paste -sd' ' - | grep . || echo "no disk"))${dep:+; on it, -f: $dep}"
      done
      [[ "$(meta_get "$name" "$(host_arch)" .backend)" != tart ]] || plan_line delete "its builds' tart VMs (pmm-image-$name-*)"
      [[ -n "$(img_build_dirs "$name")" ]] || plan_line keep "$name: no build here"
      plan_line keep "its resource"
    done
    if plan_dry; then plan_tail; return 0; fi
  fi
  $yes || confirm "remove deletes builds" "Delete the builds of ${names[*]}?"
  for name in "${names[@]}"; do
    case "$(meta_get "$name" "$(host_arch)" .backend)" in tart) tart_rm "$name" ;; esac
    while IFS= read -r d; do rm -rf "${d:?}"; rmdir "${d%/*}" 2>/dev/null || true; done < <(img_build_dirs "$name")
    echo "Removed $name"
  done
}

# `pmm image prune`: delete superseded build disks that no other build and no machine is on, and
# stale build workspaces. The ISOs are not pmm's alone: `iso remove`, `iso prune`
cmd_image_prune() {
  local f dir keys d d_key src
  local -a disks=() records=() gone=() works=()
  for dir in "$PMM_IMAGE_BUILDS"/*/*/*/; do
    dir="${dir%/}"
    # a shadowed resource's record, when the resource is gone, is nothing's
    keys=" "
    for f in "$dir"/meta@*.yml; do
      [[ -f "$f" ]] || continue
      src="${f##*/meta@}"
      canon "${src%.yml}/$(basename "$(dirname "$dir")")" >/dev/null 2>&1 || records+=("$f")
    done
    # a build of the name in another organisation's directory than the name's, whose resource is
    # gone (an override that went: the name's builds are its organisation's again), is nothing's
    f="$dir/meta.yml"
    if [[ -f "$f" && "$(img_build_dir "$(basename "$(dirname "$dir")")")" != "${dir%/*}" ]] &&
       ! anfs_dir "$(yq -r '.id // ""' "$f" 2>/dev/null)" >/dev/null 2>&1; then
      gone+=("$f")
    fi
    # the current build of each resource of the name: the effective one's, and a shadowed one's
    # still there
    for f in "$dir"/meta*.yml; do
      [[ -f "$f" && " ${records[*]-} ${gone[*]-} " != *" $f "* ]] || continue
      keys+="$(yq -r .cache_key "$f") "
    done
    [[ "$keys" != " " || " ${gone[*]-} " == *" $dir/meta.yml "* ]] || continue
    for d in "$dir"/*.qcow2 "$dir"/*.qcow2.part; do
      d_key=$(basename "${d%%.qcow2*}")
      [[ -f "$d" ]] || continue
      [[ "$d" == *.part || "$keys" != *" $d_key "* ]] || continue
      [[ -n "$(dependents_of_disk "$d")" ]] && continue
      [[ -n "$(holders_of "$(basename "$(dirname "$dir")")" "$(basename "$dir")" "$d_key")" ]] && continue
      disks+=("$d")
    done
  done
  for d in "$PMM_STATE_HOME"/build/*/; do
    [[ -d "$d" ]] || continue
    [[ -f "${d}pid" ]] && pid_alive "$(cat "${d}pid")" && continue
    works+=("$d")
  done
  # the plan: -n's, and before the question (asked when disks go)
  if plan_dry || { [[ ${#disks[@]} -gt 0 ]] && ! ${CLI_OPT[yes]:-false}; }; then
    plan_head "$(plan_cmd)"
    for d in ${disks[@]+"${disks[@]}"}; do
      plan_line delete "$(tilde "$d") (superseded: no build's current disk, and nothing is on it), and its UEFI vars"
    done
    for f in ${records[@]+"${records[@]}"}; do
      plan_line delete "$(tilde "$f") (the record of a shadowed resource that is gone)"
    done
    for f in ${gone[@]+"${gone[@]}"}; do
      plan_line delete "$(tilde "$f") (the record of a resource that is gone; the name's builds are another organisation's)"
    done
    for d in ${works[@]+"${works[@]}"}; do
      plan_line delete "$(tilde "${d%/}") (a build workspace no build is running in)"
    done
    [[ ${#disks[@]} -gt 0 || ${#records[@]} -gt 0 || ${#gone[@]} -gt 0 || ${#works[@]} -gt 0 ]] || plan_line keep "everything: nothing is superseded"
    if plan_dry; then plan_tail; return 0; fi
  fi
  [[ ${#disks[@]} -eq 0 ]] || confirm "prune deletes ${#disks[@]} superseded build disks" "Delete them?"
  for f in ${records[@]+"${records[@]}"}; do rm -f "$f"; done
  for d in ${disks[@]+"${disks[@]}"}; do
    echo "Deleting $(tilde "$d")"
    rm -f "$d" "${d%.qcow2}-efivars.fd"
  done
  for d in ${works[@]+"${works[@]}"}; do rm -rf "$d"; done
  # a gone build's record once nothing is on its disks, then its directories left empty
  for f in ${gone[@]+"${gone[@]}"}; do
    compgen -G "${f%/*}/*.qcow2" >/dev/null && continue
    rm -f "$f" "${f%/*}"/*-efivars.fd
    rmdir "${f%/*}" "${f%/*/*}" "${f%/*/*/*}" 2>/dev/null || true
  done
  echo "Pruned (${#disks[@]} superseded disks)"
}
