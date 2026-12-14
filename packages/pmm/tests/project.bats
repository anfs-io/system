#!/usr/bin/env bats
# project.sh: a project's pmm.yml — found here or above (or -f), its machines read and validated as
# a source's machine.yml, <project>/<name> as their identity and state, FROM in list and ps,
# orphans, shares relative to the file, gui on tart and qemu, provision: once and again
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
  for f in "$PMM_STATE_HOME"/run/*/pid "$PMM_STATE_HOME"/run/*/*/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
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
  mkdir -p "$FIX" "$PMM_CONFIG_HOME/provisioners"
  cat > "$PMM_CONFIG_HOME/provisioners/fix" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  check) [[ ! -f "$FIX/missing" ]] || { cat "$FIX/missing"; exit 1; } ;;
  fingerprint) echo "$2" ;;
  run)
    echo "$(pwd -P) $2" >> "$FIX/runs"
    env | grep -E '^ANFS_(IMAGE|MACHINE)_' | LC_ALL=C sort > "$FIX/env.$(basename "$2")"
    $ANFS_IMAGE_GUEST_EXEC id -u
    exit "$(cat "$FIX/rc" 2>/dev/null || echo 0)" ;;
esac
EOF
  chmod +x "$PMM_CONFIG_HOME/provisioners/fix"
}

@test "discovery: pmm.yml here or in the nearest parent; not at or above \$HOME; -f and PMM_FILE name one; none is no project" {
  project "$P" "machines: {web: {image: deb}}"
  mkdir -p "$P/src/lib"
  in_dir "$P/src/lib"
  [ "$PMM_PROJECT_FILE" = "$(cd -P "$P" && pwd)/pmm.yml" ]
  [[ "$PMM_PROJECT" =~ ^app-[0-9a-f]{8}$ ]]
  # nothing at $HOME or above it counts, however near
  project "$HOME" "machines: {h: {image: deb}}"
  project "$T" "machines: {t: {image: deb}}"
  mkdir -p "$HOME/sub"
  in_dir "$HOME/sub"
  [ -z "$PMM_PROJECT" ]
  # PMM_FILE: the file, or its directory, from anywhere
  project "$T/other" "machines: {o: {image: deb}}"
  PMM_FILE="$T/other/pmm.yml" in_dir "$P"
  [ "$PMM_PROJECT_FILE" = "$(cd -P "$T/other" && pwd)/pmm.yml" ]
  PMM_FILE="$T/other" in_dir "$HOME/sub"
  [ "$(project_names)" = o ]
  PMM_FILE="$T/nope.yml" run load_machines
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
  machine "$PMM_MACHINES_HOME/web1" "image: deb"
  load_machines
  ANFS_JSON=true run cli_call list
  [ "$(yq -p json -r '.[] | .machine + " " + .from' <<< "$output")" = "local/web1 local" ]
}

@test "the project: the directory's name and a hash of its path, so two apps differ" {
  mkdir -p "$T/a/app" "$T/b/app" "$T/My Project!"
  [ "$(project_id "$T/a/app")" != "$(project_id "$T/b/app")" ]
  [[ "$(project_id "$T/a/app")" =~ ^app-[0-9a-f]{8}$ ]]
  [[ "$(project_id "$T/My Project!")" =~ ^my-project--[0-9a-f]{8}$ ]]
  [ "$(project_id "$T/a/app")" = "$(project_id "$T/a/../a/app")" ]
}

@test "the format: an entry is checked as a machine.yml is, with gui: and provision:; validate checks the file" {
  fix_provisioner
  project "$P" "$(printf 'machines:\n  web:\n    image: deb\n    gui: big\n    colour: red\n    provision:\n      - fix: nope.fix\n      - nothing.sh\n      - ansible: site.yml\n  Bad:\n    image: deb')"
  in_dir "$P"
  run cli_call validate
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
  machine "$PMM_MACHINES_HOME/web" "$(printf 'image: deb\ngui: big\ncolour: red')"
  cd "$T"; load_machines
  run cli_call validate web
  [[ "$output" == *"colour: is not a machine setting"* ]]
  [[ "$output" == *"gui 'big' (window, vnc or none)"* ]]
  # what check prints is the provisioner's problem
  echo "fixer 2.0" > "$FIX/missing"
  : > "$P/nope.fix"
  project "$P" "$(printf 'machines:\n  web:\n    image: deb\n    provision: [{fix: nope.fix}]')"
  in_dir "$P"
  run cli_call validate web
  [[ "$output" == *"the fix provisioner is not ready: fixer 2.0"* ]]
  rm "$FIX/missing"
  run cli_call validate
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"$PMM_PROJECT/web ok"* ]]
  # the file's own shape
  project "$P" "$(printf 'machine:\n  web: {image: deb}')"
  in_dir "$P"
  run cli_call validate
  [ "$status" -ne 0 ]
  [[ "$output" == *"machine: is not a pmm.yml key (machines)"* ]]
  [[ "$output" == *"machines: is empty or missing"* ]]
  # up validates first
  project "$P" "$(printf 'machines:\n  web: {image: deb, gui: big}')"
  in_dir "$P"
  run cli_call up web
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
  machine "$PMM_MACHINES_HOME/web" "image: deb"
  machine "$PMM_MACHINES_HOME/db" "image: deb"
  project "$P" "machines: {web: {image: deb, cpus: 3}}"
  in_dir "$P"
  run cli_call up web
  echo "$output"
  [ "$status" -eq 0 ]
  id="$PMM_PROJECT/web"
  [ -f "$PMM_DATA_HOME/machines/$id/state.yml" ]
  [ -f "$PMM_DATA_HOME/machines/$id/disk.qcow2" ]
  [ -f "$PMM_STATE_HOME/run/$id/pid" ]
  [ ! -e "$PMM_DATA_HOME/machines/web" ]
  [ "$(state_get "$id" .file)" = "$PMM_PROJECT_FILE" ]
  [ "$(state_get "$id" .project)" = "$PMM_PROJECT" ]
  [[ "$(argv)" == *"-smp 3"* ]]
  [[ "$(argv)" == *"socket,path=$PMM_SOCK_DIR/web.$PMM_PROJECT.ga"* ]]
  [ "$(held deb)" = "$id" ]
  # the ssh Host is <name>.<project>: another project's web, or the catalog's, is another Host
  grep -qx "Host web.$PMM_PROJECT" "$PMM_SSH_CONFIG"
  # db is not the file's: the catalog's, and -d says so
  ANFS_DEBUG=true run cli_call up db
  echo "$output"
  [[ "$output" == *"db: local/db, from the catalog"* ]]
  [ -f "$PMM_DATA_HOME/machines/db/state.yml" ]
  ANFS_DEBUG=true run cli_call show web
  [[ "$output" == *"web: $PMM_PROJECT_FILE's machine ($id)"* ]]
  [[ "$output" == *"Definition: $PMM_PROJECT_FILE (machines.web)"* ]]
  [[ "$output" != *"# "* ]]
  # from anywhere, by its full name
  cd "$T"; load_machines
  run cli_call show "$id"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nStatus: running (ssh '* ]]
  run cli_call down "$id" db
  [ "$status" -eq 0 ]
  [ ! -e "$PMM_STATE_HOME/run/$id" ]
  [ ! -e "$PMM_STATE_HOME/run/${id%/*}" ]
  # two projects, one name: two machines
  project "$T/work2/app" "machines: {web: {image: deb}}"
  in_dir "$T/work2/app"
  run cli_call up
  [ "$status" -eq 0 ]
  [ "$(mach_made | grep -c '/web$')" -eq 2 ]
}

@test "list and ps: FROM; in a project its own machines, -a all of them with the project's first; orphans" {
  add_source lab
  machine "$T/srcs/lab/machines/zed" "image: deb"
  machine "$PMM_MACHINES_HOME/web" "image: deb"
  project "$P" "$(printf 'machines:\n  web: {image: deb}\n  idle: {image: deb}')"
  in_dir "$P"
  cli_call up web >/dev/null
  cli_call up zed >/dev/null
  ANFS_JSON=true run cli_call list
  echo "$output"
  [ "$(yq -p json -r '.[] | .machine + " " + .status + " " + .from' <<< "$output")" = "$PMM_PROJECT/idle defined $PMM_PROJECT_FILE
$PMM_PROJECT/web running $PMM_PROJECT_FILE" ]
  ANFS_JSON=true run cli_call list -a
  [ "$(yq -p json -r '.[] | .machine + " " + .status + " " + .from' <<< "$output")" = "$PMM_PROJECT/idle defined $PMM_PROJECT_FILE
$PMM_PROJECT/web running $PMM_PROJECT_FILE
local/web defined local
lab/zed running source/lab" ]
  ANFS_JSON=true run cli_call ps
  [ "$(yq -p json -r '.[] | .name + " " + .from' <<< "$output")" = "$PMM_PROJECT/web $PMM_PROJECT_FILE" ]
  ANFS_JSON=true run cli_call ps -a
  [ "$(yq -p json -r '.[] | .name + " " + .from' <<< "$output" | LC_ALL=C sort)" = "$PMM_PROJECT/web $PMM_PROJECT_FILE
zed source/lab" ]
  id="$PMM_PROJECT/web" file="$PMM_PROJECT_FILE"
  # outside any project: every machine, as before
  cd "$T"; load_machines
  ANFS_JSON=true run cli_call list
  [ "$(yq -p json -r '.[].machine' <<< "$output" | wc -l | tr -d ' ')" -eq 3 ]
  # the directory moves: the machine is an orphan, and its full name still removes it
  cli_call down "$id" >/dev/null
  mv "$T/work" "$T/moved"
  ANFS_JSON=true run cli_call list
  [ "$(yq -p json -r ".[] | select(.machine == \"$id\") | .status + \" \" + .from" <<< "$output")" = "orphan $file" ]
  run cli_call up "$id"
  [ "$status" -ne 0 ]
  [[ "$output" == *"definition is gone"* ]]
  run cli_call show "$id"
  [[ "$output" == *"Definition: gone: an orphan of $file"* ]]
  [[ "$output" == *$'\nStatus: orphan'* ]]
  run cli_call remove -y "$id"
  echo "$output"
  [ "$status" -eq 0 ]
  not mach_exists "$id"
  [ ! -e "$PMM_DATA_HOME/machines/${id%/*}" ]
  [ "$(held deb)" = zed ]
  # in its new place it is another project, and a machine taken out of the file is an orphan too
  in_dir "$T/moved/app"
  [ "$PMM_PROJECT" != "${id%/*}" ]
  cli_call up idle >/dev/null
  cli_call down idle >/dev/null
  project "$T/moved/app" "machines: {web: {image: deb}}"
  in_dir "$T/moved/app"
  ANFS_JSON=true run cli_call list
  [ "$(yq -p json -r ".[] | select(.machine == \"$PMM_PROJECT/idle\") | .status" <<< "$output")" = orphan ]
}

@test "shares: a relative PATH is from the file's directory, . is the directory itself; the command line's from here" {
  mkdir -p "$P/data" "$T/here"
  project "$P" "$(printf 'machines:\n  q: {image: deb, shares: [".", "data:d:ro"]}\n  m: {image: mac, shares: [".:work"]}')"
  in_dir "$P"
  run cli_call validate
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" != *"is not a directory"* ]]
  real=$(cd -P "$P" && pwd)
  cd "$T"
  run cli_call up q --share here
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$(argv)" == *"path=$real,security_model=none -device virtio-9p-pci,fsdev=fs"*",mount_tag=app"* ]]
  [[ "$(argv)" == *"path=$real/data,security_model=none,readonly=on -device virtio-9p-pci,fsdev=fs"*",mount_tag=d"* ]]
  [[ "$(argv)" == *"path=here,security_model=none"* ]]
  run cli_call up m
  [ "$status" -eq 0 ]
  grep -q "tart run --no-graphics --dir=work:$real pmm-m.$PMM_PROJECT" "$PMM_CALLS"
}

@test "gui on tart: window drops --no-graphics, vnc is tart's --vnc and a vnc:// address; --gui and --vnc override the file" {
  project "$P" "$(printf 'machines:\n  win: {image: mac, gui: window}\n  vnc: {image: mac, gui: vnc}\n  plain: {image: mac}')"
  in_dir "$P"
  run cli_call up win
  echo "$output"
  [ "$status" -eq 0 ]
  grep -qx "tart run pmm-win.$PMM_PROJECT" "$PMM_CALLS"
  [[ "$output" == *"win's screen: tart's window"* ]]
  run cli_call up vnc
  [ "$status" -eq 0 ]
  grep -qx "tart run --vnc pmm-vnc.$PMM_PROJECT" "$PMM_CALLS"
  [[ "$output" == *"vnc://192.168.64.9"* ]]
  run cli_call show vnc
  [[ "$output" == *$'\nGui: vnc\n'* ]]
  [[ "$output" == *$'\nScreen: vnc://192.168.64.9 (open vnc://192.168.64.9)\n'* ]]
  cli_call down win vnc >/dev/null
  # the flags win over the file, for one run; and they take one machine
  run cli_call up --vnc win
  [ "$status" -eq 0 ]
  grep -qx "tart run --vnc pmm-win.$PMM_PROJECT" "$PMM_CALLS"
  cli_call down win >/dev/null
  run cli_call up plain
  grep -qx "tart run --no-graphics pmm-plain.$PMM_PROJECT" "$PMM_CALLS"
  cli_call down plain >/dev/null
  run cli_call up plain --gui
  grep -qx "tart run pmm-plain.$PMM_PROJECT" "$PMM_CALLS"
  run cli_call up --gui --vnc plain
  [ "$status" -eq 64 ]
  run cli_call up --gui
  [ "$status" -eq 64 ]
  [[ "$output" == *"--gui takes one machine"* ]]
}

@test "gui on qemu: vnc is VNC on 127.0.0.1 and a vnc:// address; a window is qemu's own" {
  project "$P" "$(printf 'machines:\n  q: {image: deb, gui: vnc}')"
  in_dir "$P"
  run cli_call up q
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$(argv)" == *"-vnc 127.0.0.1:0,to=99"* ]]
  [[ "$output" == *"vnc://127.0.0.1:5900"* ]]
  run cli_call show q
  [[ "$output" == *$'\nScreen: vnc://127.0.0.1:5900'* ]]
  cli_call down q >/dev/null
  run cli_call up --gui --console q
  [ "$status" -eq 64 ]
}

@test "provision: once, after the first up, from the file's directory; not at the next up; again with up --provision and pmm provision" {
  fix_provisioner
  mkdir -p "$P/steps"
  : > "$P/steps/one.fix"; : > "$P/two.fix"
  printf 'echo hi\n' > "$P/setup.sh"
  project "$P" "$(printf 'machines:\n  web:\n    image: deb\n    provision:\n      - fix: steps/one.fix\n      - fix: ./two.fix\n      - sh: setup.sh')"
  in_dir "$P"
  real=$(cd -P "$P" && pwd)
  run cli_call up web
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Provisioned $PMM_PROJECT/web"* ]]
  [ "$(cat "$FIX/runs")" = "$real $real/steps/one.fix
$real $real/two.fix" ]
  grep -qx "ANFS_MACHINE_NAME=web" "$FIX/env.one.fix"
  grep -qx "ANFS_IMAGE_NAME=deb" "$FIX/env.one.fix"
  grep -qx "ANFS_IMAGE_DIR=$real" "$FIX/env.one.fix"
  grep -qx "ANFS_IMAGE_GUEST_TRANSPORT=ssh" "$FIX/env.one.fix"
  # the guest's exec ran id -u as root; the sh step reached bash in the guest
  grep -q "ssh sudo -n -- 'id' '-u'" "$PMM_CALLS"
  grep -q "'bash' '-s'" "$PMM_CALLS"
  [ -n "$(state_get "$PMM_PROJECT/web" .provisioned)" ]
  [ ! -e "$PMM_STATE_HOME/run/$PMM_PROJECT/web/guest" ]
  run cli_call show web
  [[ "$output" == *$'\nProvision:\n  - fix steps/one.fix\n  - fix ./two.fix\n  - sh setup.sh'* ]]
  [[ "$output" == *$'\nProvisioned: '* ]]
  # down and up: not again
  cli_call down web >/dev/null
  cli_call up web >/dev/null
  [ "$(wc -l < "$FIX/runs" | tr -d ' ')" -eq 2 ]
  # up --provision on a running machine, and pmm provision: again
  cli_call up --provision web >/dev/null
  [ "$(wc -l < "$FIX/runs" | tr -d ' ')" -eq 4 ]
  cli_call provision >/dev/null
  [ "$(wc -l < "$FIX/runs" | tr -d ' ')" -eq 6 ]
  # a failing step fails the run, and it is not recorded as done
  cli_call down web >/dev/null
  echo 3 > "$FIX/rc"
  yq -i 'del(.provisioned)' "$(state_file "$PMM_PROJECT/web")"
  run cli_call up web
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"fix: steps/one.fix failed"* ]]
  [ -z "$(state_get "$PMM_PROJECT/web" .provisioned)" ]
  [ ! -e "$PMM_STATE_HOME/run/$PMM_PROJECT/web/guest" ]
  # a stopped machine is not provisioned
  cli_call down web >/dev/null
  run cli_call provision web
  [ "$status" -ne 0 ]
  [[ "$output" == *"is not running"*"next: pmm up --provision"* ]]
}

@test "provision on tart: through the stock account's sudo and the askpass helper, taken out after" {
  fix_provisioner
  : > "$P/one.fix"
  project "$P" "$(printf 'machines:\n  m: {image: mac, provision: [{fix: one.fix}]}')"
  in_dir "$P"
  run cli_call up m
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$FIX/runs" | tr -d ' ')" -eq 1 ]
  grep -qx "ANFS_IMAGE_BACKEND=tart" "$FIX/env.one.fix"
  grep -q "ssh SUDO_ASKPASS=/tmp/pmm-askpass sudo -A -- 'id' '-u'" "$PMM_CALLS"
  grep -q "ssh rm -f /tmp/pmm-askpass" "$PMM_CALLS"
}

@test "up, down and provision with no machine: the project's, all of them; outside a project a usage error" {
  project "$P" "$(printf 'machines:\n  a: {image: deb}\n  b: {image: deb}')"
  in_dir "$P"
  run cli_call up
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(mach_state "$PMM_PROJECT/a")" = running ]
  [ "$(mach_state "$PMM_PROJECT/b")" = running ]
  run cli_call down
  [ "$status" -eq 0 ]
  [ "$(mach_state "$PMM_PROJECT/a")" = stopped ]
  run cli_call provision
  [ "$status" -eq 0 ]
  [[ "$output" == *"has no provision: steps"* ]]
  cd "$T"; load_machines
  run cli_call up
  [ "$status" -eq 64 ]
  [[ "$output" == *"or run it where a pmm.yml is"* ]]
  run cli_call down
  [ "$status" -eq 64 ]
}

@test "completion: the project's names, read as text, and the projects' made machines" {
  project "$P" "$(printf '# x\nmachines:\n  web:\n    image: deb\n  db: {image: deb}\nother:\n  nope: 1')"
  in_dir "$P"
  cli_call up web >/dev/null
  cli_call down web >/dev/null
  run complete_machine
  echo "$output"
  [[ "$output" == *$'web\ndb'* ]]
  [[ "$output" == *"$PMM_PROJECT/web"* ]]
  [[ "$output" != *nope* ]]
  [[ "$output" != *image* ]]
}
