#!/usr/bin/env bats
# pmm __migrate (anfs-384f5, planet): tools/pmm's machines, snapshots, builds and keys moved to
# their organisations' places and the cache; the overlays pointed at the moved disks; idempotent;
# refused while a machine runs. A fake qemu-img keeps each disk's backing file beside it.

load helper
bats_require_minimum_version 1.5.0

setup() {
  _setup_home
  # qemu-img that remembers what a disk stands on (<disk>.backing), first on PATH
  mkdir -p "$T/bin"
  cat > "$T/bin/qemu-img" <<'EOF'
#!/usr/bin/env bash
echo "qemu-img $*" >> "$PMM_CALLS"
case "$1" in
  create)
    b="" f=""
    while [[ $# -gt 0 ]]; do case "$1" in -b) b="$2"; shift ;; *.qcow2) f="$1" ;; esac; shift; done
    : > "$f"; [[ -z "$b" ]] || printf '%s' "$b" > "$f.backing" ;;
  rebase)
    b="" f=""
    while [[ $# -gt 0 ]]; do case "$1" in -b) b="$2"; shift ;; *.qcow2) f="$1" ;; esac; shift; done
    printf '%s' "$b" > "$f.backing" ;;
  info)
    for f; do :; done
    if [[ -f "$f.backing" ]]; then printf '{"backing-filename": "%s"}\n' "$(cat "$f.backing")"; else echo '{}'; fi ;;
esac
EOF
  chmod +x "$T/bin/qemu-img"
  export PATH="$T/bin:$PATH"
  [ "$(command -v qemu-img)" = "$T/bin/qemu-img" ]
  export ANFS_SPACE=acme
  O="$ANFS_PMM_DATA_HOME" ORGS="$XDG_DATA_HOME/anfs/organizations" B="$XDG_CACHE_HOME/anfs/images"
  # a build, its key, a machine on it with a snapshot, a job's test VM, a space's project's machine
  mkdir -p "$O/images/deb/arm64" "$O/keys/deb" "$O/machines/web1" "$O/snapshots/web1/s1" "$O/snapshots/web1/.layers"
  printf 'id: anfs/deb\nname: deb\narch: arm64\nbackend: qemu\ncache_key: k1\ndisk: k1.qcow2\n' > "$O/images/deb/arm64/meta.yml"
  : > "$O/images/deb/arm64/k1.qcow2"
  echo priv > "$O/keys/deb/id_ed25519"; echo pub > "$O/keys/deb/id_ed25519.pub"
  BASE="$O/images/deb/arm64/k1.qcow2"
  printf 'image: anfs/deb\narch: arm64\nbackend: qemu\nkey: k1\nbase: %s\nsshkey: %s\n' "$BASE" "$O/keys/deb/id_ed25519" > "$O/machines/web1/state.yml"
  qemu-img create -q -f qcow2 -b "$BASE" -F qcow2 "$O/machines/web1/disk.qcow2"
  qemu-img create -q -f qcow2 -b "$BASE" -F qcow2 "$O/snapshots/web1/.layers/l1.qcow2"
  cp "$O/machines/web1/state.yml" "$O/snapshots/web1/s1/state.yml"
  ln -s ../.layers/l1.qcow2 "$O/snapshots/web1/s1/disk.qcow2"
  mkdir -p "$ORGS/anfs/jobs/navy/machines/vm1" "$O/machines/vm1/m"
  : > "$ORGS/anfs/jobs/navy/machines/vm1/pmm.yml"
  printf 'image: anfs/deb\nbackend: qemu\nfile: %s\nproject: vm1\n' "$ORGS/anfs/jobs/navy/machines/vm1/pmm.yml" > "$O/machines/vm1/m/state.yml"
  mkdir -p "$ORGS/anfs/spaces/tech/lab" "$O/machines/lab/a"
  : > "$ORGS/anfs/spaces/tech/lab/pmm.yml"
  printf 'image: anfs/deb\nbackend: tart\nfile: %s\nproject: lab\n' "$ORGS/anfs/spaces/tech/lab/pmm.yml" > "$O/machines/lab/a/state.yml"
  export _ANFS_MIGRATE_MAP="$T/map.tsv"
  : > "$_ANFS_MIGRATE_MAP"
}

@test "migrate -n: every move said, nothing changed" {
  run "$PMM" __migrate -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"images/deb"*"move"*"images/anfs/deb"* ]]
  [[ "$output" == *"keys/deb"*"images/anfs/deb/.key"* ]]
  [[ "$output" == *"machines/web1"*"organizations/acme/machines/web1"* ]]
  [[ "$output" == *"snapshots/web1"*"acme/machines/web1/snapshots"* ]]
  [[ "$output" == *"machines/vm1/m"*"anfs/jobs/navy/machines/vm1/m"* ]]
  [[ "$output" == *"machines/lab/a"*"organizations/anfs/machines/lab/a"* ]]
  [[ "$output" == *"rebase"* ]]
  [ -f "$O/machines/web1/state.yml" ] && [ ! -e "$ORGS/acme" ] && [ ! -e "$B" ]
}

@test "migrate: moves them, the key copied in, the disks rebased, the records rewritten" {
  run "$PMM" __migrate </dev/null
  [ "$status" -eq 0 ]
  local M="$ORGS/acme/machines/web1" NB="$B/anfs/deb/arm64/k1.qcow2"
  [ -f "$NB" ] && [ -f "$B/anfs/deb/.key/id_ed25519" ]
  [ -f "$M/state.yml" ] && [ -f "$M/snapshots/s1/state.yml" ] && [ -L "$M/snapshots/s1/disk.qcow2" ]
  [ -e "$M/snapshots/s1/disk.qcow2" ]
  [ "$(cat "$M/ssh/id_ed25519")" = priv ]
  [ "$(yq -r .sshkey "$M/state.yml")" = "$M/ssh/id_ed25519" ]
  [ "$(yq -r .base "$M/state.yml")" = "$NB" ]
  [ "$(cat "$M/disk.qcow2.backing")" = "$NB" ]
  [ "$(cat "$M/snapshots/.layers/l1.qcow2.backing")" = "$NB" ]
  [ -f "$ORGS/anfs/jobs/navy/machines/vm1/m/state.yml" ]
  [ -f "$ORGS/anfs/machines/lab/a/state.yml" ]
  [ ! -e "$O/machines" ] && [ ! -e "$O/snapshots" ] && [ ! -e "$O/images" ] && [ ! -e "$O/keys" ]
  grep -q "^$O/machines/web1	$M\$" "$_ANFS_MIGRATE_MAP"
  # pmm finds them where they are now
  run "$PMM" list --json </dev/null
  [[ "$output" == *web1* ]]
  # again: nothing to do
  : > "$_ANFS_MIGRATE_MAP"
  run "$PMM" __migrate </dev/null
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -s "$_ANFS_MIGRATE_MAP" ]
}

@test "migrate --check: refused while a machine runs, the stop said" {
  mkdir -p "$ANFS_PMM_STATE_HOME/run/web1"
  # its qemu, as pmm knows a machine's process (mach_pid_own: qemu, with its QMP socket)
  (exec -a "qemu-system-aarch64 -qmp unix:$(mach_sock web1),server=on,wait=off" sleep 30) >/dev/null 2>&1 &
  echo $! > "$ANFS_PMM_STATE_HOME/run/web1/pid"
  run --separate-stderr "$PMM" __migrate --check </dev/null
  kill %1 2>/dev/null || true
  [ "$status" -eq 75 ]
  [[ "$stderr" == *"stop: the machine web1 (pmm down web1)"* ]]
  run "$PMM" __migrate --check </dev/null
  [ "$status" -eq 0 ]
}

@test "a machine made after: in this host's organisation, its own key in it" {
  run mach_place web2
  [ "$output" = "$ORGS/acme/machines/web2" ]
  _PMM_PROJECT_DIR="$ORGS/anfs/jobs/navy/machines/vm1" run mach_place vm1/x
  [ "$output" = "$ORGS/anfs/jobs/navy/machines/vm1/x" ]
  _PMM_PROJECT_DIR="$ORGS/anfs/spaces/tech/lab" run mach_place lab/y
  [ "$output" = "$ORGS/anfs/machines/lab/y" ]
}
