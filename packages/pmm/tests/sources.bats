#!/usr/bin/env bats
# sources.sh / settings.sh: finding machines across sources, sizes, validate
load helper

setup() {
  setup_pmm
  fake_build deb
}

@test "list and path: local shadows a source; a made machine is stopped; one without a definition lists" {
  add_source acme
  machine "$T/srcs/acme/machines/web" "image: deb"
  machine "$T/srcs/acme/machines/db" "image: deb"
  machine "$PMM_MACHINES_HOME/web" "image: deb"
  load_machines
  mach_find web;      [ "$M_ID" = local/web ]
  mach_find db;       [ "$M_ID" = acme/db ]
  run mach_find acme/web
  [ "$status" -ne 0 ]
  [[ "$output" == *"acme/web is shadowed by local/web"* ]]
  state_write "$(state_file old)" local/deb arm64 qemu aaaaaaaaaaaaaaaa /x.qcow2 pmm /k
  state_write "$(state_file db)" local/deb arm64 qemu aaaaaaaaaaaaaaaa /x.qcow2 pmm /k
  ANFS_JSON=true run cli_call list
  echo "$output"
  [ "$(yq -p json -r '.[] | select(.machine == "local/web") | .status' <<< "$output")" = defined ]
  [ "$(yq -p json -r '.[] | select(.machine == "acme/web") | .status' <<< "$output")" = shadowed ]
  [ "$(yq -p json -r '.[] | select(.machine == "acme/db") | .status + " " + .image' <<< "$output")" = "stopped local/deb" ]
  [ "$(yq -p json -r '.[] | select(.machine == "old") | .status' <<< "$output")" = stopped ]
  ANFS_TABLE=aligned run cli_call list
  [[ "${lines[0]}" == "MACHINE"*"STATUS"*"IMAGE"*"ADDRESS"*"FROM" ]]
  run cmd_path db
  [ "$output" = "$HOME/.local/share/anfs/sources/acme/machines/db" ]
  run cmd_path old
  [ "$status" -ne 0 ]
  run cli_call list --names
  [ "$status" -eq 64 ]
}

@test "sizes: the higher-priority source wins by name; a setting is the machine's, then the size's" {
  add_source acme
  printf 'small: {cpus: 1, memory: 1G}\nlarge: {cpus: 8, memory: 16G, disk: 80G}\n' > "$T/srcs/acme/machines/sizes.yml"
  printf 'large: {cpus: 6, memory: 12G}\n' > "$PMM_MACHINES_HOME/sizes.yml"
  machine "$PMM_MACHINES_HOME/a" "$(printf 'image: deb\nsize: large\nmemory: 4G')"
  machine "$PMM_MACHINES_HOME/b" "image: deb"
  load_machines
  [ "$(size_get small cpus)" = 1 ]
  [ "$(size_get large cpus)" = 6 ]
  [ -z "$(size_get large disk)" ]     # the whole size is the local one's
  [ "$(mach_setting local/a cpus)" = 6 ]
  [ "$(mach_setting local/a memory)" = 4G ]
  [ -z "$(mach_setting local/b cpus)" ]
  [ "$(size_mb 8G)" = 8192 ]; [ "$(size_mb 512M)" = 512 ]; [ "$(size_mb 2048)" = 2048 ]
  run size_mb lots
  [ "$status" -ne 0 ]
}

@test "sizes: the image names the default (image.yml machine.size)" {
  fake_build nas cccccccccccccccc 'machine: {size: big, min: {memory: 8G, cpus: 2}}'
  printf 'big: {cpus: 4, memory: 16G}\n' > "$PMM_MACHINES_HOME/sizes.yml"
  machine "$PMM_MACHINES_HOME/n1" "image: nas"
  machine "$PMM_MACHINES_HOME/n2" "$(printf 'image: nas\nmemory: 4G')"
  load_machines
  [ "$(mach_size local/n1)" = big ]
  [ "$(mach_setting local/n1 memory)" = 16G ]
  run cmd_validate n1
  [ "$status" -eq 0 ]
  run cmd_validate n2
  [ "$status" -ne 0 ]
  [[ "$output" == *"memory 4G is below nas's minimum of 8G"* ]]
}

@test "validate: an unknown key, a missing image, a bad size, port and named size" {
  machine "$PMM_MACHINES_HOME/ok" "$(printf 'image: deb\ncpus: 2\nmemory: 2G\ndisk: 30G\nports: ["8080:80"]')"
  machine "$PMM_MACHINES_HOME/bad" "$(printf 'image: nope\ndisks: []\nmemory: lots\nports: [http]\nsize: huge\ndisk: 40')"
  machine "$PMM_MACHINES_HOME/none" "cpus: 2"
  load_machines
  run cmd_validate ok
  [ "$status" -eq 0 ]
  [[ "$output" == *"local/ok ok"* ]]
  run cmd_validate bad
  [ "$status" -ne 0 ]
  [[ "$output" == *"disks: is not a machine setting"* ]]
  [[ "$output" == *"image 'nope' not found"* ]]
  [[ "$output" == *"memory 'lots'"* ]]
  [[ "$output" == *"ports: 'http' is not host:guest"* ]]
  [[ "$output" == *"size 'huge' not found (machines/sizes.yml in a source)"* ]]
  [[ "$output" == *"disk '40'"* ]]
  run cmd_validate none
  [[ "$output" == *"image: is required"* ]]
  run cmd_validate
  [[ "$output" == *"3 machine(s):"* ]]
}

@test "sizes: profile:, machine.profile and profiles.yml were their names: validate says what replaced them" {
  printf 'small: {cpus: 1}\n' > "$PMM_MACHINES_HOME/profiles.yml"
  machine "$PMM_MACHINES_HOME/old" "$(printf 'image: deb\nprofile: small')"
  machine "$PMM_MACHINES_HOME/s" "$(printf 'image: deb\nsize: small')"
  load_machines
  run cmd_validate old
  [ "$status" -ne 0 ]
  [[ "$output" == *"profile: is now size: (a named size"* ]]
  # a size only an old profiles.yml defines: the rename is said, not a size gone missing
  run cmd_validate s
  [ "$status" -ne 0 ]
  [[ "$output" == *"size 'small' not found: ~/"*"/profiles.yml is now sizes.yml (rename it)"* ]]
  mv "$PMM_MACHINES_HOME/profiles.yml" "$PMM_MACHINES_HOME/sizes.yml"
  run cmd_validate s
  [ "$status" -eq 0 ]
  [ "$(mach_setting local/s cpus)" = 1 ]
  # an image's machine.profile is machine.size now
  image "$PMM_IMAGES_HOME/olds" "$(printf 'distro: debian\narch: [arm64]\niso: {arm64: t-arm64}\nmachine: {profile: small}')"
  load_images
  run cmd_image_validate olds
  [ "$status" -ne 0 ]
  [[ "$output" == *"machine.profile: is now machine.size"* ]]
}

@test "install: source/ is every machine of the source; PMM_INSTALL=validate only validates" {
  add_source acme
  machine "$T/srcs/acme/machines/web" "image: deb"
  machine "$T/srcs/acme/machines/db" "image: deb"
  load_machines
  PMM_INSTALL=validate run cmd_install acme/
  [ "$status" -eq 0 ]
  [[ "$output" == *"2 machine(s): 0 error(s)"* ]]
  not grep -q qemu "$PMM_CALLS"
  PMM_INSTALL=create run cli_call install -y acme/
  [ "$status" -eq 0 ]
  mach_exists web; mach_exists db
  not grep -q qemu-system "$PMM_CALLS"
  run cmd_install nope/
  [ "$status" -ne 0 ]
}

@test "completion: machines by file name, with source/name; images and sizes" {
  add_source acme
  machine "$T/srcs/acme/machines/web" "image: deb"
  machine "$PMM_MACHINES_HOME/mine" "image: deb"
  printf 'small: {cpus: 1}\n# a comment\nlarge:\n  cpus: 8\n' > "$T/srcs/acme/machines/sizes.yml"
  run complete_machine
  [ "$output" = "$(printf 'mine\nweb\nacme/web')" ]
  run complete_machine_spec
  [[ "$output" == *"acme/"* ]]
  run complete_image
  [ "$output" = deb ]
  run complete_size
  [ "$output" = "$(printf 'small\nlarge')" ]
  # images are below machines/, in a source and in the local mirror; networks are not in
  # sources: a source's machines/networks/ is nothing to pmm, the host's are networks.yml
  image "$T/srcs/acme/machines/images/app" "from: deb"
  mkdir -p "$T/srcs/acme/machines/networks/lab"
  printf 'kind: nat\n' > "$T/srcs/acme/machines/networks/lab/network.yml"
  network mine "kind: nat"
  run complete_image
  [ "$output" = "$(printf 'deb\napp\nacme/app')" ]
  run complete_network
  [ "$output" = mine ]
  run complete_network_spec
  [ "$output" = mine ]
  run complete_machine
  [ "$output" = "$(printf 'mine\nweb\nacme/web')" ]
}

@test "images and networks are machines/'s directories, never machine names" {
  add_source acme
  image "$T/srcs/acme/machines/images/app" "from: deb"
  mkdir -p "$T/srcs/acme/machines/networks/lab"
  printf 'kind: nat\nsubnet: 10.20.0.0/24\n' > "$T/srcs/acme/machines/networks/lab/network.yml"
  machine "$T/srcs/acme/machines/web" "image: app"
  load_machines
  # neither directory is listed as a machine; the image is found in its, and a network in a
  # source is nothing (networks are not in sources)
  [ "$(all_ids | tr '\n' ' ')" = "acme/web " ]
  not net_canon lab
  [ "$(image_def_dir app)" = "$HOME/.local/share/anfs/sources/acme/machines/images/app" ]
  # a machine.yml in one of them is refused by validate, and nothing makes a machine of the name
  machine "$T/srcs/acme/machines/images" "image: deb"
  run cmd_validate acme/images
  [ "$status" -ne 0 ]
  [[ "$output" == *"the name 'images'"* ]]
  PMM_INSTALL=create run cli_call install images
  [ "$status" -ne 0 ]
  not mach_exists images
  rm "$T/srcs/acme/machines/images/machine.yml"
  load_machines
  run cli_call run deb --name networks
  [ "$status" -ne 0 ]
  [[ "$output" == *"not 'images' or 'networks'"* ]]
  not mach_exists networks
  # pmm-image-... are the builds in tart's store, and a tart machine is pmm-<name>
  run cli_call run deb --name image-deb-test
  [ "$status" -ne 0 ]
  [[ "$output" == *"not 'image-...'"* ]]
  not mach_exists image-deb-test
  run cli_call run deb --name images --no-start
  [ "$status" -ne 0 ]
  not mach_exists images
}
