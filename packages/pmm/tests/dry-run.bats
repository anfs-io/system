#!/usr/bin/env bats
# plan.sh: -n (--dry-run) on every pmm command that changes the machine (core AGENTS.md, "Every
# change to the machine is shown and reversible"): the plan, each thing and why, and nothing
# changed: HOME's files as they were, and no call that makes or changes a disk, a VM or a
# network in $PMM_CALLS (qemu, qemu-img, virsh's define/start/destroy/undefine/update, tart's
# clone/delete, ssh). Without -y, the same plan before the question (77 with no terminal).
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pmm/tests/dry-run.bats
load helper

setup() {
  case "$BATS_TEST_DESCRIPTION" in
    "image "*) setup_images ;;
    *) setup_pmm; fake_build deb; current deb ;;
  esac
}

# <image>'s fake build made its current one: under the key its resource has now
current() {
  local d="$PMM_DATA_HOME/images/$1/arm64" old
  old=$(yq -r .cache_key "$d/meta.yml")
  KEY=$( (load_images; build_key "local/$1" arm64) )
  mv "$d/$old.qcow2" "$d/$KEY.qcow2"; mv "$d/$old-efivars.fd" "$d/$KEY-efivars.fd"
  K="$KEY" yq -i '.cache_key = strenv(K) | .disk = strenv(K) + ".qcow2"' "$d/meta.yml"
}

teardown() {
  local f
  for f in "$PMM_STATE_HOME"/run/*/pid "$PMM_STATE_HOME"/run/*/*/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}

# HOME's files and what is in them, to compare before and after
snap_home() { (cd "$HOME" && find . | LC_ALL=C sort | while IFS= read -r f; do printf '%s %s\n' "$f" "$([[ -f "$f" ]] && cksum < "$f")"; done); }

# What changes a disk, a VM or a network: none of it may be in PMM_CALLS under -n
changers='^(qemu-system|qemu-img (create|convert|resize|rebase|commit)|tart (clone|delete|set|run|stop)|virsh .*net-(define|start|destroy|undefine|update|autostart)|ssh |image build)'

# run <cmd>... and check the plan's frame and that nothing changed
dry() {
  local before
  before=$(snap_home)
  : > "$PMM_CALLS"
  run cli_run "$@"
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Plan for pmm "*"; nothing is changed (-n):"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  diff <(echo "$before") <(snap_home)
  not grep -E "$changers" "$PMM_CALLS"
}

fix_provisioner() {
  mkdir -p "$PMM_CONFIG_HOME/provisioners"
  printf '#!/usr/bin/env bash\necho "fix $*" >> "%s"\n' "$PMM_CALLS" > "$PMM_CONFIG_HOME/provisioners/fix"
  chmod +x "$PMM_CONFIG_HOME/provisioners/fix"
}

@test "run -n: the machine on its image's build, its start; no draft, no disk, no record" {
  dry run -n deb --name web1 --cpus 4
  [[ "$output" == *"Run web1"* ]]
  [[ "$output" == *"make     web1: a disk over deb's build $KEY (arm64), in ~/.local/share/anfs/tools/pmm/machines/web1"* ]]
  [[ "$output" == *"record   web1's settings and build in ~/.local/share/anfs/tools/pmm/machines/web1/state.yml"* ]]
  [[ "$output" == *"start    web1 on qemu, then waits for its ssh"* ]]
  not mach_exists web1
  dry run --dry-run deb --name web2 --no-start
  [[ "$output" != *"start    "* ]]
  # a stale build is built first
  echo 'build: {cpus: 8}' >> "$PMM_IMAGES_HOME/deb/image.yml"
  dry run -n deb --name web3
  [[ "$output" == *"build    deb (arm64): stale, so built first (pmm image build -n deb says how)"* ]]
}

@test "up -n: a defined machine made, started, its first up's steps; a running one kept; --provision" {
  fix_provisioner
  machine "$PMM_MACHINES_HOME/web" "$(printf 'image: deb\nprovision:\n  - fix: setup.fix')"
  : > "$PMM_MACHINES_HOME/web/setup.fix"
  load_machines
  dry up -n web
  [[ "$output" == *"Up web"*"make     web: a disk over deb's build $KEY"*"start    web on qemu, no screen; then waits for its ssh"* ]]
  [[ "$output" == *"run      fix: setup.fix in web over ssh (its first up)"* ]]
  [[ "$output" == *"write    ~/.local/state/anfs/tools/pmm/logs/machine-web/provision.log, and the time in its record"* ]]
  not mach_exists web
  cli_run up web >/dev/null
  mach_running web
  dry up -n web
  [[ "$output" == *"keep     web: running (127.0.0.1:"* ]]
  [[ "$output" != *"run      fix"* ]]
  dry up -n --provision web
  [[ "$output" == *"run      fix: setup.fix in web over ssh (--provision)"* ]]
  # provision -n: the steps, nothing run
  dry apply -n web
  [[ "$output" == *"run      fix: setup.fix in web over ssh"* ]]
  not grep -q '^fix run' "$PMM_CALLS"
}

@test "down -n: each machine's stop and what goes with it; a stopped one is said; it keeps running" {
  cli_run run deb --name web1 >/dev/null
  cli_run run deb --name web2 --no-start >/dev/null
  mach_running web1
  dry down -n web1 web2
  [[ "$output" == *"stop     web1 (running, pid "*"): guest poweroff, then QMP, then kill"* ]]
  [[ "$output" == *"keep     web2: not running"* ]]
  mach_running web1
}

@test "reset -n: onto a snapshot or the build, the stop and start; without -y the plan before the question" {
  cli_run run deb --name web1 --no-start >/dev/null
  cli_run "snapshot create" web1 s1 >/dev/null
  dry reset -n web1 s1
  [[ "$output" == *"Reset web1"*"replace  web1's disk (~/.local/share/anfs/tools/pmm/machines/web1): a new empty one over snapshot s1's layer"* ]]
  dry reset -n web1
  [[ "$output" == *"a fresh one on its image's current build"*"make     web1: a disk over deb's build $KEY"* ]]
  run cli_run reset web1 s1 </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pmm reset web1 s1 will:"*"replace  web1's disk"* ]]
}

@test "snapshot create -n and snapshot remove -n: what is saved, replaced, deleted; nothing is" {
  cli_run run deb --name web1 --no-start >/dev/null
  cli_run "snapshot create" web1 s1 >/dev/null
  dry "snapshot create" -n web1 s2
  [[ "$output" == *"save     web1's disk as snapshot s2"* ]]
  [ ! -d "$PMM_DATA_HOME/snapshots/web1/s2" ]
  dry "snapshot create" -n web1 s1
  [[ "$output" == *"replace  snapshot s1 of web1: it has one of that name"* ]]
  run cli_run "snapshot create" web1 s1 </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pmm snapshot create web1 s1 will:"* ]]
  dry "snapshot remove" -n web1 s1
  [[ "$output" == *"delete   ~/.local/share/anfs/tools/pmm/snapshots/web1/s1 (snapshot s1 of web1)"* ]]
  [ -d "$PMM_DATA_HOME/snapshots/web1/s1" ]
  run cli_run "snapshot remove" web1 s1 </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pmm snapshot remove web1 s1 will:"* ]]
}

@test "network create -n, install -n, remove -n: the libvirt network, the bridge, the record; nothing defined" {
  setup_net
  network lab "$(printf 'kind: nat\nsubnet: 10.20.0.0/24\ndomain: lab')"
  load_machines
  dry "network create" -n tmp --kind nat --subnet 10.30.0.0/24
  [[ "$output" == *"define   libvirt network pmm-tmp (nat, 10.30.0.0/24)"*"allow    pmm-tmp in "*"record   ~/.local/share/anfs/tools/pmm/networks/tmp/state.yml"* ]]
  not net_installed tmp
  dry "network install" -n lab
  [[ "$output" == *"Install network lab"*"define   libvirt network pmm-lab (nat, 10.20.0.0/24, names under lab"* ]]
  not net_installed lab
  cli_run "network install" lab >/dev/null
  dry "network install" -n lab
  [[ "$output" == *"keep     lab: installed (active); started if it is stopped"* ]]
  dry "network remove" -n lab
  [[ "$output" == *"stop     libvirt network pmm-lab, and undefine it"*"delete   ~/.local/share/anfs/tools/pmm/networks/lab (its record)"*"keep     its definition in "* ]]
  net_installed lab
  run cli_run "network remove" lab </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pmm network remove lab will:"* ]]
}

@test "install -n: each machine made and started; a source/ without -y has the plan before the question" {
  add_source acme
  machine "$T/srcs/acme/machines/box" "image: deb"
  load_machines
  dry install -n acme/box
  [[ "$output" == *"Up acme-box"*"make     acme-box: a disk over deb's build $KEY"*"start    acme-box on qemu"* ]]
  PMM_INSTALL=create dry install -n acme/box
  [[ "$output" != *"start    "* ]]
  dry install -n acme/
  [[ "$output" == *"Up acme-box"* ]]
  run cli_run install acme/ </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pmm install acme/ will:"*"Up acme-box"* ]]
  not mach_exists acme-box
}

@test "image build -n: each image and its parent, up to date or built and why, from what, its steps; nothing fetched" {
  image "$PMM_IMAGES_HOME/d" "$(deb_yml)"
  mkdir -p "$PMM_IMAGES_HOME/d/provision"
  echo 'echo base' > "$PMM_IMAGES_HOME/d/provision/10-base.sh"
  image "$PMM_IMAGES_HOME/c" "from: d"
  load_images
  dry "image build" -n c --test
  [[ "$output" == *"Build local/c (arm64)"* ]]
  [[ "$output" == *"fetch    the ISO t-arm64 into the ISO store"*": it is not there"* ]]
  [[ "$output" == *"build    local/d (arm64) as "*": no build yet; installed from the ISO t-arm64"* ]]
  [[ "$output" == *"run      provision/10-base.sh in the build's guest"* ]]
  [[ "$output" == *"build    local/c (arm64): its parent is built first; an overlay on local/d's build"* ]]
  [[ "$output" == *"test     local/c (arm64): test.sh on the result"* ]]
  [ ! -d "$PMM_DATA_HOME/images/d" ]
  # a build that is there: up to date; one whose resource changed: stale
  fake_build e
  load_images
  dry "image build" -n e
  [[ "$output" == *"build    local/e (arm64) as "*": its resource changed since its build (stale)"* ]]
}

@test "image remove -n and image prune -n: each build directory and superseded disk that goes; nothing does" {
  fake_build deb
  KEY=aaaaaaaaaaaaaaaa
  : > "$PMM_DATA_HOME/images/deb/arm64/0000000000000000.qcow2"
  load_images
  dry "image remove" -n deb
  [[ "$output" == *"Remove deb's builds"*"delete   ~/.local/share/anfs/tools/pmm/images/deb/arm64 (arm64: 0000000000000000 $KEY)"*"keep     its resource"* ]]
  [ -f "$PMM_DATA_HOME/images/deb/arm64/$KEY.qcow2" ]
  run cli_run "image remove" deb </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pmm image remove deb will:"* ]]
  dry "image prune" -n
  [[ "$output" == *"delete   ~/.local/share/anfs/tools/pmm/images/deb/arm64/0000000000000000.qcow2 (superseded"* ]]
  [[ "$output" != *"$KEY.qcow2"* ]]
  [ -f "$PMM_DATA_HOME/images/deb/arm64/0000000000000000.qcow2" ]
  run cli_run "image prune" </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pmm image prune will:"* ]]
}

@test "every --changes command of pmm but implode lists -n, --dry-run in its help" {
  local name
  local -a miss=()
  while IFS= read -r -d '' name; do
    [[ -n "$name" && "$name" != implode ]] || continue
    # shellcheck disable=SC2086
    "$PMM" $name -h 2>&1 | grep -qE -- '-n, --dry-run' || miss+=("$name")
  done < <("$PMM" __changes)
  echo "${miss[*]-}"
  [ ${#miss[@]} -eq 0 ]
}

@test "snapshot create --all -n and reset --all -n: every machine of the project; nothing taken or replaced" {
  P="$T/work/app"
  mkdir -p "$P"
  printf 'machines:\n  a: {image: deb}\n  b: {image: deb}\n' > "$P/pmm.yml"
  cd "$P" && load_machines
  cli_run up >/dev/null
  cli_run down >/dev/null
  cli_run "snapshot create" --all s1 >/dev/null
  cli_run up >/dev/null
  dry "snapshot create" -n --all s2
  [[ "$output" == *"Snapshot app/a"*"save     app/a's disk as snapshot s2"*"Snapshot app/b"* ]]
  [ ! -d "$PMM_DATA_HOME/snapshots/app/a/s2" ]
  dry reset -n --all s1
  [[ "$output" == *"Reset a"*"stop     app/a (running) for it"*"replace  app/a's disk"*"Reset b"* ]]
  mach_running app/a
}
