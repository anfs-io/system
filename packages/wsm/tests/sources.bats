#!/usr/bin/env bats
# A repositories entry with source: <id> (anfs-mtsyn; <org>, or <org>/<label>): the repository is
# that anfs source, its clone where anfs keeps the sources (sources/<org>/anfs, sources/<org>/<label>),
# and the space gets a link at the entry's path to it (by default the id's last segment). A source no list has is added and cloned from the entry's url first; a
# re-install changes nothing; remove takes the link, never the clone; anything else at the path is
# refused and never moved. links: went with it (an error naming what to do instead).
# Run: bats packages/wsm/tests/sources.bats

load helper
bats_require_minimum_version 1.5.0
setup() {
  wsm_setup
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  SRCS="$HOME/.local/share/anfs/sources"
  H="$SPACES/acme/tech"
  # the organisation acme (its default source: the spaces) and its source acme/lib (a git
  # checkout), local directories in the machine's list
  mkdir -p "$T/srcs/acme/spaces" "$T/srcs/lib" "$HOME/.config/anfs" "$SRCS/acme"
  git -C "$T/srcs/lib" init -q -b main
  echo lib > "$T/srcs/lib/README"
  git -C "$T/srcs/lib" add -A && git -C "$T/srcs/lib" commit -q -m lib
  printf 'organizations:\n  acme:\n    resolve: auto\n    sources:\n      anfs: {origin: "%s"}\n      lib: {origin: "%s"}\n' "$T/srcs/acme" "$T/srcs/lib" > "$HOME/.config/anfs/machine.yml"
  ln -s "$T/srcs/acme" "$SRCS/acme/anfs"
  ln -s "$T/srcs/lib" "$SRCS/acme/lib"
  LIB="$SRCS/acme/lib"
}

# <link> is an absolute link to <dir> (as written: the sources' path, not where it resolves)
points() { [[ -L "$1" && "$(readlink "$1")" == "$2" ]]; }

@test "a source: entry is linked at its path (the id's last segment by default), absolute, to the source; re-install changes nothing" {
  space_def acme tech <<'EOF2'
repositories:
  - {source: acme/lib}
  - {source: acme/lib, path: deps/lib2}
  - {source: acme, path: top}
EOF2
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"linked lib -> "* ]]
  points "$H/lib" "$LIB"
  points "$H/deps/lib2" "$LIB"
  points "$H/top" "$SRCS/acme/anfs"
  [ "$(cat "$H/lib/README")" = lib ]
  # the clone stays where it is: nothing was cloned into the space
  [ ! -e "$T/srcs/lib/spaces" ]
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"present lib"* && "$output" != *"linked lib"* ]]
  run wsm ls acme/tech
  [[ "$output" == *$'\tok\t'* ]]
  # ls --json's sources: how the other tools find them (agm's guard), by path
  run --separate-stderr wsm ls --json acme/tech
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[0].sources | to_entries | map(.key + "=" + .value.source + "," + .value.name + "," + .value.dir + "," + .value.status) | join(" ")' <<< "$output")" = "lib=acme/lib,lib,$LIB,ok deps/lib2=acme/lib,lib2,$LIB,ok top=acme,top,$SRCS/acme/anfs,ok" ]
  run --separate-stderr wsm ls --json --space all
  [ "$(yq -p json -r '.[] | select(.space == "acme/tech") | .sources | keys | join(" ")' <<< "$output")" = "lib deps/lib2 top" ]
  # repo ls leaves it out (anfs source's: anfs-pdmzq); show has it among the repos, its source
  # and directory, its state the source's, the dir through the link
  run wsm repo ls acme/tech --json
  [ "$status" -eq 0 ]
  [ "$output" = "[]" ]
  run wsm show acme/tech --json
  [ "$(yq -p json -r '.repos[0] | [.repository, .source, .dir, .name, .status] | join(" ")' <<< "$output")" = "acme/tech/lib acme/lib $H/lib lib no upstream" ]
  [ "$(yq -p json -r '.repos[0].url' <<< "$output")" = "$T/srcs/lib" ]
  # show: the links
  run wsm show acme/tech --json
  [ "$(yq -p json -r '.links | map(.dest + "=" + .status) | join(" ")' <<< "$output")" = "lib=ok deps/lib2=ok top=ok" ]
}

@test "a source no list has is added and cloned from the entry's url, then linked; -n says so and does nothing" {
  local bare
  bare=$(mkbare fresh)
  space_def acme tech <<EOF2
repositories:
  - {source: acme/fresh, url: "file://$bare", path: fr}
EOF2
  run wsm install -n acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"would add and clone source acme/fresh <- file://$bare"* ]]
  [[ "$output" == *"would link fr -> "* ]]
  [ ! -e "$SRCS/acme/fresh" ]
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"cloned source acme/fresh"* ]]
  [ -d "$SRCS/acme/fresh/.git" ] && [ ! -L "$SRCS/acme/fresh" ]
  points "$H/fr" "$SRCS/acme/fresh"
  [ "$(cat "$H/fr/README")" = fresh ]
  [ "$(yq -r '.organizations.acme.sources.fresh.origin' "$HOME/.config/anfs/machine.yml")" = "file://$bare" ]
}

@test "a source listed but not cloned is cloned; one unknown with no url is invalid, the rest installed" {
  local bare
  bare=$(mkbare later)
  printf '  later: {resolve: auto, sources: {anfs: {origin: "file://%s"}}}\n' "$bare" >> "$HOME/.config/anfs/machine.yml"
  space_def acme tech <<'EOF2'
repositories:
  - {source: later}
  - {source: nowhere}
  - {source: acme/anfs}
EOF2
  run wsm install acme/tech
  [ "$status" -eq 1 ]
  [[ "$output" == *"cloned source later"* ]]
  points "$H/later" "$SRCS/later/anfs"
  [[ "$output" == *"invalid repository acme/tech/anfs (source: acme/anfs): source: 'acme/anfs' is not a source's id"* ]]
  [[ "$output" == *"invalid repository acme/tech/nowhere (source: nowhere): no source 'nowhere' here (anfs source ls) and no url"* ]]
  [ ! -e "$H/nowhere" ]
  run wsm validate acme/tech
  [ "$status" -eq 1 ]
  [[ "$output" == *"no source 'nowhere' here"* ]]
}

@test "remove takes the link only, never the clone; a link the user repointed stays" {
  space_def acme tech <<'EOF2'
repositories: [{source: acme/lib}, {source: acme/lib, path: other}]
EOF2
  wsm install acme/tech >/dev/null
  rm "$H/other"; ln -s "$T" "$H/other"
  run wsm remove -y acme/tech
  [ "$status" -eq 0 ]
  [ ! -e "$H/lib" ] && [ ! -L "$H/lib" ]
  [ -L "$H/other" ]
  [ -d "$T/srcs/lib/.git" ] && [ "$(cat "$T/srcs/lib/README")" = lib ]
  [ -L "$LIB" ]
}

@test "anything else at the path is refused, said, never moved, even with -f" {
  space_def acme tech <<'EOF2'
repositories: [{source: acme/lib}, {source: acme/lib, path: elsewhere}]
EOF2
  mkdir -p "$H/lib"
  echo mine > "$H/lib/mine"
  ln -s "$T" "$H/elsewhere"
  run wsm install -f acme/tech
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/tech/lib: "*"is not a link to the source: source acme/lib is "*"move what is there away"* ]]
  [[ "$output" == *"acme/tech/elsewhere: "*"is a link elsewhere"* ]]
  [ "$(cat "$H/lib/mine")" = mine ] && [ ! -L "$H/lib" ]
  [ "$(readlink "$H/elsewhere")" = "$T" ]
  [ ! -e "$WSM_STATE_HOME/backup" ]
}

@test "a source: path that leaves the space, or two repositories at one path: invalid" {
  space_def acme tech <<'EOF2'
repositories:
  - {url: x, path: lib}
  - {source: acme/lib}
  - {source: acme/lib, path: ../out}
EOF2
  run wsm validate acme/tech
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/tech/lib (source: acme/lib): two repositories in lib"* ]]
  [[ "$output" == *"acme/tech/../out (source: acme/lib): a path inside the space is needed"* ]]
}

@test "repo install makes a missing source link, its spec's listing without it; by its id it points to anfs source; repo push refuses it (anfs-pdmzq)" {
  space_def acme tech <<'EOF2'
repositories: [{source: acme/lib}]
EOF2
  wsm install acme/tech >/dev/null
  run wsm repo install acme/tech
  [ "$status" -eq 0 ]
  [ "$output" = "acme/tech" ]
  rm "$H/lib"
  run --separate-stderr wsm repo install acme/tech/lib
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/tech/lib is the source acme/lib, linked in: anfs source ls acme/lib"* ]]
  [ ! -e "$H/lib" ]
  run wsm repo install acme/tech
  [ "$status" -eq 0 ]
  points "$H/lib" "$LIB"
  # a spec passes it over (a space with no repository of its own: none to push); named, it is
  # the source's to push
  run wsm repo push acme/tech
  [ "$status" -eq 1 ]
  [[ "$output" == *"no repositories in space 'acme/tech'"* ]]
  run wsm repo push -n acme/tech/lib
  [ "$status" -eq 1 ]
  [[ "$output" != *"no repository 'acme/tech/lib'"* ]]
  [[ "$output" == *"acme/tech/lib is the source acme/lib, linked in: anfs source push acme/lib"* ]]
}

@test "links: is gone: the space is invalid, its error naming source:; wsm migrate turns a source's link into an entry" {
  space_def acme tech <<'EOF2'
links:
  - {src: ~/.local/share/anfs/sources}
  - {src: ~/.local/share/anfs/sources/acme/lib, dest: deps/lib}
EOF2
  run wsm install acme/tech
  [ "$status" -ne 0 ]
  [[ "$output" == *"links: is gone: a source in the space is a repositories entry"* ]]
  [ ! -e "$H/space.yml" ]
  run wsm validate acme/tech
  [ "$status" -eq 1 ]
  [[ "$output" == *"links"*"links: is gone"* ]]
  run wsm migrate acme/tech
  [ "$status" -eq 0 ]
  local f="$T/srcs/acme/spaces/tech/space.yml"
  [ "$(yq -r 'has("links")' "$f")" = false ]
  [ "$(yq -r '.repositories[0].source + " " + .repositories[0].path' "$f")" = "acme/lib deps/lib" ]
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  points "$H/deps/lib" "$LIB"
}
