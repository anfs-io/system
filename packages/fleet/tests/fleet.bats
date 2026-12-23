#!/usr/bin/env bats
# fleet: join, leave, show, path, node list|show and the help, run as a person runs them, in a
# temp HOME with every XDG directory inside it; a fleet's origin is a bare repo in the test's
# directory, never GitHub. anfs's libraries: this checkout's distro/lib/anfs (ANFS_TEST_LIB's when
# set), given to the tool as ANFS_LIB.
#   bats tests/fleet.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)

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
  # nothing of the caller's: its settings, its directories, its colour, an agent harness's
  unset $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done) "${!FLEET_@}" "${!ANFS_@}" "${!GIT_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR
  export ANFS_LIB="$lib" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80
  export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  machine one
  ORIGIN="$T/origin.git"
  git init -q --bare "$ORIGIN"
}

# A machine: its own HOME, every XDG directory in it (a second one is another machine)
machine() {
  export HOME="$T/$1"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export XDG_RUNTIME_DIR="$T/run-$1"
  mkdir -p "$XDG_CONFIG_HOME/fleet" "$XDG_CONFIG_HOME/anfs"
  [[ -e "$XDG_CONFIG_HOME/fleet/fleet.env" ]] || ln -s "$PKG/home/.config/fleet/fleet.env" "$XDG_CONFIG_HOME/fleet/fleet.env"
  MF="$XDG_CONFIG_HOME/anfs/machine.yml"
  CLONE="$XDG_DATA_HOME/fleet/acme"
}

# This machine's machine.yml: one organisation
machine_yml() { printf 'organizations:\n  %s: {priority: 1}\n' "${1:-acme}" > "$MF"; }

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
  [[ "$output" == *"--origin"* ]]
}

@test "an unknown command is a short error with next:, never the help" {
  run "$TOOL" frobnicate
  [ "$status" -eq 64 ]
  (( ${#lines[@]} <= 3 ))
  [ "${lines[-1]}" = "next: fleet -h" ]
}

@test "before a join: every read says this machine is in no fleet, and how to join" {
  local c
  for c in show path "node list" "node show"; do
    run "$TOOL" $c
    [ "$status" -eq 1 ]
    [ "${lines[0]}" = "fleet: this machine is in no fleet" ]
    [ "${lines[1]}" = "next: fleet join <owner>" ]
  done
  run "$TOOL" leave
  [ "$status" -eq 1 ]
}

@test "join: an empty repo becomes a fleet; machine.yml moves into the node's entry and is linked back" {
  machine_yml
  run "$TOOL" join acme/n1 --origin "$ORIGIN"
  [ "$status" -eq 0 ]
  [[ "$output" == "next: commit it in ~/.local/share/fleet/acme (--commit does it)" ]]
  [ -L "$MF" ]
  [ "$(readlink "$MF")" = "$(cd -P "$CLONE" && pwd -P)/nodes/n1/machine.yml" ]
  [ "$(yq -r '.organizations.acme.priority' "$CLONE/nodes/n1/machine.yml")" = 1 ]
  [ "$(yq -r '.owner' "$CLONE/fleet.yml")" = acme ]
  [ "$(yq -r '.os' "$CLONE/nodes/n1/node.yml")" = "$(uname -s | sed 's/Darwin/macos/; s/Linux/linux/')" ]
  [ "$(yq -r '.joined' "$CLONE/nodes/n1/node.yml")" = "$(date +%Y-%m-%d)" ]
  [[ "$(yq -r '.arch' "$CLONE/nodes/n1/node.yml")" =~ ^(arm64|amd64)$ ]]
  [ -n "$(yq -r '.host' "$CLONE/nodes/n1/node.yml")" ]
  # nothing committed without --commit
  run git -C "$CLONE" rev-parse -q --verify HEAD
  [ "$status" -ne 0 ]
}

@test "join --commit: one commit of the paths it wrote, never pushed" {
  machine_yml
  run "$TOOL" join acme/n1 --origin "$ORIGIN" --commit
  [ "$status" -eq 0 ]
  [[ "$output" == "committed "*" in ~/.local/share/fleet/acme" ]]
  [ "$(git -C "$CLONE" log --format=%s)" = "fleet join acme/n1" ]
  [ "$(git -C "$CLONE" show --name-only --format= HEAD | sort | tr '\n' ' ')" = "fleet.yml nodes/n1/machine.yml nodes/n1/node.yml " ]
  [ -z "$(git -C "$ORIGIN" for-each-ref)" ]
  [ -z "$(git -C "$CLONE" status --porcelain)" ]
}

@test "join with no machine.yml: the entry's has no organisations; the node defaults to the host name" {
  run "$TOOL" join acme --origin "$ORIGIN" -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"this machine has none"* ]]
  [[ "$output" != *"move "* ]]
  run "$TOOL" join acme --origin "$ORIGIN"
  [ "$status" -eq 0 ]
  local node
  node=$(hostname -s | tr 'A-Z' 'a-z' | sed 's/[^a-z0-9-]/-/g; s/^-*//')
  [ -L "$MF" ]
  [ "$(yq -r '.organizations | length' "$CLONE/nodes/$node/machine.yml")" = 0 ]
  run "$TOOL" node show --json
  [ "$(yq -p json -r '.node' <<< "$output")" = "$node" ]
}

@test "anfs's own commands write the fleet's copy through the link" {
  machine_yml
  "$TOOL" join acme/n1 --origin "$ORIGIN"
  local anfs="${ANFS_LIB%/lib/anfs}/bin/anfs"
  [ -x "$anfs" ] || { echo "no anfs beside the library ($anfs)" >&2; return 1; }
  ANFS_MACHINE_DEFAULT=/dev/null run "$anfs" organization set acme priority 3
  [ "$status" -eq 0 ]
  [ -L "$MF" ]
  [ "$(yq -r '.organizations.acme.priority' "$CLONE/nodes/n1/machine.yml")" = 3 ]
}

@test "join again: the same node is no change; another node or fleet is refused until leave" {
  machine_yml
  "$TOOL" join acme/n1 --origin "$ORIGIN"
  run "$TOOL" join acme/n1
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run "$TOOL" join acme/n2
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: this machine is node n1 of acme's fleet: leave it first" ]
  [ "${lines[1]}" = "next: fleet leave" ]
  run "$TOOL" join other/n1 --origin "$ORIGIN"
  [ "$status" -eq 1 ]
}

@test "leave: machine.yml a file again, with the entry's content; the entry stays" {
  machine_yml
  "$TOOL" join acme/n1 --origin "$ORIGIN"
  run "$TOOL" leave -n
  [ "$status" -eq 0 ]
  [ -L "$MF" ]
  run "$TOOL" leave
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  [ "$(yq -r '.organizations.acme.priority' "$MF")" = 1 ]
  [ -f "$CLONE/nodes/n1/machine.yml" ]
  run "$TOOL" show
  [ "$status" -eq 1 ]
}

@test "a second machine: its own entry in the same fleet; node list has both, this one marked" {
  machine_yml
  "$TOOL" join acme/n1 --origin "$ORIGIN" --commit
  git -C "$CLONE" push -q origin HEAD
  machine two
  machine_yml other
  run "$TOOL" join acme/n2 --origin "$ORIGIN" --commit
  [ "$status" -eq 0 ]
  run "$TOOL" node list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == n1$'\t'* ]]
  [[ "${lines[1]}" == n2$'\t'* ]]
  run "$TOOL" node list --json
  [ "$(yq -p json -r '[.[] | select(.this) | .node] | join(",")' <<< "$output")" = n2 ]
  run "$TOOL" node show n1
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: n1" ]
  [[ "$output" == *$'Organizations:\n  - acme'* ]]
  run "$TOOL" show --json
  [ "$(yq -p json -r '.fleet + " " + .node + " " + (.nodes | tostring)' <<< "$output")" = "acme n2 2" ]
  [ "$(yq -p json -r '.origin' <<< "$output")" = "$ORIGIN" ]
  run "$TOOL" path
  [ "$output" = "$(cd -P "$CLONE" && pwd -P)" ]
  run "$TOOL" node show nope
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: node 'nope' is not in acme's fleet" ]
  [ "${lines[1]}" = "next: fleet node list" ]
}

@test "a rebuilt node: its entry wins; a differing local machine.yml is kept aside, asked first" {
  machine_yml
  "$TOOL" join acme/n1 --origin "$ORIGIN" --commit
  git -C "$CLONE" push -q origin HEAD
  machine again
  machine_yml other
  # no terminal, no -y: nobody to ask
  run "$TOOL" join acme/n1 --origin "$ORIGIN"
  [ "$status" -eq 77 ]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  run "$TOOL" join acme/n1 --origin "$ORIGIN" -y
  [ "$status" -eq 0 ]
  [ -L "$MF" ]
  [ "$(yq -r '.organizations | keys | .[0]' "$MF")" = acme ]
  [ "$(yq -r '.organizations | keys | .[0]' "$MF.before-fleet")" = other ]
  # the entry's own files untouched: nothing to commit
  [ -z "$(git -C "$CLONE" status --porcelain)" ]
}

@test "a rebuilt node with the same machine.yml: linked, nothing asked, nothing kept" {
  machine_yml
  "$TOOL" join acme/n1 --origin "$ORIGIN" --commit
  git -C "$CLONE" push -q origin HEAD
  machine again
  machine_yml
  run "$TOOL" join acme/n1 --origin "$ORIGIN"
  [ "$status" -eq 0 ]
  [ -L "$MF" ]
  [ ! -e "$MF.before-fleet" ]
}

@test "join -n says the plan and changes nothing" {
  machine_yml
  run "$TOOL" join acme/n1 --origin "$ORIGIN" -n
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "clone $ORIGIN into ~/.local/share/fleet/acme" ]]
  [ ! -e "$CLONE" ]
  [ -f "$MF" ] && [ ! -L "$MF" ]
}

@test "refused: a bad owner or node (64), a missing --origin directory (69), another owner's fleet, a link" {
  run "$TOOL" join Acme_x/n1
  [ "$status" -eq 64 ]
  run "$TOOL" join acme/N_1
  [ "$status" -eq 64 ]
  run "$TOOL" join acme/n1 --origin "$T/nope"
  [ "$status" -eq 69 ]
  # a clone of another origin
  machine_yml
  "$TOOL" join acme/n1 --origin "$ORIGIN"
  "$TOOL" leave
  git init -q --bare "$T/other.git"
  run "$TOOL" join acme/n1 --origin "$T/other.git"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is a clone of"* ]]
  # machine.yml a link somewhere else
  mv "$MF" "$T/elsewhere.yml"
  ln -s "$T/elsewhere.yml" "$MF"
  run "$TOOL" join acme/n1
  [ "$status" -eq 1 ]
  [[ "$output" == *"fleet adopts a file, not a link"* ]]
}

@test "a repo that is another owner's fleet is refused" {
  machine_yml
  git clone -q "$ORIGIN" "$T/w" 2>/dev/null
  printf 'owner: someone\n' > "$T/w/fleet.yml"
  git -C "$T/w" add fleet.yml && git -C "$T/w" commit -qm init && git -C "$T/w" push -q origin HEAD
  run "$TOOL" join acme/n1 --origin "$ORIGIN"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is someone's fleet, not acme's"* ]]
  [ -f "$MF" ] && [ ! -L "$MF" ]
}

@test "settings: config list works with none of fleet's own" {
  run "$TOOL" config list
  [ "$status" -eq 0 ]
}
