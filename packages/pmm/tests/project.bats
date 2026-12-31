#!/usr/bin/env bats
# project.sh: a project's pmm.yml — found here or above (or -f), its machines read and validated as
# a source's machine.yml in Compose's terms, <project>/<name> as their identity and state (the
# directory's name, name:, the old names adopted), FROM in list and ps, orphans, volumes at guest
# paths, depends_on and environment, gui on tart and qemu, provision: once and again
load helper

setup() {
  setup_pmm
  mkdir -p "$HOME/.tart"     # tart's home: pmm leaves tart alone on a machine that never ran it
  fake_build deb
  fake_tart_build mac
  P="$T/work/app"
  mkdir -p "$P"
}

teardown() {
  local f
  for f in "$ANFS_PMM_STATE_HOME"/run/*/pid "$ANFS_PMM_STATE_HOME"/run/*/*/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}

# project <dir> <yaml>: write <dir>/pmm.yml
project() {
  mkdir -p "$1"
  printf '%s\n' "$2" > "$1/pmm.yml"
}

# Into <dir>, and the project there loaded, as a pmm started there would
in_dir() { cd "$1" && load_machines; }

argv() { grep "^qemu-system" "$PMM_CALLS" | tail -n1; }

# A provisioner for .fix steps, in the person's own directory: each run is a line in $FIX/runs,
# what it was told in $FIX/env.<step>
fix_provisioner() {
  export FIX="$T/fix"
  mkdir -p "$FIX" "$ANFS_PMM_CONFIG_HOME/provisioners"
  cat > "$ANFS_PMM_CONFIG_HOME/provisioners/fix" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  check) [[ ! -f "$FIX/missing" ]] || { cat "$FIX/missing"; exit 1; } ;;
  fingerprint) echo "$2" ;;
  run)
    echo "$(pwd -P) $2" >> "$FIX/runs"
    env | grep -E '^(ANFS_PMM_(IMAGE|MACHINE)_|ROLE=)' | LC_ALL=C sort > "$FIX/env.$(basename "$2")"
    $ANFS_PMM_IMAGE_GUEST_EXEC id -u
    exit "$(cat "$FIX/rc" 2>/dev/null || echo 0)" ;;
esac
EOF
  chmod +x "$ANFS_PMM_CONFIG_HOME/provisioners/fix"
}

@test "discovery: pmm.yml here or in the nearest parent; not at or above \$HOME; -f and _PMM_FILE name one; none is no project" {
  project "$P" "machines: {web: {image: deb}}"
  mkdir -p "$P/src/lib"
  in_dir "$P/src/lib"
  [ "$PMM_PROJECT_FILE" = "$(cd -P "$P" && pwd)/pmm.yml" ]
  [ "$PMM_PROJECT" = app ]
  # nothing at $HOME or above it counts, however near
  project "$HOME" "machines: {h: {image: deb}}"
  project "$T" "machines: {t: {image: deb}}"
  mkdir -p "$HOME/sub"
  in_dir "$HOME/sub"
  [ -z "$PMM_PROJECT" ]
  # _PMM_FILE: the file, or its directory, from anywhere
  project "$T/other" "machines: {o: {image: deb}}"
  _PMM_FILE="$T/other/pmm.yml" in_dir "$P"
  [ "$PMM_PROJECT_FILE" = "$(cd -P "$T/other" && pwd)/pmm.yml" ]
  _PMM_FILE="$T/other" in_dir "$HOME/sub"
  [ "$(project_names)" = o ]
  _PMM_FILE="$T/nope.yml" run load_machines
  [ "$status" -eq 1 ]
  [[ "$output" == *"$T/nope.yml: no such file"* ]]
  # -f before the command, in pmm itself
  cd "$HOME/sub"
  ANFS_JSON=true run "$PMM" -f "$T/other/pmm.yml" list
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[].machine' <<< "$output")" = "$(project_id "$T/other")/o" ]
  run "$PMM" -f
  [ "$status" -eq 64 ]
  # no project: today's pmm, the catalog's machines only
  rm "$HOME/pmm.yml"
  in_dir "$HOME/sub"
  [ -z "$PMM_PROJECT" ]
  machine "$_PMM_MACHINES_DIR/web1" "image: deb"
  load_machines
  ANFS_JSON=true run cli_run list
  [ "$(yq -p json -r '.[] | .machine + " " + .from' <<< "$output")" = "local/web1 local" ]
}

@test "the project: the directory's name, as Compose's; name: overrides it" {
  mkdir -p "$T/a/app" "$T/b/app" "$T/My Project!" "$T/.Hidden.Dir"
  [ "$(project_id "$T/a/app")" = app ]
  [ "$(project_id "$T/b/app")" = app ]                # Compose's rule: one name, one project
  [ "$(project_id "$T/My Project!")" = myproject ]
  [ "$(project_id "$T/.Hidden.Dir")" = hiddendir ]
  project "$T/b/app" "$(printf 'name: other\nmachines: {web: {image: deb}}')"
  [ "$(project_id "$T/b/app" "$T/b/app/pmm.yml")" = other ]
  # the old name, which project_adopt looks for
  [[ "$(project_id_old "$T/a/app")" =~ ^app-[0-9a-f]{8}$ ]]
  # name: is a word
  project "$P" "$(printf 'name: Bad.Name\nmachines: {web: {image: deb}}')"
  in_dir "$P"
  run pmm_validate machine
  [ "$status" -ne 0 ]
  [[ "$output" == *"name 'Bad.Name': lowercase letters, digits"* ]]
}

@test "validate in a tree (--staged, --at: the pre-commit hook): a provisioner this host has not, or not ready here, warns (c4dbf876)" {
  fix_provisioner
  : > "$P/nope.fix"; : > "$P/site.yml"
  project "$P" "$(printf 'machines:\n  web:\n    image: deb\n    provision:\n      - fix: nope.fix\n      - ansible: site.yml')"
  in_dir "$P"
  echo "fixer 2.0" > "$FIX/missing"
  run pmm_validate machine web
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *$'\tprovision\tfail\tprovision: nothing provides ansible steps'* ]]
  [[ "$output" == *$'\tprovision\tfail\tprovision: the fix provisioner is not ready: fixer 2.0'* ]]
  # a tree's record is checked as it is, not against this host's packages
  source "$ANFS_LIB/validate.sh"
  _ANFS_VALIDATE_TREE="$T/tree" run pmm_validate machine web
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\tprovision\twarn\tprovision: nothing provides ansible steps'* ]]
  [[ "$output" == *$'\tprovision\twarn\tprovision: the fix provisioner is not ready: fixer 2.0'* ]]
  # what the record itself gets wrong still fails
  rm "$P/nope.fix"
  _ANFS_VALIDATE_TREE="$T/tree" run pmm_validate machine web
  [ "$status" -ne 0 ]
}

@test "the format: an entry is checked as a machine.yml is, with gui: and provision:; validate checks the file" {
  fix_provisioner
  project "$P" "$(printf 'machines:\n  web:\n    image: deb\n    gui: big\n    colour: red\n    provision:\n      - fix: nope.fix\n      - nothing.sh\n      - ansible: site.yml\n  Bad:\n    image: deb')"
  in_dir "$P"
  run pmm_validate machine
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"pmm.yml ok"* ]]
  [[ "$output" == *"colour: is not a machine setting"* ]]
  [[ "$output" == *"gui 'big' (window, vnc or none)"* ]]
  [[ "$output" == *"provision: nope.fix is not a file here"* ]]
  [[ "$output" == *'provision: "nothing.sh" is not a step'* ]]
  [[ "$output" == *"provision: nothing provides ansible steps"* ]]
  [[ "$output" == *"the name 'Bad'"* ]]
  # the same entry as a source's machine.yml says the same
  machine "$_PMM_MACHINES_DIR/web" "$(printf 'image: deb\ngui: big\ncolour: red')"
  cd "$T"; load_machines
  run pmm_validate machine web
  [[ "$output" == *"colour: is not a machine setting"* ]]
  [[ "$output" == *"gui 'big' (window, vnc or none)"* ]]
  # what check prints is the provisioner's problem
  echo "fixer 2.0" > "$FIX/missing"
  : > "$P/nope.fix"
  project "$P" "$(printf 'machines:\n  web:\n    image: deb\n    provision: [{fix: nope.fix}]')"
  in_dir "$P"
  run pmm_validate machine web
  [[ "$output" == *"the fix provisioner is not ready: fixer 2.0"* ]]
  rm "$FIX/missing"
  run pmm_validate machine
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"$PMM_PROJECT/web ok"* ]]
  # the file's own shape
  project "$P" "$(printf 'machine:\n  web: {image: deb}')"
  in_dir "$P"
  run pmm_validate machine
  [ "$status" -ne 0 ]
  [[ "$output" == *"machine: is not a pmm.yml key (name machines networks, or an x- extension)"* ]]
  [[ "$output" == *"machines: is empty or missing"* ]]
  # Compose's keys: x- extensions anywhere, the old keys named for what replaced them
  project "$P" "$(printf 'x-common: &c {cpus: 2}\nmachines:\n  web: {image: deb, x-note: hi, shares: [.], environment: [NOPE], depends_on: [ghost, web]}')"
  in_dir "$P"
  run pmm_validate machine
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" != *"x-note"* && "$output" != *"x-common"* ]]
  [[ "$output" == *'shares: is now volumes: (HOST:GUEST[:ro], the guest path where it is mounted: "./:/work")'* ]]
  [[ "$output" == *"environment: 'NOPE' is not KEY=value"* ]]
  [[ "$output" == *"depends_on: 'ghost' is not a machine of this file"* ]]
  [[ "$output" == *"depends_on: web is this machine"* ]]
  # up validates first
  project "$P" "$(printf 'machines:\n  web: {image: deb, gui: big}')"
  in_dir "$P"
  run cli_run up web
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not validate"* ]]
  not mach_exists "$PMM_PROJECT/web"
}

@test "init: a starter with one machine that validates; refuses a file there; --name" {
  cd "$P"
  run "$PMM" init deb
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(yq -r '.machines | keys | .[]' pmm.yml)" = deb ]
  [ "$(yq -r '.machines.deb.image' pmm.yml)" = deb ]
  grep -q '# gui: window' pmm.yml
  grep -q '#   - sh: provision.sh' pmm.yml
  run "$PMM" validate
  echo "$output"
  [ "$status" -eq 0 ]
  run "$PMM" init deb
  [ "$status" -eq 73 ]
  mkdir -p "$T/two"; cd "$T/two"
  run "$PMM" init mac --name m1
  [ "$status" -eq 0 ]
  [ "$(yq -r '.machines.m1.image' pmm.yml)" = mac ]
  run "$PMM" init mac --name Bad
  [ "$status" -eq 64 ]
}

@test "identity: <project>/<name>, its state a level below the catalog's; a plain name is the file's first, then the catalog's" {
  machine "$_PMM_MACHINES_DIR/web" "image: deb"
  machine "$_PMM_MACHINES_DIR/db" "image: deb"
  project "$P" "machines: {web: {image: deb, cpus: 3}}"
  in_dir "$P"
  run cli_run up web
  echo "$output"
  [ "$status" -eq 0 ]
  id="$PMM_PROJECT/web"
  [ -f "$MACHINES/$id/state.yml" ]
  [ -f "$MACHINES/$id/disk.qcow2" ]
  [ -f "$ANFS_PMM_STATE_HOME/run/$id/pid" ]
  [ ! -e "$MACHINES/web" ]
  [ "$(state_get "$id" .file)" = "$PMM_PROJECT_FILE" ]
  [ "$(state_get "$id" .project)" = "$PMM_PROJECT" ]
  [[ "$(argv)" == *"-smp 3"* ]]
  [[ "$(argv)" == *"socket,path=$_PMM_SOCK_DIR/web.$PMM_PROJECT.ga"* ]]
  [ "$(held deb)" = "$id" ]
  # the ssh Host is <name>.<project>: another project's web, or the catalog's, is another Host
  grep -qx "Host web.$PMM_PROJECT" "$_PMM_SSH_CONFIG"
  # db is not the file's: the catalog's, and -d says so
  ANFS_DEBUG=true run cli_run up db
  echo "$output"
  [[ "$output" == *"db: local/db, from the catalog"* ]]
  [ -f "$MACHINES/db/state.yml" ]
  ANFS_DEBUG=true run cli_run show web
  [[ "$output" == *"web: $PMM_PROJECT_FILE's machine ($id)"* ]]
  [[ "$output" == *"Resource: $PMM_PROJECT_FILE (machines.web)"* ]]
  [[ "$output" != *"# "* ]]
  # from anywhere, by its full name
  cd "$T"; load_machines
  run cli_run show "$id"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nStatus: running (ssh '* ]]
  run cli_run down "$id" db
  [ "$status" -eq 0 ]
  [ ! -e "$ANFS_PMM_STATE_HOME/run/$id" ]
  [ ! -e "$ANFS_PMM_STATE_HOME/run/${id%/*}" ]
  # two directories of one name are one project (Compose's rule): the second is refused, and a
  # name: of its own makes it another
  project "$T/work2/app" "machines: {web: {image: deb}}"
  in_dir "$T/work2/app"
  run cli_run up
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"app/web was made from "*"/work/app/pmm.yml, another project of the name app: give one of them a name:"* ]]
  project "$T/work2/app" "$(printf 'name: app2\nmachines: {web: {image: deb}}')"
  in_dir "$T/work2/app"
  run cli_run up
  [ "$status" -eq 0 ]
  [ "$(mach_made | grep '/web$' | LC_ALL=C sort | paste -sd' ' -)" = "app/web app2/web" ]
}

@test "list and ps: FROM; in a project its own machines, -a all of them with the project's first; orphans" {
  add_source lab
  machine "$T/srcs/lab/machines/zed" "image: deb"
  machine "$_PMM_MACHINES_DIR/web" "image: deb"
  project "$P" "$(printf 'machines:\n  web: {image: deb}\n  idle: {image: deb}')"
  in_dir "$P"
  cli_run up web >/dev/null
  cli_run up zed >/dev/null
  ANFS_JSON=true run cli_run list
  echo "$output"
  [ "$(yq -p json -r '.[] | .machine + " " + .status + " " + .from' <<< "$output")" = "$PMM_PROJECT/idle defined $PMM_PROJECT_FILE
$PMM_PROJECT/web running $PMM_PROJECT_FILE" ]
  ANFS_JSON=true run cli_run list -a
  [ "$(yq -p json -r '.[] | .machine + " " + .status + " " + .from' <<< "$output")" = "$PMM_PROJECT/idle defined $PMM_PROJECT_FILE
$PMM_PROJECT/web running $PMM_PROJECT_FILE
lab/zed running source/lab
local/web defined local" ]
  ANFS_JSON=true run cli_run ps
  [ "$(yq -p json -r '.[] | .name + " " + .from' <<< "$output")" = "$PMM_PROJECT/web $PMM_PROJECT_FILE" ]
  ANFS_JSON=true run cli_run ps -a
  [ "$(yq -p json -r '.[] | .name + " " + .from' <<< "$output" | LC_ALL=C sort)" = "$PMM_PROJECT/web $PMM_PROJECT_FILE
lab-zed source/lab" ]
  id="$PMM_PROJECT/web" file="$PMM_PROJECT_FILE"
  # outside any project: every machine, as before
  cd "$T"; load_machines
  ANFS_JSON=true run cli_run list
  [ "$(yq -p json -r '.[].machine' <<< "$output" | wc -l | tr -d ' ')" -eq 3 ]
  # the directory moves: the machine is an orphan, and its full name still removes it
  cli_run down "$id" >/dev/null
  mv "$T/work" "$T/moved"
  ANFS_JSON=true run cli_run list
  [ "$(yq -p json -r ".[] | select(.machine == \"$id\") | .status + \" \" + .from" <<< "$output")" = "orphan $file" ]
  run cli_run up "$id"
  [ "$status" -ne 0 ]
  [[ "$output" == *"resource is gone"* ]]
  run cli_run show "$id"
  [[ "$output" == *"Resource: gone: an orphan of $file"* ]]
  [[ "$output" == *$'\nStatus: orphan'* ]]
  run cli_run remove -y "$id"
  echo "$output"
  [ "$status" -eq 0 ]
  not mach_exists "$id"
  [ ! -e "$MACHINES/${id%/*}" ]
  [ "$(held deb)" = lab-zed ]
  # in its new place it is the same project (the directory's name): its machines follow it
  in_dir "$T/moved/app"
  [ "$PMM_PROJECT" = "${id%/*}" ]
  cli_run up idle >/dev/null
  [ "$(state_get "$PMM_PROJECT/idle" .file)" = "$PMM_PROJECT_FILE" ]
  cli_run down idle >/dev/null
  # moved again: its next up there makes the new file its own
  mv "$T/moved" "$T/again"
  in_dir "$T/again/app"
  run cli_run up idle
  echo "$output"
  [[ "$output" == *"$PMM_PROJECT/idle is "*"/again/app/pmm.yml's now (it was made from "*"/moved/app/pmm.yml)"* ]]
  [ "$(state_get "$PMM_PROJECT/idle" .file)" = "$PMM_PROJECT_FILE" ]
  cli_run down idle >/dev/null
  mv "$T/again" "$T/moved"
  project "$T/moved/app" "machines: {web: {image: deb}}"
  in_dir "$T/moved/app"
  ANFS_JSON=true run cli_run list
  [ "$(yq -p json -r ".[] | select(.machine == \"$PMM_PROJECT/idle\") | .status" <<< "$output")" = orphan ]
}

@test "volumes: HOST:GUEST, mounted at GUEST; a relative HOST is from the file's directory, a /* one each directory; the command line's from here" {
  mkdir -p "$P/data" "$T/here" "$T/srcs/one" "$T/srcs/two"
  project "$P" "$(printf 'machines:\n  q: {image: deb, volumes: ["./:/work", {source: ./data, target: /srv/data, read_only: true}, "%s/*:/src:ro"]}\n  m: {image: mac, volumes: [".:/Users/owner/work"]}' "$T/srcs")"
  in_dir "$P"
  run pmm_validate machine
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" != *"is not a directory"* ]]
  real=$(cd -P "$P" && pwd)
  cd "$T"
  run cli_run up q --volume here:/here
  echo "$output"
  [ "$status" -eq 0 ]
  rt=$(cd -P "$T" && pwd)
  [[ "$(argv)" == *"path=$rt/here,security_model=none -device virtio-9p-pci,fsdev=fs"*",mount_tag=here"* ]]
  [[ "$(argv)" == *"path=$real,security_model=none -device virtio-9p-pci,fsdev=fs"*",mount_tag=work"* ]]
  [[ "$(argv)" == *"path=$real/data,security_model=none,readonly=on -device virtio-9p-pci,fsdev=fs"*",mount_tag=data"* ]]
  [[ "$(argv)" == *"path=$T/srcs/one,security_model=none,readonly=on -device virtio-9p-pci,fsdev=fs"*",mount_tag=one"* ]]
  # each is mounted at its guest path
  grep -q "sudo -n mkdir -p '/work' && sudo -n mount -t 9p .* work '/work'" "$PMM_CALLS"
  grep -q "mount -t 9p .* data '/srv/data'" "$PMM_CALLS"
  grep -q "mount -t 9p .* two '/src/two'" "$PMM_CALLS"
  run cli_run show q
  [[ "$output" == *$'\nVolumes:\n  - ./:/work\n  - ./data:/srv/data:ro\n  - '"$T/srcs"$'/*:/src:ro'* ]]
  # tart mounts each under My Shared Files, and pmm links its guest path there
  run cli_run up m
  echo "$output"
  [ "$status" -eq 0 ]
  grep -q "tart run --no-graphics --dir=work:$real pmm-m.$PMM_PROJECT" "$PMM_CALLS"
  grep -q "ssh SUDO_ASKPASS=/tmp/pmm-askpass sudo -A sh -s" "$PMM_CALLS"
  # what is not HOST:GUEST, a relative guest path, a named volume
  project "$P" "$(printf 'machines:\n  q: {image: deb, volumes: [".", "./:work", "cache:/cache"]}')"
  in_dir "$P"
  run pmm_validate machine
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"volumes: '.' is not HOST:GUEST[:ro]"* ]]
  [[ "$output" == *"the guest path 'work' is not absolute"* ]]
  [[ "$output" == *"'cache' is a named volume"* ]]
}

@test "volumes: a HOST may start with a variable of anfs's paths register, expanded here; any other \${NAME} is refused, named (bantam)" {
  anfs_root data.sources; src="$REPLY"
  anfs_base_dir cache; cache="$REPLY"
  mkdir -p "$src/lgat/anfs" "$cache/x"
  export ANFS_DATA_ORGANIZATIONS_HOME="$T/orgs-moved"   # a root moved by the environment
  mkdir -p "$T/orgs-moved/t"
  project "$P" "$(printf 'machines:\n  q: {image: deb, volumes: ["${ANFS_DATA_SOURCES_HOME}/lgat/anfs:/src/lgat:ro", "${ANFS_CACHE_HOME}/x:/x", "${ANFS_DATA_ORGANIZATIONS_HOME}:/orgs"]}')"
  in_dir "$P"
  run pmm_validate machine
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" != *"is not a directory"* ]]
  run cli_run up q
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$(argv)" == *"path=$src/lgat/anfs,security_model=none,readonly=on"* ]]
  [[ "$(argv)" == *"path=$cache/x,security_model=none -device"* ]]
  [[ "$(argv)" == *"path=$T/orgs-moved,security_model=none -device"* ]]
  cli_run down q >/dev/null
  # a name the register has not (the old ANFS_SOURCES_HOME), one not alone before a /, a bare $NAME
  project "$P" "$(printf 'machines:\n  q: {image: deb, volumes: ["${ANFS_SOURCES_HOME}/lgat/anfs:/a", "${ANFS_CACHE_HOME}x:/b", "$HOME/c:/c"]}')"
  in_dir "$P"
  run pmm_validate machine
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *'${ANFS_SOURCES_HOME} is not a variable of anfs'"'"'s paths register'* ]]
  [[ "$output" == *"'\${ANFS_CACHE_HOME}x' is not a host path"* ]]
  [[ "$output" == *"'\$HOME/c' is not a host path"* ]]
  [[ "$output" != *"named volume"* ]]
  # the command line's too
  run cli_run up q --volume '${ANFS_NOPE_HOME}/y:/y'
  [ "$status" -ne 0 ]
  [[ "$output" == *'${ANFS_NOPE_HOME} is not a variable'* ]]
}

@test "depends_on: up with no machine starts each after what it depends on; a cycle is refused; environment: reaches the provision steps" {
  fix_provisioner
  : > "$P/one.fix"
  project "$P" "$(printf 'machines:\n  web: {image: deb, depends_on: [db], environment: {ROLE: web, ANFS_PMM_MACHINE_NAME: no}, provision: [{fix: one.fix}]}\n  db: {image: deb, depends_on: {cache: {condition: service_started}}}\n  cache: {image: deb}')"
  in_dir "$P"
  run cli_run up
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(grep -o 'machines/app/[a-z]*/disk.qcow2' "$PMM_CALLS" | grep -v snapshot | awk -F/ '!seen[$3]++ { print $3 }' | paste -sd' ' -)" = "cache db web" ]
  # the machine's environment reaches its steps; pmm's own names win over it
  grep -qx "ROLE=web" "$FIX/env.one.fix"
  grep -qx "ANFS_PMM_MACHINE_NAME=web" "$FIX/env.one.fix"
  project_order web
  [ "${PROJECT_ORDER[*]}" = "cache db web" ]
  project "$P" "$(printf 'machines:\n  a: {image: deb, depends_on: [b]}\n  b: {image: deb, depends_on: [a]}')"
  in_dir "$P"
  run cli_run up
  [ "$status" -ne 0 ]
  [[ "$output" == *"depends_on: a cycle through"* ]]
}

@test "provision: a source's machine is told its name, <source>-<name>, and its source (anfs-j9p7)" {
  fix_provisioner
  add_source lab
  machine "$T/srcs/lab/machines/box" "$(printf 'image: deb\nprovision: [{fix: box.fix}]')"
  : > "$T/srcs/lab/machines/box/box.fix"
  load_machines
  run cli_run up lab/box
  echo "$output"
  [ "$status" -eq 0 ]
  grep -qx "ANFS_PMM_MACHINE_NAME=lab-box" "$FIX/env.box.fix"
  grep -qx "ANFS_PMM_MACHINE_SOURCE=lab" "$FIX/env.box.fix"
  [ "$(mach_source_of local/web)" = "" ] && [ "$(mach_source_of -/web)" = "" ] && [ "$(mach_source_of lab/box)" = lab ]
}

@test "adoption: a machine made under the project's old name is renamed in list -a and ps -a; up adopts it once it is stopped" {
  project "$P" "machines: {web: {image: deb}}"
  in_dir "$P"
  cli_run up web >/dev/null
  old="$(project_id_old "$P")/web"
  # as pmm 0.4 left it: its record and its runtime state under <dir>-<hash>
  mkdir -p "$ANFS_PMM_STATE_HOME/run/${old%/*}"
  mv "$ANFS_PMM_STATE_HOME/run/app/web" "$ANFS_PMM_STATE_HOME/run/$old"
  rmdir "$ANFS_PMM_STATE_HOME/run/app"
  # and its qemu, started under that name (its QMP socket: mach_pid_own)
  kill "$(cat "$ANFS_PMM_STATE_HOME/run/$old/pid")"
  (exec -a "qemu-system-aarch64 -qmp unix:$(mach_sock "$old"),server=on,wait=off" sleep 300) >/dev/null 2>&1 &
  echo $! > "$ANFS_PMM_STATE_HOME/run/$old/pid"
  mkdir -p "$MACHINES/${old%/*}"
  mv "$MACHINES/app/web" "$MACHINES/$old"
  rmdir "$MACHINES/app"
  P2="${old%/*}" yq -i '.project = strenv(P2)' "$MACHINES/$old/state.yml"
  ANFS_JSON=true run cli_run list -a
  echo "$output"
  [ "$(yq -p json -r ".[] | select(.machine == \"$old\") | .status + \" \" + .from" <<< "$output")" = "running, renamed $PMM_PROJECT_FILE" ]
  ANFS_JSON=true run cli_run ps -a
  [ "$(yq -p json -r '.[].name' <<< "$output")" = "$old" ]
  run cli_run up
  [ "$status" -ne 0 ]
  [[ "$output" == *"$old is app/web under the project's old name: stop it, and pmm up adopts it"* ]]
  cli_run down "$old" >/dev/null
  run cli_run up
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"adopted $old as app/web"* ]]
  mach_exists app/web
  not mach_exists "$old"
  [ ! -e "$MACHINES/${old%/*}" ]
  [ "$(state_get app/web .project)" = app ]
  [ "$(held deb)" = app/web ]
  # once: the next up is a plain one
  cli_run down >/dev/null
  run cli_run up
  [[ "$output" != *adopted* ]]
}

@test "adoption on tart: the VM and its snapshots are renamed" {
  project "$P" "machines: {m: {image: mac}}"
  in_dir "$P"
  cli_run up m >/dev/null
  cli_run "snapshot create" m s1 >/dev/null
  cli_run down m >/dev/null
  old="$(project_id_old "$P")/m"
  mach_rename app/m "$old"
  P2="${old%/*}" yq -i '.project = strenv(P2)' "$(state_file "$old")"
  [ -f "$TART_STUB/pmm-m.${old%/*}" ]
  [ -f "$TART_STUB/pmm-m.${old%/*}-snap-s1" ]
  run cli_run up m
  echo "$output"
  [ "$status" -eq 0 ]
  [ -f "$TART_STUB/pmm-m.app" ]
  [ -f "$TART_STUB/pmm-m.app-snap-s1" ]
  [ ! -e "$TART_STUB/pmm-m.${old%/*}" ]
}

@test "adoption on tart: show and snapshot ls list the same snapshots, every one; a failed rename leaves it as it was" {
  # the person's vm-mac/mac (2026-12-15): two snapshots, adopted under the project's new name
  project "$P" "machines: {m: {image: mac}}"
  in_dir "$P"
  cli_run up m >/dev/null
  cli_run "snapshot create" m anfs-plain >/dev/null
  cli_run "snapshot create" m clean >/dev/null
  cli_run down m >/dev/null
  old="$(project_id_old "$P")/m"
  mach_rename app/m "$old"
  P2="${old%/*}" yq -i '.project = strenv(P2)' "$(state_file "$old")"
  # one snapshot's rename fails: nothing is moved, the old name has all of them
  touch "$TART_STUB/.fail-rename-pmm-m.${old%/*}-snap-clean"
  run cli_run up m
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not rename the tart VM pmm-m.${old%/*}-snap-clean; $old is as it was"* ]]
  [ -f "$TART_STUB/pmm-m.${old%/*}" ]
  [ -f "$TART_STUB/pmm-m.${old%/*}-snap-anfs-plain" ]
  [ ! -e "$TART_STUB/pmm-m.app" ]
  [ "$(mach_snapshots "$old" | sort | xargs)" = "anfs-plain clean" ]
  rm "$TART_STUB/.fail-rename-pmm-m.${old%/*}-snap-clean"
  cli_run up m >/dev/null
  cli_run down m >/dev/null
  ANFS_JSON=true run cli_run show app/m
  [ "$(yq -p json -r '.snapshots | sort | join(" ")' <<< "$output")" = "anfs-plain clean" ]
  ANFS_JSON=true run cli_run "snapshot list" app/m
  [ "$(yq -p json -r '[.[].name] | sort | join(" ")' <<< "$output")" = "anfs-plain clean" ]
}

@test "gui on tart: window drops --no-graphics, vnc is tart's --vnc and a vnc:// address; --gui and --vnc override the file" {
  project "$P" "$(printf 'machines:\n  win: {image: mac, gui: window}\n  vnc: {image: mac, gui: vnc}\n  plain: {image: mac}')"
  in_dir "$P"
  run cli_run up win
  echo "$output"
  [ "$status" -eq 0 ]
  grep -qx "tart run pmm-win.$PMM_PROJECT" "$PMM_CALLS"
  [[ "$output" == *"win's screen: tart's window"* ]]
  run cli_run up vnc
  [ "$status" -eq 0 ]
  grep -qx "tart run --vnc pmm-vnc.$PMM_PROJECT" "$PMM_CALLS"
  [[ "$output" == *"vnc://192.168.64.9"* ]]
  run cli_run show vnc
  [[ "$output" == *$'\nGui: vnc\n'* ]]
  [[ "$output" == *$'\nScreen: vnc://192.168.64.9 (open vnc://192.168.64.9)\n'* ]]
  cli_run down win vnc >/dev/null
  # the flags win over the file, for one run; and they take one machine
  run cli_run up --vnc win
  [ "$status" -eq 0 ]
  grep -qx "tart run --vnc pmm-win.$PMM_PROJECT" "$PMM_CALLS"
  cli_run down win >/dev/null
  run cli_run up plain
  grep -qx "tart run --no-graphics pmm-plain.$PMM_PROJECT" "$PMM_CALLS"
  cli_run down plain >/dev/null
  run cli_run up plain --gui
  grep -qx "tart run pmm-plain.$PMM_PROJECT" "$PMM_CALLS"
  run cli_run up --gui --vnc plain
  [ "$status" -eq 64 ]
  run cli_run up --gui
  [ "$status" -eq 64 ]
  [[ "$output" == *"--gui takes one machine"* ]]
}

@test "gui on qemu: vnc is VNC on 127.0.0.1 and a vnc:// address; a window is qemu's own" {
  project "$P" "$(printf 'machines:\n  q: {image: deb, gui: vnc}')"
  in_dir "$P"
  run cli_run up q
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$(argv)" == *"-vnc 127.0.0.1:0,to=99"* ]]
  [[ "$output" == *"vnc://127.0.0.1:5900"* ]]
  run cli_run show q
  [[ "$output" == *$'\nScreen: vnc://127.0.0.1:5900'* ]]
  cli_run down q >/dev/null
  run cli_run up --gui --console q
  [ "$status" -eq 64 ]
}

@test "provision: once, after the first up, from the file's directory; not at the next up; again with up --provision and pmm apply" {
  fix_provisioner
  mkdir -p "$P/steps"
  : > "$P/steps/one.fix"; : > "$P/two.fix"
  printf 'echo hi\n' > "$P/setup.sh"
  project "$P" "$(printf 'machines:\n  web:\n    image: deb\n    provision:\n      - fix: steps/one.fix\n      - fix: ./two.fix\n      - sh: setup.sh')"
  in_dir "$P"
  real=$(cd -P "$P" && pwd)
  run cli_run up web
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Provisioned $PMM_PROJECT/web"* ]]
  [ "$(cat "$FIX/runs")" = "$real $real/steps/one.fix
$real $real/two.fix" ]
  grep -qx "ANFS_PMM_MACHINE_NAME=web" "$FIX/env.one.fix"
  grep -qx "ANFS_PMM_MACHINE_SOURCE=" "$FIX/env.one.fix"     # a project's machine: no source
  grep -qx "ANFS_PMM_IMAGE_NAME=deb" "$FIX/env.one.fix"
  grep -qx "ANFS_PMM_IMAGE_DIR=$real" "$FIX/env.one.fix"
  grep -qx "ANFS_PMM_IMAGE_GUEST_TRANSPORT=ssh" "$FIX/env.one.fix"
  # the guest's exec ran id -u as root; the sh step reached bash in the guest
  grep -q "ssh sudo -n -- 'id' '-u'" "$PMM_CALLS"
  grep -q "'bash' '-s'" "$PMM_CALLS"
  [ -n "$(state_get "$PMM_PROJECT/web" .provisioned)" ]
  [ ! -e "$ANFS_PMM_STATE_HOME/run/$PMM_PROJECT/web/guest" ]
  run cli_run show web
  [[ "$output" == *$'\nProvision:\n  - fix steps/one.fix\n  - fix ./two.fix\n  - sh setup.sh'* ]]
  [[ "$output" == *$'\nProvisioned: '* ]]
  # down and up: not again
  cli_run down web >/dev/null
  cli_run up web >/dev/null
  [ "$(wc -l < "$FIX/runs" | tr -d ' ')" -eq 2 ]
  # up --provision on a running machine, and pmm apply: again
  cli_run up --provision web >/dev/null
  [ "$(wc -l < "$FIX/runs" | tr -d ' ')" -eq 4 ]
  cli_run apply >/dev/null
  [ "$(wc -l < "$FIX/runs" | tr -d ' ')" -eq 6 ]
  # a failing step fails the run, and it is not recorded as done
  cli_run down web >/dev/null
  echo 3 > "$FIX/rc"
  yq -i 'del(.provisioned)' "$(state_file "$PMM_PROJECT/web")"
  run cli_run up web
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"fix: steps/one.fix failed"* ]]
  [ -z "$(state_get "$PMM_PROJECT/web" .provisioned)" ]
  [ ! -e "$ANFS_PMM_STATE_HOME/run/$PMM_PROJECT/web/guest" ]
  # a stopped machine is not provisioned
  cli_run down web >/dev/null
  run cli_run apply web
  [ "$status" -ne 0 ]
  [[ "$output" == *"is not running"*"next: pmm up --provision"* ]]
}

@test "provision on tart: through the stock account's sudo and the askpass helper, taken out after" {
  fix_provisioner
  : > "$P/one.fix"
  project "$P" "$(printf 'machines:\n  m: {image: mac, provision: [{fix: one.fix}]}')"
  in_dir "$P"
  run cli_run up m
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$FIX/runs" | tr -d ' ')" -eq 1 ]
  grep -qx "ANFS_PMM_IMAGE_BACKEND=tart" "$FIX/env.one.fix"
  grep -q "ssh SUDO_ASKPASS=/tmp/pmm-askpass sudo -A -- 'id' '-u'" "$PMM_CALLS"
  grep -q "ssh rm -f /tmp/pmm-askpass" "$PMM_CALLS"
}

@test "up, down and provision with no machine: the project's, all of them; outside a project a usage error" {
  project "$P" "$(printf 'machines:\n  a: {image: deb}\n  b: {image: deb}')"
  in_dir "$P"
  run cli_run up
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(mach_state "$PMM_PROJECT/a")" = running ]
  [ "$(mach_state "$PMM_PROJECT/b")" = running ]
  run cli_run down
  [ "$status" -eq 0 ]
  [ "$(mach_state "$PMM_PROJECT/a")" = stopped ]
  run cli_run apply
  [ "$status" -eq 0 ]
  [[ "$output" == *"has no provision: steps"* ]]
  cd "$T"; load_machines
  run cli_run up
  [ "$status" -eq 64 ]
  [[ "$output" == *"or run it where a pmm.yml is"* ]]
  run cli_run down
  [ "$status" -eq 64 ]
}

@test "completion: the project's names, read as text, and the projects' made machines" {
  project "$P" "$(printf '# x\nmachines:\n  web:\n    image: deb\n  db: {image: deb}\nother:\n  nope: 1')"
  in_dir "$P"
  cli_run up web >/dev/null
  cli_run down web >/dev/null
  run complete_machine
  echo "$output"
  [[ "$output" == *$'web\ndb'* ]]
  [[ "$output" == *"$PMM_PROJECT/web"* ]]
  [[ "$output" != *nope* ]]
  [[ "$output" != *image* ]]
}

@test "validate with no yq on PATH says yq is required (69), not that the file does not parse (anfs-5if9)" {
  project "$P" "machines: {web: {image: deb}}"
  in_dir "$P"
  mkdir -p "$T/noyq"
  PATH="$T/noyq" run validate_project_file "$P/pmm.yml"
  [ "$status" -eq 69 ]
  [[ "$output" == *"yq is required (not on PATH"* ]]
  [[ "$output" != *"does not parse"* ]]
}
