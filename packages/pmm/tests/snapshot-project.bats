#!/usr/bin/env bats
# A project's snapshot (anfs-74nh): snapshot create --all, reset --all, snapshot list --all, and a
# running machine snapshotted running (paused through QMP, not restarted). The machines are a
# pmm.yml's two, db and web (web depends_on db), started with the stubs; their build and disks
# are then small real qcow2 files and qemu-img is the real one, as in snapshot-qcow2.bats. QMP is
# a fake socat ($QMP_DIR: each socket's query-block, fail-<command> to make one fail); nothing
# boots. Skipped when qemu-img or qemu-io is not installed.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pmm/tests/snapshot-project.bats </dev/null
load ../../core/tests/not  # not <command>: core/tests/not.bash

load helper

setup() {
  export PMM_SNAPSHOT_LIVE=1   # the running path is opt-in since 0.18.1 (anfs-zi1pp); these test it
  setup_pmm
  local q io
  q=$(type -ap qemu-img | grep -v "/tests/stubs/" | head -n 1 || true)
  io=$(type -ap qemu-io | head -n 1 || true)
  [[ -n "$q" && -n "$io" ]] || skip "qemu-img and qemu-io are not installed"
  fake_build deb
  P="$T/work/app"
  mkdir -p "$P"
  printf 'machines:\n  web: {image: deb, depends_on: [db]}\n  db: {image: deb}\n' > "$P/pmm.yml"
  cd "$P" && load_machines
  cli_run up >/dev/null
  REAL="$T/real"
  mkdir -p "$REAL"
  ln -s "$q" "$REAL/qemu-img"
  ln -s "$io" "$REAL/qemu-io"
  export PATH="$REAL:$PATH"
  BASE="$PMM_DATA_HOME/images/deb/arm64/aaaaaaaaaaaaaaaa.qcow2"
  rm -f "$BASE"
  qemu-img create -q -f qcow2 "$BASE" 4M
  qemu-io -f qcow2 -c 'write -q -P 0x01 0 256k' "$BASE" >/dev/null
  local m
  for m in db web; do
    rm -f "$(disk $m)"
    qemu-img create -q -f qcow2 -b "$BASE" -F qcow2 "$(disk $m)"
  done
  export QMP_DIR="$T/qmp"
  mkdir -p "$QMP_DIR"
}

teardown() {
  local f
  for f in "$PMM_STATE_HOME"/run/*/pid "$PMM_STATE_HOME"/run/*/*/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}

disk() { echo "$PMM_DATA_HOME/machines/app/$1/disk.qcow2"; }
# the file a machine snapshotted running writes until it is stopped (live/<id>/, anfs-zi1pp)
live() { echo "$PMM_DATA_HOME/machines/app/$1/live/$(cat "$PMM_DATA_HOME/machines/app/$1/live/current")/disk.qcow2"; }
links() { stat -f %l "$1" 2>/dev/null || stat -c %h "$1"; }
snap() { echo "$PMM_DATA_HOME/snapshots/app/$1/$2/disk.qcow2"; }
put() { qemu-io -f qcow2 -c "write -q -P $2 $3 64k" "$1" >/dev/null; }
has() {
  local out
  out=$(qemu-io -f qcow2 -c "read -q -P $2 $3 64k" "$1" 2>&1)
  [[ "$out" != *"failed"* && "$out" != *"rror"* ]] || { echo "$1 at $3: $out"; return 1; }
}
inode() { stat -f %i "$1" 2>/dev/null || stat -c %i "$1"; }
backing() { qemu-img info --output=json "$1" | yq -p json -r '.["backing-filename"]'; }
# the machines qemu was started for since the line <n> of the calls, in order
started_since() { tail -n +"$1" "$PMM_CALLS" | grep '^qemu-system' | grep -o 'machines/app/[a-z]*/disk.qcow2' | awk -F/ '{ print $3 }' | paste -sd' ' -; }

# QMP for the running machines: a socket each, and a socat that answers as qemu would
qmp_fake() {
  local m sock
  mkdir -p "$T/fakeqmp"
  cat > "$T/fakeqmp/socat" <<'EOF'
#!/usr/bin/env bash
sock=""; for a; do [[ "$a" == UNIX-CONNECT:* ]] && sock=${a#UNIX-CONNECT:}; done
b=$(basename "$sock" .qmp)
echo '{"QMP": {"version": {}, "capabilities": []}}'
while IFS= read -r line; do
  cmd=$(sed -n 's/.*"execute":"\([^"]*\)".*/\1/p' <<< "$line")
  echo "qmp $b $cmd" >> "$PMM_CALLS"
  if [[ -f "$QMP_DIR/fail-$cmd" ]]; then echo "{\"error\": {\"class\": \"GenericError\", \"desc\": \"no $cmd\"}}"; continue; fi
  case "$cmd" in
    query-block) cat "$QMP_DIR/$b.blocks" ;;
    blockdev-add)
      f=$(sed -n 's/.*"filename":"\([^"]*\)".*/\1/p' <<< "$line")
      echo "qmp $b overlay $(basename "$(qemu-img info --output=json "$f" | yq -p json -r '.["backing-filename"]')")" >> "$PMM_CALLS"
      echo '{"return": {}}' ;;
    stop) echo '{"timestamp": {"seconds": 1}, "event": "STOP"}'; echo '{"return": {}}' ;;
    *) echo '{"return": {}}' ;;
  esac
done
EOF
  chmod +x "$T/fakeqmp/socat"
  export PATH="$T/fakeqmp:$PATH"
  for m in db web; do
    sock=$(mach_sock "app/$m")
    mkdir -p "$(dirname "$sock")"
    rm -f "$sock"
    python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$sock"
    printf '{"return": [{"device": "virtio0", "inserted": {"node-name": "#block1%s", "image": {"virtual-size": 4194304}}}, {"device": "cd0"}]}\n' "$m" \
      > "$QMP_DIR/$(basename "$sock" .qmp).blocks"
  done
}

@test "create --all on running machines with no QMP: stopped together, saved, started again in depends_on order" {
  put "$(disk db)" 0xaa 0
  put "$(disk web)" 0xbb 0
  n=$(($(wc -l < "$PMM_CALLS") + 1))
  run cli_run "snapshot create" --all s1
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Stopping app/db"* && "$output" == *"Stopping app/web"* ]]
  [[ "$output" == *"Saved snapshot s1 of app's 2 machines, stopped for it (pmm reset --all s1)"* ]]
  [ "$(started_since "$n")" = "db web" ]
  # both stopped before either was saved or started: every Stopping comes before the first Saved
  [ "$(grep -n '^Stopping' <<< "$output" | tail -n1 | cut -d: -f1)" -lt "$(grep -n '^Saved' <<< "$output" | head -n1 | cut -d: -f1)" ]
  has "$(snap db s1)" 0xaa 0
  has "$(snap web s1)" 0xbb 0
  mach_running app/db
  mach_running app/web
}

@test "create --all with QMP: every machine paused, then frozen, then resumed; none restarted; the disks are layers" {
  qmp_fake
  put "$(disk db)" 0xaa 0
  put "$(disk web)" 0xbb 0
  before=$(inode "$(disk web)")
  n=$(($(wc -l < "$PMM_CALLS") + 1))
  ANFS_JSON=true run cli_run "snapshot create" --all s1
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.result | [.project, .snapshot, (.machines | join(",")), .running, (.restarted | length)] | join(" ")' <<< "$output")" = "app s1 db,web true 0" ]
  # nothing started again, nothing stopped
  [ -z "$(started_since "$n")" ]
  mach_running app/db
  mach_running app/web
  # the order: both paused before any disk was switched, both resumed after
  qmp=$(tail -n +"$n" "$PMM_CALLS" | grep '^qmp' | grep -v 'qmp_capabilities\|overlay' | awk '{ print $2 ":" $3 }' | paste -sd' ' -)
  [ "$qmp" = "db.app:stop web.app:stop db.app:query-block db.app:blockdev-add db.app:transaction web.app:query-block web.app:blockdev-add web.app:transaction db.app:cont web.app:cont" ]
  # the overlay qemu was given is a new file, live/<id>/, on the layer; the layer is the disk
  # under a second name: never moved, never copied (qemu reopens the old top by its name)
  [ "$(readlink -f "$(snap web s1)")" = "$(readlink -f "$(backing "$(live web)")")" ]
  grep -q "^qmp web.app overlay $(basename "$(readlink -f "$(snap web s1)")")$" "$PMM_CALLS"
  [ "$(inode "$(readlink -f "$(snap web s1)")")" = "$before" ]
  [ "$(inode "$(disk web)")" = "$before" ] && [ "$(links "$(disk web)")" = 2 ]
  [ "$(cat "$PMM_DATA_HOME/machines/app/web/layer").qcow2" = "$(basename "$(readlink -f "$(snap web s1)")")" ]
  [ "$(qemu-img info --output=json "$(live web)" | yq -p json -r '.["virtual-size"]')" = 4194304 ]
  has "$(live web)" 0xbb 0
  has "$(live web)" 0x01 64k
  has "$(snap db s1)" 0xaa 0
  qemu-img check -q "$(live db)"
  run cli_run "snapshot list" --all
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 's1\tdb web\t-')" ]
  # down: the overlay is the disk again, on the layer; the old name was the layer's second one
  cli_run down >/dev/null
  [ ! -e "$PMM_DATA_HOME/machines/app/web/live" ]
  [ "$(inode "$(disk web)")" != "$before" ]
  [ "$(readlink -f "$(backing "$(disk web)")")" = "$(readlink -f "$(snap web s1)")" ]
  [ "$(links "$(readlink -f "$(snap web s1)")")" = 1 ]
  has "$(disk web)" 0xbb 0
  qemu-img check -q "$(disk web)"
}

@test "a single running machine with QMP is paused, not restarted; --stop restarts it" {
  qmp_fake
  put "$(disk web)" 0xbb 0
  n=$(($(wc -l < "$PMM_CALLS") + 1))
  run cli_run "snapshot create" web s1
  [ "$status" -eq 0 ]
  [ "$output" = "Saved snapshot s1 of app/web (pmm reset app/web s1)" ]
  [ -z "$(started_since "$n")" ]
  [ "$(tail -n +"$n" "$PMM_CALLS" | grep '^qmp web.app' | grep -c 'stop\|cont')" = 2 ]
  has "$(snap web s1)" 0xbb 0
  n=$(($(wc -l < "$PMM_CALLS") + 1))
  run cli_run "snapshot create" --stop web s2
  [ "$status" -eq 0 ]
  [ "$(started_since "$n")" = web ]
  not grep -q '^qmp web.app stop' < <(tail -n +"$n" "$PMM_CALLS")
}

@test "a failed switch: every disk back where it was, no snapshot on any machine, every machine resumed" {
  qmp_fake
  put "$(disk db)" 0xaa 0
  : > "$QMP_DIR/fail-transaction"
  before=$(inode "$(disk db)")
  run cli_run "snapshot create" --all s1
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"none was taken"* && "$output" == *"--all --stop s1"* ]]
  [ "$(inode "$(disk db)")" = "$before" ] && [ "$(links "$(disk db)")" = 1 ]
  [ "$(backing "$(disk db)")" = "$BASE" ]
  has "$(disk db)" 0xaa 0
  [ ! -e "$PMM_DATA_HOME/machines/app/db/live" ]
  [ ! -e "$PMM_DATA_HOME/snapshots/app/db/s1" ]
  [ ! -e "$PMM_DATA_HOME/snapshots/app/web/s1" ]
  [ -z "$(ls "$PMM_DATA_HOME/snapshots/app/db/.layers" 2>/dev/null)" ]
  grep -q '^qmp db.app blockdev-del' "$PMM_CALLS"
  grep -q '^qmp db.app cont' "$PMM_CALLS"
  grep -q '^qmp web.app cont' "$PMM_CALLS"
  mach_running app/web
}

# The real qemu: its block layer only (-M none: no CPU, no guest, no network), its disk the
# machine's, written and read through qemu (HMP qemu-io) as a guest would. 0.18's path fails
# here: after the switch qemu read the new empty overlay as the old disk (anfs-zi1pp)
@test "a real qemu: what was written before a running snapshot reads back after it, through qemu; two in a row; down settles; reset brings each back" {
  local qs so r sock pid out
  qs=$(type -ap qemu-system-aarch64 | grep -v "/tests/stubs/" | head -n 1 || true)
  so=$(type -ap socat | grep -v "/tests/stubs/" | head -n 1 || true)
  [[ -n "$qs" && -n "$so" ]] || skip "qemu-system-aarch64 and socat are not installed"
  ln -s "$so" "$REAL/socat"
  [ "$(command -v socat)" = "$REAL/socat" ]
  r=$(run_dir app/web) sock=$(mach_sock app/web)
  kill "$(cat "$r/pid")"
  rm -f "$sock"
  put "$(disk web)" 0xbb 0
  "$qs" -M none -nodefaults -display none -S -drive "file=$(disk web),format=qcow2,if=none,id=disk0" \
    -qmp "unix:$sock,server=on,wait=off" -daemonize -pidfile "$r/pid"
  pid=$(cat "$r/pid")
  mach_running app/web
  io() {
    out=$(printf '{"execute":"qmp_capabilities"}\n{"execute":"human-monitor-command","arguments":{"command-line":"qemu-io disk0 \\"%s\\""}}\n' "$1" |
      socat -t5 - "UNIX-CONNECT:$sock" | tr -d '\r' | grep '^{"return"' | tail -n 1)
    [ "$out" = '{"return": ""}' ] || { echo "qemu-io $1: $out"; return 1; }
  }
  io "write -P 0xcc 64k 64k"           # the guest writes after the layer below (the build)
  before=$(inode "$(disk web)")
  run cli_run "snapshot create" app/web s1
  echo "$output"
  [ "$status" -eq 0 ]
  io "read -P 0xcc 64k 64k"
  io "read -P 0xbb 0 64k"
  io "write -P 0xdd 128k 64k"
  run cli_run "snapshot create" app/web s2
  [ "$status" -eq 0 ]
  io "read -P 0xcc 64k 64k"
  io "read -P 0xdd 128k 64k"
  io "write -P 0xee 192k 64k"
  # nothing qemu opened was renamed: the disk is s1's layer, under its own name still
  [ "$(inode "$(disk web)")" = "$before" ]
  [ "$(inode "$(readlink -f "$(snap web s1)")")" = "$before" ]
  printf '{"execute":"qmp_capabilities"}\n{"execute":"quit"}\n' | socat -t5 - "UNIX-CONNECT:$sock" >/dev/null
  wait_exit "$pid" 10
  run cli_run down app/web
  [ "$status" -eq 0 ]
  [ ! -e "$PMM_DATA_HOME/machines/app/web/live" ]
  [ "$(readlink -f "$(backing "$(disk web)")")" = "$(readlink -f "$(snap web s2)")" ]
  qemu-img check -q "$(disk web)"
  has "$(disk web)" 0xbb 0 && has "$(disk web)" 0xcc 64k && has "$(disk web)" 0xdd 128k && has "$(disk web)" 0xee 192k
  cli_run reset -y app/web s1 >/dev/null
  has "$(disk web)" 0xbb 0 && has "$(disk web)" 0xcc 64k && has "$(disk web)" 0x01 128k
  cli_run reset -y app/web s2 >/dev/null
  has "$(disk web)" 0xcc 64k && has "$(disk web)" 0xdd 128k && has "$(disk web)" 0x01 192k
}

@test "a machine stopped by itself after a running snapshot is settled at its next up; a name that is no layer's is never dropped" {
  qmp_fake
  put "$(disk web)" 0xbb 0
  cli_run "snapshot create" app/web s1 >/dev/null
  [ -f "$(live web)" ]
  kill "$(cat "$(run_dir app/web)/pid")"
  sleep 0.2
  not mach_running app/web
  # a disk.qcow2 with one name only (not the layer's): left as it is, and said
  cp "$(disk web)" "$T/disk.keep"
  rm "$(disk web)" && cp "$T/disk.keep" "$(disk web)"
  run cli_run up app/web
  [ "$status" -ne 0 ]
  [[ "$output" == *"disk.qcow2 is no layer's (one name only)"* ]]
  [ -f "$(live web)" ]
  rm "$(disk web)" && ln "$(readlink -f "$(snap web s1)")" "$(disk web)"
  run cli_run up app/web
  echo "$output"
  [ "$status" -eq 0 ]
  [ ! -e "$PMM_DATA_HOME/machines/app/web/live" ]
  [ "$(readlink -f "$(backing "$(disk web)")")" = "$(readlink -f "$(snap web s1)")" ]
  has "$(disk web)" 0xbb 0
}

@test "0.18.1: the running path is off unless PMM_SNAPSHOT_LIVE=1" {
  grep -qF '[[ "${PMM_SNAPSHOT_LIVE:-0}" == 1 ]] || return 1' "$BATS_TEST_DIRNAME/../home/.local/lib/pmm/snapshot.sh"
}

@test "reset --all: every machine to the snapshot, the running ones stopped together and started in depends_on order" {
  put "$(disk db)" 0xaa 0
  put "$(disk web)" 0xbb 0
  cli_run down >/dev/null
  cli_run "snapshot create" --all s1 >/dev/null
  put "$(disk db)" 0xcc 0
  put "$(disk web)" 0xdd 0
  cli_run up >/dev/null
  n=$(($(wc -l < "$PMM_CALLS") + 1))
  run cli_run reset -y --all s1
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Reset db to s1"*"Reset web to s1"* ]]
  [ "$(started_since "$n")" = "db web" ]
  has "$(disk db)" 0xaa 0
  has "$(disk web)" 0xbb 0
}

@test "a snapshot one machine lacks: list --all says which; reset --all refuses and changes nothing; --all outside a project is refused" {
  cli_run down >/dev/null
  cli_run "snapshot create" db only >/dev/null
  cli_run "snapshot create" --all both >/dev/null
  run cli_run "snapshot list" --all
  [ "$status" -eq 0 ]
  [ "$(sort <<< "$output")" = "$(printf 'both\tdb web\t-\nonly\tdb\tweb')" ]
  put "$(disk db)" 0xcc 0
  run cli_run reset -y --all only
  [ "$status" -ne 0 ]
  [[ "$output" == *"not every machine has the snapshot 'only': web"* ]]
  has "$(disk db)" 0xcc 0
  run cli_run reset -y --all
  [ "$status" -eq 64 ]
  cd "$T" && load_machines
  run cli_run "snapshot create" --all x
  [ "$status" -eq 64 ]
}
