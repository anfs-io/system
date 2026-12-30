#!/usr/bin/env bats
# sources.sh / settings.sh: finding machines across sources, sizes, validate
load helper

setup() {
  setup_pmm
  fake_build deb
}

@test "list and path: a source's machine is <source>-<name>; a name is one machine; one without a resource lists" {
  add_source acme
  machine "$T/srcs/acme/machines/web" "image: deb"
  machine "$T/srcs/acme/machines/db" "image: deb"
  machine "$T/srcs/acme/machines/www" "$(printf 'image: deb\nname: web')"
  machine "$_PMM_MACHINES_DIR/web" "image: deb"
  load_machines
  mach_find web;      [ "$M_ID" = local/web ];  [ "$M_NAME" = web ]
  mach_find db;       [ "$M_ID" = acme/db ];    [ "$M_NAME" = acme-db ]
  mach_find acme/web; [ "$M_ID" = acme/web ];   [ "$M_NAME" = acme-web ]
  mach_find acme-web; [ "$M_ID" = acme/web ];   [ "$M_NAME" = acme-web ]
  run mach_find acme/www
  [ "$status" -ne 0 ]
  [[ "$output" == *"acme/www is shadowed by local/web: the machine web is local/web's"* ]]
  state_write "$(state_file old)" local/deb arm64 qemu aaaaaaaaaaaaaaaa /x.qcow2 pmm /k
  state_write "$(state_file acme-db)" local/deb arm64 qemu aaaaaaaaaaaaaaaa /x.qcow2 pmm /k
  ANFS_JSON=true run cli_run list
  echo "$output"
  [ "$(yq -p json -r '.[] | select(.machine == "local/web") | .status + " " + .name' <<< "$output")" = "defined web" ]
  [ "$(yq -p json -r '.[] | select(.machine == "acme/web") | .status + " " + .name' <<< "$output")" = "defined acme-web" ]
  [ "$(yq -p json -r '.[] | select(.machine == "acme/www") | .status' <<< "$output")" = shadowed ]
  [ "$(yq -p json -r '.[] | select(.machine == "acme/db") | .status + " " + .image + " " + .from' <<< "$output")" = "stopped local/deb source/acme" ]
  [ "$(yq -p json -r '.[] | select(.machine == "old") | .status' <<< "$output")" = stopped ]
  [ "$(yq -p json -r '[.[] | select(.name == "acme-db")] | length' <<< "$output")" = 1 ]
  _ANFS_TABLE=aligned run cli_run list
  [[ "${lines[0]}" == "MACHINE"*"NAME"*"STATUS"*"IMAGE"*"ADDRESS"*"FROM" ]]
  run cmd_path db
  [ "$output" = "$HOME/.local/share/anfs/sources/acme/anfs/machines/db" ]
  run cmd_path acme-db
  [ "$output" = "$HOME/.local/share/anfs/sources/acme/anfs/machines/db" ]
  run cmd_path old
  [ "$status" -ne 0 ]
  # none: the machines' directory, where pmm cd goes with none (anfs-glxb9)
  run cmd_path
  [ "$output" = "$_PMM_MACHINES_DIR" ]
  run cli_run list --names
  [ "$status" -eq 64 ]
}

@test "naming: two sources' rails are two machines; name: and a <source>- directory; validate; run and completion" {
  add_source lgat
  add_source cnfs
  machine "$T/srcs/lgat/machines/rails" "image: deb"
  machine "$T/srcs/cnfs/machines/rails" "image: deb"
  machine "$T/srcs/lgat/machines/lgat-solana" "image: deb"
  machine "$T/srcs/cnfs/machines/box" "$(printf 'image: deb\nname: cnfs-dev')"
  machine "$T/srcs/cnfs/machines/bad" "$(printf 'image: deb\nname: images')"
  load_machines
  [ "$(mach_named lgat/rails)" = lgat-rails ]
  [ "$(mach_named cnfs/rails)" = cnfs-rails ]
  [ "$(mach_named lgat/lgat-solana)" = lgat-solana ]   # what lgat's machine was made as before
  [ "$(mach_named cnfs/box)" = cnfs-dev ]
  mach_find lgat/rails; [ "$M_NAME" = lgat-rails ]
  mach_find cnfs/rails; [ "$M_NAME" = cnfs-rails ]
  mach_find rails;      [ "$M_ID" = lgat/rails ]      # a bare name: the higher-priority source's
  mach_find cnfs-dev;   [ "$M_ID" = cnfs/box ]
  mach_find lgat-solana; [ "$M_ID" = lgat/lgat-solana ]
  run pmm_validate machine cnfs/rails
  [ "$status" -eq 0 ]
  run pmm_validate machine cnfs-rails
  [ "$status" -eq 0 ]
  [[ "$output" == *"cnfs/rails"$'\tmachine\tok\t'* ]]
  run pmm_validate machine cnfs/bad
  [ "$status" -ne 0 ]
  [[ "$output" == *"name: 'images'"* ]]
  printf 'machines:\n  m: {image: deb, name: x}\n' > "$T/pmm.yml"
  # a pmm.yml's machine is named by its key
  cd "$T"; load_machines
  run pmm_validate machine m
  [ "$status" -ne 0 ]
  [[ "$output" == *"name: is a source's machine's"* ]]
  rm "$T/pmm.yml"; cd "$HOME"; load_machines
  run cli_run run deb --name cnfs-rails --no-start
  [ "$status" -eq 73 ]
  [[ "$output" == *"cnfs-rails is cnfs/rails's machine"* ]]
  run complete_machine
  grep -qx lgat-rails <<< "$output"; grep -qx cnfs-rails <<< "$output"; grep -qx cnfs/rails <<< "$output"
  not grep -q lgat-lgat-solana <<< "$output"
}

@test "naming: a checkout's machine (pmm validate DIR, --staged, the pre-commit hook) is its directory's, never its temp copy's origin's; above an installed source's (anfs-8hfoj)" {
  # the kinds register knows pmm's machines (as ppm's installed pmm would say)
  load ../../core/tests/kinds
  seed_kinds pmm
  _ANFS_KINDS_LOADED="" ANFS_KINDS=()
  source "$ANFS_LIB/validate.sh"
  add_source lgat
  machine "$T/srcs/lgat/machines/lgat-solana" "image: deb"
  load_machines
  R="$T/repo"
  mkdir -p "$R"; echo "# lgat" > "$R/README.md"
  git -C "$R" init -q
  git -C "$R" add -A
  git -C "$R" -c user.email=t@example.com -c user.name=t commit -qm init
  machine "$R/machines/lgat-solana" "image: deb"
  machine "$R/machines/box" "$(printf 'image: deb\nname: cnfs-dev')"
  git -C "$R" add machines
  cd "$R"
  CLI_OPT[staged]=true
  run pmm_validate machine
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(nrows ok)" -eq 2 ]
  not grep -q '\.dir' <<< "$output"
  [ "$(nrows fail)" -eq 0 ]
  [ "$(nrows warn)" -eq 0 ]
  CLI_OPT[staged]=false
  run anfs_validate_hook pre-commit
  echo "$output"
  [ "$status" -eq 0 ]
  not grep -q '\.dir' <<< "$output"
  # the work tree by its path: the same
  run pmm_validate machine ./machines/lgat-solana ./machines/box
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(nrows warn)" -eq 0 ]
  # the directory's name is checked as the machine's
  machine "$R/machines/images" "image: deb"
  run pmm_validate machine ./machines/images
  [ "$status" -ne 0 ]
  [[ "$output" == *"name: 'images'"* ]]
  not grep -q '\.dir' <<< "$output"
}

@test "naming: an explicit source's machine by its full name or its machine name, never a bare name (anfs-j9p7, anfs-xe2c)" {
  mkdir -p "$T/srcs/lgat/machines/solana"
  mkdir -p "$HOME/.local/share/anfs/sources/lgat"; ln -sfn "$T/srcs/lgat" "$HOME/.local/share/anfs/sources/lgat/anfs"
  printf 'organizations:\n  lgat: {sources: {anfs: {origin: "%s"}}}\n' "$T/srcs/lgat" > "$HOME/.config/anfs/machine.yml"
  machine "$T/srcs/lgat/machines/solana" "image: deb"
  load_machines
  mach_find lgat/solana;  [ "$M_ID" = lgat/solana ] && [ "$M_NAME" = lgat-solana ]
  mach_find lgat-solana;  [ "$M_ID" = lgat/solana ]
  run mach_find solana
  [ "$status" -ne 0 ]
  [[ "$output" == *"lgat/solana: in an explicit source"* ]]
  run pmm_validate machine lgat-solana
  [ "$status" -eq 0 ]
  ANFS_PMM_INSTALL=create run cli_run install lgat/solana
  [ "$status" -eq 0 ]
  mach_exists lgat-solana
  run cli_run show lgat-solana
  [ "${lines[0]}" = "Name: lgat-solana" ]
}

@test "sizes: the higher-priority source wins by name; a setting is the machine's, then the size's" {
  add_source acme
  printf 'small: {cpus: 1, memory: 1G}\nlarge: {cpus: 8, memory: 16G, disk: 80G}\n' > "$T/srcs/acme/machines/sizes.yml"
  printf 'large: {cpus: 6, memory: 12G}\n' > "$_PMM_MACHINES_DIR/sizes.yml"
  machine "$_PMM_MACHINES_DIR/a" "$(printf 'image: deb\nsize: large\nmemory: 4G')"
  machine "$_PMM_MACHINES_DIR/b" "image: deb"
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
  printf 'big: {cpus: 4, memory: 16G}\n' > "$_PMM_MACHINES_DIR/sizes.yml"
  machine "$_PMM_MACHINES_DIR/n1" "image: nas"
  machine "$_PMM_MACHINES_DIR/n2" "$(printf 'image: nas\nmemory: 4G')"
  load_machines
  [ "$(mach_size local/n1)" = big ]
  [ "$(mach_setting local/n1 memory)" = 16G ]
  run pmm_validate machine n1
  [ "$status" -eq 0 ]
  run pmm_validate machine n2
  [ "$status" -ne 0 ]
  [[ "$output" == *"memory 4G is below nas's minimum of 8G"* ]]
}

@test "validate: an unknown key, a missing image, a bad size, port and named size" {
  machine "$_PMM_MACHINES_DIR/ok" "$(printf 'image: deb\ncpus: 2\nmemory: 2G\ndisk: 30G\nports: ["8080:80"]')"
  machine "$_PMM_MACHINES_DIR/bad" "$(printf 'image: nope\ndrives: []\nmemory: lots\nports: [http]\nsize: huge\ndisk: 40')"
  machine "$_PMM_MACHINES_DIR/none" "cpus: 2"
  load_machines
  run pmm_validate machine ok
  [ "$status" -eq 0 ]
  [[ "$output" == *"local/ok"$'\tmachine\tok\t'* ]]
  run pmm_validate machine bad
  [ "$status" -ne 0 ]
  [[ "$output" == *"drives: is not a machine setting"* ]]
  [[ "$output" == *"image 'nope' not found"* ]]
  [[ "$output" == *"memory 'lots'"* ]]
  [[ "$output" == *"ports: 'http' is not host:guest"* ]]
  [[ "$output" == *"size 'huge' not found (machines/sizes.yml in a source)"* ]]
  [[ "$output" == *"disk '40'"* ]]
  run pmm_validate machine none
  [[ "$output" == *"image: is required"* ]]
  run pmm_validate machine
  [ "$(cut -f1 <<< "$output" | sort -u | wc -l | tr -d ' ')" -eq 3 ]
}

@test "sizes: profile:, machine.profile and profiles.yml were their names: validate says what replaced them" {
  printf 'small: {cpus: 1}\n' > "$_PMM_MACHINES_DIR/profiles.yml"
  machine "$_PMM_MACHINES_DIR/old" "$(printf 'image: deb\nprofile: small')"
  machine "$_PMM_MACHINES_DIR/s" "$(printf 'image: deb\nsize: small')"
  load_machines
  run pmm_validate machine old
  [ "$status" -ne 0 ]
  [[ "$output" == *"profile: is now size: (a named size"* ]]
  # a size only an old profiles.yml defines: the rename is said, not a size gone missing
  run pmm_validate machine s
  [ "$status" -ne 0 ]
  [[ "$output" == *"size 'small' not found: ~/"*"/profiles.yml is now sizes.yml (rename it)"* ]]
  mv "$_PMM_MACHINES_DIR/profiles.yml" "$_PMM_MACHINES_DIR/sizes.yml"
  run pmm_validate machine s
  [ "$status" -eq 0 ]
  [ "$(mach_setting local/s cpus)" = 1 ]
  # an image's machine.profile is machine.size now
  image "$_PMM_IMAGES_DIR/olds" "$(printf 'distro: debian\narch: [arm64]\niso: {arm64: t-arm64}\nmachine: {profile: small}')"
  load_images
  run pmm_validate image olds
  [ "$status" -ne 0 ]
  [[ "$output" == *"machine.profile: is now machine.size"* ]]
}

@test "install: source/ is every machine of the source; ANFS_PMM_INSTALL=validate only validates" {
  add_source acme
  machine "$T/srcs/acme/machines/web" "image: deb"
  machine "$T/srcs/acme/machines/db" "image: deb"
  load_machines
  ANFS_PMM_INSTALL=validate run cmd_install acme/
  [ "$status" -eq 0 ]
  [ "$(nrows ok)" -eq 2 ] && [ "$(nrows fail)" -eq 0 ]
  not grep -q qemu "$PMM_CALLS"
  ANFS_PMM_INSTALL=create run cli_run install -y acme/
  [ "$status" -eq 0 ]
  mach_exists acme-web; mach_exists acme-db
  not grep -q qemu-system "$PMM_CALLS"
  run cmd_install nope/
  [ "$status" -ne 0 ]
}

@test "completion: machines by file name, with source/name and <source>-<name>; images and sizes" {
  add_source acme
  machine "$T/srcs/acme/machines/web" "image: deb"
  machine "$_PMM_MACHINES_DIR/mine" "image: deb"
  printf 'small: {cpus: 1}\n# a comment\nlarge:\n  cpus: 8\n' > "$T/srcs/acme/machines/sizes.yml"
  run complete_machine
  [ "$output" = "$(printf 'mine\nweb\nacme/web\nacme-web')" ]
  run complete_machine_spec
  [[ "$output" == *"acme/"* ]]
  run complete_image
  [ "$output" = deb ]
  run complete_size
  [ "$output" = "$(printf 'small\nlarge')" ]
  # images are below machines/, in a source and in the local mirror; networks are not in
  # sources: a source's machines/networks/ is nothing to pmm, the host's are networks.yml
  image "$T/srcs/acme/images/app" "from: deb"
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
  [ "$output" = "$(printf 'mine\nweb\nacme/web\nacme-web')" ]
}

@test "images and networks are machines/'s directories, never machine names" {
  add_source acme
  # the old layout (machines/images/, before 0.15): read for one release when there is no images/
  rmdir "$T/srcs/acme/images"
  image "$T/srcs/acme/machines/images/app" "from: deb"
  mkdir -p "$T/srcs/acme/machines/networks/lab"
  printf 'kind: nat\nsubnet: 10.20.0.0/24\n' > "$T/srcs/acme/machines/networks/lab/network.yml"
  machine "$T/srcs/acme/machines/web" "image: app"
  load_machines
  # neither directory is listed as a machine; the image is found in its, and a network in a
  # source is nothing (networks are not in sources)
  [ "$(all_ids | tr '\n' ' ')" = "acme/web " ]
  not net_canon lab
  [ "$(image_def_dir app)" = "$HOME/.local/share/anfs/sources/acme/anfs/machines/images/app" ]
  # a machine.yml in one of them is refused by validate, and nothing makes a machine of the name
  machine "$T/srcs/acme/machines/images" "image: deb"
  run pmm_validate machine acme/images
  [ "$status" -ne 0 ]
  [[ "$output" == *"the name 'images'"* ]]
  ANFS_PMM_INSTALL=create run cli_run install images
  [ "$status" -ne 0 ]
  not mach_exists images
  rm "$T/srcs/acme/machines/images/machine.yml"
  load_machines
  run cli_run run deb --name networks
  [ "$status" -ne 0 ]
  [[ "$output" == *"not 'images' or 'networks'"* ]]
  not mach_exists networks
  # pmm-image-... are the builds in tart's store, and a tart machine is pmm-<name>
  run cli_run run deb --name image-deb-test
  [ "$status" -ne 0 ]
  [[ "$output" == *"not 'image-...'"* ]]
  not mach_exists image-deb-test
  run cli_run run deb --name images --no-start
  [ "$status" -ne 0 ]
  not mach_exists images
}

@test "completion: <org>/<name> from sources/<org>/<source>/machines and images; never the source's label" {
  mkdir -p "$HOME/.config/anfs"
  [[ -s "$HOME/.config/anfs/machine.yml" ]] || echo organizations: > "$HOME/.config/anfs/machine.yml"
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$HOME/.config/anfs/machine.yml"
  machine "$HOME/.local/share/anfs/sources/c/extra/machines/web" "image: deb"
  image "$HOME/.local/share/anfs/sources/c/extra/images/app" "from: deb"
  run complete_machine
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'web\nc/web\nc-web')" ]
  run complete_image
  [ "$output" = "$(printf 'app\nc/app')" ]
  run complete_source
  [ "$output" = c/extra ]
}
