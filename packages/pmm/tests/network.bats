#!/usr/bin/env bats
# network.sh / interfaces.sh: the host's networks (networks.yml) and a project's, installing them
# into libvirt (stubbed), a machine's networks:, reservations, and the ssh config fragment
load helper

setup() {
  setup_pmm
  setup_net
  fake_build deb
}

teardown() {
  local f
  for f in "$ANFS_PMM_STATE_HOME"/run/*/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}

lab() { network lab "$(printf 'kind: nat\nsubnet: 10.20.0.0/24\ndomain: lab')"; }

@test "subnet_parse: the host, the mask, and what is not a subnet" {
  subnet_parse 10.20.0.0/24
  [ "$(int_ip "$SN_BASE")" = 10.20.0.0 ]
  [ "$SN_SIZE" -eq 256 ]
  [ "$SN_MASK" = 255.255.255.0 ]
  subnet_parse 172.16.8.0/22
  [ "$SN_MASK" = 255.255.252.0 ]
  not subnet_parse 10.20.0.1/24        # not the network's address
  not subnet_parse 10.20.0.0/30
  not subnet_parse 10.20.0.0
  not subnet_parse 10.20.300.0/24
  subnet_has 10.20.0.0/24 10.20.0.11
  not subnet_has 10.20.0.0/24 10.20.0.1     # the host's
  not subnet_has 10.20.0.0/24 10.20.0.255
  not subnet_has 10.20.0.0/24 10.21.0.11
}

@test "validate: kinds, what each needs, a subnet two networks share, a name too long for a bridge" {
  lab
  network lan "$(printf 'kind: bridged\ninterface: br0')"
  network bad "$(printf 'kind: routed\nvlan: 3')"
  network dup "$(printf 'kind: isolated\nsubnet: 10.20.0.0/24')"
  network nosub "kind: nat"
  network brsub "$(printf 'kind: bridged\nsubnet: 10.9.0.0/24')"
  network averylongname "$(printf 'kind: isolated\nsubnet: 10.99.0.0/24')"
  load_machines
  run pmm_validate network
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"local/lan"$'\tnetwork\tok\t'* ]]
  [[ "$output" == *"kind 'routed'"* ]]
  [[ "$output" == *"vlan: is not a network setting"* ]]
  [[ "$output" == *"subnet 10.20.0.0/24 is also local/lab's"* ]]
  [[ "$output" == *"subnet: is required for a nat network"* ]]
  [[ "$output" == *"interface: is required for a bridged network"* ]]
  [[ "$output" == *"subnet: a bridged network's addresses are the LAN's"* ]]
  [[ "$output" == *"at most 11 characters"* ]]
  # the networks alone: pmm validate is the machines'
  [ "$(cut -f1 <<< "$output" | sort -u | wc -l | tr -d ' ')" -eq 7 ]
}

@test "install: a nat network is defined in libvirt, started, set to autostart, and its bridge allowed" {
  lab
  load_machines
  run cli_run "network install" lab
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Installed network lab (nat, 10.20.0.0/24)"* ]]
  grep -q "<forward mode='nat'/>" "$VIRSH_STUB/pmm-lab.xml"
  grep -q "<bridge name='pmm-lab'" "$VIRSH_STUB/pmm-lab.xml"
  grep -q "<domain name='lab' localOnly='yes'/>" "$VIRSH_STUB/pmm-lab.xml"
  grep -q "<ip address='10.20.0.1' netmask='255.255.255.0'>" "$VIRSH_STUB/pmm-lab.xml"
  grep -q "<range start='10.20.0.128' end='10.20.0.254'/>" "$VIRSH_STUB/pmm-lab.xml"
  grep -q "virsh -c qemu:///system net-autostart pmm-lab" "$PMM_CALLS"
  [ "$(cat "$VIRSH_STUB/pmm-lab.state")" = active ]
  grep -qx "allow pmm-lab" "$_PMM_BRIDGE_CONF"
  [ "$(net_state_get lab .kind)" = nat ]
  ANFS_JSON=true run cli_run "network list"
  [ "$(yq -p json -r '.[] | .network + " " + .kind + " " + .subnet + " " + .status' <<< "$output")" = "local/lab nat 10.20.0.0/24 active" ]
  # again: nothing new, and a stopped one is started
  echo inactive > "$VIRSH_STUB/pmm-lab.state"
  run cli_run "network install" lab
  [[ "$output" == *"lab is installed (nat, active)"* ]]
  [ "$(grep -c net-define "$PMM_CALLS")" -eq 1 ]
  # changed underneath an installed one
  network lab "$(printf 'kind: nat\nsubnet: 10.21.0.0/24')"
  run cli_run "network install" lab
  [ "$status" -ne 0 ]
  [[ "$output" == *"installed with other settings"* ]]
}

@test "install: isolated has no forward; bridged defines nothing and needs the host's bridge" {
  network iso "$(printf 'kind: isolated\nsubnet: 10.30.0.0/24')"
  network lan "$(printf 'kind: bridged\ninterface: br0')"
  load_machines
  cli_run "network install" iso >/dev/null
  not grep -q "<forward" "$VIRSH_STUB/pmm-iso.xml"
  not grep -q "<domain" "$VIRSH_STUB/pmm-iso.xml"
  run cli_run "network install" lan
  [ "$status" -ne 0 ]
  [[ "$output" == *"the host has no bridge 'br0'"* ]]
  host_bridge br0
  run cli_run "network install" lan
  echo "$output"
  [ "$status" -eq 0 ]
  [ ! -f "$VIRSH_STUB/pmm-lan.xml" ]
  grep -qx "allow br0" "$_PMM_BRIDGE_CONF"
  [ "$(net_status lan)" = active ]
}

@test "open: forward mode open, validated as nat is, in help and completion; a kind change of a host network is planned, refused without -y, done with it" {
  network pub "$(printf 'kind: open\nsubnet: 10.50.0.0/24')"
  network nosub "kind: open"
  load_machines
  run pmm_validate network
  echo "$output"
  [[ "$output" == *"local/pub"$'\tnetwork\tok\t'* ]]
  [[ "$output" == *"subnet: is required for an open network"* ]]
  [ "$(complete_kind | paste -sd' ' -)" = "nat open isolated bridged" ]
  [[ "$(topic_networks)" == *"open (routed by the host both ways"* ]]
  run cli_run "network install" pub
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Installed network pub (open, 10.50.0.0/24)"* ]]
  grep -q "<forward mode='open'/>" "$VIRSH_STUB/pmm-pub.xml"
  grep -q "<range start='10.50.0.128' end='10.50.0.254'/>" "$VIRSH_STUB/pmm-pub.xml"
  [ "$(net_state_get pub .kind)" = open ]
  # nat now: no machine on it, still -y only
  network pub "$(printf 'kind: nat\nsubnet: 10.50.0.0/24')"
  run pmm_validate network pub
  [[ "$output" == *$'\twarn\t'"kind: kind open -> nat: applies only at pmm network install pub -y"* ]]
  : > "$PMM_CALLS"
  run cli_run "network install" -n pub
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"define   pub again: kind open -> nat (its uuid, bridge MAC and reservations kept)"* ]]
  [[ "$output" == *"restart  pub: its bridge is made again"* ]]
  [[ "$output" != *"stop "* ]]
  run cli_run "network install" pub
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"pub: kind open -> nat restarts it: not without -y"* ]]
  [[ "$output" == *"pmm network install -y pub"* ]]
  not grep -q "net-define\|net-destroy" "$PMM_CALLS"
  run cli_run "network install" -y pub
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Network pub: kind open -> nat; defining it again and restarting it"* ]]
  grep -q "<forward mode='nat'/>" "$VIRSH_STUB/pmm-pub.xml"
  [ "$(net_state_get pub .kind)" = nat ]
  [ "$(cat "$VIRSH_STUB/pmm-pub.state")" = active ]
  [ "$(grep -o "net-define\|net-destroy pmm-pub\|net-start pmm-pub" "$PMM_CALLS" | paste -sd' ' -)" = "net-define net-destroy pmm-pub net-start pmm-pub" ]
  # to bridged is another network: remove it, then install it again
  host_bridge br0
  network pub "$(printf 'kind: bridged\ninterface: br0')"
  run cli_run "network install" -y pub
  [ "$status" -ne 0 ]
  [[ "$output" == *"installed with other settings"* ]]
}

@test "kind: changed on a project's installed network: up refuses, -n plans stop, define, restart, start; -y stops what runs on it, defines it again (reservations kept), and starts them again" {
  P="$T/work/pve"
  mkdir -p "$P"
  printf '%s\n' 'machines:' '  pve1: {image: deb, networks: {mgmt: {ipv4_address: 10.40.0.11}}}' \
    '  pve2: {image: deb, networks: [mgmt]}' \
    'networks:' '  mgmt: {kind: nat, subnet: 10.40.0.0/24, dns: false, name: pve_mgmt}' > "$P/pmm.yml"
  cd "$P" && load_machines
  run cli_run up pve1
  [ "$status" -eq 0 ]
  cli_run up pve2 >/dev/null
  cli_run down pve2 >/dev/null
  x="$VIRSH_STUB/pmm-pve_mgmt.xml"
  grep -q "<forward mode='nat'/>" "$x"
  mac=$(state_get pve/pve1 '.interfaces[0].mac')
  M="$mac" perl -i -pe 's|^(  <name>pmm-pve_mgmt</name>)$|$1\n  <uuid>4d6f0c1e-0000-4000-8000-000000000002</uuid>|;
    s|^(      <range .*/>)$|$1\n      <host mac=\x27$ENV{M}\x27 name=\x27pve1.pve\x27 ip=\x2710.40.0.11\x27/>|' "$x"
  sed -i.bak 's/kind: nat,/kind: open,/' "$P/pmm.yml"
  load_machines
  run pmm_validate machine
  echo "$output"
  [[ "$output" == *$'\twarn\t'"networks.mgmt.kind: kind nat -> open: applies only at pmm network install pve_mgmt -y, which stops pve/pve1 (started again after)"* ]]
  # up of the stopped one: refused, naming the command
  run cli_run up pve2
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"network pve_mgmt is nat here and open in its definition: pmm network install pve_mgmt -y changes it, which stops pve/pve1"* ]]
  : > "$PMM_CALLS"
  run cli_run "network install" -n pve_mgmt
  echo "$output"
  [ "$status" -eq 0 ]
  plan=$(grep -E '^  (stop|define|restart|start) ' <<< "$output" | awk '{print $1}' | paste -sd' ' -)
  [ "$plan" = "stop define restart start" ]
  [[ "$output" == *"stop     pve/pve1: it runs on pve_mgmt, whose bridge is made again"* ]]
  [[ "$output" == *"define   pve_mgmt again: kind nat -> open (its uuid, bridge MAC and reservations kept)"* ]]
  [[ "$output" == *"start    pve/pve1 again"* ]]
  [[ "$output" != *"pve/pve2"* ]]
  ANFS_JSON=true run cli_run "network install" -n pve_mgmt
  [ "$status" -eq 0 ]
  echo "$output"
  [ "$(grep '^{' <<< "$output" | yq -p json -r 'select(.item) | .status' | grep -vx -- --- | paste -sd' ' -)" = "stop define restart start" ]
  run cli_run "network install" pve_mgmt
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"pve_mgmt: kind nat -> open restarts it and stops pve/pve1 (started again after): not without -y"* ]]
  not grep -q "net-define\|net-destroy\|qemu-system" "$PMM_CALLS"
  mach_running pve/pve1
  run cli_run "network install" -y pve_mgmt
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Stopping pve/pve1"* ]]
  [[ "$output" == *"Network pve_mgmt: kind nat -> open; defining it again and restarting it"* ]]
  cat "$x"
  grep -q "<forward mode='open'/>" "$x"
  grep -q "<dns enable='no'/>" "$x"
  grep -q "<uuid>4d6f0c1e-0000-4000-8000-000000000002</uuid>" "$x"
  grep -q "<host mac='$mac' name='pve1.pve' ip='10.40.0.11'/>" "$x"
  [ "$(net_state_get pve_mgmt .kind)" = open ]
  # defined, stopped and started, and only then the machine again
  calls=$(grep "net-define\|net-destroy pmm-pve_mgmt\|net-start pmm-pve_mgmt\|qemu-system" "$PMM_CALLS" | awk '/qemu-system/ {print "qemu"; next} {print $4}' | paste -sd' ' -)
  echo "$calls"
  [[ "$calls" == "net-define net-destroy net-start "* ]]
  [[ "$calls" == *" qemu"* ]]
  mach_running pve/pve1
  not mach_running pve/pve2
  [ "$(state_get pve/pve1 '.interfaces[0].mac + " " + .interfaces[0].address')" = "$mac 10.40.0.11" ]
  run pmm_validate machine
  [[ "$output" != *"kind nat -> open"* ]]
  # again: nothing to change
  : > "$PMM_CALLS"
  run cli_run "network install" pve_mgmt
  [ "$status" -eq 0 ]
  [[ "$output" == *"pve_mgmt is installed (open, active)"* ]]
  not grep -q "net-define" "$PMM_CALLS"
}

@test "a host that is not set up: install says what is missing; with no backend, that" {
  lab
  load_machines
  chmod u-s "$_PMM_BRIDGE_HELPER"
  rm -f "$_PMM_BRIDGE_CONF"
  run cli_run "network install" lab
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"bridge helper is not setuid"* ]]
  [[ "$output" == *"pmm-bridge.conf is missing or not writable"* ]]
  [[ "$output" == *"ppm install anfs/pmm-network"* ]]
  _PMM_NET_BACKEND=none
  run cli_run "network install" lab
  [[ "$output" == *"Linux only so far"* ]]
}

@test "create: the network is made and recorded with pmm's data; no definition is written" {
  before=$(find "$ANFS_PMM_CONFIG_HOME" | sort)
  run cli_run "network create" lab --kind nat --subnet 10.20.0.0/24 --domain lab
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(find "$ANFS_PMM_CONFIG_HOME" | sort)" = "$before" ]
  [ "$(net_state_get lab '.kind + " " + .subnet + " " + .domain')" = "nat 10.20.0.0/24 lab" ]
  [ -z "$(net_state_get lab .id)" ]
  [ "$(net_status lab)" = active ]
  ANFS_JSON=true run cli_run "network list"
  [ "$(yq -p json -r '.[] | .network + " " + .kind + " " + .subnet + " " + .status' <<< "$output")" = "lab nat 10.20.0.0/24 active" ]
  # show prints its settings; --json has network list's keys first
  run cli_run "network show" lab
  echo "$output"
  [ "${lines[0]}" = "Name: lab" ]
  [ "${lines[1]}" = "Definition: none: it was made with pmm network create" ]
  [[ "$output" == *$'\nKind: nat\nStatus: active\nBridge: pmm-lab\nSubnet: 10.20.0.0/24 (host 10.20.0.1)\n'* ]]
  [[ "$output" == *$'\nDomain: lab'* ]]
  ANFS_JSON=true run cli_run "network show" lab
  [ "$(yq -p json -r '[.network, .status, .kind, .subnet, .domain, .host] | join(" ")' <<< "$output")" = "lab active nat 10.20.0.0/24 lab 10.20.0.1" ]
  run cli_run "network path" lab
  [ "$status" -ne 0 ]
  run cli_run "network install" lab
  [ "$status" -ne 0 ]
  [[ "$output" == *"lab is not in ~/.config/anfs/tools/pmm/networks.yml: nothing to install it from"* ]]
  run cli_run "network create" lab --kind nat --subnet 10.40.0.0/24
  [ "$status" -eq 73 ]
  run cli_run "network create" dup --kind isolated --subnet 10.20.0.0/24
  [ "$status" -ne 0 ]
  [[ "$output" == *"subnet 10.20.0.0/24 is also the network lab's"* ]]
  run cli_run "network create" bad --kind nat
  [ "$status" -ne 0 ]
  [[ "$output" == *"subnet: is required"* ]]
  not net_installed bad
  run cli_run "network create" x
  [ "$status" -eq 64 ]
  # a bridged one is the name of a bridge the host has
  host_bridge br0
  cli_run "network create" lan --kind bridged --interface br0 >/dev/null
  ANFS_JSON=true run cli_run "network list"
  [ "$(yq -p json -r '.[] | select(.network == "lan") | .kind + " " + .subnet' <<< "$output")" = "bridged br0" ]
  run cli_run "network show" lan
  [[ "$output" == *$'\nKind: bridged\n'*$'\nBridge: br0 (the host\'s)'* ]]
  # a machine's resource names one like any other
  machine "$_PMM_MACHINES_DIR/web1" "$(printf 'image: deb\nnetworks: {lab: {ipv4_address: 10.20.0.11}, lan: null}')"
  load_machines
  run pmm_validate machine web1
  echo "$output"
  [ "$status" -eq 0 ]
  ANFS_PMM_INSTALL=create run cli_run install web1
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(state_get web1 '.interfaces[0].address')" = 10.20.0.11 ]
  [ "$(state_get web1 '.interfaces[1].bridge')" = br0 ]
  cli_run remove -y web1 >/dev/null
  run cli_run "network remove" -y lab lan
  [ "$status" -eq 0 ]
  [ ! -e "$ANFS_PMM_DATA_HOME/networks/lab" ]
  [ ! -f "$VIRSH_STUB/pmm-lab.state" ]
}

@test "a machine's interfaces: a MAC each, an address kept, reserved under its name, its networks installed" {
  lab
  network lan "$(printf 'kind: bridged\ninterface: br0')"
  host_bridge br0
  machine "$_PMM_MACHINES_DIR/web1" "$(printf 'image: deb\nnetworks:\n  lab:\n    ipv4_address: 10.20.0.11\n  lan:\n    mac_address: 52:54:00:aa:bb:cc')"
  machine "$_PMM_MACHINES_DIR/web2" "$(printf 'image: deb\nnetworks: [lab]')"
  load_machines
  ANFS_PMM_INSTALL=create run cli_run install web1
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(net_status lab)" = active ]                     # installed on the way
  [ "$(state_get web1 '.interfaces | length')" -eq 2 ]
  [ "$(state_get web1 '.interfaces[0].address')" = 10.20.0.11 ]
  [ "$(state_get web1 '.interfaces[0].bridge')" = pmm-lab ]
  mac1=$(state_get web1 '.interfaces[0].mac')
  mac_ok "$mac1"
  [ "$(state_get web1 '.interfaces[1].mac')" = 52:54:00:aa:bb:cc ]
  [ "$(state_get web1 '.interfaces[1].bridge')" = br0 ]
  [ -z "$(state_get web1 '.interfaces[1].address')" ]
  grep -q "net-update pmm-lab add ip-dhcp-host <host mac='$mac1' name='web1' ip='10.20.0.11'/> --config --live" "$PMM_CALLS"
  # no address of its own: the first one free
  ANFS_PMM_INSTALL=create cli_run install web2 >/dev/null
  [ "$(state_get web2 '.interfaces[0].address')" = 10.20.0.2 ]
  [ "$(net_machines lab | paste -sd' ' -)" = "web1 web2" ]
  run cli_run "network remove" -y lab
  [ "$status" -ne 0 ]
  [[ "$output" == *"lab has machines on it (web1 web2)"* ]]
  # reset keeps the MAC and the address; remove gives the reservation back
  cli_run reset -y web2 >/dev/null
  [ "$(state_get web2 '.interfaces[0].address')" = 10.20.0.2 ]
  mac2=$(state_get web2 '.interfaces[0].mac')
  cli_run reset -y web1 >/dev/null
  [ "$(state_get web1 '.interfaces[0].mac')" = "$mac1" ]
  : > "$PMM_CALLS"
  cli_run remove -y web1 web2 >/dev/null
  grep -q "net-update pmm-lab delete ip-dhcp-host <host mac='$mac2' name='web2' ip='10.20.0.2'/>" "$PMM_CALLS"
  run cli_run "network remove" -y lab lan
  echo "$output"
  [ "$status" -eq 0 ]
  [ ! -f "$VIRSH_STUB/pmm-lab.state" ]
  not grep -qx "allow pmm-lab" "$_PMM_BRIDGE_CONF"
  grep -qx "allow br0" "$_PMM_BRIDGE_CONF"            # the host's bridge is not pmm's to forget
  [[ "$output" == *"Removed network lab (still in ~/.config/anfs/tools/pmm/networks.yml)"* ]]
  [ "$(yq -r '.lab.kind' "$_PMM_NETWORKS_FILE")" = nat ]   # the config is never changed
}

@test "validate: an interface's network, address and mac; an address another machine holds" {
  lab
  network lan "$(printf 'kind: bridged\ninterface: br0')"
  machine "$_PMM_MACHINES_DIR/bad" "$(printf 'image: deb\nnetworks:\n  nope:\n  lab:\n    ipv4_address: 10.21.0.5\n    mac_address: XX\n    vlan: 3\n  lan:\n    ipv4_address: 10.0.0.9')"
  machine "$_PMM_MACHINES_DIR/twice" "$(printf 'image: deb\nnetworks: [lab, lab]')"
  machine "$_PMM_MACHINES_DIR/shape" "$(printf 'image: deb\nnetworks: [lab, {network: lan}]')"
  machine "$_PMM_MACHINES_DIR/old" "$(printf 'image: deb\ninterfaces: [{network: lab}]')"
  machine "$_PMM_MACHINES_DIR/a" "$(printf 'image: deb\nnetworks: {lab: {ipv4_address: 10.20.0.11}}')"
  machine "$_PMM_MACHINES_DIR/b" "$(printf 'image: deb\nnetworks: {lab: {ipv4_address: 10.20.0.11}}')"
  load_machines
  run pmm_validate machine bad
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"networks: 'nope' not found"* ]]
  [[ "$output" == *"10.21.0.5 is not an address in lab"* ]]
  [[ "$output" == *"mac_address 'XX'"* ]]
  [[ "$output" == *"networks.lab.vlan: is not a machine's network setting"* ]]
  [[ "$output" == *"lan is bridged"* ]]
  run pmm_validate machine twice
  [[ "$output" == *"lab is listed twice"* ]]
  run pmm_validate machine shape
  [[ "$output" == *"networks: a list holds names"* ]]
  # the old key is not read: validate names what replaced it
  run pmm_validate machine old
  [ "$status" -ne 0 ]
  [[ "$output" == *"interfaces: is now networks: (a list of names, or name: {ipv4_address, mac_address}, as Compose's)"* ]]
  ANFS_PMM_INSTALL=create cli_run install a >/dev/null
  ANFS_PMM_INSTALL=create run cli_run install b
  [ "$status" -ne 0 ]
  [[ "$output" == *"10.20.0.11 on lab is another machine's"* ]]
  # with no backend, a machine on a network does not validate
  _PMM_NET_BACKEND=none
  run pmm_validate machine a
  [ "$status" -ne 0 ]
  [[ "$output" == *"Linux only so far"* ]]
}

@test "up: on a network there is no user-mode nic, ssh goes to the address, and ssh <machine> works" {
  lab
  network lan "$(printf 'kind: bridged\ninterface: br0')"
  host_bridge br0
  machine "$_PMM_MACHINES_DIR/web1" "$(printf 'image: deb\nnetworks: {lab: {ipv4_address: 10.20.0.11}, lan: null}')"
  machine "$_PMM_MACHINES_DIR/edge" "$(printf 'image: deb\nnetworks: [lan]')"
  machine "$_PMM_MACHINES_DIR/plain" "image: deb"
  load_machines
  run cli_run up web1 edge plain
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"web1 is up: pmm shell web1  (ssh pmm@10.20.0.11 "* ]]
  m0=$(state_get web1 '.interfaces[0].mac') m1=$(state_get web1 '.interfaces[1].mac')
  line=$(grep "machines/web1/disk.qcow2" "$PMM_CALLS" | grep qemu-system)
  [[ "$line" != *"-netdev user"* ]]
  [[ "$line" == *"-netdev bridge,id=net1,br=pmm-lab -device virtio-net-pci,netdev=net1,mac=$m0 -netdev bridge,id=net2,br=br0 -device virtio-net-pci,netdev=net2,mac=$m1"* ]]
  # all bridged: the address is the LAN's, so the forwarded port stays, with a MAC of its own
  line=$(grep "machines/edge/disk.qcow2" "$PMM_CALLS" | grep qemu-system)
  [[ "$line" == *"hostfwd=tcp:127.0.0.1:$ANFS_PMM_SSH_PORT_BASE-:22 -device virtio-net-pci,netdev=net0,mac=$(state_get edge .mac) -netdev bridge,id=net1,br=br0"* ]]
  line=$(grep "machines/plain/disk.qcow2" "$PMM_CALLS" | grep qemu-system)
  [[ "$line" == *"netdev=net0,mac=$(state_get plain .mac) -display none"* ]]
  [ "$(state_get plain .mac)" != "$(state_get edge .mac)" ]
  ANFS_JSON=true run cli_run list
  [ "$(yq -p json -r '.[] | select(.machine == "local/web1") | .address' <<< "$output")" = 10.20.0.11 ]
  [ "$(yq -p json -r '.[] | select(.machine == "local/edge") | .address' <<< "$output")" = "127.0.0.1:$ANFS_PMM_SSH_PORT_BASE" ]
  run cmd_show web1
  [[ "$output" == *$'\nInterfaces:\n  - lab 10.20.0.11 '"$m0"$'\n  - lan (from the LAN) '"$m1"* ]]
  ANFS_JSON=true run cmd_show web1
  [ "$(yq -p json -o json -I0 '.interfaces[1]' <<< "$output")" = "{\"network\":\"lan\",\"address\":null,\"mac\":\"$m1\"}" ]
  grep -A2 -x "Host web1" "$_PMM_SSH_CONFIG" | grep -qx "  HostName 10.20.0.11"
  grep -A2 -x "Host web1" "$_PMM_SSH_CONFIG" | grep -qx "  Port 22"
  grep -A2 -x "Host edge" "$_PMM_SSH_CONFIG" | grep -qx "  Port $ANFS_PMM_SSH_PORT_BASE"
  cli_run down web1 >/dev/null
  not grep -qx "Host web1" "$_PMM_SSH_CONFIG"
  grep -qx "Host plain" "$_PMM_SSH_CONFIG"
}

@test "networks are not in sources: network install takes a host network's name, not a source/" {
  add_source acme
  mkdir -p "$T/srcs/acme/machines/networks/lab"
  printf 'kind: nat\nsubnet: 10.20.0.0/24\n' > "$T/srcs/acme/machines/networks/lab/network.yml"
  load_machines
  run cli_run "network install" acme/
  [ "$status" -eq 64 ]
  [[ "$output" == *"networks are not in sources"* ]]
  run cli_run "network install" lab
  [ "$status" -ne 0 ]
  ANFS_JSON=true run cli_run "network list"
  [ "$output" = "[]" ]
  lab
  ANFS_PMM_INSTALL=validate run cli_run "network install" lab
  [ "$status" -eq 0 ]
  [[ "$output" == *"local/lab"$'\tmachine\tok\t'* ]]
  run cli_run "network install" lab
  [ "$status" -eq 0 ]
  [ "$(net_status lab)" = active ]
  run cli_run "network path" lab
  [ "$output" = "$_PMM_NETWORKS_FILE" ]
}

@test "a project's networks: its own made as <project>_<name> with its first machine, external names a host one, the last rm takes its own" {
  lab
  host_bridge br0
  network lan "$(printf 'kind: bridged\ninterface: br0')"
  P="$T/work/myproject"
  mkdir -p "$P"
  printf '%s\n' 'machines:' '  a: {image: deb, networks: {back: {ipv4_address: 10.30.0.5}, lan: null}}' \
    '  b: {image: deb, networks: [back]}' 'networks:' '  back: {kind: isolated, subnet: 10.30.0.0/24}' \
    '  lan: {external: true}' '  out: {external: true, name: nope}' > "$P/pmm.yml"
  cd "$P" && load_machines
  run pmm_validate machine
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"networks.out: the host network 'nope' is not here"* ]]
  printf '%s\n' 'machines:' '  a: {image: deb, networks: {back: {ipv4_address: 10.30.0.5}, lan: null}}' \
    '  b: {image: deb, networks: [back]}' '  c: {image: deb, networks: [lab]}' 'networks:' \
    '  back: {kind: isolated, subnet: 10.30.0.0/24}' '  lan: {external: true}' > "$P/pmm.yml"
  load_machines
  run pmm_validate machine
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"networks: 'lab' is not one of the file's networks:"* ]]
  printf '%s\n' 'machines:' '  a: {image: deb, networks: {back: {ipv4_address: 10.30.0.5}, lan: null}}' \
    '  b: {image: deb, networks: [back]}' 'networks:' '  back: {kind: isolated, subnet: 10.30.0.0/24}' \
    '  lan: {external: true}' > "$P/pmm.yml"
  load_machines
  run pmm_validate machine
  echo "$output"
  [ "$status" -eq 0 ]
  ANFS_PMM_INSTALL=create run cli_run install a b
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(net_state_get myproject_back '.kind + " " + .project')" = "isolated myproject" ]
  lv="pmm-$(printf '%s' myproject_back | _sha256 | cut -c1-8)"   # myproject_back is too long for a bridge's name
  [ "$(net_lv myproject_back)" = "$lv" ]
  [ "$(state_get myproject/a '.interfaces[0].network + " " + .interfaces[0].address + " " + .interfaces[0].bridge')" = "myproject_back 10.30.0.5 $lv" ]
  [ "$(state_get myproject/a '.interfaces[1].network + " " + .interfaces[1].bridge')" = "lan br0" ]
  [ "$(state_get myproject/b '.interfaces[0].address')" = 10.30.0.2 ]
  grep -q "net-update $lv add ip-dhcp-host <host mac='.*' name='a.myproject' ip='10.30.0.5'/>" "$PMM_CALLS"
  ANFS_JSON=true run cli_run "network list"
  [ "$(yq -p json -r '.[] | select(.network == "myproject_back") | .status + " " + .machines' <<< "$output")" = "active myproject/a,myproject/b" ]
  run cli_run "network show" myproject_back
  [[ "$output" == *"Definition: the project myproject's (its pmm.yml's networks:)"* ]]
  # a project's machine whose address changed: validate warns, up moves the reservation
  sed -i.bak 's/10.30.0.5/10.30.0.20/' "$P/pmm.yml"
  load_machines
  run pmm_validate machine a
  [[ "$output" == *$'\twarn\t'"networks: myproject_back: 10.30.0.5 -> 10.30.0.20, against myproject/a's interfaces: applies at the next up"* ]]
  run cli_run up a
  echo "$output"
  [[ "$output" == *"myproject/a: myproject_back 10.30.0.5 "*" -> 10.30.0.20 "* ]]
  grep -q "net-update $lv add ip-dhcp-host <host mac='.*' name='a.myproject' ip='10.30.0.20'/>" "$PMM_CALLS"
  cli_run down a >/dev/null
  cli_run remove -y a >/dev/null
  net_installed myproject_back
  # -n names the network that goes with the last machine on it, and leaves it
  run cli_run remove -n b
  [[ "$output" == *"release  10.30.0.2 on myproject_back"* ]]
  [[ "$output" == *"Remove network myproject_back (the project myproject's; no machine would be on it)"* ]]
  net_installed myproject_back
  [ -d "$MACHINES/myproject/b" ]
  run cli_run remove -y b
  [[ "$output" == *"Removed network myproject_back"* ]]
  not net_installed myproject_back
  net_installed lan                       # a host network is not the project's to take away
}

@test "a project's own network installed before any machine of it: by its name in the project, again, its kind changed; an rm of another machine leaves it, its first machine uses it, the last takes it" {
  P="$T/work/fw"
  mkdir -p "$P"
  printf '%s\n' 'machines:' '  a: {image: deb, networks: [back]}' '  c: {image: deb}' \
    'networks:' '  back: {kind: open, subnet: 10.30.0.0/24}' > "$P/pmm.yml"
  # outside the project there is nothing to install it from
  cd "$T" && load_machines
  run cli_run "network install" fw_back
  [ "$status" -ne 0 ]
  [[ "$output" == *"network 'fw_back' not found"* ]]
  cd "$P" && load_machines
  run cli_run "network install" -n fw_back
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Install network fw_back"* ]]
  not net_installed fw_back
  run cli_run "network install" fw_back
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Installed network fw_back (open, 10.30.0.0/24)"* ]]
  grep -q "<forward mode='open'/>" "$VIRSH_STUB/pmm-fw_back.xml"
  [ "$(net_state_get fw_back '.id + " " + .project')" = "@/fw/back fw" ]
  [ ! -d "$MACHINES/fw" ]
  # again, with no machine on it: its definition is still the project's
  run cli_run "network install" fw_back
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"fw_back is installed (open, active)"* ]]
  sed -i.bak 's/kind: open,/kind: nat,/' "$P/pmm.yml"
  load_machines
  run cli_run "network install" -y fw_back
  echo "$output"
  [ "$status" -eq 0 ]
  grep -q "<forward mode='nat'/>" "$VIRSH_STUB/pmm-fw_back.xml"
  [ "$(net_state_get fw_back .kind)" = nat ]
  # a machine that is not on it comes and goes: the network stays
  cli_run up c >/dev/null
  cli_run down c >/dev/null
  run cli_run remove -n c
  [[ "$output" != *"fw_back"* ]]
  run cli_run remove -y c
  echo "$output"
  [[ "$output" != *"Removed network fw_back"* ]]
  net_installed fw_back
  # its first machine is put on the network that is there
  : > "$PMM_CALLS"
  run cli_run up a
  echo "$output"
  [ "$status" -eq 0 ]
  not grep -q "net-define" "$PMM_CALLS"
  [ "$(state_get fw/a '.interfaces[0].network')" = fw_back ]
  cli_run down a >/dev/null
  run cli_run remove -y a
  [[ "$output" == *"Removed network fw_back"* ]]
  not net_installed fw_back
}

@test "networks: changed on a made machine: a network added gets a MAC and its reservation at the next up, and validate says so first" {
  lab
  network ring "$(printf 'kind: nat\nsubnet: 10.41.0.0/24')"
  machine "$_PMM_MACHINES_DIR/nas" "$(printf 'image: deb\nnetworks: [lab]')"
  load_machines
  ANFS_PMM_INSTALL=create cli_run install nas >/dev/null
  mac0=$(state_get nas '.interfaces[0].mac')
  [ "$(state_get nas '.interfaces[0].address')" = 10.20.0.2 ]
  machine "$_PMM_MACHINES_DIR/nas" "$(printf 'image: deb\nnetworks:\n  lab:\n    ipv4_address: 10.20.0.20\n  ring:\n    ipv4_address: 10.41.0.20')"
  load_machines
  run pmm_validate machine nas
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\twarn\t'"networks: lab: 10.20.0.2 -> 10.20.0.20, against nas's interfaces: applies at the next up"* ]]
  [[ "$output" == *$'\twarn\t'"networks: added ring 10.41.0.20, against nas's interfaces: applies at the next up"* ]]
  : > "$PMM_CALLS"
  run cli_run up nas
  echo "$output"
  [ "$status" -eq 0 ]
  mac1=$(state_get nas '.interfaces[1].mac')
  [[ "$output" == *"nas: lab 10.20.0.2 $mac0 -> 10.20.0.20 $mac0"* ]]
  [[ "$output" == *"nas: added ring 10.41.0.20 $mac1"* ]]
  [ "$(state_get nas '.interfaces | length')" -eq 2 ]
  [ "$(state_get nas '.interfaces[0].mac')" = "$mac0" ]          # the MAC is kept
  [ "$(state_get nas '.interfaces[1].network + " " + .interfaces[1].address + " " + .interfaces[1].bridge')" = "ring 10.41.0.20 pmm-ring" ]
  mac_ok "$mac1"
  [ "$mac1" != "$mac0" ]
  [ "$(net_status ring)" = active ]                     # installed on the way
  grep -q "net-update pmm-lab delete ip-dhcp-host <host mac='$mac0' name='nas' ip='10.20.0.2'/>" "$PMM_CALLS"
  grep -q "net-update pmm-lab add ip-dhcp-host <host mac='$mac0' name='nas' ip='10.20.0.20'/>" "$PMM_CALLS"
  grep -q "net-update pmm-ring add ip-dhcp-host <host mac='$mac1' name='nas' ip='10.41.0.20'/>" "$PMM_CALLS"
  line=$(grep "machines/nas/disk.qcow2" "$PMM_CALLS" | grep qemu-system | tail -n1)
  [[ "$line" == *"br=pmm-lab -device virtio-net-pci,netdev=net1,mac=$mac0 -netdev bridge,id=net2,br=pmm-ring -device virtio-net-pci,netdev=net2,mac=$mac1"* ]]
  run cmd_show nas
  [[ "$output" == *$'\nInterfaces:\n  - lab 10.20.0.20 '"$mac0"$'\n  - ring 10.41.0.20 '"$mac1"* ]]
  cli_run down nas >/dev/null
  # agreeing now: nothing to say, nothing reserved again
  run pmm_validate machine nas
  [ "$(nrows fail)" -eq 0 ] && [ "$(nrows warn)" -eq 0 ]
  : > "$PMM_CALLS"
  run cli_run up nas
  [[ "$output" != *"nas: "*" -> "* && "$output" != *"added"* ]]
  not grep -q "ip-dhcp-host" "$PMM_CALLS"
}

@test "networks: changed on a made machine: one removed gives its reservation back; the order is the resource's, each MAC kept" {
  lab
  network ring "$(printf 'kind: nat\nsubnet: 10.41.0.0/24')"
  machine "$_PMM_MACHINES_DIR/nas" "$(printf 'image: deb\nnetworks: [lab, ring]')"
  load_machines
  ANFS_PMM_INSTALL=create cli_run install nas >/dev/null
  mac0=$(state_get nas '.interfaces[0].mac') mac1=$(state_get nas '.interfaces[1].mac')
  # the order changed: create (install) brings a stopped machine to its resource too
  machine "$_PMM_MACHINES_DIR/nas" "$(printf 'image: deb\nnetworks: [ring, lab]')"
  load_machines
  run pmm_validate machine nas
  [[ "$output" == *$'\twarn\t'"networks: order: ring, lab, against nas's interfaces"* ]]
  ANFS_PMM_INSTALL=create run cli_run install nas
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"nas: interfaces in the resource's order: ring, lab"* ]]
  [ "$(state_get nas '[.interfaces[] | .network + "=" + .mac] | join(" ")')" = "ring=$mac1 lab=$mac0" ]
  [ "$(state_get nas '.interfaces[1].address')" = 10.20.0.2 ]
  machine "$_PMM_MACHINES_DIR/nas" "$(printf 'image: deb\nnetworks: [ring]')"
  load_machines
  run pmm_validate machine nas
  [[ "$output" == *$'\twarn\t'"networks: removed lab 10.20.0.2, against nas's interfaces: applies at the next up"* ]]
  : > "$PMM_CALLS"
  run cli_run up nas
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"nas: removed lab 10.20.0.2 $mac0"* ]]
  [ "$(state_get nas '[.interfaces[] | .network + "=" + .mac] | join(" ")')" = "ring=$mac1" ]
  grep -q "net-update pmm-lab delete ip-dhcp-host <host mac='$mac0' name='nas' ip='10.20.0.2'/>" "$PMM_CALLS"
  not grep -q "net-update pmm-lab add" "$PMM_CALLS"
  [ -z "$(net_machines lab)" ]
  # while it runs, validate says the change waits for a down
  machine "$_PMM_MACHINES_DIR/nas" "$(printf 'image: deb\nnetworks: [ring, lab]')"
  load_machines
  run pmm_validate machine nas
  [[ "$output" == *"added lab, against nas's interfaces: applies at the next up after pmm down"* ]]
}

@test "networks: changed on a made machine: an address another machine holds is refused, and nothing is given back" {
  lab
  machine "$_PMM_MACHINES_DIR/a" "$(printf 'image: deb\nnetworks: {lab: {ipv4_address: 10.20.0.11}}')"
  machine "$_PMM_MACHINES_DIR/b" "$(printf 'image: deb\nnetworks: [lab]')"
  load_machines
  ANFS_PMM_INSTALL=create cli_run install a b >/dev/null
  machine "$_PMM_MACHINES_DIR/b" "$(printf 'image: deb\nnetworks: {lab: {ipv4_address: 10.20.0.11}}')"
  load_machines
  : > "$PMM_CALLS"
  run cli_run up b
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"b: 10.20.0.11 on lab is another machine's"* ]]
  [ "$(state_get b '.interfaces[0].address')" = 10.20.0.2 ]
  not grep -q "ip-dhcp-host" "$PMM_CALLS"
}

@test "implode takes the networks with it" {
  cli_run "network create" lab --kind nat --subnet 10.20.0.0/24 >/dev/null
  cli_run run deb --name w >/dev/null
  run cli_run implode -y
  [ "$status" -eq 0 ]
  [ ! -f "$VIRSH_STUB/pmm-lab.state" ]
  [ ! -f "$_PMM_SSH_CONFIG" ]
  not grep -qx "allow pmm-lab" "$_PMM_BRIDGE_CONF"
}

@test "dns: validate: true or false, dns_servers: with false and addresses, none on a bridged or external network" {
  network ok "$(printf 'kind: nat\nsubnet: 10.40.0.0/24\ndns: false\ndns_servers: [10.40.0.53, 1.1.1.1]')"
  network one "$(printf 'kind: isolated\nsubnet: 10.41.0.0/24\ndns: false\ndns_servers: 10.41.0.1')"
  network yes "$(printf 'kind: nat\nsubnet: 10.42.0.0/24\ndns: true')"
  network word "$(printf 'kind: nat\nsubnet: 10.43.0.0/24\ndns: off')"
  network srv "$(printf 'kind: nat\nsubnet: 10.44.0.0/24\ndns_servers: [10.44.0.1]')"
  network badip "$(printf 'kind: nat\nsubnet: 10.45.0.0/24\ndns: false\ndns_servers: [10.45.0.300]')"
  network br "$(printf 'kind: bridged\ninterface: br0\ndns: false')"
  load_machines
  run pmm_validate network
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"local/ok"$'\tnetwork\tok\t'* ]]
  [[ "$output" == *"local/one"$'\tnetwork\tok\t'* ]]
  [[ "$output" == *"local/yes"$'\tnetwork\tok\t'* ]]
  [[ "$output" == *"dns 'off': true (libvirt's dnsmasq answers DNS on the host address, the default) or false"* ]]
  [[ "$output" == *"dns_servers: is for dns: false"* ]]
  [[ "$output" == *"dns_servers: '10.45.0.300' is not an IPv4 address"* ]]
  [[ "$output" == *"dns: a bridged network's DNS is the LAN's"* ]]
  P="$T/work/proj"
  mkdir -p "$P"
  printf '%s\n' 'machines:' '  a: {image: deb, networks: [ok]}' 'networks:' '  ok: {external: true, dns: false}' > "$P/pmm.yml"
  cd "$P" && load_machines
  run pmm_validate machine
  [ "$status" -ne 0 ]
  [[ "$output" == *"networks.ok: an external network is the host's: its settings are its own"* ]]
}

@test "dns: false: a new network's libvirt DNS is off and DHCP names the host address, or dns_servers:" {
  network mgmt "$(printf 'kind: nat\nsubnet: 10.40.0.0/24\ndomain: lab\ndns: false')"
  network ring "$(printf 'kind: isolated\nsubnet: 10.41.0.0/24\ndns: false\ndns_servers: [10.41.0.53, 1.1.1.1]')"
  lab
  load_machines
  run cli_run "network install" mgmt ring lab
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Installed network mgmt (nat, 10.40.0.0/24, DNS off (DHCP names 10.40.0.1))"* ]]
  x="$VIRSH_STUB/pmm-mgmt.xml"
  cat "$x"
  grep -q "^<network xmlns:dnsmasq='http://libvirt.org/schemas/network/dnsmasq/1.0'>$" "$x"
  grep -q "<dns enable='no'/>" "$x"
  grep -q "<domain name='lab' localOnly='yes'/>" "$x"
  grep -q "<range start='10.40.0.128' end='10.40.0.254'/>" "$x"
  grep -q "<dnsmasq:option value='dhcp-option=option:dns-server,10.40.0.1'/>" "$x"
  grep -q "<dnsmasq:option value='dhcp-option=option:dns-server,10.41.0.53,1.1.1.1'/>" "$VIRSH_STUB/pmm-ring.xml"
  [ "$(net_state_get mgmt '.dns + " " + .dns_servers')" = "false 10.40.0.1" ]
  # libvirt's own, as before: no namespace, no dns element
  not grep -q "dns" "$VIRSH_STUB/pmm-lab.xml"
  grep -qx "<network>" "$VIRSH_STUB/pmm-lab.xml"
  run cli_run "network show" mgmt
  echo "$output"
  [[ "$output" == *"off (DHCP names 10.40.0.1)"* ]]
  ANFS_JSON=true run cli_run "network show" ring
  [ "$(yq -p json -r '.dns + " " + .dns_servers' <<< "$output")" = "off 10.41.0.53,1.1.1.1" ]
  ANFS_JSON=true run cli_run "network show" lab
  [ "$(yq -p json -r '.dns' <<< "$output")" = libvirt ]
  # installed again with the same settings: nothing is defined again
  n=$(grep -c "net-define" "$PMM_CALLS")
  run cli_run "network install" mgmt
  [ "$status" -eq 0 ]
  [ "$(grep -c "net-define" "$PMM_CALLS")" -eq "$n" ]
}

@test "dns: changed on an installed network: up waits while a machine on it runs, then defines it again (uuid, MAC, reservations kept) and restarts it; a second up changes nothing" {
  P="$T/work/pve"
  mkdir -p "$P"
  printf '%s\n' 'machines:' '  pve1: {image: deb, networks: {mgmt: {ipv4_address: 10.40.0.11}}}' \
    'networks:' '  mgmt: {kind: nat, subnet: 10.40.0.0/24, name: pve_mgmt}' > "$P/pmm.yml"
  cd "$P" && load_machines
  run cli_run up pve1
  echo "$output"
  [ "$status" -eq 0 ]
  x="$VIRSH_STUB/pmm-pve_mgmt.xml"
  not grep -q dns "$x"
  mac=$(state_get pve/pve1 '.interfaces[0].mac')
  # what libvirt adds to a definition: a uuid, the bridge's MAC, and the reservation (net-update)
  M="$mac" perl -i -pe 's|^(  <name>pmm-pve_mgmt</name>)$|$1\n  <uuid>4d6f0c1e-0000-4000-8000-000000000001</uuid>|;
    s|^(  <bridge name=.pmm-pve_mgmt. .*/>)$|$1\n  <mac address=\x2752:54:00:11:22:33\x27/>|;
    s|^(      <range .*/>)$|$1\n      <host mac=\x27$ENV{M}\x27 name=\x27pve1.pve\x27 ip=\x2710.40.0.11\x27/>|' "$x"
  sed -i.bak 's/name: pve_mgmt}/name: pve_mgmt, dns: false}/' "$P/pmm.yml"
  load_machines
  run pmm_validate machine
  echo "$output"
  [[ "$output" == *$'\twarn\t'"networks.mgmt.dns: DNS libvirt's -> off (DHCP names 10.40.0.1): applies at the next up, which restarts pve_mgmt (its DHCP is down a moment); not while machines on it run (pve/pve1): pmm down them first"* ]]
  n=$(grep -c "net-define" "$PMM_CALLS")
  run cli_run up pve1
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"DNS libvirt's -> off (DHCP names 10.40.0.1) restarts the network, which drops the links of the machines on it: not while pve/pve1 runs on it. pmm down them, then pmm up"* ]]
  [ "$(grep -c "net-define" "$PMM_CALLS")" -eq "$n" ]
  not grep -q dns "$x"
  cli_run down pve1 >/dev/null
  run pmm_validate machine
  [[ "$output" == *"applies at the next up, which restarts pve_mgmt (its DHCP is down a moment)"* ]]
  [[ "$output" != *"pmm down them first"* ]]
  : > "$PMM_CALLS"
  run cli_run up pve1
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Network pve_mgmt: DNS libvirt's -> off (DHCP names 10.40.0.1); defining it again and restarting it"* ]]
  cat "$x"
  grep -q "<dns enable='no'/>" "$x"
  grep -q "<uuid>4d6f0c1e-0000-4000-8000-000000000001</uuid>" "$x"
  grep -q "<mac address='52:54:00:11:22:33'/>" "$x"
  grep -q "<host mac='$mac' name='pve1.pve' ip='10.40.0.11'/>" "$x"
  grep -q "<dnsmasq:option value='dhcp-option=option:dns-server,10.40.0.1'/>" "$x"
  # defined, then stopped and started, before the machine starts on it
  calls=$(grep -n "net-define\|net-destroy pmm-pve_mgmt\|net-start pmm-pve_mgmt\|qemu-system" "$PMM_CALLS" | cut -d: -f2- | awk '{print $4}' | paste -sd' ' -)
  echo "$calls"
  [[ "$calls" == "net-define net-destroy net-start"* ]]
  [ "$(cat "$VIRSH_STUB/pmm-pve_mgmt.state")" = active ]
  [ "$(state_get pve/pve1 '.interfaces[0].mac + " " + .interfaces[0].address')" = "$mac 10.40.0.11" ]
  run pmm_validate machine
  [[ "$output" != *"DNS"* ]]
  # a second up: nothing changes
  cli_run down pve1 >/dev/null
  : > "$PMM_CALLS"
  run cli_run up pve1
  [ "$status" -eq 0 ]
  [[ "$output" != *"Network pve_mgmt: DNS"* ]]
  not grep -q "net-define\|net-destroy" "$PMM_CALLS"
  # other servers, then back to libvirt's
  cli_run down pve1 >/dev/null
  sed -i.bak 's/dns: false}/dns: false, dns_servers: [10.40.0.53]}/' "$P/pmm.yml"
  load_machines
  run cli_run up pve1
  [[ "$output" == *"Network pve_mgmt: DNS off (DHCP names 10.40.0.1) -> off (DHCP names 10.40.0.53)"* ]]
  grep -q "dns-server,10.40.0.53'" "$x"
  cli_run down pve1 >/dev/null
  sed -i.bak 's/, dns: false, dns_servers: \[10.40.0.53\]}/}/' "$P/pmm.yml"
  load_machines
  run cli_run up pve1
  echo "$output"
  [[ "$output" == *"Network pve_mgmt: DNS off (DHCP names 10.40.0.53) -> libvirt's"* ]]
  not grep -q dns "$x"
  grep -q "<host mac='$mac' name='pve1.pve' ip='10.40.0.11'/>" "$x"
  [ -z "$(net_state_get pve_mgmt .dns_servers)" ]
}
