#!/usr/bin/env bats
# fleet: join, leave, show, path, pull, node list|show|validate and the help, run as a person runs
# them, in a temp HOME with every XDG directory inside it (anfs-gu7u9). A fleet is kept in fleet/ of
# its organisation's repositories that hold instances (anfs-imyze): clones of bare repos under a
# directory that stands for GitHub, which the tests' wsm lists and finds (a fake on PATH, checked as
# the one found: `wsm repo list --json [--instances]` and `wsm repo find fleet [--write]`, from the
# machine's ~/.wsm-repos); the organisation itself is cloned by the real anfs
# (anfs organization create, ANFS_GITHUB file://). Whether a repository is public is GitHub's API,
# a directory of answers here (ANFS_FLEET_GITHUB_API, file://). Nothing reaches the network. anfs's
# libraries: this checkout's distro/lib/anfs (ANFS_TEST_LIB's when set), given to the tool as ANFS_LIB.
#   bats tests/fleet.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TOOL="$PKG/home/.local/bin/fleet"
  # anfs's libraries: ANFS_TEST_LIB's, else this checkout's (../../distro/lib/anfs). The suite
  # guard (setup_suite.bash) unsets what names the real home, so the checkout's is computed here;
  # no library is a failure, never a skip
  local lib="${ANFS_TEST_LIB:-$PKG/../../distro/lib/anfs}"
  [[ -f "$lib/bash.sh" && -f "$lib/table.sh" ]] || { echo "anfs's libraries are not at $lib" >&2; return 1; }
  lib=$(cd -P "$lib" && pwd -P)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  # nothing of the caller's: its settings, its directories, its colour, a harness's
  unset $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done) "${!ANFS_FLEET_@}" "${!ANFS_@}" "${!GIT_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR
  export ANFS_LIB="$lib" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80
  ANFS="${lib%/lib/anfs}/bin/anfs"
  [ -x "$ANFS" ] || { echo "no anfs beside the library ($ANFS)" >&2; return 1; }
  # no tool's own list of organisations (anfs-io's, from GitHub); GitHub a directory of bare repos
  export _ANFS_MACHINE_DEFAULT= ANFS_GITHUB="file://$T/gh" ANFS_FLEET_GITHUB_API="file://$T/api"
  export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  fake_wsm
  # acme: its .anfs (the organisation); its repositories that hold instances: oprepo, fleetrepo
  remote acme/.anfs 'organization.yml' $'name: acme\nsources:\n  anfs: {origin: .anfs}'
  machine one
}

# The tests' wsm, from the machine's ~/.wsm-repos, a line each, "<repository> <dir or -> <url>
# <i: holds instances, or ->" (its space the id without its last part). `wsm repo list --json
# [--space SPEC] [--instances]`: those under SPEC (none: the current directory's space's and those
# below it), --instances the flagged alone. `wsm repo find fleet --json [--space S] [--write]`:
# the flagged ones installed with fleet/ under S (the union), or --write the one a write goes to,
# as wsm's: the nearest up the space tree from S, else S's organisation's only one, else none; two
# at one space refused. Nothing else of wsm's
fake_wsm() {
  mkdir -p "$T/bin"
  cat > "$T/bin/wsm" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$HOME/.wsm-log"
# fleet create's: a space known (show), made (create), installed (install), a repository made in it
# (repo create: its clone under ~/spaces, flagged when --instances, never pushed)
case "$1" in
  show) grep -qx "$2" "$HOME/.wsm-spaces" 2>/dev/null; exit ;;
  create) printf '%s\n' "$2" >> "$HOME/.wsm-spaces"; exit 0 ;;
  install) exit 0 ;;
esac
if [[ "$1 $2" == "repo create" ]]; then
  space="$3" name="$4" url="" fl=-
  shift 4
  while (( $# )); do case "$1" in --url) url="$2"; shift ;; --instances) fl=i ;; esac; shift; done
  d="$HOME/spaces/$space/$name"
  git init -q -b main "$d" && git -C "$d" remote add origin "$url"
  mkdir -p "$d/.anfs" && echo abcdefghij > "$d/.anfs/id" && git -C "$d" add .anfs && git -C "$d" commit -qm id
  printf '%s %s %s %s\n' "$space/$name" "$d" "$url" "$fl" >> "$HOME/.wsm-repos"
  exit 0
fi
cmd="$1 $2"
case "$cmd" in "repo list"|"repo ls"|"repo find") ;; *) echo "fake wsm: $*" >&2; exit 64 ;; esac
shift 2
spec="" inst=false write=false dirname=""
while (( $# )); do case "$1" in
  --space) spec="$2"; shift ;; --space=*) spec="${1#--space=}" ;;
  --instances) inst=true ;; --write) write=true ;;
  --json|--columns=*) ;; -*) echo "fake wsm: $1" >&2; exit 64 ;; *) dirname="$1" ;;
esac; shift; done
canon() { (cd -P -- "$1" 2>/dev/null && pwd -P); }
f="$HOME/.wsm-repos"
[[ -f "$f" ]] || { echo '[]'; exit 0; }
row() { # <id> <dir> <url> <by>
  local space="${1%/*}" d st
  if [[ "$2" == - ]]; then d=null st='"not installed"'; else d="\"$2\"" st='"clean"'; fi
  out+="$sep{\"repository\":\"$1\",\"space\":\"$space\",\"dir\":$d,\"url\":\"$3\",\"status\":$st,\"by\":\"$4\"}"
  sep=","
}
out="" sep=""
if [[ "$cmd" == "repo find" ]]; then
  [[ "$dirname" == fleet ]] || { echo "wsm: no installed package keeps instances in $dirname/" >&2; exit 1; }
  if $write; then
    p="$spec" org="${spec%%/*}"
    while [[ -n "$p" ]]; do
      hit=()
      while read -r id dir url fl; do
        [[ "$fl" == i && "$dir" != - && -d "$dir/fleet" && "${id%/*}" == "$p" ]] && hit+=("$id $dir $url")
      done < "$f"
      if (( ${#hit[@]} > 1 )); then echo "wsm: $p has ${#hit[@]} flagged repositories holding fleet/: name one (the tool's --repository)" >&2; exit 1; fi
      if (( ${#hit[@]} == 1 )); then row ${hit[0]} nearest; printf '[%s]\n' "$out"; exit 0; fi
      [[ "$p" == */* ]] || break
      p="${p%/*}"
    done
    hit=()
    while read -r id dir url fl; do
      [[ "$fl" == i && "$dir" != - && -d "$dir/fleet" && "${id%%/*}" == "$org" ]] && hit+=("$id $dir $url")
    done < "$f"
    (( ${#hit[@]} != 1 )) || row ${hit[0]} only
    printf '[%s]\n' "$out"; exit 0
  fi
  while read -r id dir url fl; do
    [[ "$fl" == i && "$dir" != - && -d "$dir/fleet" ]] || continue
    [[ "${id%/*}" == "$spec" || "${id%/*}" == "$spec"/* ]] || continue
    row "$id" "$dir" "$url" flagged
  done < "$f"
  printf '[%s]\n' "$out"; exit 0
fi
if [[ -z "$spec" ]]; then
  here=$(canon "$PWD")
  while read -r id dir url fl; do
    [[ "$dir" != - ]] || continue
    d=$(canon "$dir") || continue
    [[ "$here" == "$d" || "$here" == "$d"/* ]] && { spec="${id%/*}"; break; }
  done < "$f"
  [[ -n "$spec" ]] || { echo '[]'; exit 0; }
fi
while read -r id dir url fl; do
  space="${id%/*}"
  [[ "$space" == "$spec" || "$space" == "$spec"/* ]] || continue
  ! $inst || [[ "$fl" == i ]] || continue
  row "$id" "$dir" "$url" ""
done < "$f"
printf '[%s]\n' "$out"
EOF
  chmod +x "$T/bin/wsm"
  export PATH="$T/bin:$PATH"
  [ "$(command -v wsm)" = "$T/bin/wsm" ] || { echo "the fake wsm is not the one found" >&2; return 1; }
}

# A machine: its own HOME, every XDG directory in it (a second one is another machine)
machine() {
  export HOME="$T/$1"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export XDG_RUNTIME_DIR="$T/run-$1"
  mkdir -p "$XDG_CONFIG_HOME/anfs/tools/fleet" "$XDG_CONFIG_HOME/anfs" "$XDG_RUNTIME_DIR"
  [[ -e "$XDG_CONFIG_HOME/anfs/tools/fleet/fleet.env" ]] || ln -s "$PKG/home/.config/anfs/tools/fleet/fleet.env" "$XDG_CONFIG_HOME/anfs/tools/fleet/fleet.env"
  MF="$XDG_CONFIG_HOME/anfs/machine.yml"
  OPS="$HOME/spaces/acme/operations/ops"
  INFRA="$HOME/spaces/acme/technical/infra"
}

# remote <owner>/<repo> [<path> <content>]...: a bare repo at GitHub's place, one commit of the files
remote() {
  local bare="$T/gh/$1" w="$T/w-${1//\//-}"
  shift
  [[ ! -d "$bare" ]] || return 0
  git init -q --bare --initial-branch=main "$bare"
  git init -q --initial-branch=main "$w"
  (( $# )) || set -- README.md seed
  while (( $# )); do mkdir -p "$(dirname "$w/$1")"; printf '%s\n' "$2" > "$w/$1"; shift 2; done
  git -C "$w" add -A && git -C "$w" commit -qm seed && git -C "$w" push -q "$bare" main
  rm -rf "$w"
}

# oprepo <repository> [url]: a space's repository that holds instances (instances: true),
# installed on this machine as wsm install leaves it (cloned from its bare repo; url what wsm says,
# default the bare repo: not public); no fleet/ in it yet
oprepo() {
  local id="$1" dir="$HOME/spaces/$1"
  remote "$id"
  [[ -d "$dir" ]] || git clone -q "$T/gh/$id" "$dir"
  printf '%s %s %s %s\n' "$id" "$dir" "${2:-$T/gh/$id}" "${FLAG:-i}" >> "$HOME/.wsm-repos"
}

# fleetrepo <repository> [url]: oprepo, holding the fleet: fleet/ in it (as a first join leaves it)
fleetrepo() { oprepo "$@"; mkdir -p "$HOME/spaces/$1/fleet"; }

# coderepo <repository>: a space's repository that holds no instances (no instances: true)
coderepo() { FLAG=- oprepo "$1"; }

# notinstalled <repository>: one wsm knows (it holds instances), its space not installed here
notinstalled() { printf '%s - %s i\n' "$1" "$T/gh/$1" >> "$HOME/.wsm-repos"; }

# visibility <owner> <repo> true|false: GitHub's answer for it (none: unreachable)
visibility() { mkdir -p "$T/api/repos/$1"; printf '{"name": "%s", "private": %s}\n' "$2" "$3" > "$T/api/repos/$1/$2"; }

# acme on this machine; then this machine's machine.yml has one organisation
acme() { "$ANFS" organization create acme </dev/null >/dev/null; }

# A node's entry committed and pushed in a repository's clone (as another machine's join leaves it)
entry() {
  local dir="$1" node="$2"
  mkdir -p "$dir/fleet/nodes/$node"
  printf 'host: %s\nos: linux\narch: amd64\njoined: 2026-12-01\n' "$node" > "$dir/fleet/nodes/$node/node.yml"
  printf 'organizations:\n  acme: {}\n' > "$dir/fleet/nodes/$node/machine.yml"
  git -C "$dir" add fleet && git -C "$dir" commit -qm "node $node" && git -C "$dir" push -q origin HEAD:main
}

# The widest line of $output
widest() { local l w=0; while IFS= read -r l; do (( ${#l} <= w )) || w=${#l}; done <<< "$output"; echo "$w"; }

@test "help: bare, -h and --help differ, within their sizes and 80 columns" {
  run "$TOOL"
  [ "$status" -eq 0 ]
  local bare="$output"
  [[ "$output" == *"the fleet tool: a fleet's nodes, and this machine's place in its fleet"* ]]
  (( ${#lines[@]} <= 15 ))
  (( $(widest) <= 80 ))
  run "$TOOL" -h
  [ "$status" -eq 0 ]
  local short="$output"
  (( ${#lines[@]} <= 40 ))
  (( $(widest) <= 80 ))
  run "$TOOL" --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 80 ))
  (( $(widest) <= 80 ))
  [ "$bare" != "$short" ]
  [ "$short" != "$output" ]
  run "$TOOL" join --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 60 ))
  [[ "$output" == *"--repository"* ]]
  [[ "$output" != *"--source"* ]]
}

@test "an unknown command is a short error with next:, never the help" {
  run "$TOOL" frobnicate
  [ "$status" -eq 64 ]
  (( ${#lines[@]} <= 3 ))
  [ "${lines[-1]}" = "next: fleet -h" ]
}

@test "before a join: every read says this machine is in no fleet, and how to join" {
  local c
  for c in show path pull "node list" "node show"; do
    run "$TOOL" $c
    [ "$status" -eq 1 ]
    [ "${lines[0]}" = "fleet: this machine is in no fleet" ]
    [ "${lines[1]}" = "next: fleet join <organization>" ]
  done
  run "$TOOL" leave
  [ "$status" -eq 1 ]
}

@test "join: an organisation not on this machine is refused, with how to add it" {
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: the organisation 'acme' is not on this machine" ]
  [ "${lines[1]}" = "next: anfs organization create acme" ]
  [ ! -e "$MF" ]
}

@test "join: the first names its repository; the entry in fleet/nodes/<node>, machine.yml linked back" {
  acme
  oprepo acme/operations/ops
  cp "$MF" "$T/before.yml"
  # no repository holds fleet/ yet: the first join names one
  ANFS_HOST=box run "$TOOL" join acme
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: none of acme's repositories holds fleet/ yet: the first join names one (--repository)" ]
  [ "${lines[1]}" = "next: fleet join acme --repository acme/operations/ops" ]
  cmp -s "$MF" "$T/before.yml"
  # the node's id: this host's name on the bus (ANFS_HOST)
  ANFS_HOST=box run "$TOOL" join acme --repository acme/operations/ops
  [ "$status" -eq 0 ]
  [[ "$output" != *warning* ]]
  [[ "${lines[-1]}" == "next: commit it in ~/spaces/acme/operations/ops (--commit does it)" ]]
  [ -L "$MF" ]
  [ "$(readlink "$MF")" = "$OPS/fleet/nodes/box/machine.yml" ]
  cmp -s "$OPS/fleet/nodes/box/machine.yml" "$T/before.yml"
  [ "$(yq -r '.os' "$OPS/fleet/nodes/box/node.yml")" = "$(uname -s | sed 's/Darwin/macos/; s/Linux/linux/')" ]
  [ "$(yq -r '.joined' "$OPS/fleet/nodes/box/node.yml")" = "$(date +%Y-%m-%d)" ]
  [[ "$(yq -r '.arch' "$OPS/fleet/nodes/box/node.yml")" =~ ^(arm64|amd64)$ ]]
  [ ! -e "$OPS/nodes" ]
  # anfs reads its organisations through the link
  run "$ANFS" organization list </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *acme* ]]
  run "$TOOL" show --json
  [ "$(yq -p json -r '.fleet + " " + .source + " " + .node + " " + (.nodes | tostring)' <<< "$output")" = "acme acme/operations/ops box 1" ]
  [ "$(yq -p json -r '.origin' <<< "$output")" = "$T/gh/acme/operations/ops" ]
  run "$TOOL" path
  [ "$output" = "$OPS" ]
  run "$TOOL" cd
  [ "$status" -eq 69 ]
  [[ "$output" == *'fleet cd needs the shell function: open a new shell (zsh: zsrc), or: cd "$(fleet path)"'* ]]
}

@test "join with no repository that holds instances, or one not here: says so, writes nothing" {
  acme
  cp "$MF" "$T/before.yml"
  # none flagged at all
  coderepo acme/technical/code
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: none of acme's repositories holds instances: a fleet is kept in one (instances: true on its entry in its space.yml)" ]
  [ "${lines[1]}" = "next: wsm repo list --space acme" ]
  # a repository that holds no instances is refused
  run "$TOOL" join acme/n1 --repository acme/technical/code -y
  [ "$status" -eq 1 ]
  [[ "${lines[0]}" == "fleet: acme/technical/code is no repository of acme's that holds instances"* ]]
  [ "${lines[1]}" = "next: wsm repo list --instances --space acme" ]
  # flagged, not installed here
  notinstalled acme/operations/ops
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 1 ]
  [ "${lines[1]}" = "next: fleet join acme --repository acme/operations/ops" ]
  run "$TOOL" join acme/n1 --repository acme/operations/ops -y
  [ "$status" -eq 1 ]
  [[ "${lines[0]}" == "fleet: acme/operations is not installed on this machine"* ]]
  [ "${lines[1]}" = "next: wsm install acme/operations" ]
  run "$TOOL" join acme/n1 --repository acme/operations -n
  [ "$status" -eq 1 ]
  [ "${lines[1]}" = "next: wsm install acme/operations" ]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  cmp -s "$MF" "$T/before.yml"
  [ ! -e "$HOME/spaces/acme/operations" ]
}

@test "--repository: a repository that holds instances, or a space with one; the next join finds it" {
  acme
  oprepo acme/operations/ops
  oprepo acme/technical/infra
  run "$TOOL" join acme/n1 --repository acme/technical/infra
  [ "$status" -eq 0 ]
  [ "$(readlink "$MF")" = "$INFRA/fleet/nodes/n1/machine.yml" ]
  [ ! -e "$OPS/fleet" ]
  run "$TOOL" node list --json
  [ "$(yq -p json -r '.[0].node + " " + .[0].source' <<< "$output")" = "n1 acme/technical/infra" ]
  "$TOOL" leave
  # the next finds it: the organisation's only repository holding fleet/
  run "$TOOL" join acme/n2
  [ "$status" -eq 0 ]
  [ "$(readlink "$MF")" = "$INFRA/fleet/nodes/n2/machine.yml" ]
  "$TOOL" leave
  rm -rf "$INFRA/fleet"
  # no setting names it: ANFS_FLEET_REPOSITORY is gone
  ANFS_FLEET_REPOSITORY=acme/technical/infra run "$TOOL" join acme/n1
  [ "$status" -eq 1 ]
  [[ "${lines[0]}" == *"none of acme's repositories holds fleet/ yet"* ]]
  # a space with one repository that holds instances
  run "$TOOL" join acme/n1 --repository acme/technical
  [ "$status" -eq 0 ]
  [ "$(readlink "$MF")" = "$INFRA/fleet/nodes/n1/machine.yml" ]
  "$TOOL" leave
  # another organisation's repository is refused; a space of several names them
  run "$TOOL" join acme/n2 --repository other/operations
  [ "$status" -eq 64 ]
  [[ "$output" == *"'other/operations' is not acme's"* ]]
  run "$TOOL" join acme/n2 --repository acme
  [ "$status" -eq 64 ]
  rm -rf "$INFRA/fleet"
  oprepo acme/technical/docs
  run "$TOOL" join acme/n2 --repository acme/technical
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/technical has 2 repositories that hold instances (acme/technical/infra acme/technical/docs): name one"* ]]
}

@test "two repositories of one space holding fleet/: a join refused as wsm says; a read takes both" {
  acme
  fleetrepo acme/technical/infra
  fleetrepo acme/technical/docs
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: acme's fleet is in 2 repositories (acme/technical/infra acme/technical/docs): name the one for this node (--repository)" ]
  # from that space, wsm refuses: two of one space
  run "$TOOL" join acme/n1 --repository acme/technical -y
  [ "$status" -eq 1 ]
  [[ "${lines[0]}" == "fleet: acme/technical has 2 flagged repositories holding fleet/: name one"* ]]
  entry "$INFRA" n1
  entry "$HOME/spaces/acme/technical/docs" n2
  run "$TOOL" node list acme --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.[] | .node + "=" + .source] | sort | join(",")' <<< "$output")" = "n1=acme/technical/infra,n2=acme/technical/docs" ]
}

@test "join into a public repository: said and asked first; -y joins" {
  acme
  fleetrepo acme/operations/ops https://github.com/acme/operations
  visibility acme operations false
  cp "$MF" "$T/before.yml"
  # no terminal, no -y: nobody to ask
  run "$TOOL" join acme/n1
  [ "$status" -eq 77 ]
  [[ "$output" == *"acme/operations/ops is a public repository (acme/operations): this node's entry"*"readable by anyone"* ]]
  [[ "$output" == *"pass -y"* ]]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  cmp -s "$MF" "$T/before.yml"
  [ ! -e "$OPS/fleet/nodes" ]
  run "$TOOL" join acme/n1 -n
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "ask first: acme/operations/ops is public (acme/operations)" ]
  # -y: said as a warning, then written
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == *"warning:"*"acme/operations/ops is a public repository"* ]]
  [ "$(readlink "$MF")" = "$OPS/fleet/nodes/n1/machine.yml" ]
  # a repository GitHub does not answer for is asked about too
  "$TOOL" leave
  rm -rf "$OPS/fleet/nodes"
  rm "$T/api/repos/acme/operations"
  run "$TOOL" join acme/n1
  [ "$status" -eq 77 ]
  [[ "$output" == *"could not tell whether acme/operations/ops (acme/operations) is public"* ]]
}

@test "join --commit: one commit of the entry in its repository's clone, never pushed" {
  acme
  fleetrepo acme/operations/ops
  run "$TOOL" join acme/n1 --commit
  [ "$status" -eq 0 ]
  [[ "${lines[-1]}" == "committed "*" in ~/spaces/acme/operations/ops" ]]
  # no secrets manager here: said, skipped
  [[ "$output" == *"no secrets manager here: this host's key and its reading of acme's secrets wait"* ]]
  [ "$(git -C "$OPS" log -1 --format=%s)" = "fleet join acme/n1" ]
  [ "$(git -C "$OPS" show --name-only --format= HEAD | sort | tr '\n' ' ')" = "fleet/nodes/n1/machine.yml fleet/nodes/n1/node.yml " ]
  [ "$(git -C "$T/gh/acme/operations/ops" log -1 --format=%s main)" = seed ]
  [ -z "$(git -C "$OPS" status --porcelain)" ]
}

@test "anfs's own commands write the entry through the link" {
  acme
  fleetrepo acme/operations/ops
  "$TOOL" join acme/n1
  run "$ANFS" organization update acme priority=3 </dev/null
  [ "$status" -eq 0 ]
  [ -L "$MF" ]
  [ "$(yq -r '.organizations.acme.priority' "$OPS/fleet/nodes/n1/machine.yml")" = 3 ]
}

@test "a node in two repositories is an error: node list and join name both" {
  acme
  fleetrepo acme/operations/ops
  oprepo acme/technical/infra
  entry "$OPS" n1
  entry "$INFRA" n1
  entry "$OPS" n2
  run "$TOOL" node list acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"node n1 is in more than one of acme's repositories (acme/operations/ops, acme/technical/infra)"* ]]
  [[ "$output" != *n2$'\t'* ]]
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 1 ]
  [[ "${lines[0]}" == "fleet: node n1 is in more than one of acme's repositories (acme/operations/ops, acme/technical/infra)"* ]]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  run "$TOOL" node show acme/n1
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/operations/ops, acme/technical/infra"* ]]
  run "$TOOL" node validate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/n1"*"one-entry"*"fail"* ]]
  # another node of the same fleet is fine
  run "$TOOL" node show acme/n2
  [ "$status" -eq 0 ]
  [[ "$output" == *"Repository: acme/operations/ops"* ]]
}

@test "a machine without the fleet's repository: a partial view, and fleet says what it cannot see" {
  acme
  fleetrepo acme/operations/ops
  "$TOOL" join acme/n1 --commit >/dev/null
  git -C "$OPS" push -q origin HEAD:main
  machine two
  acme
  notinstalled acme/operations/ops
  run "$TOOL" node list acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/operations is not installed on this machine: the nodes in its repository acme/operations/ops are not seen (wsm install acme/operations)"* ]]
  [[ "$output" != *n1$'\t'* ]]
  run "$TOOL" node show acme/n1
  [ "$status" -eq 1 ]
  [[ "$output" == *"node 'n1' is not in acme's fleet"* ]]
  # machine one sees its node
  machine one
  run "$TOOL" node list
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == n1$'\t'*$'\tacme/operations/ops' ]]
}

@test "join again: the same node is no change; another node or fleet is refused until leave" {
  acme
  fleetrepo acme/operations/ops
  "$TOOL" join acme/n1
  run "$TOOL" join acme/n1
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run "$TOOL" join acme/n2 -y
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: this machine is node n1 of acme's fleet: leave it first" ]
  [ "${lines[1]}" = "next: fleet leave" ]
}

@test "leave: machine.yml a file again, with the entry's content; the entry stays" {
  acme
  fleetrepo acme/operations/ops
  cp "$MF" "$T/before.yml"
  "$TOOL" join acme/n1
  run "$TOOL" leave -n
  [ "$status" -eq 0 ]
  [ -L "$MF" ]
  run "$TOOL" leave
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  cmp -s "$MF" "$T/before.yml"
  [ -f "$OPS/fleet/nodes/n1/machine.yml" ]
  run "$TOOL" show
  [ "$status" -eq 1 ]
  run "$ANFS" organization list </dev/null
  [[ "$output" == *acme* ]]
}

@test "leave when the entry is gone: what join kept aside, else no organisations" {
  acme
  fleetrepo acme/operations/ops
  entry "$OPS" n1
  printf 'organizations:\n  acme: {priority: 9}\n' > "$MF"
  "$TOOL" join acme/n1 -y
  [ -f "$MF.before-fleet" ]
  rm -rf "$OPS/fleet/nodes/n1"
  run "$TOOL" leave
  [ "$status" -eq 0 ]
  [ ! -L "$MF" ]
  [ "$(yq -r '.organizations.acme.priority' "$MF")" = 9 ]
  [ ! -e "$MF.before-fleet" ]
}

@test "a second machine: its own entry in the same fleet; node list has both, this one marked" {
  acme
  fleetrepo acme/operations/ops
  "$TOOL" join acme/n1 --commit
  git -C "$OPS" push -q origin HEAD:main
  machine two
  acme
  fleetrepo acme/operations/ops
  run "$TOOL" join acme/n2 --commit
  [ "$status" -eq 0 ]
  run "$TOOL" node list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == n1$'\t'* ]]
  [[ "${lines[1]}" == n2$'\t'* ]]
  run "$TOOL" node list --json
  [ "$(yq -p json -r '[.[] | select(.this) | .node] | join(",")' <<< "$output")" = n2 ]
  [ "$(yq -p json -r '[.[] | .source] | unique | join(",")' <<< "$output")" = acme/operations/ops ]
  run "$TOOL" node show n1
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: n1" ]
  [[ "$output" == *$'Organizations:\n  - acme'* ]]
  run "$TOOL" show acme --json
  [ "$(yq -p json -r '.fleet + " " + .node + " " + (.nodes | tostring)' <<< "$output")" = "acme n2 2" ]
  run "$TOOL" node show nope
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: node 'nope' is not in acme's fleet" ]
  [ "${lines[1]}" = "next: fleet node list acme" ]
}

@test "a rebuilt node: its entry wins; a differing local machine.yml kept aside, asked first" {
  acme
  fleetrepo acme/operations/ops
  oprepo acme/technical/infra
  entry "$OPS" n1
  "$ANFS" organization update acme priority=5 </dev/null >/dev/null
  # no terminal, no -y: nobody to ask
  run "$TOOL" join acme/n1
  [ "$status" -eq 77 ]
  [[ "$output" == *"kept as machine.yml.before-fleet"* ]]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 0 ]
  [ "$(readlink "$MF")" = "$OPS/fleet/nodes/n1/machine.yml" ]
  [ "$(yq -r '.organizations.acme.priority' "$MF.before-fleet")" = 5 ]
  [ -z "$(git -C "$OPS" status --porcelain)" ]
  # an entry elsewhere than --repository asks for: it stays where it is
  "$TOOL" leave
  run "$TOOL" join acme/n1 --repository acme/technical/infra -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"node n1's entry is in acme/operations/ops already: it stays there, not in acme/technical/infra"* ]]
  [ "$(readlink "$MF")" = "$OPS/fleet/nodes/n1/machine.yml" ]
}

@test "fleet.yml: read and validated (tailnet, hub, defaults, rules); none is no error" {
  acme
  fleetrepo acme/operations/ops
  "$TOOL" join acme/n1
  # none: no error
  run "$TOOL" show --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '(.tailnet // "") + "|" + (.hub // "")' <<< "$output")" = "|" ]
  run "$TOOL" node validate -a
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/fleet.yml"*"ok"*"none: no error"* ]]
  [[ "$output" == *"acme/n1"*"entry"*"ok"* ]]
  printf '%s\n' 'tailnet: {name: acme.ts.net, target: acme/tailnet}' 'hub: n1' 'defaults: {tailnet: {ssh: true}}' \
    'rules: {acls: [{action: accept, src: [autogroup:admin], dst: ["*:*"]}]}' > "$OPS/fleet/fleet.yml"
  run "$TOOL" show
  [ "$status" -eq 0 ]
  [[ "$output" == *"Tailnet: acme.ts.net"* ]]
  [[ "$output" == *"Hub: n1"* ]]
  run "$TOOL" node validate acme -a --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.[] | select(.thing == "acme/fleet.yml") | .status] | join(",")' <<< "$output")" = ok ]
  # wrong: a key it has not, the hub no node, the tailnet's target no <org>/<name>
  printf '%s\n' 'tailnet: {name: acme.ts.net, target: tailnet, region: sg}' 'hub: nope' 'colour: red' > "$OPS/fleet/fleet.yml"
  run "$TOOL" node validate acme --json
  [ "$status" -eq 1 ]
  [ "$(yq -p json -r '[.[] | select(.status == "fail") | .field] | sort | join(",")' <<< "$output")" = "colour,hub,tailnet.region,tailnet.target" ]
  printf 'just a string\n' > "$OPS/fleet/fleet.yml"
  run "$TOOL" node validate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"is not a map"* ]]
}

@test "pull: the fleet's repository brought up to its upstream; -n fetches nothing" {
  acme
  fleetrepo acme/operations/ops
  machine two
  acme
  fleetrepo acme/operations/ops
  "$TOOL" join acme/n2
  # machine one joins and pushes after two cloned
  machine one
  "$TOOL" join acme/n1 --commit >/dev/null
  git -C "$OPS" push -q origin HEAD:main
  machine two
  git -C "$OPS" add fleet && git -C "$OPS" commit -qm "fleet join acme/n2"
  run "$TOOL" node list
  [ "${#lines[@]}" -eq 1 ]
  run "$TOOL" pull -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/operations/ops"*"update"*"plan"*"from origin/main"* ]]
  [ "$(git -C "$OPS" rev-parse origin/main)" = "$(git -C "$OPS" rev-parse HEAD~1)" ]
  run "$TOOL" pull
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/operations/ops"*"update"*"done"*"rebased 1 commits"* ]]
  run "$TOOL" node list
  [ "${#lines[@]}" -eq 2 ]
  # uncommitted changes: refused, nothing done
  printf 'x\n' > "$OPS/scratch.txt"
  run "$TOOL" pull
  [ "$status" -eq 1 ]
  [[ "$output" == *"refused"*"uncommitted changes"* ]]
}

@test "join -n says the plan and changes nothing" {
  acme
  fleetrepo acme/operations/ops
  run "$TOOL" join acme/n1 -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"write acme/operations/ops's fleet/nodes/n1/node.yml"* ]]
  [[ "$output" == *"move ~/.config/anfs/machine.yml into acme/operations/ops's fleet/nodes/n1/machine.yml"* ]]
  [ ! -e "$OPS/fleet/nodes" ]
  [ -f "$MF" ] && [ ! -L "$MF" ]
}

@test "refused: a bad organisation or node (64), a link elsewhere" {
  run "$TOOL" join 'a cme/n1'
  [ "$status" -eq 64 ]
  run "$TOOL" join acme/N_1
  [ "$status" -eq 64 ]
  acme
  fleetrepo acme/operations/ops
  mv "$MF" "$T/elsewhere.yml"
  ln -s "$T/elsewhere.yml" "$MF"
  run "$TOOL" join acme/n1
  [ "$status" -eq 1 ]
  [[ "$output" == *"fleet adopts a file, not a link"* ]]
}

@test "anfs implode with the fleet joined: the machine as before anfs, the pushed entry kept" {
  acme
  fleetrepo acme/operations/ops
  "$TOOL" join acme/n1 --commit >/dev/null
  git -C "$OPS" push -q origin HEAD:main
  # implode's own tools: ppm a stub, never the real launchctl or systemctl
  local d="$T/distro" tools="$T/tools" t
  mkdir -p "$d/bin" "$d/lib" "$tools"
  ln -s "$ANFS_LIB" "$d/lib/anfs"
  ln -s "$ANFS" "$d/bin/anfs"
  printf '#!/bin/sh\necho "ppm $*" >> "%s/ppm.calls"\n' "$T" > "$d/bin/ppm"
  for t in launchctl systemctl; do printf '#!/bin/sh\necho "%s $*" >> "%s/svc.calls"\n' "$t" "$T" > "$tools/$t"; done
  chmod +x "$d/bin/ppm" "$tools"/*
  PATH="$tools:$PATH" ANFS_LIB="$d/lib/anfs" run "$d/bin/anfs" implode -y </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$MF" ] && [ ! -L "$MF" ]
  [ ! -e "$XDG_CONFIG_HOME/anfs" ]
  [ ! -e "$XDG_DATA_HOME/anfs" ]
  grep -q "ppm implode -y" "$T/ppm.calls"
  # the fleet keeps the node: its entry is in the repository that holds the fleet
  [ "$(git -C "$T/gh/acme/operations/ops" show main:fleet/nodes/n1/node.yml | yq -r '.host')" != "" ]
}

@test "settings: config list has fleet's own" {
  run "$TOOL" config list
  [ "$status" -eq 0 ]
  [[ "$output" != *ANFS_FLEET_REPOSITORY* ]]
  [[ "$output" == *ANFS_FLEET_GITHUB_API* ]]
  [[ "$output" != *ANFS_FLEET_SOURCE* ]]
}

# A secrets manager for anfs secret (ANFS_SECRETS_CMD, core's contract): each call's argv logged,
# "<machine> <argv>", in $T/secrets.log; exit FAKE_SECRET_RC (0). Never a real key or store
fake_secrets() {
  printf '#!/usr/bin/env bash\nprintf "%%s %%s\\n" "${HOME##*/}" "$*" >> "%s/secrets.log"\nexit "${FAKE_SECRET_RC:-0}"\n' "$T" > "$T/bin/fake-secret"
  chmod +x "$T/bin/fake-secret"
  export ANFS_SECRETS_CMD="$T/bin/fake-secret"
}

# The hub's half of the bus is another host's: a fake dvm, each call's argv in $T/dvm.log
fake_dvm() {
  printf '#!/usr/bin/env bash\nprintf "%%s %%s\\n" "${HOME##*/}" "$*" >> "%s/dvm.log"\nexit 0\n' "$T" > "$T/bin/dvm"
  chmod +x "$T/bin/dvm"
  [ "$(command -v dvm)" = "$T/bin/dvm" ]
}

@test "create: a fleet of one in the organisation's repository that holds instances; hub this node; its secrets" {
  acme
  oprepo acme/operations/ops
  fake_secrets
  ANFS_HOST=cherry run "$TOOL" create acme --commit
  [ "$status" -eq 0 ]
  # fleet.yml (its hub this node) and the entry, one commit in the repository, never pushed
  [ "$(yq -r '.hub' "$OPS/fleet/fleet.yml")" = cherry ]
  [ -f "$OPS/fleet/nodes/cherry/node.yml" ]
  [ "$(readlink "$MF")" = "$OPS/fleet/nodes/cherry/machine.yml" ]
  [ "$(git -C "$OPS" log -1 --format=%s)" = "fleet create acme/cherry" ]
  [ "$(git -C "$OPS" show --name-only --format= HEAD | sort | tr '\n' ' ')" = "fleet/fleet.yml fleet/nodes/cherry/machine.yml fleet/nodes/cherry/node.yml " ]
  [ "$(git -C "$T/gh/acme/operations/ops" log -1 --format=%s main)" = seed ]
  # this host's key and acme's secrets file, then this host a reader: each committed in acme's source
  [ "$(cat "$T/secrets.log")" = "one init acme --commit"$'\n'"one reader add acme --commit" ]
  # a fleet of one: its node, the hub, valid
  run "$TOOL" node list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == cherry$'\t'* ]]
  run "$TOOL" show --json
  [ "$(yq -p json -r '.hub + " " + .node + " " + (.nodes | tostring)' <<< "$output")" = "cherry cherry 1" ]
  run "$TOOL" node validate acme
  [ "$status" -eq 0 ]
  # again: this machine is in a fleet already
  run "$TOOL" create acme
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: this machine is node cherry of acme's fleet already" ]
}

@test "create with no repository that holds instances: 69 naming --url; --url makes one through wsm" {
  acme
  fake_secrets
  ANFS_HOST=cherry run "$TOOL" create acme
  [ "$status" -eq 69 ]
  [ "${lines[0]}" = "fleet: none of acme's repositories holds instances: --url names a new one's remote (you make it, private)" ]
  [ "${lines[1]}" = "next: fleet create acme --url <a private repository's address>" ]
  [ ! -L "$MF" ]
  local url="$T/gh/acme/acme-operations"
  # -n: the plan, nothing made
  ANFS_HOST=cherry run "$TOOL" create acme --url "$url" -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"make the space acme/operations when it is not there (wsm create acme/operations), and install it"* ]]
  [[ "$output" == *"make the repository acme/operations/acme-operations there, holding instances, origin $url"* ]]
  [[ "$output" == *"write acme/operations/acme-operations's fleet/fleet.yml: acme's fleet, its hub cherry"* ]]
  [ ! -e "$HOME/.wsm-spaces" ] && [ ! -e "$HOME/spaces/acme/operations" ] && [ ! -e "$T/secrets.log" ]
  ANFS_HOST=cherry run "$TOOL" create acme --url "$url" --commit
  [ "$status" -eq 0 ]
  # wsm made the space and the repository (committed in acme's source), installed it; nothing pushed
  grep -qx 'create acme/operations --commit' "$HOME/.wsm-log"
  grep -qx 'install acme/operations' "$HOME/.wsm-log"
  grep -qx "repo create acme/operations acme-operations --url $url --instances --commit" "$HOME/.wsm-log"
  local d="$HOME/spaces/acme/operations/acme-operations"
  [ "$(yq -r '.hub' "$d/fleet/fleet.yml")" = cherry ]
  [ "$(readlink "$MF")" = "$d/fleet/nodes/cherry/machine.yml" ]
  [ "$(git -C "$d" log -1 --format=%s)" = "fleet create acme/cherry" ]
  [ ! -d "$url" ]
  # the organisation has a fleet now: refused, join it
  "$TOOL" leave
  run "$TOOL" create acme/other --url "$T/gh/acme/x"
  [ "$status" -eq 73 ]
}

@test "create: refused (73) when the organisation has a fleet; join it" {
  acme
  fleetrepo acme/operations/ops
  entry "$OPS" n1
  run "$TOOL" create acme/n2
  [ "$status" -eq 73 ]
  [ "${lines[0]}" = "fleet: acme has a fleet already (1 nodes, in acme/operations/ops): join it" ]
  [ "${lines[1]}" = "next: fleet join acme" ]
  [ ! -L "$MF" ]
  # several that hold instances, none with fleet/: name one
  oprepo acme/eu/ops
  rm -rf "$OPS/fleet"
  run "$TOOL" create acme/n2
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "fleet: acme has 2 repositories that hold instances (acme/operations/ops acme/eu/ops): name the fleet's" ]
}

@test "a second machine joins: its entry, a reader of the secrets, the hub's steps; --invite is its bus half" {
  acme
  oprepo acme/operations/ops
  fake_secrets
  fake_dvm
  ANFS_HOST=cherry "$TOOL" create acme --commit >/dev/null 2>&1
  git -C "$OPS" push -q origin HEAD:main
  # this Mac: acme, its operations space installed (the fleet's repository cloned), then the join
  machine two
  acme
  oprepo acme/operations/ops
  ANFS_HOST=mbp2 run "$TOOL" join acme --commit
  [ "$status" -eq 0 ]
  [ "$(git -C "$OPS" log -1 --format=%s)" = "fleet join acme/mbp2" ]
  [ "$(git -C "$T/gh/acme/operations/ops" log -1 --format=%s main)" = "fleet create acme/cherry" ]
  grep -qx 'two init acme --commit' "$T/secrets.log"
  grep -qx 'two reader add acme --commit' "$T/secrets.log"
  # the bus: the hub's invitation, said; nothing reached the hub
  [[ "$output" == *"the bus: on cherry, dvm invite mbp2 --owner acme --spaces acme; then here fleet join acme --invite <code>; then on cherry, dvm approve mbp2"* ]]
  [ ! -e "$T/dvm.log" ]
  # joined already, with the invitation: the secrets again (no change) and the bus's join, not pushed
  ANFS_HOST=mbp2 run "$TOOL" join acme --invite acme/mbp2/5f0c
  [ "$status" -eq 0 ]
  [ "$(cat "$T/dvm.log")" = "two join acme/mbp2/5f0c --no-push" ]
  [[ "$output" == *"then on cherry, dvm approve mbp2"* ]]
  git -C "$OPS" push -q origin HEAD:main
  # both machines see both nodes
  run "$TOOL" node list
  [ "$(cut -f1 <<< "$output" | paste -sd, -)" = cherry,mbp2 ]
  machine one
  "$TOOL" pull >/dev/null 2>&1
  run "$TOOL" node list --json
  [ "$(yq -p json -r '[.[] | .node + ":" + (.this | tostring)] | join(",")' <<< "$output")" = "cherry:true,mbp2:false" ]
}

@test "join: a host its secrets cannot take (a reader must add it) fails the join's last step, said" {
  acme
  fleetrepo acme/operations/ops
  fake_secrets
  FAKE_SECRET_RC=77 run "$TOOL" join acme/n1
  [ "$status" -eq 1 ]
  [ -L "$MF" ]
  [[ "$output" == *"this host is not a reader of acme's secrets (exit 77, said above): a host that reads them adds it (anfs secret reader add acme <this host's public key> --name n1 --commit)"* ]]
}

# anfs setup's fleet step (install.sh's onboard_fleet), as ppm __onboard runs it: the package's
# install.sh sourced with the onboarding contract's functions (lib/ppm/onboard.sh) stood in for,
# the real fleet on PATH. Your organisation is ppm_user_repo's (OB_ORG: acme, none when empty), your
# repo's address OB_URL; a question's answer OB_OPT_<name> (- for none: its default then);
# what the step said in OB_DETAIL, OB_STATE, OB_NEXT
step() {
  ln -sf "$TOOL" "$T/bin/fleet"
  [ "$(command -v fleet)" = "$T/bin/fleet" ]
  OB_DETAIL="" OB_STATE="" OB_NEXT="" OB_ASKED=""
  ppm_user_repo() { [[ -n "${OB_ORG-acme}" ]] && echo "${OB_ORG-acme}/anfs"; }
  onboard_user_repo_url() { echo "${OB_URL:-git@github.com:acme/.anfs.git}"; }
  onboard_detail() { OB_DETAIL="$*"; }
  onboard_state() { OB_STATE="$1"; }
  onboard_next() { OB_NEXT="$*"; }
  onboard_propose() { return 0; }
  onboard_opt() { local v="OB_OPT_${1//-/_}"; echo "${!v:-}"; }
  onboard_ask() { OB_ASKED="$1 [$3]"; REPLY=$(onboard_opt "$1"); [[ -n "$REPLY" ]] || REPLY="${3:-}"; }
  # shellcheck source=/dev/null
  source "$PKG/install.sh"
  "$@"
}

@test "setup's fleet step: the first setup makes the organisation's fleet, this computer its first member" {
  acme
  oprepo acme/operations/ops
  fake_secrets
  # nothing to do without an organisation of your own
  OB_ORG="" step onboard_fleet_detect
  [ "$OB_STATE" = n/a ]
  # to do, then done: the fleet of one, committed, never pushed; nothing asked
  ANFS_HOST=cherry step onboard_fleet_detect || true
  [ "$OB_DETAIL" = "this computer is in none of acme's fleet yet" ]
  ANFS_HOST=cherry step onboard_fleet
  [ -z "$OB_ASKED" ]
  [ "$OB_DETAIL" = "this computer is the first of acme's fleet (committed, not pushed)" ]
  [ "$OB_NEXT" = "wsm repo push acme/operations/ops && anfs source push acme/anfs" ]
  [ "$(yq -r '.hub' "$OPS/fleet/fleet.yml")" = cherry ]
  [ "$(git -C "$OPS" log -1 --format=%s)" = "fleet create acme/cherry" ]
  grep -qx 'one init acme --commit' "$T/secrets.log"
  ANFS_HOST=cherry step onboard_fleet_detect
  [ "$OB_DETAIL" = "this computer is cherry in acme's fleet" ]
}

@test "setup's fleet step: none of the organisation's repositories can keep it: asked where, once" {
  acme
  fake_secrets
  # the suggestion: beside your own repo; an answer given is taken (here a local bare repository)
  OB_OPT_fleet_remote="$T/gh/acme/acme-operations" ANFS_HOST=cherry step onboard_fleet
  [ "$OB_ASKED" = "fleet-remote [git@github.com:acme/acme-operations.git]" ]
  [ "$OB_DETAIL" = "this computer is the first of acme's fleet (committed, not pushed)" ]
  [[ "$OB_NEXT" == "make the private repository $T/gh/acme/acme-operations; then wsm repo cd acme/operations/acme-operations and git push -u origin main"* ]]
  grep -qx "repo create acme/operations acme-operations --url $T/gh/acme/acme-operations --instances --commit" "$HOME/.wsm-log"
  [ -L "$MF" ]
}

@test "setup's fleet step fails setup when it cannot finish: no address to keep the records at" {
  acme
  fake_secrets
  # your repo is on this computer only: nothing to suggest, nothing answered
  OB_URL=/local/acme ANFS_HOST=cherry run step onboard_fleet
  [ "$status" -eq 1 ]
  [ ! -L "$MF" ]
}

@test "setup's fleet step on a second machine: the organisation's fleet exists, this computer joins it" {
  acme
  oprepo acme/operations/ops
  fake_secrets
  ANFS_HOST=cherry "$TOOL" create acme --commit >/dev/null 2>&1
  git -C "$OPS" push -q origin HEAD:main
  machine two
  acme
  oprepo acme/operations/ops
  ANFS_HOST=mbp2 step onboard_fleet
  [ "$OB_DETAIL" = "this computer joined acme's fleet (committed, not pushed)" ]
  [ "$(git -C "$OPS" log -1 --format=%s)" = "fleet join acme/mbp2" ]
  [ ! -f "$OPS/fleet/nodes/mbp2/fleet.yml" ]
  [ "$(yq -r '.hub' "$OPS/fleet/fleet.yml")" = cherry ]
  grep -qx 'two reader add acme --commit' "$T/secrets.log"
}
