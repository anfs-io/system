#!/usr/bin/env bash
# pmm library: a machine's first boot in cloud-init's terms — user_data:, the NoCloud seed, and
# the images that boot with one. Sourced by ~/.local/bin/pmm; functions only. (units/machines/09)
#
# An image whose root is a distro's cloud image (image.yml cloud_image:, below) runs cloud-init at
# every first boot, and pmm hands it a NoCloud seed then: an ISO 9660 volume labelled CIDATA
# (bsdtar writes it: macOS ships bsdtar, anfs/qemu installs it on Linux) with three files:
#   meta-data       instance-id and local-hostname. A machine's instance-id is its name and the
#                   build it is on, so a disk made fresh (create, `pmm reset` onto a build) runs
#                   user_data again and a snapshot's disk, which remembers the id, does not
#   user-data       the machine's user_data: (#cloud-config), with pmm's own login added: its user
#                   is the first of users: (passwordless sudo, password locked, the image's public
#                   key, and the document's top-level ssh_authorized_keys). So a build carries no
#                   key (its poweroff takes it out: a pushed image is generic) and every boot pmm
#                   makes gets one
#   network-config  DHCP on every ethernet interface, however many networks the machine is on
# Builds and `image test` boot with a seed too (no user_data: only pmm's login).
#
# A tart (macOS) machine has no cloud-init: pmm applies a subset of the document itself, over ssh
# at the machine's first up, as root through the stock image's account (below, "the macOS half").
#
# user_data: on a machine is a #cloud-config document: inline (a string whose first line is
# #cloud-config, or a YAML map), a path to one from the resource's directory, or, for a source's
# machine.yml with no user_data:, a user-data.yaml beside it. cloud-init runs it at first boot
# only; `pmm provision` reruns pmm's own steps, never user_data.

# The top-level keys pmm knows cloud-init by. Anything else is warned about by validate and passed
# on as it is: cloud-init has more modules than this, and a newer one may have more still.
PMM_CLOUD_KEYS="users groups ssh_authorized_keys ssh_pwauth ssh_keys ssh_deletekeys ssh_genkeytypes \
ssh_import_id disable_root packages package_update package_upgrade package_reboot_if_required apt \
yum_repos snap write_files runcmd bootcmd mounts mount_default_fields swap hostname fqdn \
preserve_hostname manage_etc_hosts prefer_fqdn_over_hostname timezone locale keyboard ntp chpasswd \
password power_state final_message growpart resize_rootfs disk_setup fs_setup ca_certs random_seed \
phone_home rsyslog system_info merge_how merge_type"

# --- the image side -----------------------------------------------------------------------------

# The cloud image <id>'s root names for <arch> (a release in the ISO catalog, as iso: is); nothing
# when the root installs from an ISO instead
img_cloud_id() {
  yq -r ".cloud_image.$2 | select(tag == \"!!str\")" "$(img_yml "$(img_root "$1")")" 2>/dev/null || true
}

# True when <id>'s root is a cloud image: its builds, and machines on them, boot with a seed
img_cloud() {
  [[ "$(yq -r 'has("cloud_image")' "$(img_yml "$(img_root "$1" 2>/dev/null)")" 2>/dev/null)" == true ]]
}

# Print the path of <id>'s cloud image for <arch> in the store, downloading and verifying it when
# needed (the same store, downloader and pinning as an ISO: lib/anfs/iso.sh)
cloud_fetch() {
  local id="$1" arch="$2" ref file
  ref=$(img_cloud_id "$id" "$arch")
  [[ -n "$ref" ]] || anfs_die_next "pmm validate image $id" "$id: cloud_image.$arch names no image"
  [[ -n "$(iso_sha256 "$ref" "$arch")" ]] || die "$id: the cloud image '$ref' has no pinned sha256 for $arch in the catalog (iso catalog show ${ref%%@*})"
  file=$(anfs_iso_fetch_id --arch "$arch" "$ref") || die "$id: the cloud image '$ref' could not be downloaded and verified"
  echo "$file"
}

# The machine side asks in a subshell that loads the images (settings.sh): true when <image>'s
# machines boot with a seed
image_cloud_init() {
  ( load_images; id=$(canon "$1") || exit 1; img_cloud "$id" )
}

# --- user_data ----------------------------------------------------------------------------------

# Where a machine's user_data comes from: inline | map | <path> | "" (none). A source's machine.yml
# with no user_data: has a user-data.yaml beside it read as if it named it.
# Usage: mach_user_data_kind <id>
mach_user_data_kind() {
  local id="$1" tag v base
  tag=$(mach_q "$id" '.user_data | tag' 2>/dev/null) || tag=""
  case "$tag" in
    '!!map') echo map ;;
    '!!str')
      v=$(mach_q "$id" '.user_data' 2>/dev/null)
      # a document has lines (a | block keeps its last newline); a path is one line
      if [[ "$v" == '#'* || "$(mach_q "$id" '.user_data | test("\n")' 2>/dev/null)" == true ]]; then echo inline
      else
        base=$(mach_base "$id")
        if [[ "$v" == /* || -z "$base" ]]; then echo "$v"; else echo "$base/$v"; fi
      fi ;;
    '!!null'|'')
      if ! mach_is_run "$id" && ! mach_is_file "$id" && [[ -f "$(mach_base "$id")/user-data.yaml" ]]; then
        echo "$(mach_base "$id")/user-data.yaml"
      fi ;;
    *) echo "?$tag" ;;
  esac
}

# The machine's user_data as a #cloud-config document, its header line included; nothing when it
# has none. Fails when the file it names is not there.
# Usage: mach_user_data <id>
mach_user_data() {
  local kind
  kind=$(mach_user_data_kind "$1")
  case "$kind" in
    "") return 0 ;;
    inline) mach_q "$1" '.user_data' ;;
    map) printf '#cloud-config\n'; mach_q "$1" '.user_data' | yq -o yaml '.' ;;
    \?*) return 1 ;;
    *) [[ -f "$kind" ]] || return 1; cat "$kind" ;;
  esac
}

# The problems of a #cloud-config document (stdin), one per line: "error ..." or "warning ..."
# Usage: cloud_config_problems <what> < document
cloud_config_problems() {
  local what="$1" doc first k t
  doc=$(cat)
  first="${doc%%$'\n'*}"
  first="${first%$'\r'}"
  if [[ "$first" != "#cloud-config" ]]; then
    echo "error $what is not a #cloud-config document: its first line is #cloud-config (a script or MIME user-data is not taken)"
    return 0
  fi
  if ! yq -e 'true' >/dev/null 2>&1 <<< "$doc"; then
    echo "error $what does not parse as YAML"
    return 0
  fi
  t=$(yq -r 'tag' <<< "$doc" 2>/dev/null)
  case "$t" in
    '!!map') ;;
    '!!null') echo "warning $what is empty: only pmm's login is set up"; return 0 ;;
    *) echo "error $what is not a map of cloud-init's keys"; return 0 ;;
  esac
  while IFS= read -r k; do
    [[ -n "$k" ]] || continue
    [[ " $PMM_CLOUD_KEYS " == *" $k "* ]] || echo "warning $what: $k: is not a key pmm knows cloud-init by; it is passed on as it is"
  done < <(yq -r 'keys | .[]' <<< "$doc" 2>/dev/null)
  for k in users packages write_files runcmd bootcmd mounts ssh_authorized_keys; do
    t=$(K="$k" yq -r '.[strenv(K)] | tag' <<< "$doc" 2>/dev/null)
    [[ "$t" == '!!null' || "$t" == '!!seq' ]] || echo "error $what: $k: is a list"
  done
  [[ "$(yq -r '[.users[]? | select(tag == "!!map" and (has("name") | not))] | length' <<< "$doc" 2>/dev/null)" == 0 ]] ||
    echo "error $what: users: an entry that is a map has a name:"
  [[ "$(yq -r '[.write_files[]? | select(tag != "!!map" or (has("path") | not))] | length' <<< "$doc" 2>/dev/null)" == 0 ]] ||
    echo "error $what: write_files: each entry is a map with a path:"
  [[ "$(yq -r 'has("system_info")' <<< "$doc" 2>/dev/null)" != true ]] ||
    echo "warning $what: system_info: is deprecated in user-data (cloud-init 24.2): the first boot ends degraded"
  return 0
}

# A machine's user_data: where it is, that it is one, and that its machine runs it: the image's
# root is a cloud image (qemu). Prints "error ..." / "warning ..." lines, as media_problem does.
# Usage: user_data_problems <id>
user_data_problems() {
  local id="$1" kind image what=user_data
  kind=$(mach_user_data_kind "$id")
  [[ -n "$kind" ]] || return 0
  case "$kind" in
    \?*) echo "error user_data: is a #cloud-config document: a string (its first line #cloud-config), a map, or a file's path"; return 0 ;;
    inline|map) ;;
    *) what="user_data $(tilde "$kind")"
       [[ -f "$kind" ]] || { echo "error user_data: $(tilde "$kind") is not there"; return 0; } ;;
  esac
  mach_user_data "$id" | cloud_config_problems "$what"
  image=$(mach_get "$id" .image)
  if [[ -z "$image" ]]; then
    echo "error user_data: a blank machine has no first boot pmm configures (it has no image)"
  elif image_def_dir "$image" >/dev/null 2>&1 && ! image_cloud_init "$image"; then
    if [[ "$(_image_backend "$image")" == tart ]]; then
      local k
      for k in $(mach_user_data "$id" | tart_user_data_skipped); do
        echo "warning user_data: $k: is not applied on a tart (macOS) machine (pmm applies ${PMM_TART_KEYS// /, }: pmm help user-data)"
      done
    else
      echo "error user_data: $image installs from an ISO and has no seeded first boot: use an image built from a distro's cloud image (cloud_image:, as debian-13 and fedora-44)"
    fi
  fi
  return 0
}

# The backend of an image's resource (a subshell that loads the images)
_image_backend() {
  ( load_images; id=$(canon "$1") || exit 0; img_backend "$id" )
}

# --- the seed -----------------------------------------------------------------------------------

# The user-data pmm writes: the person's document (stdin, maybe empty) with pmm's login added.
# <user> is the first of users:, with passwordless sudo, a locked password and <keys> (one per
# line) after the document's top-level ssh_authorized_keys (which cloud-init would give the
# distro's default user: there is none, pmm's user is that one) and the keys of the document's
# own entry for <user>, whose other settings (groups) are kept. "default" in users: is dropped.
# Not system_info.default_user: cloud-init deprecates it in user-data, and a first boot with a
# deprecation ends "degraded".
# <ids> (uid[:gid], seed_volume_ids) is the host user's, for a machine with volumes (anfs-i7hy):
# <user> gets that uid (users: uid when cloud-init makes it; when the build already made it,
# usermod in a bootcmd run once per instance, before sshd and any login) and the gid when its own
# group is the user's and no group in the guest has that id. A uid another guest account holds is
# left alone and said in the boot's log. The document's own uid: for <user> wins.
# Usage: seed_user_data <user> <keys> [ids] < document
seed_user_data() {
  local doc pu="" pg=""
  doc=$(cat)
  if [[ -n "${3:-}" ]]; then pu="${3%%:*}"; [[ "$3" != *:* ]] || pg="${3#*:}"; fi
  printf '#cloud-config\n'
  printf '%s\n' "$doc" | U="$1" K="$2" PU="$pu" PG="$pg" S="$SEED_UID_SH" yq -o yaml '... comments = "" | (. // {}) |
    ((.users // []) | map(select(. != "default"))) as $all |
    ($all | map(select(tag == "!!map" and .name == strenv(U))) | .[0] // {}) as $mine |
    ($all | map(select(. != strenv(U) and (tag != "!!map" or .name != strenv(U))))) as $others |
    (strenv(K) | split("\n") | map(select(. != ""))) as $keys |
    (strenv(PU) != "" and ($mine | has("uid") | not)) as $map |
    .users = [$mine * {"name": strenv(U), "gecos": ($mine.gecos // strenv(U)), "lock_passwd": true,
                       "shell": ($mine.shell // "/bin/bash"), "sudo": "ALL=(ALL) NOPASSWD:ALL",
                       "ssh_authorized_keys": (($mine.ssh_authorized_keys // []) + (.ssh_authorized_keys // []) + $keys)}]
             + $others |
    (select($map) | .users[0].uid) = env(PU) |
    (select($map) | .bootcmd) = [["cloud-init-per", "instance", "pmm-volume-ids", "sh", "-c", strenv(S),
                                  "pmm-volume-ids", strenv(U), strenv(PU), strenv(PG)]] + (.bootcmd // []) |
    del(.ssh_authorized_keys) | ... style = ""'
}

# What the bootcmd runs as root (sh -c <this> _ <user> <uid> <gid>): the user made by the build
# takes the host's ids. usermod -u moves its home's files with it; a group's files are moved here.
SEED_UID_SH='u=$1 uid=$2 gid=$3 rc=0
id -u "$u" >/dev/null 2>&1 || exit 0
old=$(id -u "$u") oldg=$(id -g "$u") home=$(getent passwd "$u" | cut -d: -f6)
if [ "$old" != "$uid" ]; then
  if getent passwd "$uid" >/dev/null; then
    echo "pmm: uid $uid belongs to $(getent passwd "$uid" | cut -d: -f1) in this guest: $u keeps uid $old, and may not write its volumes" >&2
  else
    usermod -u "$uid" "$u" && echo "pmm: $u is uid $uid, the host user, to write its volumes" || rc=1
  fi
fi
if [ -n "$gid" ] && [ "$oldg" != "$gid" ] && [ "$(id -gn "$u")" = "$u" ] && ! getent group "$gid" >/dev/null; then
  groupmod -g "$gid" "$u" && find "$home" -xdev -gid "$oldg" -exec chgrp -h "$gid" {} + || rc=1
fi
exit $rc'

# The host user's ids (uid:gid) a machine with volumes gives its user (seed_user_data); nothing
# for a machine with none, or for root. qemu's 9p shares with security_model=none: a file is the
# host user's, and the guest checks access against that uid.
# Usage: seed_volume_ids <id>
seed_volume_ids() {
  local u
  [[ -n "${VOL_EXTRA[*]+x}" || -n "$(mach_volumes "$1")" ]] || return 0
  u=$(id -u)
  [[ "$u" != 0 ]] || return 0
  echo "$u:$(id -g)"
}

# A hostname from a machine's or an image's name: its last part, what a hostname may hold
seed_hostname() {
  local h="${1##*/}"
  h=$(printf '%s' "$h" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9-' '-')
  h="${h#-}"
  echo "${h:0:63}"
}

# Write a NoCloud seed: <dir>/seed/ (the three files, kept to be read) and <dir>/seed.iso, the
# volume a boot attaches (qemu_argv_seed).
# Usage: seed_write <dir> <instance-id> <hostname> <user> <keys> [ids] < user_data (maybe empty)
seed_write() {
  local dir="$1" iid="$2" host="$3" user="$4" keys="$5" ids="${6:-}" s
  s="$dir/seed"
  anfs_require bsdtar "ppm install anfs/qemu"
  rm -rf "$s" "$dir/seed.iso"
  mkdir -p "$s"
  printf 'instance-id: %s\nlocal-hostname: %s\n' "$iid" "$host" > "$s/meta-data"
  seed_user_data "$user" "$keys" "$ids" > "$s/user-data" || die "could not write the seed's user-data"
  cat > "$s/network-config" <<'NET'
version: 2
ethernets:
  pmm:
    match:
      name: "e*"
    dhcp4: true
NET
  bsdtar --format iso9660 --options 'iso9660:volume-id=CIDATA,iso9660:rockridge' \
    -cf "$dir/seed.iso" -C "$s" meta-data user-data network-config || die "could not write the seed $(tilde "$dir/seed.iso")"
}

# The seed volume, read-only (it takes no boot index). The disk is made bootindex 0 (qemu_argv's
# -drive if=virtio takes none, as qemu_argv_media does it when media boot first): a cloud image
# boots from its removable path, which UEFI finds by the disk's PCI address, and a qemu's -drive
# if=virtio devices are placed after every -device, so a volume more or less moves the disk. With
# a boot index qemu tells the firmware which device that is, wherever it is.
# Usage: qemu_argv_seed <seed.iso> <disk>
qemu_argv_seed() {
  local i
  for i in "${!QEMU_ARGV[@]}"; do
    if [[ "${QEMU_ARGV[$i]}" == "file=$2,format=qcow2,if=virtio" ]]; then
      QEMU_ARGV[i]="file=$2,format=qcow2,if=none,id=disk0"
      QEMU_ARGV+=(-device "virtio-blk-pci,drive=disk0,bootindex=0")
      break
    fi
  done
  QEMU_ARGV+=(-drive "file=${1//,/,,},format=raw,if=virtio,readonly=on")
}

# A machine's seed, made at create: its user_data, pmm's login for its user, and its instance-id
# (<machine>-<build key>), recorded in its state.yml as seed:. Nothing for a machine whose image
# is not a cloud image. B_* is the build it is made on (image_build).
# Usage: mach_seed_make <name> <id> <user>
mach_seed_make() {
  local name="$1" id="$2" user="$3" iid doc
  image_cloud_init "$B_SOURCE/$B_NAME" || return 0
  iid="$(mach_flat "$name")-$B_KEY"
  doc=$(mach_user_data "$id") || die "$name's user_data is not there (pmm validate machine $name)"
  printf '%s\n' "$doc" | seed_write "$(mdir "$name")" "$iid" "$(seed_hostname "$name")" "$user" "$(cat "$B_SSHKEY.pub" 2>/dev/null)" "$(seed_volume_ids "$id")"
  I="$iid" yq -i '.seed = strenv(I)' "$(state_file "$name")"
}

# Before a boot: the seed of a machine that has one recorded, written again when its file is gone
# (a snapshot's copy of the disk has no seed beside it). Its instance-id is the recorded one, so
# cloud-init sees the machine it already set up and runs nothing again. Prints the seed's path;
# nothing for a machine with none.
# Usage: mach_seed <name> <id>
mach_seed() {
  local name="$1" id="$2" iid d user doc=""
  iid=$(state_get "$name" .seed)
  [[ -n "$iid" ]] || return 0
  d=$(mdir "$name")
  if [[ ! -f "$d/seed.iso" ]]; then
    user=$(mach_get "$id" .user "$(state_get "$name" .user)")
    [[ -z "$id" ]] || doc=$(mach_user_data "$id" 2>/dev/null) || doc=""
    printf '%s\n' "$doc" | seed_write "$d" "$iid" "$(seed_hostname "$name")" "$user" "$(cat "$(state_get "$name" .sshkey).pub" 2>/dev/null)" "$([[ -z "$id" ]] || seed_volume_ids "$id")"
  fi
  echo "$d/seed.iso"
}

# A build's or a test's seed: pmm's login only (the image's user and key, and image.yml's
# user.authorized_keys), in <dir>
# Usage: img_seed <id> <dir> <instance-id> <pubkey file>
img_seed() {
  local id="$1" dir="$2" iid="$3" pub="$4" keys
  keys="$(cat "$pub")"$'\n'"$(img_list "$(img_root "$id")" .user.authorized_keys)"
  seed_write "$dir" "$iid" "$(seed_hostname "$(img_name "$id")")" "$(img_user "$id")" "$keys" < /dev/null
}

# Wait for cloud-init to finish this boot (a first boot runs user_data; any later one returns at
# once), and say when it did not finish well. Never fails: the machine is up either way.
# Usage: seed_wait <name> <key> <port> <user>
seed_wait() {
  local name="$1" rc=0
  pmm_ssh "$2" "$3" "$4" "timeout $PMM_SSH_TIMEOUT cloud-init status --wait" >/dev/null 2>&1 || rc=$?
  case $rc in
    0) ;;
    2) warn "cloud-init finished $name's first boot with warnings: pmm exec $name -- cloud-init status --long" ;;
    124) warn "cloud-init had not finished on $name after ${PMM_SSH_TIMEOUT}s: pmm exec $name -- cloud-init status --long" ;;
    *) warn "cloud-init failed on $name (exit $rc): pmm exec $name -- cloud-init status --long; pmm exec $name -- sudo cat /var/log/cloud-init-output.log" ;;
  esac
  return 0
}

# --- the macOS half: a subset over ssh ----------------------------------------------------------
#
# macOS has no cloud-init, so on a tart machine pmm applies these keys of the document itself, at
# the machine's first up (create, or `pmm reset` onto the build; not a snapshot's reset, whose VM
# remembers it), over ssh as root through the stock image's account (user.bootstrap), in this
# order: users, write_files, packages, runcmd. Every other key is skipped, and said.
#   users             each a name, or a map: name, gecos, shell (/bin/zsh), groups (admin makes
#                     an admin; others are joined when the guest has them), sudo (a sudoers line,
#                     /etc/sudoers.d/pmm-<name>), plain_text_passwd (else a random one: locked, as
#                     cloud-init's lock_passwd), ssh_authorized_keys. Each is let in by ssh
#                     (com.apple.access_ssh). One there already is left as it is, its keys added.
#   ssh_authorized_keys  go to pmm's login: the first of users:, which pmm shell logs in as from
#                     then on, with the image's key (as on qemu; its password and admin are the
#                     document's own: macOS's sudo then asks for it). No users: the image's user
#   write_files       path, content, encoding (b64), permissions (0644), owner (root:wheel; a
#                     group root is macOS's wheel), append
#   packages          with the guest's Homebrew, as its owner; none there: skipped, and said
#   runcmd            each a line (sh -c) or an argv, as root; a failure is said, the rest run
# The run's output is the machine's log user-data.log (pmm logs is tart's own); state.yml's
# user_data: pending until it has run, then applied.
PMM_TART_KEYS="users ssh_authorized_keys write_files packages runcmd"

# The keys of a document (stdin) a tart machine skips, space-separated
tart_user_data_skipped() {
  local k out=""
  while IFS= read -r k; do
    [[ -n "$k" && " $PMM_TART_KEYS " != *" $k "* ]] && out+="${out:+ }$k"
  done < <(yq -r '(. // {}) | select(tag == "!!map") | keys | .[]' 2>/dev/null)
  echo "$out"
}

# The users: entries of a document (stdin), "default" left out, each one line of JSON
_ud_users() { yq -o json -I0 '(.users // [])[] | select(. != "default")' 2>/dev/null; }

# The name of a users: entry (one line of JSON)
_ud_name() { yq -p json -r 'select(tag == "!!str") // .name // ""' <<< "$1"; }

# pmm's login on a tart machine from a document (stdin): the first of its users:, or nothing
tart_user_data_login() {
  local e
  e=$(_ud_users | head -n 1)
  [[ -z "$e" ]] || _ud_name "$e"
}

# What the script below is made of: functions the guest's sh runs (macOS's /bin/sh, bash 3.2)
TART_UD_LIB='set -u
rc=0
: "${UD_BREWS:=/opt/homebrew/bin/brew /usr/local/bin/brew}"
b64d() { base64 -d; }
ud_user() {  # <name> <gecos> <shell> <admin: true|false> <password, base64 or empty>
  if id "$1" >/dev/null 2>&1; then echo "user $1: there already"
  else
    if [ -n "$5" ]; then pw=$(printf %s "$5" | b64d); else pw=$(head -c 24 /dev/urandom | base64); fi
    a=""; [ "$4" != true ] || a=-admin
    sysadminctl -addUser "$1" -fullName "$2" -shell "$3" -password "$pw" $a 2>&1 |
      grep -vE "^20[0-9][0-9]-|IOServiceMatching" | sed "s/^/  /"
    id "$1" >/dev/null 2>&1 || { echo "user $1: could not be made"; rc=1; return 0; }
    [ -d "/Users/$1" ] || createhomedir -c -u "$1" >/dev/null
    echo "user $1: made$([ "$4" != true ] || echo ", an admin")"
  fi
  ! dseditgroup -o read com.apple.access_ssh >/dev/null 2>&1 || dseditgroup -o edit -a "$1" -t user com.apple.access_ssh
}
ud_group() {  # <user> <group>
  if dseditgroup -o read "$2" >/dev/null 2>&1; then dseditgroup -o edit -a "$1" -t user "$2" && echo "user $1: in $2"
  else echo "user $1: no group $2 in the guest; skipped"
  fi
}
ud_sudo() {  # <user> <sudoers rule, base64>
  f="/etc/sudoers.d/pmm-$1"
  printf "%s %s\n" "$1" "$(printf %s "$2" | b64d)" > "$f" && chmod 440 "$f"
  visudo -cf "$f" >/dev/null || { echo "user $1: sudo: the rule does not parse; not kept"; rm -f "$f"; rc=1; }
}
ud_keys() {  # <user>, the keys on stdin
  h=$(dscl . -read "/Users/$1" NFSHomeDirectory 2>/dev/null | awk "{ print \$2 }")
  [ -n "$h" ] || { echo "user $1: no home; its keys are not set"; rc=1; return 0; }
  mkdir -p "$h/.ssh" && cat >> "$h/.ssh/authorized_keys" &&
    chown -R "$1:staff" "$h/.ssh" && chmod 700 "$h/.ssh" && chmod 600 "$h/.ssh/authorized_keys" || rc=1
}
ud_file() {  # <path> <mode> <owner> <append: true|false> <content, base64>
  mkdir -p "$(dirname "$1")" || { rc=1; return 0; }
  if [ "$4" = true ]; then printf %s "$5" | b64d >> "$1"; else printf %s "$5" | b64d > "$1"; fi &&
    chmod "$2" "$1" && chown "$3" "$1" && echo "write_files: $1" || { echo "write_files: $1 failed"; rc=1; }
}
ud_packages() {  # <name>...
  b=$(command -v brew || true)
  for x in $UD_BREWS; do [ -n "$b" ] || [ ! -x "$x" ] || b=$x; done
  [ -n "$b" ] || { echo "packages: no Homebrew in the guest; skipped: $*"; return 0; }
  sudo -H -u "$(stat -f %Su "$b")" "$b" install "$@" || { echo "packages: brew install $* failed"; rc=1; }
}
ud_run() {  # <what> <argv...>
  w=$1; shift
  "$@" || { echo "runcmd: $w: exit $?"; rc=1; }
}
'

# A users: entry's groups (a list, or a string of commas), one per line
_UD_GROUPS='(.groups // []) | [(select(tag == "!!str") | split(",") | .[] | trim), (select(tag == "!!seq") | .[])] | .[]'

# The script that applies a document (stdin) on a tart machine, as root. <login> is pmm's user;
# <keys> (one per line) are added to its authorized keys with the document's top-level ones.
# Usage: tart_user_data_script <login> <keys> < document
tart_user_data_script() {
  local login="$1" keys="$2" doc e name gecos shell admin pw rule g k i n
  doc=$(cat)
  printf '%s\n' "$TART_UD_LIB"
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    name=$(_ud_name "$e")
    [[ -n "$name" ]] || continue
    gecos=$(yq -p json -r 'select(tag == "!!map") | .gecos // ""' <<< "$e")
    shell=$(yq -p json -r 'select(tag == "!!map") | .shell // ""' <<< "$e")
    admin=$(yq -p json -r "select(tag == \"!!map\") | [$_UD_GROUPS] | any_c(. == \"admin\")" <<< "$e")
    pw=$(yq -p json -r 'select(tag == "!!map") | .plain_text_passwd // ""' <<< "$e")
    printf 'ud_user %s %s %s %s %s\n' "$(shq "$name")" "$(shq "${gecos:-$name}")" "$(shq "${shell:-/bin/zsh}")" \
      "$([[ "$admin" == true ]] && echo true || echo false)" "$(shq "$([[ -z "$pw" ]] || printf '%s' "$pw" | base64 | tr -d '\n')")"
    while IFS= read -r g; do
      [[ -z "$g" || "$g" == admin ]] || printf 'ud_group %s %s\n' "$(shq "$name")" "$(shq "$g")"
    done < <(yq -p json -r "select(tag == \"!!map\") | $_UD_GROUPS" <<< "$e")
    rule=$(yq -p json -r 'select(tag == "!!map") | .sudo // "" | select(tag == "!!str")' <<< "$e")
    [[ -z "$rule" || "$rule" == false ]] || printf 'ud_sudo %s %s\n' "$(shq "$name")" "$(shq "$(printf '%s' "$rule" | base64 | tr -d '\n')")"
    k=$(yq -p json -r 'select(tag == "!!map") | (.ssh_authorized_keys // [])[]' <<< "$e")
    if [[ "$name" == "$login" ]]; then
      k+=$'\n'"$(yq -r '(.ssh_authorized_keys // [])[]' <<< "$doc" 2>/dev/null)"$'\n'"$keys"
    fi
    k=$(grep -v '^[[:space:]]*$' <<< "$k" || true)
    [[ -z "$k" ]] || printf 'printf "%%s\\n" %s | ud_keys %s\n' "$(while IFS= read -r i; do printf '%s ' "$(shq "$i")"; done <<< "$k")" "$(shq "$name")"
  done < <(_ud_users <<< "$doc")
  # no users: the document's top-level keys are the image's user's, who is pmm's login
  if [[ -z "$(_ud_users <<< "$doc")" ]]; then
    k=$(yq -r '(.ssh_authorized_keys // [])[]' <<< "$doc" 2>/dev/null || true)
    [[ -z "$k" ]] || printf 'printf "%%s\\n" %s | ud_keys %s\n' "$(while IFS= read -r i; do printf '%s ' "$(shq "$i")"; done <<< "$k")" "$(shq "$login")"
  fi
  n=$(yq -r '(.write_files // []) | length' <<< "$doc" 2>/dev/null || echo 0)
  for ((i = 0; i < n; i++)); do
    e=$(I="$i" yq -o json -I0 '.write_files[env(I)]' <<< "$doc")
    local path perms owner app enc content
    path=$(yq -p json -r '.path // ""' <<< "$e")
    [[ -n "$path" ]] || continue
    perms=$(yq -p json -r '.permissions // "0644"' <<< "$e")
    owner=$(yq -p json -r '.owner // "root:wheel"' <<< "$e")
    [[ "$owner" != *:root ]] || owner="${owner%:root}:wheel"
    app=$(yq -p json -r '.append // false' <<< "$e")
    enc=$(yq -p json -r '.encoding // ""' <<< "$e")
    case "$enc" in
      ""|text/plain) content=$(yq -p json -r '.content // "" | @base64' <<< "$e") ;;
      b64|base64) content=$(yq -p json -r '.content // ""' <<< "$e" | tr -d '\n') ;;
      *) printf 'echo %s\n' "$(shq "write_files: $path: encoding $enc is not applied on macOS; skipped")"; continue ;;
    esac
    printf 'ud_file %s %s %s %s %s\n' "$(shq "$path")" "$(shq "$perms")" "$(shq "$owner")" \
      "$([[ "$app" == true ]] && echo true || echo false)" "$(shq "$content")"
  done
  k=$(yq -r '(.packages // [])[] | [(select(tag == "!!str")), (select(tag == "!!seq") | .[0])] | .[]' <<< "$doc" 2>/dev/null || true)
  [[ -z "$k" ]] || printf 'ud_packages %s\n' "$(while IFS= read -r i; do printf '%s ' "$(shq "$i")"; done <<< "$k")"
  n=$(yq -r '(.runcmd // []) | length' <<< "$doc" 2>/dev/null || echo 0)
  for ((i = 0; i < n; i++)); do
    e=$(I="$i" yq -o json -I0 '.runcmd[env(I)]' <<< "$doc")
    if [[ "$(yq -p json -r 'tag' <<< "$e")" == '!!seq' ]]; then
      printf 'ud_run %s %s\n' "$((i + 1))" "$(yq -p json -r '.[]' <<< "$e" | while IFS= read -r k; do printf '%s ' "$(shq "$k")"; done)"
    else
      printf 'ud_run %s sh -c %s\n' "$((i + 1))" "$(shq "$(yq -p json -r '.' <<< "$e")")"
    fi
  done
  printf 'exit $rc\n'
}

# A tart machine's first boot, once: its user_data applied (above) when state.yml says it is
# pending. Sets TART_LOGIN to pmm's login from then on (the first of users:), else leaves it.
# Never fails: the machine is up either way, as a qemu machine's cloud-init (seed_wait).
# Usage: tart_first_boot <name> <id> <key> <ip>
tart_first_boot() {
  local name="$1" id="$2" key="$3" ip="$4" doc login skipped log rc=0
  [[ "$(state_get "$name" .user_data)" == pending ]] || return 0
  doc=$(mach_user_data "$id" 2>/dev/null) || { warn "$name's user_data is not there (pmm validate machine $name); not applied"; return 0; }
  login=$(tart_user_data_login <<< "$doc")
  skipped=$(tart_user_data_skipped <<< "$doc")
  log="$(mach_log_dir "$name")/user-data.log"
  mkdir -p "$(dirname "$log")"
  BOOT_USER=$(state_get "$name" .boot.user) BOOT_PW=$(state_get "$name" .boot.password)
  [[ -n "$BOOT_USER" ]] || { warn "$name has no stock account recorded: its user_data is not applied"; return 0; }
  echo "Applying $name's user_data (macOS: ${PMM_TART_KEYS// /, })${skipped:+; skipped: $skipped}"
  if printf '#!/bin/sh\necho %s\n' "$(shq "$BOOT_PW")" |
       _tart_ssh "$key" "$ip" "$BOOT_USER" "umask 077; cat > $TART_ASKPASS && chmod 700 $TART_ASKPASS" 2>>"$log"; then
    tart_user_data_script "${login:-$(state_get "$name" .user)}" "$(cat "$key.pub" 2>/dev/null)" <<< "$doc" |
      _tart_ssh "$key" "$ip" "$BOOT_USER" "SUDO_ASKPASS=$TART_ASKPASS sudo -A sh -s; r=\$?; rm -f $TART_ASKPASS; exit \$r" >> "$log" 2>&1 || rc=$?
  else
    rc=1
  fi
  yq -i '.user_data = "applied"' "$(state_file "$name")"
  if [[ -n "$login" ]]; then
    L="$login" yq -i '.user = strenv(L)' "$(state_file "$name")"
    TART_LOGIN="$login"
  fi
  [[ $rc -eq 0 ]] || warn "$name's user_data did not all apply (exit $rc): $(tilde "$log")"
  return 0
}

# At create: a tart machine with user_data has it pending, for its first up
# Usage: tart_seed_make <name> <id>
tart_seed_make() {
  [[ -n "$(mach_user_data_kind "$2")" ]] || return 0
  yq -i '.user_data = "pending"' "$(state_file "$1")"
}
