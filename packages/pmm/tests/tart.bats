#!/usr/bin/env bats
# macOS guests (the tart backend): clones in tart's store, and Apple's limit of two at once
load helper

setup() {
  setup_pmm
  mkdir -p "$HOME/.tart"     # tart's home: pmm leaves tart alone on a machine that never ran it
  fake_tart_build mac
}

teardown() {
  local f
  for f in "$ANFS_PMM_STATE_HOME"/run/*/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}

@test "up: a clone of the build named pmm-<machine>, with the resource's volumes; no hold" {
  mkdir -p "$T/share"
  machine "$_PMM_MACHINES_DIR/m1" "$(printf 'image: mac\ncpus: 6\nmemory: 8G\nvolumes: ["%s:/usr/local/src:ro"]' "$T/share")"
  load_machines
  run cli_run up m1
  echo "$output"
  [ "$status" -eq 0 ]
  grep -qx "tart clone pmm-image-mac-bbbbbbbbbbbbbbbb pmm-m1" "$PMM_CALLS"
  grep -qx "tart set pmm-m1 --cpu 6 --memory 8192" "$PMM_CALLS"
  grep -q "tart run --no-graphics --dir=src:.*/share:ro pmm-m1" "$PMM_CALLS"
  [ "$(state_get m1 .backend)" = tart ]
  [ "$(state_get m1 .boot.user)" = admin ]
  [ -z "$(held mac)" ]
  [ "$(mach_address m1)" = 192.168.64.9 ]
  # logs: tart has no serial console; pmm's own log of the run, kept after down
  [ -f "$ANFS_PMM_STATE_HOME/logs/machine-m1/tart.log" ]
  echo "tart ran" > "$ANFS_PMM_STATE_HOME/logs/machine-m1/tart.log"
  run cli_run down m1
  [ "$(mach_state m1)" = stopped ]
  run cli_run logs m1
  [ "$output" = "tart ran" ]
}

@test "the macOS limit: a third running guest is refused before anything is cloned" {
  echo running > "$TART_STUB/pmm-one"
  echo running > "$TART_STUB/someone-elses"
  echo stopped > "$TART_STUB/pmm-idle"
  machine "$_PMM_MACHINES_DIR/m3" "image: mac"
  load_machines
  run cli_run up m3
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"2 macOS guests at once and 2 are up (one someone-elses); pmm down one first"* ]]
  run grep "tart clone" "$PMM_CALLS"
  [ "$status" -ne 0 ]
  [ ! -f "$TART_STUB/pmm-m3" ]
  echo stopped > "$TART_STUB/someone-elses"
  run cli_run up m3
  [ "$status" -eq 0 ]
  # run is refused the same way, before it makes anything
  echo running > "$TART_STUB/someone-elses"
  run cli_run run mac --name m4
  [ "$status" -ne 0 ]
  [[ "$output" == *"macOS guests at once"* ]]
  not mach_exists m4
}

@test "snapshot, reset and remove: clones in tart's store, gone with the machine" {
  cli_run run mac --name m1 --no-start >/dev/null
  cli_run "snapshot create" m1 s1 >/dev/null
  cli_run "snapshot create" m1 s2 >/dev/null
  [ -f "$TART_STUB/pmm-m1-snap-s1" ]
  cli_run "snapshot remove" -y m1 s2 >/dev/null
  [ ! -f "$TART_STUB/pmm-m1-snap-s2" ]
  ANFS_JSON=true run cli_run "snapshot list" m1
  [ "$(yq -p json -r '.[].name' <<< "$output")" = s1 ]
  run cli_run reset -y m1 s1
  [ "$status" -eq 0 ]
  grep -qx "tart clone pmm-m1-snap-s1 pmm-m1" "$PMM_CALLS"
  cli_run remove -y m1 >/dev/null
  [ ! -f "$TART_STUB/pmm-m1" ] && [ ! -f "$TART_STUB/pmm-m1-snap-s1" ]
  [ -f "$TART_STUB/pmm-image-mac-bbbbbbbbbbbbbbbb" ]
}

@test "an image's VMs: its builds, by name as text; not another image's that the name would match as a pattern" {
  echo stopped > "$TART_STUB/pmm-image-a.b-cccccccccccccccc"
  echo stopped > "$TART_STUB/pmm-image-a.b-test"
  echo stopped > "$TART_STUB/pmm-image-aXb-cccccccccccccccc"
  echo stopped > "$TART_STUB/pmm-image-a.b-c-cccccccccccccccc"
  [ "$(_tart_image_vms a.b | paste -sd' ' -)" = "pmm-image-a.b-cccccccccccccccc pmm-image-a.b-test" ]
  tart_rm a.b
  [ "$(ls "$TART_STUB" | grep -c '^pmm-image-a')" -eq 2 ]
}

@test "a machine's VMs by name as text: m.a's are not m.ab's, nor mXa's (anfs-zf0q)" {
  echo stopped > "$TART_STUB/pmm-m.a"
  echo stopped > "$TART_STUB/pmm-m.a-snap-s1"
  echo stopped > "$TART_STUB/pmm-m.ab-snap-s2"
  echo stopped > "$TART_STUB/pmm-mXa-snap-s3"
  [ "$(tart_machine_vms a/m | paste -sd' ' -)" = "pmm-m.a pmm-m.a-snap-s1" ]
}

# anfs-is1v: tart's full listing fails while a guest has its disk open; pmm reads the names with
# --quiet, and a listing that fails is said, never read as "nothing there"
@test "while a guest runs (the full listing fails): its snapshots are listed, and up says it cannot count" {
  cli_run run mac --name m1 --no-start >/dev/null
  cli_run "snapshot create" m1 s1 >/dev/null
  touch "$TART_STUB/.fail-list"
  run cli_run "snapshot list" m1
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *s1* ]]
  grep -qx "tart list --source local --quiet" "$PMM_CALLS"
  machine "$_PMM_MACHINES_DIR/m2" "image: mac"
  load_machines
  run cli_run up m2
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"could not count the macOS guests that are up (tart list failed: Error: \"image info --plist"*"Resource temporarily unavailable); going on"* ]]
}

@test "a failed tart listing stops snapshot list, remove and reset; nothing is deleted" {
  cli_run run mac --name m1 --no-start >/dev/null
  cli_run "snapshot create" m1 s1 >/dev/null
  touch "$TART_STUB/.fail-list-quiet"
  run cli_run "snapshot list" m1
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"tart list failed (exit 1): Error: listing failed"* ]]
  run cli_run "snapshot remove" -y m1 s1
  [ "$status" -ne 0 ]
  [[ "$output" == *"tart list failed"* && "$output" != *"no snapshot"* ]]
  run cli_run reset -y m1 s1
  [ "$status" -ne 0 ]
  [[ "$output" == *"tart list failed"* && "$output" != *"no snapshot"* ]]
  run cli_run remove -y m1
  [ "$status" -ne 0 ]
  [[ "$output" == *"tart list failed"* ]]
  [ -f "$TART_STUB/pmm-m1" ] && [ -f "$TART_STUB/pmm-m1-snap-s1" ]
  mach_exists m1
  ANFS_JSON=true run cli_run show m1
  [ "$status" -ne 0 ]
  run tart_exists pmm-m1
  [ "$status" -ne 0 ]
  [[ "$output" == *"tart list failed"* ]]
}

@test "list names the tart VMs pmm made for a machine it has no record of (anfs-zf0q)" {
  cli_run run mac --name m1 --no-start >/dev/null
  cli_run "snapshot create" m1 s1 >/dev/null
  echo stopped > "$TART_STUB/pmm-gone.vm-mac"
  echo stopped > "$TART_STUB/pmm-gone.vm-mac-snap-clean"
  echo stopped > "$TART_STUB/someone-elses"
  run cli_run list -a
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"tart holds VMs named for machines pmm has no record of: pmm-gone.vm-mac pmm-gone.vm-mac-snap-clean"* ]]
  [[ "$output" != *"record of:"*"pmm-m1"* && "$output" != *"record of:"*pmm-image-* && "$output" != *"record of:"*someone-elses* ]]
  rm "$TART_STUB/pmm-gone.vm-mac" "$TART_STUB/pmm-gone.vm-mac-snap-clean"
  run cli_run list -a
  [[ "$output" != *"no record of"* ]]
}
