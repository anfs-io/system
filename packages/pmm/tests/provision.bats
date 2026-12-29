#!/usr/bin/env bats
# provision.sh: a step is run by the provisioner its extension names; the contract (check,
# fingerprint, run), what run is given, the build key, and pmm's own two (sh, anfs)
load helper

setup() {
  setup_images
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  mkdir -p "$_PMM_IMAGES_DIR/d/provision" "$ANFS_CACHE_ISOS_HOME"
  echo iso > "$ANFS_CACHE_ISOS_HOME/a.iso"
  sleep 1; echo "$SHA" > "$ANFS_CACHE_ISOS_HOME/a.iso.sha256"
  wait_ssh() { return 0; }
  # A fixture provisioner for .fix steps, in the person's own directory. $FIX holds what a test
  # tells it (missing: what check prints; extra: more paths for fingerprint; rc: run's exit) and
  # what it saw (env.<step>, work.<step>)
  export FIX="$T/fix"
  mkdir -p "$FIX" "$ANFS_PMM_CONFIG_HOME/provisioners"
  cat > "$ANFS_PMM_CONFIG_HOME/provisioners/fix" <<'FIX'
#!/usr/bin/env bash
case "$1" in
  check) [[ ! -f "$FIX/missing" ]] || { cat "$FIX/missing"; exit 1; } ;;
  fingerprint) echo "$2"; [[ ! -f "$FIX/extra" ]] || cat "$FIX/extra" ;;
  run)
    s=$(basename "$2")
    env | grep '^ANFS_PMM_IMAGE_' | LC_ALL=C sort > "$FIX/env.$s"
    env | grep -v '^ANFS_PMM_IMAGE_' > "$FIX/rest.$s"
    { pwd -P; [[ -d "$ANFS_PMM_IMAGE_WORK_DIR" ]] && echo work-is-there; } > "$FIX/work.$s"
    echo "fix ran $s"
    $ANFS_PMM_IMAGE_GUEST_EXEC id -u
    $ANFS_PMM_IMAGE_GUEST_PUSH "$2" /etc/pushed
    echo "on stderr" >&2
    exit "$(cat "$FIX/rc" 2>/dev/null || echo 0)" ;;
esac
FIX
  chmod +x "$ANFS_PMM_CONFIG_HOME/provisioners/fix"
}

# An ssh that runs the remote command line here, as the shell at the other end would parse it,
# with sudo doing nothing and none of the host's ANFS_PMM_IMAGE_*, ANFS_PMM_MACHINE_* or ROLE: what
# the two guest scripts do to their arguments, for real
local_ssh() {
  mkdir -p "$T/bin"
  printf '%s\n' '#!/usr/bin/env bash' 'for v in $(compgen -v ANFS_PMM_IMAGE_) $(compgen -v ANFS_PMM_MACHINE_) ROLE; do unset "$v"; done' \
    'sudo() { while [[ "$1" != -- ]]; do shift; done; shift; "$@"; }' 'eval "${*: -1}"' > "$T/bin/ssh"
  chmod +x "$T/bin/ssh"
  PATH="$T/bin:$PATH"
}

@test "a provisioner is found by the step's extension: the person's own first, then pmm's" {
  [ "$(prov_ext /x/provision/10-base.sh)" = sh ]
  [ "$(prov_ext /x/provision/50-site.tar.yml)" = yml ]
  run prov_ext /x/provision/README
  [ "$status" -ne 0 ]
  [ "$(prov_bin sh)" = "$ANFS_PMM_LIB_HOME/provisioners/sh" ]
  [ "$(prov_bin anfs)" = "$ANFS_PMM_LIB_HOME/provisioners/anfs" ]
  [ "$(prov_bin fix)" = "$ANFS_PMM_CONFIG_HOME/provisioners/fix" ]
  run prov_bin yml
  [ "$status" -ne 0 ]
  printf '#!/bin/sh\n' > "$ANFS_PMM_CONFIG_HOME/provisioners/sh"; chmod +x "$ANFS_PMM_CONFIG_HOME/provisioners/sh"
  [ "$(prov_bin sh)" = "$ANFS_PMM_CONFIG_HOME/provisioners/sh" ]
  # one that cannot be run is not one
  chmod -x "$ANFS_PMM_CONFIG_HOME/provisioners/sh"
  [ "$(prov_bin sh)" = "$ANFS_PMM_LIB_HOME/provisioners/sh" ]
  # one a package stows under the package root, after the person's (3b5848eb)
  ANFS_PACKAGE_ROOT="$HOME/.local/share/anfs/extensions"
  mkdir -p "$ANFS_PACKAGE_ROOT/.config/anfs/tools/pmm/provisioners"
  printf '#!/bin/sh\n' > "$ANFS_PACKAGE_ROOT/.config/anfs/tools/pmm/provisioners/yml"
  chmod +x "$ANFS_PACKAGE_ROOT/.config/anfs/tools/pmm/provisioners/yml"
  [ "$(prov_bin yml)" = "$ANFS_PACKAGE_ROOT/.config/anfs/tools/pmm/provisioners/yml" ]
  [ "$(prov_bin fix)" = "$ANFS_PMM_CONFIG_HOME/provisioners/fix" ]
}

@test "run: called in the image's directory with every variable of the contract; its output is the step's log" {
  d="$_PMM_IMAGES_DIR/d"
  echo 'anything' > "$d/provision/20-x.fix"
  mkdir -p "$d/files"; echo f > "$d/files/f"
  load_images
  run cmd_image_build d
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"  20-x.fix"*"  finalize"* ]]
  e="$FIX/env.20-x.fix"
  cat "$e"
  grep -qx 'ANFS_PMM_IMAGE_NAME=d' "$e"
  grep -qx 'ANFS_PMM_IMAGE_ARCH=arm64' "$e"
  grep -qx 'ANFS_PMM_IMAGE_BACKEND=qemu' "$e"
  grep -qx 'ANFS_PMM_IMAGE_DISTRO=debian' "$e"
  grep -qx 'ANFS_PMM_IMAGE_USER=pmm' "$e"
  grep -qx "ANFS_PMM_IMAGE_DIR=$d" "$e"
  grep -qx 'ANFS_PMM_IMAGE_FILES=/tmp/pmm-files' "$e"
  grep -qx 'ANFS_PMM_IMAGE_GUEST_TRANSPORT=ssh' "$e"
  grep -qx 'ANFS_PMM_IMAGE_GUEST_HOST=127.0.0.1' "$e"
  grep -qx "ANFS_PMM_IMAGE_GUEST_PORT=$ANFS_PMM_SSH_PORT_BASE" "$e"
  grep -qx 'ANFS_PMM_IMAGE_GUEST_USER=pmm' "$e"
  grep -qx "ANFS_PMM_IMAGE_GUEST_KEY=$BUILDS/d/.key/id_ed25519" "$e"
  grep -qx 'ANFS_PMM_IMAGE_SSH_PUBKEY=ssh-ed25519 AAAAstub pmm' "$e"
  grep -q '^ANFS_PMM_IMAGE_GUEST_EXEC=/.*[^ ]$' "$e"
  not grep -q '^ANFS_PMM_IMAGE_GUEST_EXEC=.* ' "$e"
  grep -q '^ANFS_PMM_IMAGE_GUEST_PUSH=/' "$e"
  grep -q '^ANFS_PMM_IMAGE_WORK_DIR=/' "$e"
  [ "$(wc -l < "$e")" -eq 16 ]
  # nothing of the old names, in what it was given or in what went to the guest
  not grep -q 'PIM_' "$e" "$FIX/rest.20-x.fix" "$PMM_CALLS"
  # in the image's directory, with a work directory that is gone afterwards
  [ "$(cat "$FIX/work.20-x.fix")" = "$(cd "$d" && pwd -P)"$'\n'work-is-there ]
  [ ! -e "$(sed -n 's/^ANFS_PMM_IMAGE_WORK_DIR=//p' "$e")" ]
  # the guest, through the two command lines: as root, each argument quoted for the far shell
  grep -qx "ssh sudo -n -- 'id' '-u'" "$PMM_CALLS"
  grep -qxF "ssh sudo -n -- 'sh' '-c' 'mkdir -p \"\$(dirname \"\$1\")\" && cat > \"\$1\"' 'sh' '/etc/pushed'" "$PMM_CALLS"
  # files/ went in before the step, the same way
  grep -n "'/tmp/pmm-files'\|'id' '-u'" "$PMM_CALLS" | head -n1 | grep -q pmm-files
  # stdout and stderr are the log
  log="$ANFS_PMM_STATE_HOME/logs/d-arm64/provision.log"
  grep -qx '== 20-x.fix' "$log"
  grep -qx '  | fix ran 20-x.fix' "$log"
  grep -qx '  | on stderr' "$log"
  # the build's scripts go with its workspace
  [ ! -e "$ANFS_PMM_STATE_HOME/build/d-arm64" ]
}

@test "run: a non-zero exit fails the build, with the end of the step's output" {
  echo one > "$_PMM_IMAGES_DIR/d/provision/20-x.fix"
  echo 'echo after' > "$_PMM_IMAGES_DIR/d/provision/30-after.sh"
  load_images
  echo 7 > "$FIX/rc"
  run cmd_image_build d
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"  20-x.fix failed (exit 7)"* ]]
  [[ "$output" == *"  | fix ran 20-x.fix"* ]]
  [[ "$output" == *"20-x.fix failed; the whole output is in"* ]]
  [[ "$output" != *"30-after.sh"* ]]
  [ -z "$(meta_get d arm64 .cache_key)" ]
  not ls "$BUILDS"/d/arm64/*.qcow2* 2>/dev/null
}

@test "push from macOS: no AppleDouble ._ files in the guest for a tree whose files carry xattrs (anfs-njkz)" {
  command -v xattr >/dev/null 2>&1 || skip "no xattr: not macOS, where bsdtar writes ._ entries"
  local_ssh
  echo key > "$T/k"; echo pub > "$T/k.pub"
  guest_ssh_qemu "$T/g" "$T/k" 2222 pmm
  mkdir -p "$T/tree/sub" "$T/tree2"
  echo one > "$T/tree/a"; echo two > "$T/tree/sub/b"
  xattr -w com.apple.provenance x "$T/tree/a"
  xattr -w com.apple.provenance x "$T/tree/sub/b"
  # a ._ file already in the tree (a copy from a FAT disk) is left behind too
  echo junk > "$T/tree/._c"
  # the guest's tar (GNU tar in a Linux guest extracts ._ entries as files): what arrives, kept;
  # macOS's own tar would fold them back into xattrs and hide them
  mkdir -p "$T/gtar"
  printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ "$a" != -xf ]] || { cat > "%s/stream"; exit 0; }; done\nexec /usr/bin/tar "$@"\n' "$T" > "$T/gtar/tar"
  chmod +x "$T/gtar/tar"
  PATH="$T/gtar:$PATH" "$T/g/push" "$T/tree" "$T/guest/tree"
  # the raw stream (tar headers name each entry in plain bytes)
  grep -aq 'sub/b' "$T/stream"
  not grep -aq '\._' "$T/stream"
  not grep -aq 'xattr\.com\.apple' "$T/stream"
}

@test "the two guest scripts: arguments arrive as they were given, stdin passes through, push copies a file and a tree" {
  local_ssh
  echo key > "$T/k"; echo pub > "$T/k.pub"
  guest_ssh_qemu "$T/g" "$T/k" 2222 pmm
  x="$T/g/exec" p="$T/g/push"
  [ "$("$x" printf '%s|' "a b" "it's" '$HOME' '"q"' 'x;y' '')" = "a b|it's|\$HOME|\"q\"|x;y||" ]
  [ "$(echo through | "$x" cat)" = through ]
  run "$x" sh -c 'exit 3'
  [ "$status" -eq 3 ]
  mkdir -p "$T/tree/sub dir"; echo one > "$T/tree/a"; echo two > "$T/tree/sub dir/b"
  "$p" "$T/tree" "$T/guest/a tree"
  [ "$(cat "$T/guest/a tree/a" "$T/guest/a tree/sub dir/b" | paste -sd' ' -)" = "one two" ]
  "$p" "$T/tree/a" "$T/guest/etc/file's"
  [ "$(cat "$T/guest/etc/file's")" = one ]
  run "$p" "$T/nosuch" /x
  [ "$status" -eq 64 ]
  # a path with a space cannot be a command line
  run guest_ssh_qemu "$T/a b" "$T/k" 2222 pmm
  [ "$status" -ne 0 ]
  [[ "$output" == *"has a space in it"* ]]
}

@test "fingerprint: a second file it names is in the key, and a tree; an unlisted file is not" {
  d="$_PMM_IMAGES_DIR/d"
  echo step > "$d/provision/20-x.fix"
  mkdir -p "$d/roles/web" "$d/notes"
  echo dep > "$T/dep"; echo r > "$d/roles/web/main"; echo n > "$d/notes/n"
  # an absolute path, and one from the image's directory
  printf '%s\nroles\n' "$T/dep" > "$FIX/extra"
  load_images
  local -a keys=()
  k() { keys+=("$(build_key local/d arm64)"); }
  k
  echo changed > "$T/dep"; k
  echo changed > "$d/roles/web/main"; k
  echo new > "$d/roles/web/handlers"; k
  mv "$d/roles/web/handlers" "$d/roles/web/renamed"; k
  echo changed > "$d/provision/20-x.fix"; k
  printf '%s\n' "${keys[@]}"
  [ "$(printf '%s\n' "${keys[@]}" | sort -u | wc -l)" -eq 6 ]
  # what it does not name: a file beside them, the same content, another time
  echo changed > "$d/notes/n"; touch "$T/dep" "$d/roles/web/main"
  [ "$(build_key local/d arm64)" = "${keys[5]}" ]
  # the names it printed are not in the key: the same content somewhere else is the same build
  cp "$T/dep" "$T/dep2"; printf '%s\nroles\n' "$T/dep2" > "$FIX/extra"
  [ "$(build_key local/d arm64)" = "${keys[5]}" ]
  # a link in a tree it names is its target's name: added, retargeted, and never followed
  k6=${keys[5]}
  echo t > "$T/target"; ln -s "$T/target" "$d/roles/web/link"
  k7=$(build_key local/d arm64); [ "$k7" != "$k6" ]
  echo changed > "$T/target"
  [ "$(build_key local/d arm64)" = "$k7" ]
  ln -sfn /etc/hosts "$d/roles/web/link"
  [ "$(build_key local/d arm64)" != "$k7" ]
  rm "$d/roles/web/link"
  [ "$(build_key local/d arm64)" = "$k6" ]
  # files/ the same
  mkdir -p "$d/files"; echo f > "$d/files/f"
  k8=$(build_key local/d arm64)
  ln -s f "$d/files/l"
  [ "$(build_key local/d arm64)" != "$k8" ]
  rm -r "$d/files"
  # a provisioner of the same name in pmm's place would be another step
  mv "$d/provision/20-x.fix" "$d/provision/20-y.fix"
  [ "$(build_key local/d arm64)" != "${keys[5]}" ]
}

@test "fingerprint: one that fails, names a file that is not there or not the step first, fails validate, the key and the build" {
  d="$_PMM_IMAGES_DIR/d"
  echo step > "$d/provision/20-x.fix"
  load_images
  echo "$T/nosuch" > "$FIX/extra"
  run build_key local/d arm64
  [ "$status" -eq 2 ]
  [[ "$output" == *"provision/20-x.fix: its fingerprint names $T/nosuch, which is not there"* ]]
  # validate reads a fingerprint as the key does: what passes it has a key
  run pmm_validate image d
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"provision/20-x.fix: its fingerprint names $T/nosuch, which is not there"* ]]
  run cmd_image_build d
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not validate"* ]]
  not grep -q qemu-system "$PMM_CALLS"
  rm "$FIX/extra"
  run pmm_validate image d
  [ "$status" -eq 0 ]
  # the step first: one that names nothing, or something else, would leave the step out of the key
  for body in ':' 'echo "$ANFS_PMM_IMAGE_DIR/image.yml"'; do
    printf '#!/bin/sh
[ "$1" != fingerprint ] || %s
' "$body" > "$ANFS_PMM_CONFIG_HOME/provisioners/fix"
    run build_key local/d arm64
    [ "$status" -eq 2 ]
    [[ "$output" == *"provision/20-x.fix: its fingerprint does not name the step first"* ]]
    run pmm_validate image d
    [ "$status" -ne 0 ]
    [[ "$output" == *"provision/20-x.fix: its fingerprint does not name the step first"* ]]
  done
  printf '#!/bin/sh\n[ "$1" != fingerprint ] || { echo "bad step: no hosts" >&2; exit 1; }\n' > "$ANFS_PMM_CONFIG_HOME/provisioners/fix"
  run build_key local/d arm64
  [ "$status" -eq 2 ]
  [[ "$output" == *"provision/20-x.fix: bad step: no hosts"* ]]
  # one that fails and says nothing
  printf '#!/bin/sh\n[ "$1" != fingerprint ] || exit 1\n' > "$T/silent"; chmod +x "$T/silent"
  cp "$ANFS_PMM_CONFIG_HOME/provisioners/fix" "$T/fix.bad"; cp "$T/silent" "$ANFS_PMM_CONFIG_HOME/provisioners/fix"
  run build_key local/d arm64
  [ "$status" -eq 2 ]
  [[ "$output" == *"provision/20-x.fix: the .fix provisioner's fingerprint failed"* ]]
  run pmm_validate image d
  [[ "$output" == *"provision/20-x.fix: its fingerprint failed"* ]]
  cp "$T/fix.bad" "$ANFS_PMM_CONFIG_HOME/provisioners/fix"
  run build_key local/d arm64
  run pmm_validate image d
  [ "$status" -ne 0 ]
  [[ "$output" == *"provision/20-x.fix: bad step: no hosts"* ]]
  run cmd_image_build d
  echo "$output"
  [ "$status" -ne 0 ]
  not grep -q qemu-system "$PMM_CALLS"
}

@test "validate: a step nothing provides fails, naming the extension; so does one with none, and what check prints" {
  d="$_PMM_IMAGES_DIR/d"
  echo '- hosts: all' > "$d/provision/50-site.yml"
  echo x > "$d/provision/README"
  echo step > "$d/provision/20-x.fix"
  : > "$d/provision/30-empty.fix"
  mkdir -p "$d/provision/roles"; echo x > "$d/provision/roles/main.yml"
  echo 'ansible is not installed (ppm install stack/ansible)' > "$FIX/missing"
  load_images
  run pmm_validate image d
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"provision/50-site.yml: nothing provides .yml steps: install the package that does"* ]]
  [[ "$output" == *"provision/README has no extension: a step's provisioner is its extension"* ]]
  [[ "$output" == *".fix steps: ansible is not installed (ppm install stack/ansible)"* ]]
  [[ "$output" == *"provision/30-empty.fix is empty"* ]]
  [[ "$output" != *"roles"* ]]
  [ "$(nrows fail)" -eq 3 ] && [ "$(nrows warn)" -eq 1 ]
  # in a tree (--staged, --at: the pre-commit hook) what this host lacks is a warn (c4dbf876)
  source "$ANFS_LIB/validate.sh"
  _ANFS_VALIDATE_TREE="$T/tree" run pmm_validate image d
  echo "$output"
  [[ "$output" == *$'\twarn\tprovision/50-site.yml: nothing provides .yml steps'* ]]
  [[ "$output" == *$'\twarn\t.fix steps: ansible is not installed'* ]]
  [ "$(nrows fail)" -eq 1 ] && [ "$(nrows warn)" -eq 3 ]
  # and nothing is built from it
  run cmd_image_build d
  [ "$status" -ne 0 ]
  [[ "$output" == *"nothing provides .yml steps"* ]]
  not grep -q qemu-system "$PMM_CALLS"
  # check says nothing: only what nothing provides is left
  rm "$FIX/missing" "$d/provision/README" "$d/provision/50-site.yml"
  run pmm_validate image d
  [ "$status" -eq 0 ]
  [ "$(nrows fail)" -eq 0 ] && [ "$(nrows warn)" -eq 1 ]
}

@test "steps of mixed provisioners run in name order; a .sh step sees ANFS_PMM_IMAGE_* and none of the host's" {
  d="$_PMM_IMAGES_DIR/d"
  echo 'echo a' > "$d/provision/10-a.sh"
  echo b > "$d/provision/20-b.fix"
  echo 'echo c' > "$d/provision/30-c.sh"
  echo d > "$d/provision/40-d.fix"
  load_images
  run cmd_image_build d
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"  10-a.sh"*"  20-b.fix"*"  30-c.sh"*"  40-d.fix"*"  finalize"* ]]
  [ "$(grep -c "'bash' '-s'" "$PMM_CALLS")" -eq 3 ]   # the two scripts and finalize
  sh=$(grep "'bash' '-s'" "$PMM_CALLS" | head -n1)
  echo "$sh"
  [[ "$sh" == "ssh sudo -n -- 'env' "*"'ANFS_PMM_IMAGE_ARCH=arm64'"*"'ANFS_PMM_IMAGE_FILES='"*"'ANFS_PMM_IMAGE_NAME=d'"*"'ANFS_PMM_IMAGE_USER=pmm'"*" 'bash' '-s'" ]]
  [[ "$sh" == *"'ANFS_PMM_IMAGE_BACKEND=qemu'"*"'ANFS_PMM_IMAGE_DISTRO=debian'"* ]]
  [[ "$sh" == *"'ANFS_PMM_IMAGE_SSH_PUBKEY=ssh-ed25519 AAAAstub pmm'"* ]]
  [[ "$sh" != *GUEST* && "$sh" != *ANFS_PMM_IMAGE_DIR* && "$sh" != *ANFS_PMM_IMAGE_WORK_DIR* ]]
  # the order they reached the guest in
  [ "$(grep -n "'bash' '-s'\|'id' '-u'" "$PMM_CALLS" | sed "s/.*'id' '-u'.*/fix/; s/.*'bash' '-s'.*/sh/" | paste -sd' ' -)" = "sh fix sh fix sh" ]
}

@test "the sh provisioner: the script reaches bash in the guest as it is, with what it was told" {
  local_ssh
  echo key > "$T/k"; echo pub > "$T/k.pub"
  guest_ssh_qemu "$T/g" "$T/k" 2222 pmm
  printf '%s\n' 'echo "name=$ANFS_PMM_IMAGE_NAME files=$ANFS_PMM_IMAGE_FILES key=$ANFS_PMM_IMAGE_SSH_PUBKEY dir=${ANFS_PMM_IMAGE_DIR:-unset} exec=${ANFS_PMM_IMAGE_GUEST_EXEC:-unset}"' 'exit 4' > "$T/s.sh"
  run env ANFS_PMM_IMAGE_GUEST_EXEC="$T/g/exec" ANFS_PMM_IMAGE_NAME="a b" ANFS_PMM_IMAGE_FILES= ANFS_PMM_IMAGE_SSH_PUBKEY="ssh-ed25519 AAA it's" \
    ANFS_PMM_IMAGE_DIR=/host ANFS_PMM_IMAGE_WORK_DIR=/host/w "$ANFS_PMM_LIB_HOME/provisioners/sh" run "$T/s.sh"
  echo "$output"
  [ "$status" -eq 4 ]
  [ "$output" = "name=a b files= key=ssh-ed25519 AAA it's dir=unset exec=unset" ]
  [ "$("$ANFS_PMM_LIB_HOME/provisioners/sh" fingerprint "$T/s.sh")" = "$T/s.sh" ]
  run "$ANFS_PMM_LIB_HOME/provisioners/sh" check
  [ "$status" -eq 0 ] && [ -z "$output" ]
  run "$ANFS_PMM_LIB_HOME/provisioners/sh" frobnicate
  [ "$status" -ne 0 ]
}

@test "the sh provisioner: a machine's step sees ANFS_PMM_MACHINE_NAME, _SOURCE and the machine's environment:, not _ENV (f770e4b7)" {
  local_ssh
  echo key > "$T/k"; echo pub > "$T/k.pub"
  guest_ssh_qemu "$T/g" "$T/k" 2222 pmm
  printf '%s\n' 'set -u' 'echo "name=$ANFS_PMM_MACHINE_NAME source=$ANFS_PMM_MACHINE_SOURCE role=$ROLE env=${ANFS_PMM_MACHINE_ENV:-unset}"' > "$T/node.sh"
  run env ANFS_PMM_IMAGE_GUEST_EXEC="$T/g/exec" ANFS_PMM_IMAGE_NAME=deb ANFS_PMM_MACHINE_NAME=lab-box ANFS_PMM_MACHINE_SOURCE=lab \
    ANFS_PMM_MACHINE_ENV=ROLE ROLE=web "$ANFS_PMM_LIB_HOME/provisioners/sh" run "$T/node.sh"
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$output" = "name=lab-box source=lab role=web env=unset" ]
}

# A source that is a git repository with one commit
git_source() {
  add_source "$1"
  git -C "$T/srcs/$1" init -q
  echo one > "$T/srcs/$1/f"
  commit "$1" one
}
# A git source of the tool's own list (anfs/kernel's and anfs/extensions's place: sources of the
# organisation anfs, at sources/anfs/<label>): what every guest gets
git_sys_source() {
  mkdir -p "$T/srcs/$1" "$HOME/.local/share/anfs/sources/anfs"
  ln -sfn "$T/srcs/$1" "$HOME/.local/share/anfs/sources/anfs/$1"
  export _ANFS_MACHINE_DEFAULT="$T/default-machine.yml"
  [[ -f "$_ANFS_MACHINE_DEFAULT" ]] || printf 'organizations:\n  anfs: {origin: anfs-io, resolve: auto, sources: {}}\n' > "$_ANFS_MACHINE_DEFAULT"
  yq -i ".organizations.anfs.sources.\"$1\" = {\"origin\": \"$T/srcs/$1\"}" "$_ANFS_MACHINE_DEFAULT"
  git -C "$T/srcs/$1" init -q
  echo one > "$T/srcs/$1/f"
  commit "$1" one
}
commit() { git -C "$T/srcs/$1" add -A && git -C "$T/srcs/$1" -c user.name=t -c user.email=t@t commit -q -m "$2"; }

@test "the anfs step, host mode: the key changes when a source gains a commit, or a change; pushed mode's does not" {
  git_sys_source s1
  git_source u1     # a user source: an image's guest gets none, so it is not in the key
  d="$_PMM_IMAGES_DIR/d"
  echo 'sources: host' > "$d/provision/50-toolkit.anfs"
  load_images
  run pmm_validate image d
  echo "$output"
  [ "$status" -eq 0 ]
  k1=$(build_key local/d arm64)
  [ "$(build_key local/d arm64)" = "$k1" ]
  echo two > "$T/srcs/s1/f"
  k2=$(build_key local/d arm64)
  [ "$k2" != "$k1" ]
  commit s1 two
  k3=$(build_key local/d arm64)
  [ "$k3" != "$k2" ] && [ "$k3" != "$k1" ]
  echo two > "$T/srcs/u1/f"; commit u1 two
  [ "$(build_key local/d arm64)" = "$k3" ]
  # another source is another build
  git_sys_source s2
  [ "$(build_key local/d arm64)" != "$k3" ]
  # pushed: the guest clones them, so what the host has is not part of it
  echo 'sources: pushed' > "$d/provision/50-toolkit.anfs"
  k4=$(build_key local/d arm64)
  echo three > "$T/srcs/s1/f"; commit s1 three
  [ "$(build_key local/d arm64)" = "$k4" ]
  echo 'sources: sideways' > "$d/provision/50-toolkit.anfs"
  run pmm_validate image d
  [ "$status" -ne 0 ]
  [[ "$output" == *"provision/50-toolkit.anfs: anfs: 50-toolkit.anfs: sources must be host or pushed (or a list of sources), not 'sideways'"* ]]
}

@test "the anfs provisioner: runs on the host, and reaches the guest only through what it is given" {
  git_sys_source s1
  git_source u1     # a user source the step does not ask for: never copied
  # a guest that is not ssh: the two command lines log what they are asked, and answer for ~u
  printf '%s\n' '#!/bin/sh' 'echo "exec $*" >> "$FIX/guest"' 'case "$*" in "sh -c echo ~u") echo /home/u ;; su*) cat > "$FIX/script" ;; esac' > "$T/gexec"
  printf '%s\n' '#!/bin/sh' 'echo "push $*" >> "$FIX/guest"' > "$T/gpush"
  chmod +x "$T/gexec" "$T/gpush"
  mkdir -p "$T/work"
  anfs() { env ANFS_PMM_IMAGE_GUEST_EXEC="$T/gexec" ANFS_PMM_IMAGE_GUEST_PUSH="$T/gpush" ANFS_PMM_IMAGE_GUEST_TRANSPORT=buildah \
    ANFS_PMM_IMAGE_USER=u ANFS_PMM_IMAGE_WORK_DIR="$T/work" "$ANFS_PMM_LIB_HOME/provisioners/anfs" "$@"; }
  printf 'sources: host\nrepo: git@x:me/dots.git\npackages: [anfs/zsh, anfs/git]\n' > "$T/50-kit.anfs"
  run anfs check
  [ "$status" -eq 0 ] && [ -z "$output" ]
  run anfs fingerprint "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  [ "$output" = "$T/50-kit.anfs"$'\n'"$T/work/sources" ]
  [[ "$(cat "$T/work/sources")" =~ ^anfs/s1\ [0-9a-f]{40}\ [0-9a-f]{12}$ ]]
  run anfs run "$T/50-kit.anfs"
  echo "$output"; cat "$FIX/guest" "$FIX/script"
  [ "$status" -eq 0 ]
  [[ "$output" == *"copying source anfs/s1"*"anfs install (host; sources: anfs/anfs anfs/s1; anfs/zsh anfs/git)"* ]]
  [[ "$output" != *"copying source u1"* ]]
  src=$(cd "$T/srcs/s1" && pwd -P)
  [ "$(cat "$FIX/guest")" = "exec sh -c echo ~u
push $src /home/u/.local/share/anfs/host-sources/anfs/s1
exec chown -R u: /home/u/.local
exec su -l u -c bash -l -s" ]
  # install.sh links what the lists name from the copies (--sources): no machine.yml is written
  # for a guest that gets no source of its own list
  grep -qx "bash '/home/u/.local/share/anfs/host-sources/anfs/kernel/install.sh' --sources '/home/u/.local/share/anfs/host-sources' --repo 'git@x:me/dots.git' 'anfs/zsh' 'anfs/git'" "$FIX/script"
  not grep -q 'machine.yml' "$FIX/script"
  # repo: naming a host source is its copy, so an unpushed repo is what the guest gets
  printf 'sources: host\nrepo: u1\n' > "$T/50-kit.anfs"
  run anfs run "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  grep -qx "bash '/home/u/.local/share/anfs/host-sources/anfs/kernel/install.sh' --sources '/home/u/.local/share/anfs/host-sources' --repo '/home/u/.local/share/anfs/host-sources/u1/anfs'" "$FIX/script"
  printf 'sources: host\nrepo: git@x:me/dots.git\npackages: [anfs/zsh, anfs/git]\n' > "$T/50-kit.anfs"
  : > "$FIX/guest"
  [ "$(head -n1 "$FIX/script")" = 'set -euo pipefail' ]
  grep -q 'export XDG_RUNTIME_DIR="/run/user/$(id -u)"' "$FIX/script"
  # pushed: nothing is copied; install.sh is fetched in the guest, from where the step says
  : > "$FIX/guest"
  printf 'installer: https://x/install.sh\n' > "$T/50-kit.anfs"
  [ "$(anfs fingerprint "$T/50-kit.anfs")" = "$T/50-kit.anfs" ]
  run anfs run "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  [ "$(cat "$FIX/guest")" = "exec su -l u -c bash -l -s" ]
  grep -qx "curl -fsSL 'https://x/install.sh' | bash -s --" "$FIX/script"
  # every value of the step is quoted for the guest's shell
  printf 'packages: [anfs/zsh, "a; touch /tmp/x", "it'"'"'s"]\n' > "$T/50-kit.anfs"
  run anfs run "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  grep -qxF "curl -fsSL 'https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh' | bash -s -- 'anfs/zsh' 'a; touch /tmp/x' 'it'\''s'" "$FIX/script"
  # a key that is not one is refused, by every verb: a misspelt sources: is not the default
  printf 'source: host\nbogus: 1\n' > "$T/50-kit.anfs"
  for v in fingerprint run; do
    run anfs "$v" "$T/50-kit.anfs"
    [ "$status" -ne 0 ]
    [[ "$output" == *"50-kit.anfs: source bogus: not a key of an .anfs step (sources, repo, packages, installer)"* ]]
  done
  # a guest without the user
  printf '%s\n' '#!/bin/sh' 'echo "~u"' > "$T/gexec"
  printf 'sources: host\n' > "$T/50-kit.anfs"
  run anfs run "$T/50-kit.anfs"
  [ "$status" -ne 0 ]
  [[ "$output" == *"the guest has no user 'u'"* ]]
}

@test "the anfs provisioner, what goes inside: a machine's organisation by convention, sources: overrides, never the person's own (anfs-j9p7)" {
  git_sys_source kernel
  git_sys_source extensions
  git_source lgat
  git_source cnfs
  git_source me
  # the person's own organisation: the highest-priority one of the machine's list a bare name reaches
  printf 'organizations:\n  me: {priority: 1, resolve: auto, sources: {anfs: {origin: "%s"}}}\n  lgat: {sources: {anfs: {origin: "git@github.com:lgat-io/anfs"}}}\n  cnfs: {sources: {anfs: {origin: "%s"}}}\n' \
    "$T/srcs/me" "$T/srcs/cnfs" > "$HOME/.config/anfs/machine.yml"
  printf '%s\n' '#!/bin/sh' 'echo "exec $*" >> "$FIX/guest"' 'case "$*" in "sh -c echo ~u") echo /home/u ;; su*) cat > "$FIX/script" ;; esac' > "$T/gexec"
  printf '%s\n' '#!/bin/sh' 'echo "push $*" >> "$FIX/guest"' > "$T/gpush"
  chmod +x "$T/gexec" "$T/gpush"
  mkdir -p "$T/work"
  anfs() { env ANFS_PMM_IMAGE_GUEST_EXEC="$T/gexec" ANFS_PMM_IMAGE_GUEST_PUSH="$T/gpush" ANFS_PMM_IMAGE_GUEST_TRANSPORT=buildah \
    ANFS_PMM_IMAGE_USER=u ANFS_PMM_IMAGE_WORK_DIR="$T/work" ANFS_PMM_MACHINE_NAME=lgat-solana "$ANFS_PMM_LIB_HOME/provisioners/anfs" "$@"; }
  pushes() { sed -n 's|^push [^ ]* /home/u/.local/share/anfs/host-sources/||p' "$FIX/guest" | paste -sd' ' -; }
  # a machine lgat defines: lgat, with anfs/kernel and anfs/extensions; not cnfs, not me
  printf 'sources: host\n' > "$T/50-kit.anfs"
  : > "$FIX/guest"
  ANFS_PMM_MACHINE_SOURCE=lgat run anfs run "$T/50-kit.anfs"
  echo "$output"; cat "$FIX/script"
  [ "$status" -eq 0 ]
  [ "$(pushes)" = "lgat/anfs anfs/kernel anfs/extensions" ]
  [[ "$output" == *"anfs install (host; sources: anfs/anfs anfs/kernel anfs/extensions lgat/anfs)"* ]]
  grep -qx '  lgat:' "$FIX/script"
  grep -qx '      anfs: {origin: "/home/u/.local/share/anfs/host-sources/lgat/anfs"}' "$FIX/script"
  not grep -q 'cnfs\|  me:\|resolve: auto' "$FIX/script"
  grep -q 'anfs/machine.yml' "$FIX/script"
  ANFS_PMM_MACHINE_SOURCE=lgat run anfs fingerprint "$T/50-kit.anfs"
  [ "$(cut -d' ' -f1 "$T/work/sources" | paste -sd' ' -)" = "lgat/anfs anfs/kernel anfs/extensions" ]
  # the script writes the guest's list
  g="$T/guest-home"; mkdir -p "$g"
  HOME="$g" XDG_CONFIG_HOME= bash -c "$(sed -n '/^f=/,/^PMM_USER_LIST$/p' "$FIX/script")"
  [ "$(yq -r '.organizations.lgat.sources.anfs.origin' "$g/.config/anfs/machine.yml")" = /home/u/.local/share/anfs/host-sources/lgat/anfs ]
  # pushed: the guest clones lgat from its url
  printf 'sources: pushed\n' > "$T/50-kit.anfs"
  : > "$FIX/guest"
  ANFS_PMM_MACHINE_SOURCE=lgat run anfs run "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  [ -z "$(pushes)" ]
  grep -qx '      anfs: {origin: "git@github.com:lgat-io/anfs"}' "$FIX/script"
  # ...but not a source the host has at a local path
  ANFS_PMM_MACHINE_SOURCE=cnfs run anfs run "$T/50-kit.anfs"
  [ "$status" -ne 0 ]
  [[ "$output" == *"cnfs/anfs is at a local path on this host"*"sources: {host: [cnfs]}"* ]]
  # sources: overrides: a list (host mode), a one-key map, none
  printf 'sources: [cnfs]\n' > "$T/50-kit.anfs"
  : > "$FIX/guest"
  ANFS_PMM_MACHINE_SOURCE=lgat run anfs run "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  [ "$(pushes)" = "cnfs/anfs anfs/kernel anfs/extensions" ]
  printf 'sources: {pushed: [lgat]}\n' > "$T/50-kit.anfs"
  run anfs run "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  grep -qx '      anfs: {origin: "git@github.com:lgat-io/anfs"}' "$FIX/script"
  printf 'sources: []\n' > "$T/50-kit.anfs"
  : > "$FIX/guest"
  ANFS_PMM_MACHINE_SOURCE=lgat run anfs run "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  [ "$(pushes)" = "anfs/kernel anfs/extensions" ]
  not grep -q 'machine.yml' "$FIX/script"
  # the person's own source goes in no VM: by convention it is left out, named it is refused
  printf 'sources: host\n' > "$T/50-kit.anfs"
  : > "$FIX/guest"
  ANFS_PMM_MACHINE_SOURCE=me run anfs run "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  [[ "$output" == *"me is your own organisation: it goes in no VM"* ]]
  [ "$(pushes)" = "anfs/kernel anfs/extensions" ]
  printf 'sources: [me]\n' > "$T/50-kit.anfs"
  run anfs run "$T/50-kit.anfs"
  [ "$status" -ne 0 ]
  [[ "$output" == *"me is your own organisation: it goes in no VM"* ]]
  printf 'sources: [nope]\n' > "$T/50-kit.anfs"
  run anfs fingerprint "$T/50-kit.anfs"
  [ "$status" -ne 0 ]
  [[ "$output" == *"nope is not one of this host's organisations"* ]]
  printf 'sources: {sideways: [lgat]}\n' > "$T/50-kit.anfs"
  run anfs fingerprint "$T/50-kit.anfs"
  [ "$status" -ne 0 ]
  # an image's step (no machine) gets no user source
  printf 'sources: host\n' > "$T/50-kit.anfs"
  : > "$FIX/guest"
  run anfs run "$T/50-kit.anfs"
  [ "$status" -eq 0 ]
  [ "$(pushes)" = "anfs/kernel anfs/extensions" ]
}

@test "the anfs provisioner: an organisation goes in with all its sources, each at <org>/<label> (anfs-t0r8s)" {
  git_sys_source kernel
  git_source lgat
  mkdir -p "$T/srcs/mkt" "$HOME/.local/share/anfs/sources/lgat"
  git -C "$T/srcs/mkt" init -q; echo one > "$T/srcs/mkt/f"; commit mkt one
  ln -sfn "$T/srcs/mkt" "$HOME/.local/share/anfs/sources/lgat/marketing"
  printf 'organizations:\n  lgat: {priority: 2, sources: {anfs: {origin: "%s"}, marketing: {origin: "git@github.com:lgat-io/marketing"}}}\n' "$T/srcs/lgat" > "$HOME/.config/anfs/machine.yml"
  printf '%s\n' '#!/bin/sh' 'echo "exec $*" >> "$FIX/guest"' 'case "$*" in "sh -c echo ~u") echo /home/u ;; su*) cat > "$FIX/script" ;; esac' > "$T/gexec"
  printf '%s\n' '#!/bin/sh' 'echo "push $*" >> "$FIX/guest"' > "$T/gpush"
  chmod +x "$T/gexec" "$T/gpush"
  mkdir -p "$T/work"
  anfs() { env ANFS_PMM_IMAGE_GUEST_EXEC="$T/gexec" ANFS_PMM_IMAGE_GUEST_PUSH="$T/gpush" ANFS_PMM_IMAGE_GUEST_TRANSPORT=buildah \
    ANFS_PMM_IMAGE_USER=u ANFS_PMM_IMAGE_WORK_DIR="$T/work" ANFS_PMM_MACHINE_NAME=lgat-web "$ANFS_PMM_LIB_HOME/provisioners/anfs" "$@"; }
  pushes() { sed -n 's|^push [^ ]* /home/u/.local/share/anfs/host-sources/||p' "$FIX/guest" | paste -sd' ' -; }
  printf 'sources: [lgat]\n' > "$T/50-kit.anfs"
  : > "$FIX/guest"
  run anfs run "$T/50-kit.anfs"
  echo "$output"; cat "$FIX/script"
  [ "$status" -eq 0 ]
  [ "$(pushes)" = "lgat/anfs lgat/marketing anfs/kernel" ]
  grep -qx '    priority: 2' "$FIX/script"
  grep -qx '      anfs: {origin: "/home/u/.local/share/anfs/host-sources/lgat/anfs"}' "$FIX/script"
  grep -qx '      marketing: {origin: "/home/u/.local/share/anfs/host-sources/lgat/marketing"}' "$FIX/script"
  # pushed: each with its own url; a local path cannot be cloned
  printf 'sources: {pushed: [lgat]}\n' > "$T/50-kit.anfs"
  run anfs run "$T/50-kit.anfs"
  [ "$status" -ne 0 ]
  [[ "$output" == *"lgat/anfs is at a local path on this host"* ]]
  # sources: lists organisations, never a source
  printf 'sources: [lgat/marketing]\n' > "$T/50-kit.anfs"
  run anfs fingerprint "$T/50-kit.anfs"
  [ "$status" -ne 0 ]
  [[ "$output" == *"lgat/marketing is a source: sources: lists organisations (lgat)"* ]]
}

@test "tart: the steps are root through an askpass helper pmm installs first and removes after the last" {
  mkdir -p "$HOME/.tart"
  m="$_PMM_IMAGES_DIR/m"
  mkdir -p "$m/provision" "$m/files"
  printf 'backend: tart\ndistro: macos\narch: [arm64]\nbase: base-vm\nuser: {name: owner, bootstrap: {name: admin, password: s3cret}}\n' > "$m/image.yml"
  echo 'echo p' > "$m/provision/10-p.sh"; echo x > "$m/provision/20-x.fix"; echo f > "$m/files/f"
  echo stopped > "$TART_STUB/base-vm"
  _tart_shutdown() { kill "$2" 2>/dev/null || true; command sleep 0.2; }
  sleep() { [[ "$1" == 20 ]] || command sleep "$@"; }   # the wait for the reboot
  load_images
  run cmd_image_build m
  echo "$output"; cat "$PMM_CALLS"
  [ "$status" -eq 0 ]
  [[ "$output" == *"  10-p.sh"*"  20-x.fix"*"Rebooting"* ]]
  key=$(meta_get m arm64 .cache_key)
  [ -f "$TART_STUB/pmm-image-m-$key" ]
  # the helper goes in, every step is root through it, and it comes out before the reboot
  [ "$(grep -n 'pmm-askpass\|shutdown -r' "$PMM_CALLS" | sed -E "s/^[0-9]+:ssh //; s/^umask.*/install/; s/^SUDO_ASKPASS=\/tmp\/pmm-askpass sudo -A -- .*tar -C.*/files/; s/^SUDO_ASKPASS=\/tmp\/pmm-askpass sudo -A -- .*'bash' '-s'$/sh/; s/^SUDO_ASKPASS=\/tmp\/pmm-askpass sudo -A -- 'id' '-u'$/fix/; s/^SUDO_ASKPASS=\/tmp\/pmm-askpass sudo -A -- 'sh' '-c'.*pushed'$/fix-push/; s/^SUDO_ASKPASS=\/tmp\/pmm-askpass sudo -A -- 'rm' '-rf' '\/tmp\/pmm-files'$/files-out/; s/^rm -f \/tmp\/pmm-askpass$/remove/; s/.*shutdown -r.*/reboot/" | paste -sd' ' -)" = "install files sh fix fix-push files-out remove reboot" ]
  # the provisioner is told how to be root, never the password
  e="$FIX/env.20-x.fix"
  not grep -q s3cret "$e" "$FIX/rest.20-x.fix"
  not grep -rq s3cret "$ANFS_PMM_STATE_HOME"
  grep -qx 'ANFS_PMM_IMAGE_BACKEND=tart' "$e"
  grep -qx 'ANFS_PMM_IMAGE_USER=owner' "$e"
  grep -qx 'ANFS_PMM_IMAGE_GUEST_USER=admin' "$e"
  grep -qx 'ANFS_PMM_IMAGE_GUEST_HOST=192.168.64.9' "$e"
  grep -qx 'ANFS_PMM_IMAGE_FILES=/tmp/pmm-files' "$e"
  grep -qx 'ANFS_PMM_IMAGE_SSH_PUBKEY=ssh-ed25519 AAAAstub pmm' "$e"
  [ ! -e "$ANFS_PMM_STATE_HOME/build/m-arm64" ]
  # test.sh the same way, in a clone that is deleted with the helper in it
  echo 'true' > "$m/test.sh"
  : > "$PMM_CALLS"
  run cmd_image_test m
  echo "$output"; cat "$PMM_CALLS"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Tested local/m (tart)"* ]]
  [ "$(meta_get m arm64 .tested_key)" = "$key" ]
  grep -q "^ssh umask 077; cat > /tmp/pmm-askpass" "$PMM_CALLS"
  t=$(grep "'bash' '-s'" "$PMM_CALLS")
  [[ "$t" == "ssh SUDO_ASKPASS=/tmp/pmm-askpass sudo -A -- 'env' "*"'ANFS_PMM_IMAGE_BACKEND=tart'"*"'ANFS_PMM_IMAGE_FILES='"*"'ANFS_PMM_IMAGE_NAME=m'"*" 'bash' '-s'" ]]
  [[ "$t" != *GUEST* ]]
  grep -qx "tart delete pmm-image-m-test" "$PMM_CALLS"
  [ ! -e "$TART_STUB/pmm-image-m-test" ] && [ -f "$TART_STUB/pmm-image-m-$key" ]
  [ ! -e "$ANFS_PMM_STATE_HOME/build/test-m-arm64" ]
  not grep -rq s3cret "$ANFS_PMM_STATE_HOME"
  # one that fails: not tested, and nothing of the test is left
  yq -i 'del(.tested_key)' "$BUILDS/m/arm64/meta.yml"
  export PMM_STUB_FAIL_SCRIPT=1; : > "$T/fail-next"
  run cmd_image_test m
  [ "$status" -ne 0 ]
  [[ "$output" == *"The test of local/m (tart) FAILED"* ]]
  [ -z "$(meta_get m arm64 .tested_key)" ]
  [ ! -e "$TART_STUB/pmm-image-m-test" ] && [ ! -e "$ANFS_PMM_STATE_HOME/build/test-m-arm64" ]
}

@test "user.authorized_keys: appended as root through the guest's exec, before the first step" {
  d="$_PMM_IMAGES_DIR/d"
  image "$d" "$(deb_yml 'user: {name: dev, authorized_keys: ["ssh-ed25519 AAAA one", "ssh-ed25519 BBBB two"]}')"
  echo 'echo a' > "$d/provision/10-a.sh"
  load_images
  run cmd_image_build d
  echo "$output"; cat "$PMM_CALLS"
  [ "$status" -eq 0 ]
  [ "$(grep -n "authorized_keys\|'bash' '-s'" "$PMM_CALLS" | head -n1 | sed 's/^[0-9]*://')" = "ssh sudo -n -- 'sh' '-c' 'cat >> ~dev/.ssh/authorized_keys'" ]
  # a child's root already has them
  image "$_PMM_IMAGES_DIR/c" "from: d"
  load_images
  : > "$PMM_CALLS"
  run cmd_image_build c
  [ "$status" -eq 0 ]
  not grep -q authorized_keys "$PMM_CALLS"
}

@test "nothing in the repository names a PIM_ variable" {
  run grep -rn 'PIM_' "$BATS_TEST_DIRNAME/../../.." --exclude-dir=.git --exclude=provision.bats
  echo "$output"
  [ "$status" -ne 0 ]
}
