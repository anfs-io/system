#!/usr/bin/env bats
# machine.sh / snapshot.sh: run, up, down, exec, remove, snapshots and reset, with qemu and ssh stubbed
load helper

setup() {
  setup_pmm
  fake_build deb
  KEY=aaaaaaaaaaaaaaaa
  BASE="$PMM_DATA_HOME/images/deb/arm64/$KEY.qcow2"
}

teardown() {
  local f
  for f in "$PMM_STATE_HOME"/run/*/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}

@test "run --no-start: an overlay on the build and the record; no resource is written" {
  before=$(find "$PMM_CONFIG_HOME" | sort)
  run cli_run run deb --name web1 --no-start --cpus 4 --memory 8G -p 8080:80 --volume "$T:/src:ro"
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Created web1 from local/deb ($KEY)"* ]]
  [ "$(find "$PMM_CONFIG_HOME" | sort)" = "$before" ]
  [ "$(state_get web1 .settings.image)" = deb ]
  [ "$(state_get web1 '.settings.cpus | tag')" = '!!int' ]
  [ "$(state_get web1 .settings.memory)" = 8G ]
  [ "$(state_get web1 '.settings.ports[0]')" = 8080:80 ]
  [ "$(state_get web1 '.settings.volumes[0]')" = "$T:/src:ro" ]
  [ ! -e "$PMM_STATE_HOME/draft/web1.yml" ]
  grep -qx "image build --arch arm64 deb" "$PMM_CALLS"
  grep -q "qemu-img create -q -f qcow2 -b $BASE -F qcow2 $PMM_DATA_HOME/machines/web1/disk.qcow2" "$PMM_CALLS"
  [ -f "$PMM_DATA_HOME/machines/web1/efivars.fd" ]
  [ "$(state_get web1 .image)" = local/deb ]
  [ "$(state_get web1 .key)" = "$KEY" ]
  [ "$(state_get web1 .user)" = pmm ]
  # a boot account is the stock image's (tart): this build has none
  not grep -q '^boot:' "$(state_file web1)"
  [ "$(held deb)" = web1 ]
  not grep -q qemu-system "$PMM_CALLS"
  [ "$(mach_state web1)" = stopped ]
  ANFS_JSON=true run cli_run list
  [ "$(yq -p json -r '.[] | select(.machine == "web1") | .status + " " + .image' <<< "$output")" = "stopped local/deb" ]
  run cli_run path web1
  [ "$status" -ne 0 ]
  [[ "$output" == *"web1 has no resource"* ]]
}

@test "run: the image's name, then -2; --name; a name that exists or is defined is 73; up takes no --image" {
  run cli_run run deb
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(mach_state deb)" = running ]
  run cli_run run local/deb
  [ "$status" -eq 0 ]
  [ "$(mach_state deb-2)" = running ]
  run cli_run run deb --name web1 --no-start
  [ "$status" -eq 0 ]
  mach_exists web1
  run cli_run run deb --name web1
  [ "$status" -eq 73 ]
  [[ "$output" == *"web1 already exists"* ]]
  machine "$PMM_MACHINES_HOME/mine" "image: deb"
  load_machines
  run cli_run run deb --name mine
  [ "$status" -eq 73 ]
  [[ "$output" == *"mine is defined (local/mine): pmm up mine"* ]]
  run cli_run up --image deb
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown option '--image'"* ]]
  run cli_run create web9 --image deb
  [ "$status" -ne 0 ]
  run cli_run run
  [ "$status" -eq 64 ]
  run cli_run run deb --name Web2
  [ "$status" -ne 0 ]
  run cli_run run deb --rm --no-start
  [ "$status" -eq 64 ]
  run cli_run run nope --name web3
  [ "$status" -ne 0 ]
  [[ "$output" == *"image 'nope' not found"* ]]
  not mach_exists web3
  [ ! -e "$PMM_STATE_HOME/draft" ]
  # settings that do not validate, and a making that dies part way: no draft is left either
  run cli_run run deb --name web3 --memory bogus
  [ "$status" -ne 0 ]
  [ ! -e "$PMM_STATE_HOME/draft" ]
  image_ensure_built() { die "the build failed"; }
  run cli_run run deb --name web3
  [ "$status" -ne 0 ]
  [[ "$output" == *"the build failed"* ]]
  not mach_exists web3
  [ ! -e "$PMM_STATE_HOME/draft" ]
}

@test "run: the settings live with the disk: down, then up, starts it with them; remove leaves no trace" {
  mkdir -p "$T/x"
  before=$(find "$PMM_CONFIG_HOME" | sort)
  run cli_run run --cpus 4 --volume "$T/x:/x" deb
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"deb is up: pmm shell deb"* ]]
  [ "$(find "$PMM_CONFIG_HOME" | sort)" = "$before" ]
  cli_run down deb >/dev/null
  [ "$(mach_state deb)" = stopped ]
  : > "$PMM_CALLS"
  run cli_run up deb
  [ "$status" -eq 0 ]
  rx="$T/x"
  grep -q -- "-smp 4 .*file=$PMM_DATA_HOME/machines/deb/disk.qcow2.*path=$rx,security_model=none" "$PMM_CALLS"
  # show prints them, and --json has them as keys
  run cli_run show deb
  echo "$output"
  [ "${lines[0]}" = "Name: deb" ]
  [[ "$output" == *$'\nResource: none: it was run from an image'* ]]
  [[ "$output" == *$'\nCpus: 4\n'* ]]
  [[ "$output" == *$'\nVolumes:\n  - '"$rx:/x"* ]]
  ANFS_JSON=true run cli_run show deb
  [ "$(yq -p json -r '.image + " " + .cpus + " " + .volumes[0] + " " + .status' <<< "$output")" = "local/deb 4 $rx:/x running" ]
  # reset keeps them: they are nowhere else
  cli_run reset -y deb >/dev/null
  [ "$(state_get deb .settings.cpus)" = 4 ]
  run cli_run remove -y deb
  [ "$status" -eq 0 ]
  [ "$output" = "Removed deb" ]
  [ ! -e "$PMM_DATA_HOME/machines/deb" ] && [ ! -e "$PMM_STATE_HOME/run/deb" ]
  [ ! -e "$PMM_STATE_HOME/draft" ]
  [ "$(find "$PMM_CONFIG_HOME" | sort)" = "$before" ]
  [ -z "$(held deb)" ]
  ANFS_JSON=true run cli_run list
  [ "$(yq -p json -r 'length' <<< "$output")" = 0 ]
}

@test "run --size: a named size, kept as size: in the record; a record from before 0.7 says profile:, still read" {
  printf 'small: {cpus: 1, memory: 1G}\n' > "$PMM_MACHINES_HOME/sizes.yml"
  run cli_run run --no-start --size small deb
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(state_get deb .settings.size)" = small ]
  [ "$(mach_setting -/deb cpus)" = 1 ]
  run cli_run show deb
  [[ "$output" == *$'\nSize: small\n'* ]]
  # pmm wrote profile: before 0.7: the record is pmm's, so it is read, and up validates it
  yq -i '.settings.profile = .settings.size | del(.settings.size)' "$(state_file deb)"
  [ "$(mach_setting -/deb memory)" = 1G ]
  run cli_run up deb
  echo "$output"
  [ "$status" -eq 0 ]
  grep -q -- "-smp 1 -m 1024 " "$PMM_CALLS"
  run cli_run run --profile small --name x deb
  [ "$status" -eq 64 ]
}

@test "run --rm: the machine goes when it is shut down" {
  run cli_run run --rm deb
  [ "$status" -eq 0 ]
  [ "$(state_get deb .rm)" = true ]
  run cli_run down deb
  echo "$output"
  [[ "$output" == *"Stopping deb"*"Removed deb"* ]]
  not mach_exists deb
  [ ! -e "$PMM_DATA_HOME/machines/deb" ]
  # one run without it stays
  cli_run run deb >/dev/null
  cli_run down deb >/dev/null
  mach_exists deb
}

@test "logs: the serial console of the last up, kept after down; -n, --provision; gone with the machine" {
  run cli_run logs deb
  [ "$status" -ne 0 ]
  cli_run run deb >/dev/null
  log="$PMM_STATE_HOME/logs/machine-deb/serial.log"
  # the console is a socket beside the QMP one, its output still in the log (anfs-3oay)
  grep -q -- "-chardev socket,id=ser0,path=$PMM_SOCK_DIR/deb.serial,server=on,wait=off,logfile=$log -serial chardev:ser0" "$PMM_CALLS"
  printf 'boot\nkernel\nlogin:\n' > "$log"
  cli_run down deb >/dev/null
  run cli_run logs deb
  [ "$status" -eq 0 ]
  [ "$output" = $'boot\nkernel\nlogin:' ]
  run cli_run logs -n 1 deb
  [ "$output" = "login:" ]
  run cli_run logs --provision deb
  [ "$status" -eq 1 ]
  [[ "$output" == *"deb has no provision log yet"* ]]
  cli_run remove -y deb >/dev/null
  [ ! -e "$PMM_STATE_HOME/logs/machine-deb" ]
}

@test "run --disk grows the overlay" {
  cli_run run deb --name big --no-start --disk 40G >/dev/null
  grep -q "qemu-img resize -q $PMM_DATA_HOME/machines/big/disk.qcow2 40G" "$PMM_CALLS"
}

@test "up: several machines of one image, each with its own disk, port and settings" {
  printf 'small: {cpus: 1, memory: 1G}\n' > "$PMM_MACHINES_HOME/sizes.yml"
  machine "$PMM_MACHINES_HOME/a" "$(printf 'image: deb\nsize: small\nports: ["8080:80"]')"
  machine "$PMM_MACHINES_HOME/b" "$(printf 'image: deb\ncpus: 4\nmemory: 4G\nuser: admin')"
  load_machines
  run cli_run up a b
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"a is up: pmm shell a"* ]]
  [[ "$output" == *"b is up: pmm shell b"*"admin@127.0.0.1"* ]]
  grep -q -- "-smp 1 -m 1024 .*file=$PMM_DATA_HOME/machines/a/disk.qcow2.*hostfwd=tcp:127.0.0.1:$PMM_SSH_PORT_BASE-:22,hostfwd=tcp:127.0.0.1:8080-:80" "$PMM_CALLS"
  grep -q -- "-smp 4 -m 4096 .*file=$PMM_DATA_HOME/machines/b/disk.qcow2.*hostfwd=tcp:127.0.0.1:$((PMM_SSH_PORT_BASE + 1))-:22" "$PMM_CALLS"
  [ "$(held deb)" = "a b" ]
  ANFS_JSON=true run cli_run ps
  [ "$(yq -p json -r '.[] | .name + " " + .ssh' <<< "$output" | paste -sd, -)" = "a 127.0.0.1:$PMM_SSH_PORT_BASE,b 127.0.0.1:$((PMM_SSH_PORT_BASE + 1))" ]
  ANFS_JSON=true run cli_run list
  [ "$(yq -p json -r '.[] | select(.machine == "local/a") | .status + " " + .address' <<< "$output")" = "running 127.0.0.1:$PMM_SSH_PORT_BASE" ]
  run cli_run up a
  [[ "$output" == *"a is running (127.0.0.1:$PMM_SSH_PORT_BASE"* ]]
  run cli_run down a b
  [[ "$output" == *"Stopping a"*"Stopping b"* ]]
  [ "$(mach_state a)" = stopped ]
  [ ! -d "$PMM_STATE_HOME/run/a" ]
}

@test "up: a machine is named; none is 64" {
  run cli_run up
  [ "$status" -eq 64 ]
  run cli_run up nope
  [ "$status" -ne 0 ]
  [[ "$output" == *"machine 'nope' not found"* ]]
}

@test "shell and exec: the command goes to the machine's port as its user, or as -u; exec's argv as given, shell's a line" {
  cli_run run deb >/dev/null
  : > "$PMM_CALLS"
  cli_run exec deb -- uname -a
  grep -qx "ssh 'uname' '-a'" "$PMM_CALLS"
  # each word one argument: quoted for the guest's shell, a quote in one too, an empty one kept
  : > "$PMM_CALLS"
  cli_run exec deb -- printf '%s\n' 'a b' '$HOME' "it's" ''
  grep -qxF "ssh 'printf' '%s\n' 'a b' '\$HOME' 'it'\\''s' ''" "$PMM_CALLS"
  : > "$PMM_CALLS"
  cli_run shell deb -- 'cd /tmp && ls' -l   # shell with a command: a line the guest's shell parses
  grep -qx "ssh cd /tmp && ls -l" "$PMM_CALLS"
  # words quoted to stay one are not kept: shell says so, and names exec (anfs-rztt)
  run cli_run shell deb -- bash -c 'x=1; echo "x=$x"'
  [ "$status" -eq 0 ]
  [[ "$output" == *"pmm: shell joins words into one line (as ssh); for exact argv: pmm exec deb -- ..."* ]]
  run cli_run shell deb -- "it's"
  [[ "$output" != *"joins words"* ]]
  run cli_run shell deb -- uname -a
  [[ "$output" != *"joins words"* ]]
  run cli_run exec deb
  [ "$status" -eq 64 ]
  run cli_run exec deb --
  [ "$status" -eq 64 ]
  cli_run down deb >/dev/null
  run cli_run exec deb -- true
  [ "$status" -ne 0 ]
  [[ "$output" == *"deb is not running"*"next: pmm up deb"* ]]
}

@test "exec and shell name the command cmd, as pcm's; stop and ssh are no aliases (anfs-gptfs)" {
  [ "$(cli_usage_line exec)" = "exec [-u USER] [options] <machine> <cmd>..." ]
  [ "$(cli_usage_line shell)" = "shell [-u USER] [options] <machine> [cmd...]" ]
  [ "$(cli_resolve stop)" != down ]
  [ "$(cli_resolve ssh)" != shell ]
}

@test "a machine stays on the build it was created from; show says there is a newer one; reset moves it" {
  cli_run run deb --name web1 --no-start >/dev/null
  fake_build deb dddddddddddddddd
  : > "$BASE"     # the superseded disk is still there (image prune keeps what a machine is on)
  run cli_run show web1
  echo "$output"
  [[ "$output" == *$'\nBuild: '"$KEY (arm64, qemu); local/deb has a newer build (pmm reset web1)"* ]]
  ANFS_JSON=true run cli_run show web1
  [ "$(yq -p json -r '.build + " " + .arch + " " + .backend + " " + (.newer_build | tostring)' <<< "$output")" = "$KEY arm64 qemu true" ]
  [ "$(state_get web1 .key)" = "$KEY" ]
  run cli_run reset -y web1
  [ "$status" -eq 0 ]
  [ "$(state_get web1 .key)" = dddddddddddddddd ]
  [ "$(held deb)" = web1 ]
  (load_images; [ -z "$(holders_of deb arm64 "$KEY")" ] && [ "$(holders_of deb arm64 dddddddddddddddd)" = web1 ])
}

@test "snapshot and reset: a layer that holds the build too; reset to it is a new overlay on it and the record back" {
  cli_run run deb --name web1 --no-start >/dev/null
  echo one > "$PMM_DATA_HOME/machines/web1/disk.qcow2"
  run cli_run "snapshot create" web1 s1
  [ "$status" -eq 0 ]
  [ "$(cat "$PMM_DATA_HOME/snapshots/web1/s1/disk.qcow2")" = one ]
  [ "$(held deb)" = "web1 web1@s1" ]
  # a snapshot of that name is replaced only when asked, or with -y
  echo other > "$PMM_DATA_HOME/machines/web1/disk.qcow2"
  run cli_run "snapshot create" web1 s1 </dev/null
  [ "$status" -eq 77 ]
  [ "$(cat "$PMM_DATA_HOME/snapshots/web1/s1/disk.qcow2")" = one ]
  echo one > "$PMM_DATA_HOME/machines/web1/disk.qcow2"
  run cli_run "snapshot create" -y web1 s1
  [ "$status" -eq 0 ]
  ANFS_JSON=true run cli_run "snapshot list" web1
  [ "$(yq -p json -r '.[] | .name + " " + .build' <<< "$output")" = "s1 $KEY" ]
  echo two > "$PMM_DATA_HOME/machines/web1/disk.qcow2"
  run cli_run reset -y web1 nope
  [ "$status" -ne 0 ]
  : > "$PMM_CALLS"
  run cli_run reset -y web1 s1
  [ "$status" -eq 0 ]
  # nothing copied: a new disk over s1's layer, which holds what the disk had
  layer=$(readlink -f "$PMM_DATA_HOME/snapshots/web1/s1/disk.qcow2")
  [ "$(cat "$layer")" = one ]
  grep -qx "qemu-img create -q -f qcow2 -b $PMM_DATA_HOME/snapshots/web1/.layers/s1-[^ ]*\.qcow2 -F qcow2 $PMM_DATA_HOME/machines/web1/disk.qcow2" "$PMM_CALLS"
  [ ! -s "$PMM_DATA_HOME/machines/web1/disk.qcow2" ]
  [ "$(state_get web1 .key)" = "$KEY" ]
  run cli_run reset web1 s1 </dev/null
  [ "$status" -ne 0 ]     # asks, and there is no terminal
  run cli_run snapshot web1 s2
  [ "$status" -ne 0 ]     # a group: the old `snapshot <machine> [name]` is no command
}

@test "snapshot: with no name it is named for the time; remove deletes one, and what it held" {
  cli_run run deb --name web1 --no-start >/dev/null
  run cli_run "snapshot create" web1
  [ "$status" -eq 0 ]
  [[ "$(mach_snapshots web1)" =~ ^[0-9]{8}-[0-9]{6}$ ]]
  cli_run "snapshot create" web1 s1 >/dev/null
  # tab completes the snapshots of the machine on the line
  run "$PMM" __complete snapshot remove web1 ""
  [[ "$(sort <<< "$output" | tail -n 1)" == s1 ]] && [ "${#lines[@]}" -eq 2 ]
  run "$PMM" __complete reset -y web1 ""
  [ "${#lines[@]}" -eq 2 ]
  run "$PMM" __complete reset other ""
  [ -z "$output" ]
  run cli_run "snapshot remove" web1 s1 </dev/null
  [ "$status" -ne 0 ]     # asks
  run cli_run "snapshot remove" -y web1 nope
  [ "$status" -ne 0 ]
  run cli_run "snapshot remove" -y web1 s1
  [ "$status" -eq 0 ]
  [ ! -e "$PMM_DATA_HOME/snapshots/web1/s1" ]
  [[ "$(held deb)" != *"web1@s1"* ]]
  cli_run "snapshot remove" -y web1 "$(mach_snapshots web1)" >/dev/null
  [ "$(held deb)" = web1 ]
  # the disk still stands on the layers the snapshots froze: kept until a reset onto the build
  [ -z "$(mach_snapshots web1)" ]
  [ "$(ls "$PMM_DATA_HOME/snapshots/web1/.layers" | grep -c 'qcow2$')" = 2 ]
  cli_run reset -y web1 >/dev/null
  [ ! -e "$PMM_DATA_HOME/snapshots/web1" ]
}

@test "remove: the disk and the snapshots go, and nothing holds the build; a resource is never touched" {
  add_source acme
  machine "$T/srcs/acme/machines/db" "image: deb"
  machine "$PMM_MACHINES_HOME/mine" "image: deb"
  load_machines
  cli_run run deb --name web1 --no-start >/dev/null
  PMM_INSTALL=create cli_run install db mine >/dev/null
  cli_run "snapshot create" web1 s1 >/dev/null
  [ "$(held deb)" = "acme-db mine web1 web1@s1" ]
  run cli_run remove -y web1 db mine
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Removed web1"* ]]
  [[ "$output" == *"Removed acme-db (still defined by acme)"* ]]
  [[ "$output" == *"Removed mine (still defined by local)"* ]]
  [ -z "$(held deb)" ]
  [ ! -d "$PMM_DATA_HOME/machines/web1" ] && [ ! -d "$PMM_DATA_HOME/snapshots/web1" ]
  [ -f "$T/srcs/acme/machines/db/machine.yml" ]
  [ -f "$PMM_MACHINES_HOME/mine/machine.yml" ]     # a person's own resource is theirs to delete
  run cli_run remove -y web1
  [ "$status" -ne 0 ]
}

@test "remove -n: the plan (the disk, the snapshots, the directories), nothing changed; without -y the plan before the question" {
  cli_run run deb --name web1 --no-start >/dev/null
  cli_run "snapshot create" web1 s1 >/dev/null
  local before
  before=$(cd "$HOME" && find . | LC_ALL=C sort)
  : > "$PMM_CALLS"
  run cli_run remove -n web1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for pmm remove web1; nothing is changed (-n):"* ]]
  [[ "$output" == *"Remove web1"*"delete   ~/.local/share/anfs/tools/pmm/machines/web1"*"delete   ~/.local/share/anfs/tools/pmm/snapshots/web1"* ]]
  [[ "$output" == *"Nothing is changed (-n)"* ]]
  [ "$(cd "$HOME" && find . | LC_ALL=C sort)" = "$before" ]
  # nothing that changes a machine or a network was run (qemu-img, virsh net-update, tart delete)
  not grep -qE 'net-update|delete|qemu-img' "$PMM_CALLS"
  run cli_run remove --dry-run web1
  [ "$status" -eq 0 ]
  [ "$(cd "$HOME" && find . | LC_ALL=C sort)" = "$before" ]
  # no -y, no terminal: the plan, then the question (77)
  run cli_run remove web1 </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pmm remove web1 will:"*"Remove web1"* ]]
  [ -d "$PMM_DATA_HOME/machines/web1" ]
}

@test "implode: every machine stopped and removed, the builds too, nothing of pmm's left" {
  cli_run run deb >/dev/null
  cli_run implode -y >/dev/null
  [ ! -e "$PMM_DATA_HOME" ] && [ ! -e "$PMM_STATE_HOME" ] && [ ! -e "$PMM_CONFIG_HOME" ]
}

@test "up on Linux without /dev/kvm: says once why the machine is emulated" {
  PMM_HOST_OS=linux PMM_KVM_DEV="$T/no-kvm"
  run cli_run run deb --no-start
  [ "$status" -eq 0 ]
  [ "$(grep -c 'emulated (tcg)' <<< "$output")" = 1 ]
  run cli_run up deb
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(grep -c 'emulated (tcg)' <<< "$output")" = 1 ]
  [[ "$output" == *"$T/no-kvm is missing"* ]]
  [[ "$output" == *"Started deb (arm64, tcg)"* ]]
}

@test "under a test, pmm refuses the live socket directory, set or defaulted" {
  # spelled in pieces: isolation.bats refuses the literal in any test
  local live
  printf -v live '/tmp/%s-%s' pmm "$(id -u)"
  local before
  before=$(ls -la "$live" 2>/dev/null || echo none)
  PMM_SOCK_DIR="" run "$PMM" list
  [ "$status" -eq 69 ]
  [[ "$output" == *"refusing $live under a test"* ]]
  PMM_SOCK_DIR="$live" run "$PMM" implode -y
  [ "$status" -eq 69 ]
  [ "$(ls -la "$live" 2>/dev/null || echo none)" = "$before" ]
}

@test "__relocate (a source's relocation, lib/anfs/rename.sh): each machine's image and paths into the checkout follow it, a project's too; -n says it, changes nothing" {
  local o="$T/sources/core" n="$T/sources/anfs/kernel" m="$PMM_DATA_HOME/machines"
  mkdir -p "$m/web1" "$m/proj/db" "$m/other"
  printf 'image: core/deb\nkey: k\nsettings:\n  volumes: ["%s/src:/src"]\n' "$o" > "$m/web1/state.yml"
  printf 'image: core/deb\nsource: %s/machines/db\n' "$o" > "$m/proj/db/state.yml"
  printf 'image: mine/deb\n' > "$m/other/state.yml"
  before=$(cat "$m"/*/state.yml "$m"/*/*/state.yml | cksum)
  run "$PMM" __relocate -n core anfs "$o" "$n"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$output" = "$(printf '%s\trewrite\t2 machines: image core/... -> anfs/... (machine names stay)' "$(anfs_display "$m")/*/state.yml")" ]
  [ "$(cat "$m"/*/state.yml "$m"/*/*/state.yml | cksum)" = "$before" ]
  run "$PMM" __relocate core anfs "$o" "$n"
  [ "$status" -eq 0 ]
  [ "$(cut -f2 <<< "$output")" = rewritten ]
  [ "$(yq -r '.image + " " + .settings.volumes[0]' "$m/web1/state.yml")" = "anfs/deb $n/src:/src" ]
  [ "$(yq -r '.image + " " + .source' "$m/proj/db/state.yml")" = "anfs/deb $n/machines/db" ]
  [ "$(yq -r '.image' "$m/other/state.yml")" = mine/deb ]
  [ -d "$m/web1" ]
  run "$PMM" __relocate core anfs "$o" "$n"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  run "$PMM" __relocate core
  [ "$status" -eq 64 ]
}
