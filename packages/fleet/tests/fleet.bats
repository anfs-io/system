#!/usr/bin/env bats
# fleet: join, leave, show, path, node list|show and the help, run as a person runs them, in a
# temp HOME with every XDG directory inside it (anfs-e1qgw). A fleet is its organisation's
# sources: acme's default source (.anfs, public) and acme/private (.anfs-private), bare repos
# under a directory that stands for GitHub (ANFS_GITHUB, file://), cloned by the real anfs
# (anfs organization create); whether a repository is public is GitHub's API, a directory of
# answers here (ANFS_FLEET_GITHUB_API, file://). Nothing reaches the network. anfs's libraries: this
# checkout's distro/lib/anfs (ANFS_TEST_LIB's when set), given to the tool as ANFS_LIB.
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
  # acme: its .anfs public, declaring its private source; .anfs-private private
  remote acme .anfs 'organization.yml' $'name: acme\nsources:\n  anfs: {origin: .anfs}\n  private: {origin: .anfs-private}'
  remote acme .anfs-private README.md 'acme private'
  visibility acme .anfs false
  visibility acme .anfs-private true
  machine one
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
  PUB="$XDG_DATA_HOME/anfs/sources/acme/anfs"
  PRIV="$XDG_DATA_HOME/anfs/sources/acme/private"
}

# remote <owner> <repo> [<path> <content>]...: a bare repo at GitHub's place, one commit of the files
remote() {
  local bare="$T/gh/$1/$2" w="$T/w-$1-$2"
  shift 2
  git init -q --bare --initial-branch=main "$bare"
  (( $# )) || return 0
  git init -q --initial-branch=main "$w"
  while (( $# )); do mkdir -p "$(dirname "$w/$1")"; printf '%s\n' "$2" > "$w/$1"; shift 2; done
  git -C "$w" add -A && git -C "$w" commit -qm seed && git -C "$w" push -q "$bare" main
  rm -rf "$w"
}

# visibility <owner> <repo> true|false: GitHub's answer for it (none: unreachable)
visibility() { mkdir -p "$T/api/repos/$1"; printf '{"name": "%s", "private": %s}\n' "$2" "$3" > "$T/api/repos/$1/$2"; }

# acme on this machine, its sources cloned; then this machine's machine.yml has one organisation
acme() { "$ANFS" organization create acme </dev/null >/dev/null; }

# A node's entry committed and pushed in a source's clone (as another machine's join leaves it)
entry() {
  local dir="$1" node="$2"
  mkdir -p "$dir/nodes/$node"
  printf 'host: %s\nos: linux\narch: amd64\njoined: 2026-12-01\n' "$node" > "$dir/nodes/$node/node.yml"
  printf 'organizations:\n  acme: {}\n' > "$dir/nodes/$node/machine.yml"
  git -C "$dir" add nodes && git -C "$dir" commit -qm "node $node" && git -C "$dir" push -q origin HEAD:main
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
  [[ "$output" == *"--source"* ]]
  [[ "$output" != *owner* ]]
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

@test "join into a public source: said and asked first; nothing written until it is confirmed" {
  acme
  cp "$MF" "$T/before.yml"
  # no terminal, no -y: nobody to ask
  run "$TOOL" join acme/n1
  [ "$status" -eq 77 ]
  [[ "$output" == *"acme/anfs is a public repository (acme/.anfs): this node's entry"*"readable by anyone"* ]]
  [[ "$output" == *"pass -y"* ]]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  cmp -s "$MF" "$T/before.yml"
  [ ! -e "$PUB/nodes" ]
  # -y: said as a warning, then written
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == *"warning:"*"acme/anfs is a public repository"* ]]
  [[ "${lines[-1]}" == "next: commit it in ~/.local/share/anfs/sources/acme/anfs (--commit does it)" ]]
  [ -L "$MF" ]
  [ "$(readlink "$MF")" = "$PUB/nodes/n1/machine.yml" ]
  cmp -s "$PUB/nodes/n1/machine.yml" "$T/before.yml"
  [ "$(yq -r '.os' "$PUB/nodes/n1/node.yml")" = "$(uname -s | sed 's/Darwin/macos/; s/Linux/linux/')" ]
  [ "$(yq -r '.joined' "$PUB/nodes/n1/node.yml")" = "$(date +%Y-%m-%d)" ]
  [[ "$(yq -r '.arch' "$PUB/nodes/n1/node.yml")" =~ ^(arm64|amd64)$ ]]
  [ ! -e "$PUB/fleet.yml" ]
  # anfs reads its organisations through the link
  run "$ANFS" organization list </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *acme* ]]
}

@test "join --source private (or ANFS_FLEET_SOURCE): a private repository, nothing asked" {
  acme
  run "$TOOL" join acme/n1 --source private
  [ "$status" -eq 0 ]
  [[ "$output" != *warning* ]]
  [ "$(readlink "$MF")" = "$PRIV/nodes/n1/machine.yml" ]
  [ ! -e "$PUB/nodes" ]
  "$TOOL" leave
  rm -rf "$PRIV/nodes"
  ANFS_FLEET_SOURCE=private run "$TOOL" join acme/n1
  [ "$status" -eq 0 ]
  [ "$(readlink "$MF")" = "$PRIV/nodes/n1/machine.yml" ]
  run "$TOOL" show --json
  [ "$(yq -p json -r '.fleet + " " + .source + " " + .node + " " + (.nodes | tostring)' <<< "$output")" = "acme acme/private n1 1" ]
  [ "$(yq -p json -r '.origin' <<< "$output")" = "$ANFS_GITHUB/acme/.anfs-private" ]
  run "$TOOL" path
  [ "$output" = "$PRIV" ]
  run "$TOOL" cd
  [ "$status" -eq 69 ]
  [[ "$output" == *'fleet cd needs the shell function: open a new shell (zsh: zsrc), or: cd "$(fleet path)"'* ]]
}

@test "join: a repository GitHub does not answer for is asked about too" {
  acme
  rm "$T/api/repos/acme/.anfs-private"
  run "$TOOL" join acme/n1 --source private
  [ "$status" -eq 77 ]
  [[ "$output" == *"could not tell whether acme/private (acme/.anfs-private) is public"* ]]
  run "$TOOL" join acme/n1 --source private -y
  [ "$status" -eq 0 ]
  [ -L "$MF" ]
}

@test "join --commit: one commit of the entry in its source's clone, never pushed" {
  acme
  run "$TOOL" join acme/n1 --source private --commit
  [ "$status" -eq 0 ]
  [[ "$output" == "committed "*" in ~/.local/share/anfs/sources/acme/private" ]]
  [ "$(git -C "$PRIV" log -1 --format=%s)" = "fleet join acme/n1" ]
  [ "$(git -C "$PRIV" show --name-only --format= HEAD | sort | tr '\n' ' ')" = "nodes/n1/machine.yml nodes/n1/node.yml " ]
  [ "$(git -C "$T/gh/acme/.anfs-private" log -1 --format=%s main)" = seed ]
  [ -z "$(git -C "$PRIV" status --porcelain)" ]
}

@test "anfs's own commands write the entry through the link" {
  acme
  "$TOOL" join acme/n1 --source private
  run "$ANFS" organization update acme priority=3 </dev/null
  [ "$status" -eq 0 ]
  [ -L "$MF" ]
  [ "$(yq -r '.organizations.acme.priority' "$PRIV/nodes/n1/machine.yml")" = 3 ]
}

@test "a node in two of the organisation's sources is an error naming both, never a first-wins" {
  acme
  entry "$PUB" n1
  entry "$PRIV" n1
  entry "$PRIV" n2
  run "$TOOL" node list acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"node n1 is in more than one of acme's sources (acme/anfs, acme/private)"* ]]
  [[ "$output" != *n2$'\t'* ]]
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 1 ]
  [[ "${lines[0]}" == "fleet: node n1 is in more than one of acme's sources (acme/anfs, acme/private)"* ]]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  run "$TOOL" node show acme/n1
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/anfs, acme/private"* ]]
  # another node of the same fleet is fine
  run "$TOOL" node show acme/n2
  [ "$status" -eq 0 ]
  [[ "$output" == *"Source: acme/private"* ]]
}

@test "a node without the private source: a partial view, and fleet says what it cannot see" {
  # the private source named in machine.yml only (its name stays private too)
  remote acme .anfs-hidden README.md 'acme hidden'
  visibility acme .anfs-hidden true
  acme
  "$ANFS" source create acme/hidden .anfs-hidden </dev/null >/dev/null
  "$ANFS" source pull acme/hidden </dev/null >/dev/null 2>&1 || true
  local hidden="$XDG_DATA_HOME/anfs/sources/acme/hidden"
  [ -d "$hidden/.git" ]
  "$TOOL" join acme/n1 --source hidden --commit >/dev/null
  git -C "$hidden" push -q origin HEAD:main
  # machine two has acme, not acme/hidden; acme/private is declared but not cloned here
  machine two
  acme
  "$ANFS" source update acme/private clone=false </dev/null >/dev/null
  rm -rf "$PRIV"
  run "$TOOL" node list acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/private is not on this machine: the nodes in it are not seen"* ]]
  [[ "$output" != *n1$'\t'* ]]
  "$ANFS" source update acme/private clone=true </dev/null >/dev/null
  "$ANFS" source pull acme/private </dev/null >/dev/null 2>&1 || true
  run "$TOOL" node list acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"none of acme's sources on this machine holds nodes/"* ]]
  run "$TOOL" node show acme/n1
  [ "$status" -eq 1 ]
  [[ "$output" == *"node 'n1' is not in acme's fleet"* ]]
  # machine one sees its node
  machine one
  run "$TOOL" node list
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == n1$'\t'*$'\tacme/hidden' ]]
  run "$TOOL" node list --json
  [ "$(yq -p json -r '.[0].node + " " + .[0].source + " " + (.[0].this | tostring)' <<< "$output")" = "n1 acme/hidden true" ]
}

@test "join again: the same node is no change; another node or fleet is refused until leave" {
  acme
  "$TOOL" join acme/n1 --source private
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
  cp "$MF" "$T/before.yml"
  "$TOOL" join acme/n1 --source private
  run "$TOOL" leave -n
  [ "$status" -eq 0 ]
  [ -L "$MF" ]
  run "$TOOL" leave
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  cmp -s "$MF" "$T/before.yml"
  [ -f "$PRIV/nodes/n1/machine.yml" ]
  run "$TOOL" show
  [ "$status" -eq 1 ]
  run "$ANFS" organization list </dev/null
  [[ "$output" == *acme* ]]
}

@test "leave when the entry is gone: what join kept aside, else no organisations" {
  acme
  entry "$PRIV" n1
  printf 'organizations:\n  acme: {priority: 9}\n' > "$MF"
  "$TOOL" join acme/n1 -y
  [ -f "$MF.before-fleet" ]
  rm -rf "$PRIV/nodes/n1"
  run "$TOOL" leave
  [ "$status" -eq 0 ]
  [ ! -L "$MF" ]
  [ "$(yq -r '.organizations.acme.priority' "$MF")" = 9 ]
  [ ! -e "$MF.before-fleet" ]
}

@test "a second machine: its own entry in the same fleet; node list has both, this one marked" {
  acme
  "$TOOL" join acme/n1 --source private --commit
  git -C "$PRIV" push -q origin HEAD:main
  machine two
  acme
  run "$TOOL" join acme/n2 --source private --commit
  [ "$status" -eq 0 ]
  run "$TOOL" node list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == n1$'\t'* ]]
  [[ "${lines[1]}" == n2$'\t'* ]]
  run "$TOOL" node list --json
  [ "$(yq -p json -r '[.[] | select(.this) | .node] | join(",")' <<< "$output")" = n2 ]
  [ "$(yq -p json -r '[.[] | .source] | unique | join(",")' <<< "$output")" = acme/private ]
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

@test "a rebuilt node: its entry wins, in its source; a differing local machine.yml is kept aside, asked first" {
  acme
  entry "$PRIV" n1
  "$ANFS" organization update acme priority=5 </dev/null >/dev/null
  # no terminal, no -y: nobody to ask (the entry is in acme/private: not asked about public)
  run "$TOOL" join acme/n1
  [ "$status" -eq 77 ]
  [[ "$output" == *"kept as machine.yml.before-fleet"* ]]
  [ -f "$MF" ] && [ ! -L "$MF" ]
  run "$TOOL" join acme/n1 -y
  [ "$status" -eq 0 ]
  [ "$(readlink "$MF")" = "$PRIV/nodes/n1/machine.yml" ]
  [ "$(yq -r '.organizations.acme.priority' "$MF.before-fleet")" = 5 ]
  [ -z "$(git -C "$PRIV" status --porcelain)" ]
  # an entry elsewhere than --source asks for: it stays where it is
  "$TOOL" leave
  run "$TOOL" join acme/n1 --source anfs -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"node n1's entry is in acme/private already"* ]]
  [ "$(readlink "$MF")" = "$PRIV/nodes/n1/machine.yml" ]
}

@test "join -n says the plan and changes nothing" {
  acme
  run "$TOOL" join acme/n1 -n
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "ask first: acme/anfs is public (acme/.anfs)" ]]
  [[ "$output" == *"move ~/.config/anfs/machine.yml into acme/anfs's nodes/n1/machine.yml"* ]]
  [ ! -e "$PUB/nodes" ]
  [ -f "$MF" ] && [ ! -L "$MF" ]
}

@test "refused: a bad organisation or node (64), a source not on this machine, a link elsewhere" {
  run "$TOOL" join 'a cme/n1'
  [ "$status" -eq 64 ]
  run "$TOOL" join acme/N_1
  [ "$status" -eq 64 ]
  acme
  run "$TOOL" join acme/n1 --source nope
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "fleet: acme/nope is not a source of acme on this machine" ]
  mv "$MF" "$T/elsewhere.yml"
  ln -s "$T/elsewhere.yml" "$MF"
  run "$TOOL" join acme/n1 --source private
  [ "$status" -eq 1 ]
  [[ "$output" == *"fleet adopts a file, not a link"* ]]
}

@test "nodes is a kind: anfs catalog counts a fleet's nodes" {
  acme
  entry "$PRIV" n1
  # the kind fleet's package declares, as ppm's installed packages' declarations would be
  local cache="$XDG_STATE_HOME/anfs/kinds/declared"
  mkdir -p "${cache%/*}"
  (
    source "$ANFS_LIB/kinds.sh"
    P=fleet yq -r '(.meta.kinds // []) as $v | strenv(P) as $p | '"$_ANFS_KINDS_EXPR" "$PKG/package.yml" |
      sed -E "s| -- | package=anfs/fleet -- |; / package=/!s|\$| package=anfs/fleet|"
  ) >> "$cache"
  run "$ANFS" catalog list nodes </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *acme/n1* ]]
}

@test "anfs implode with the fleet joined: the machine as before anfs, the pushed entry kept" {
  acme
  "$TOOL" join acme/n1 --source private --commit >/dev/null
  git -C "$PRIV" push -q origin HEAD:main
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
  # the fleet keeps the node: its entry is in the organisation's repository
  [ "$(git -C "$T/gh/acme/.anfs-private" show main:nodes/n1/node.yml | yq -r '.host')" != "" ]
}

@test "settings: config list has fleet's own" {
  run "$TOOL" config list
  [ "$status" -eq 0 ]
  [[ "$output" == *ANFS_FLEET_SOURCE* ]]
  [[ "$output" == *ANFS_FLEET_GITHUB_API* ]]
}
