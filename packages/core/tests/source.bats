#!/usr/bin/env bats
# `anfs source`: add, remove, set, update, show, list, and the source.* events, through the real
# anfs in a temp HOME (every XDG directory in it). Organisations are on the machine's list
# (machine.yml, orgs.bash); their repositories are bare repos under $T/remotes named as
# GitHub names them (acme/.anfs, acme/tools), reached through ANFS_GITHUB=file://$T/remotes, so
# nothing touches the network. The events: the merged view is recorded in
# $ANFS_STATE_HOME/sources.view and each difference found at the next `source list`, `source
# update` or editing command is one host-scope event, a hand edit of a list too.
# Run: bats packages/core/tests/source.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's

bats_require_minimum_version 1.5.0

load not
load orgs
load kinds

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  SOURCES="$HOME/.local/share/anfs/sources"
  LIST="$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$tools" "$SOURCES"
  export ANFS_LIB="$(cd "$(cd "$packages/../distro/lib/anfs" && pwd)" && pwd)"
  for t in bash git yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS ANFS_EVENT_LOG
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_CONFIG_HOME="$XDG_CONFIG_HOME/anfs" ANFS_DATA_HOME="$XDG_DATA_HOME/anfs"
  export ANFS_CACHE_HOME="$XDG_CACHE_HOME/anfs" ANFS_STATE_HOME="$XDG_STATE_HOME/anfs" _ANFS_SOURCES_DIR="$SOURCES"
  export ANFS_WSM_CONFIG_HOME="$XDG_CONFIG_HOME/anfs/tools/wsm" ANFS_WSM_DATA_HOME="$XDG_DATA_HOME/anfs/tools/wsm" ANFS_WSM_CACHE_HOME="$XDG_CACHE_HOME/anfs/tools/wsm"
  export ANFS_WSM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/wsm" ANFS_ANFSD_STATE_HOME="$XDG_STATE_HOME/anfs/tools/anfsd"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export ORGS_REMOTES="$T/remotes" _ANFS_MACHINE_DEFAULT=
  orgs_github
  # the kinds pcm, pmm, psm, wsm and iso declare, as if installed (anfs-k61py: core names none)
  seed_kinds pcm pmm psm wsm iso
}

# acme: its .anfs declaring the source tools, and tools' repository; the organisation on the
# machine's list (nothing cloned: `source pull` does)
acme() {
  printf 'organization.yml\tsources:\\n  anfs: {origin: .anfs}\\n  tools: {}\npackages/p1/package.yml\tversion: 0.1.0\n' |
    remote acme .anfs >/dev/null
  printf 'packages/t1/package.yml\tversion: 0.1.0\nspaces/a/space.yml\tid: a\n' | remote acme tools >/dev/null
  org acme
}
# acme, its .anfs and tools cloned
acme_cloned() { acme; "$ANFS" source pull acme/anfs </dev/null >/dev/null; }

# The tool's own list as the tool ships it: anfs (anfs-io), resolve: auto, kernel (system)
tool_list() {
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n' > "$T/default.yml"
  export _ANFS_MACHINE_DEFAULT="$T/default.yml"
}

# Organisation <org> on the machine's list with its .anfs cloned (two packages, two spaces)
cloned() {
  printf 'packages/p1/package.yml\tversion: 0.1.0\npackages/p2/package.yml\tversion: 0.1.0\nspaces/a/space.yml\tid: a\nspaces/a/b/space.yml\tid: a/b\n' |
    remote "$1" .anfs >/dev/null
  org "$1"
  git clone -q "$ANFS_GITHUB/$1/.anfs" "$SOURCES/$1/anfs"
}

# <n> commits pushed to <owner>/<repo>'s remote by someone else (the clone does not have them)
upstream_commits() {
  local i w="$T/remote-work/$1/$2"
  for (( i = 0; i < $3; i++ )); do git -C "$w" commit -q --allow-empty -m "up$i"; done
  git -C "$w" push -q "$T/remotes/$1/$2" HEAD:main
}

# anfs ... --json (the form --json asks for: not the tests' tsv)
json() { _ANFS_TABLE= "$ANFS" "$@" --json; }
# One key of `source list --json`'s row for <id>
lkey() { yq -p json -r ".[] | select(.source == \"$1\") | .$2" <<< "$output"; }
# The machine's entry at <yq path>, as JSON on one line
mine() { yq -o json -I0 "$1" "$LIST"; }
# The events so far, one line each: type subject
evs() { cat "$ANFS_STATE_HOME"/events/machine/*.jsonl 2>/dev/null | yq -p json -r '.type + " " + .subject' | grep -v -e '^---$' -e '^ *$' || true; }
# The <n>th event's data key <key>
evdata() { cat "$ANFS_STATE_HOME"/events/machine/*.jsonl | yq -p json -r "select(document_index == $(($1 - 1))) | .data.$2"; }

# --- add --------------------------------------------------------------------------------------

@test "create: a repository of the organisation's owner, a URL; cloned by the next pull" {
  acme
  remote acme notes < /dev/null >/dev/null
  local url
  url=$(remote other far < /dev/null)
  run "$ANFS" source create acme/notes </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "Added source acme/notes: anfs source pull acme/notes clones it" ]
  [ "$(mine '.organizations.acme')" = '{"sources":{"notes":{}}}' ]
  run "$ANFS" source create acme/far "$url" </dev/null
  [ "$status" -eq 0 ]
  [ "$(mine '.organizations.acme.sources.far')" = "{\"origin\":\"$url\"}" ]
  # the commands' shape: each source an inline map
  grep -qx '      notes: {}' "$LIST"
  run "$ANFS" source pull acme/notes acme/far </dev/null
  [ "$status" -eq 0 ]
  [ "$(git -C "$SOURCES/acme/notes" remote get-url origin)" = "$ANFS_GITHUB/acme/notes" ]
  [ "$(git -C "$SOURCES/acme/far" remote get-url origin)" = "$url" ]
}

@test "create: a local directory is linked at sources/<org>/<label> by pull, never pulled; a bare repo is refused" {
  acme
  mkdir -p "$T/dev/notes/packages/n1"
  run "$ANFS" source create acme/notes "$T/dev/notes" </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "Added source acme/notes ($T/dev/notes): anfs source pull acme/notes links it at ~/.local/share/anfs/sources/acme/notes" ]
  run "$ANFS" source pull acme/notes </dev/null
  [ "$status" -eq 0 ]
  [ "$(readlink "$SOURCES/acme/notes")" = "$T/dev/notes" ]
  run "$ANFS" source show acme/notes </dev/null
  [[ "$output" == *$'\nStatus: local\n'* ]]
  git init -q --bare "$T/bare.git"
  run --separate-stderr "$ANFS" source create acme/b "$T/bare.git" </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"is a bare git repository"*"file://$T/bare.git"* ]]
}

@test "create: refused: the default source (1), no such organisation (69), not an id (64), one there already, a repository another serves" {
  acme_cloned
  run --separate-stderr "$ANFS" source create acme/anfs </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/anfs is the organisation's default source"* ]]
  run --separate-stderr "$ANFS" source create nope/x </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no organisation 'nope' (anfs organization create nope)"* ]]
  for id in bare acme/x/y 'acme/-x'; do
    run --separate-stderr "$ANFS" source create "$id" </dev/null
    [ "$status" -eq 64 ]
    [[ "$stderr" == *"is not a source (<org>/<label>"* ]]
  done
  run --separate-stderr "$ANFS" source create acme/tools </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"source acme/tools is there already"* ]]
  run --separate-stderr "$ANFS" source create acme/again tools </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/tools is cloned from that repository already"* ]]
  [ "$(mine '.organizations.acme')" = '{}' ]
}

# --- remove -----------------------------------------------------------------------------------

@test "remove: a source only this machine has goes off the list; a declared one is clone: false, skipped by pull; create clones it again" {
  acme_cloned
  mkdir -p "$T/dev/notes"
  "$ANFS" source create acme/notes "$T/dev/notes" </dev/null >/dev/null
  run "$ANFS" source remove --yes acme/notes </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "Removed source acme/notes (its checkout at ~/.local/share/anfs/sources/acme/notes is left as it is)" ]
  [ "$(mine '.organizations.acme')" = '{}' ]
  run "$ANFS" source remove -y acme/tools </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == "Source acme/tools: not cloned here (clone: false; acme's organization.yml declares it); its checkout at ~/.local/share/anfs/sources/acme/tools is left as it is" ]]
  [ "$(mine '.organizations.acme.sources.tools')" = '{"clone":false}' ]
  [ -d "$SOURCES/acme/tools/.git" ]
  rm -rf "$SOURCES/acme/tools"
  run "$ANFS" source pull </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$SOURCES/acme/tools" ]
  run "$ANFS" source pull acme/tools </dev/null
  [[ "$output" == *"Not cloning acme/tools: clone: false on this machine (anfs source create acme/tools clones it)"* ]]
  [ ! -e "$SOURCES/acme/tools" ]
  run "$ANFS" source remove -y acme/tools </dev/null
  [ "$output" = "Source acme/tools is not cloned here already (clone: false)" ]
  run "$ANFS" source create acme/tools </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "Source acme/tools: cloned here again (clone: false taken off): anfs source pull acme/tools" ]
  [ "$(mine '.organizations.acme')" = '{}' ]
}

@test "remove: the default source goes with its organisation; an unknown source is 69" {
  acme
  run --separate-stderr "$ANFS" source remove -y acme/anfs </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/anfs is the organisation's default source: it goes with the organisation (anfs organization remove acme)"* ]]
  run --separate-stderr "$ANFS" source remove -y acme/nope </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no source 'acme/nope'"* ]]
}

# --- pull, push: a source named that no list has ------------------------------------------------

@test "pull, pull -n, push: a named source no list has is an error, nothing pulled; a machine.yml of the old shape says why (report 056be652)" {
  acme_cloned
  run --separate-stderr "$ANFS" source pull acme/nope </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no source 'acme/nope' (anfs source list)"* ]]
  # a clone behind its origin, and the machine's list in the shape before the organisations
  printf 'packages/t1/package.yml\tversion: 0.1.0\n' | remote rws extensions >/dev/null
  git clone -q "$ANFS_GITHUB/rws/extensions" "$SOURCES/rws/extensions"
  upstream_commits rws extensions 1
  local before
  before=$(git -C "$SOURCES/rws/extensions" rev-parse HEAD)
  printf 'sources:\n  rws: {url: %s, priority: 1}\n  extensions: {url: %s}\n' "$ANFS_GITHUB/rws/.anfs" "$ANFS_GITHUB/rws/extensions" > "$LIST"
  local why="no source 'rws/extensions': ~/.config/anfs/machine.yml is not a list of organizations, so none of its organisations is read (its sources: is the shape before the organisations; anfs organization create <org> [<origin>] writes one in the shape organizations: {<label>: {...}})"
  run --separate-stderr "$ANFS" source pull rws/extensions </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"$why"* ]]
  [ "$(git -C "$SOURCES/rws/extensions" rev-parse HEAD)" = "$before" ]
  run --separate-stderr "$ANFS" source pull -n rws/extensions </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"$why"* ]]
  run --separate-stderr "$ANFS" source push rws/extensions </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"$why"* ]]
  [ "$(git -C "$SOURCES/rws/extensions" rev-parse HEAD)" = "$before" ]
}

# --- set --------------------------------------------------------------------------------------

@test "update origin: the clone's origin follows; an empty value takes the key off, back to the declared one" {
  acme
  "$ANFS" source pull </dev/null >/dev/null
  remote acme tools2 < /dev/null >/dev/null
  run "$ANFS" source update acme/tools origin=tools2 </dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Source acme/tools: origin: tools2" ]
  [ "${lines[1]}" = "Source acme/tools: the clone's origin is $ANFS_GITHUB/acme/tools2" ]
  [ "$(git -C "$SOURCES/acme/tools" remote get-url origin)" = "$ANFS_GITHUB/acme/tools2" ]
  [ "$(mine '.organizations.acme.sources.tools')" = '{"origin":"tools2"}' ]
  run "$ANFS" source update acme/tools origin= </dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Source acme/tools: origin taken off this machine's list" ]
  [ "$(git -C "$SOURCES/acme/tools" remote get-url origin)" = "$ANFS_GITHUB/acme/tools" ]
  [ "$(mine '.organizations.acme')" = '{}' ]
  # the label itself is the default: nothing written
  run "$ANFS" source update acme/tools origin=tools </dev/null
  [ "$output" = "Source acme/tools: this machine's list has no origin for it" ]
  # a directory in place of a clone: said, not touched
  mkdir -p "$T/dev/t"
  rm -rf "$SOURCES/acme/tools"; ln -s "$T/dev/t" "$SOURCES/acme/tools"
  run "$ANFS" source update acme/tools "origin=$T/dev/t" </dev/null
  [[ "$output" == *"is not a clone anfs made: move it away and anfs source pull acme/tools"* ]]
}

@test "update ref, clone: written in the machine's list, taken off by an empty value (or clone true)" {
  acme_cloned
  run "$ANFS" source update acme/tools ref=v1 </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "Source acme/tools: ref: v1" ]
  run "$ANFS" source update acme/tools clone=false </dev/null
  [ "$output" = "Source acme/tools: clone: false" ]
  [ "$(mine '.organizations.acme.sources.tools')" = '{"ref":"v1","clone":false}' ]
  run json source list
  [ "$(lkey acme/tools ref)" = v1 ]
  [ "$(lkey acme/tools clone)" = false ]
  run "$ANFS" source update acme/tools clone=true </dev/null
  [ "$output" = "Source acme/tools: clone taken off this machine's list" ]
  run "$ANFS" source update acme/tools ref= </dev/null
  [ "$output" = "Source acme/tools: ref taken off this machine's list" ]
  [ "$(mine '.organizations.acme')" = '{}' ]
  # the default source has a ref too
  run "$ANFS" source update acme/anfs ref=main </dev/null
  [ "$status" -eq 0 ]
  [ "$(mine '.organizations.acme.sources.anfs')" = '{"ref":"main"}' ]
}

@test "update: refused: a key (64), a value (64), the default source's clone (1), an unknown source (69)" {
  acme_cloned
  local -a c
  for c in "nope=x:a source's keys are origin, ref and clone, not 'nope'" "clone=maybe:clone is true or false, not 'maybe'" \
    "ref=a..b:'a..b' is not a tag or a branch name" "origin=a/../b?:is neither a git URL nor a directory"; do
    run --separate-stderr "$ANFS" source update acme/tools ${c%%:*} </dev/null
    [ "$status" -ne 0 ]
    [[ "$stderr" == *"${c#*:}"* ]]
  done
  run --separate-stderr "$ANFS" source update acme/tools nope=x </dev/null
  [ "$status" -eq 64 ]
  run --separate-stderr "$ANFS" source update acme/tools ref v1 </dev/null   # not <field>=<value>
  [ "$status" -eq 64 ]
  run --separate-stderr "$ANFS" source update acme/tools </dev/null   # no field
  [ "$status" -eq 64 ]
  run --separate-stderr "$ANFS" source update acme/anfs clone=false </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/anfs is the organisation's default source: it is always cloned"* ]]
  run --separate-stderr "$ANFS" source update acme/zz ref=v1 </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no source 'acme/zz' (anfs source list; anfs source create acme/zz)"* ]]
  [ "$(mine '.organizations.acme')" = '{}' ]
}

# --- update -----------------------------------------------------------------------------------

@test "update: the .anfs cloned links its organization.yml; the sources it declares are cloned in the same run" {
  acme
  run "$ANFS" source pull </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"Linked: ~/.config/anfs/organizations/acme.yml -> acme's organization.yml"* ]]
  [ "$(readlink "$HOME/.config/anfs/organizations/acme.yml")" = "$SOURCES/acme/anfs/organization.yml" ]
  [ -d "$SOURCES/acme/anfs/.git" ]
  [ -f "$SOURCES/acme/tools/packages/t1/package.yml" ]
  run json source list
  [ "$(lkey acme/tools layer)" = org ]
  [ "$(lkey acme/anfs layer)" = machine ]
  # a second run: nothing new, nothing linked again
  run "$ANFS" source pull </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *Linked:* && "$output" != *Cloning:* ]]
}

@test "update: an organisation whose .anfs calls itself another name is refused, its declaration not linked" {
  printf 'organization.yml\tname: roteoh\\nsources:\\n  anfs: {origin: .anfs}\\n  tools: {}\n' | remote maxcole .anfs >/dev/null
  remote maxcole tools < /dev/null >/dev/null
  org maxcole
  run --separate-stderr "$ANFS" source pull </dev/null
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"organisation maxcole calls itself 'roteoh' (name: in its organization.yml)"*"refused"* ]]
  [ ! -e "$HOME/.config/anfs/organizations/maxcole.yml" ]
  [ ! -e "$SOURCES/maxcole/tools" ]
  # its GitHub owner when it declares no name: lgat on lgat-io is refused too
  printf 'organization.yml\tsources:\\n  anfs: {origin: .anfs}\n' | remote lgat-io .anfs >/dev/null
  org lgat origin=lgat-io
  run --separate-stderr "$ANFS" source pull lgat/anfs </dev/null
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"organisation lgat calls itself 'lgat-io' (its GitHub owner"* ]]
}

@test "update: source.pulled (machine scope) for each source whose HEAD moved, from and to" {
  acme
  "$ANFS" source pull </dev/null >/dev/null
  local before n
  before=$(git -C "$SOURCES/acme/tools" rev-parse HEAD)
  [ "$(evs | grep -c 'source.pulled')" = 2 ]
  upstream_commits acme tools 1
  n=$(( $(evs | wc -l) + 1 ))
  run "$ANFS" source pull </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs | tail -n +"$n")" = "io.anfs.source.pulled acme/tools" ]
  [ "$(evdata "$n" from)" = "$before" ]
  [ "$(evdata "$n" to)" = "$(git -C "$SOURCES/acme/tools" rev-parse HEAD)" ]
  [ "$(evdata "$n" to)" != "$before" ]
}

# --- list -------------------------------------------------------------------------------------

@test "list: behind as of the last fetch; --fetch makes it current and pulls nothing" {
  cloned a
  upstream_commits a .anfs 2
  git -C "$SOURCES/a/anfs" commit -q --allow-empty -m mine
  local head
  head=$(git -C "$SOURCES/a/anfs" rev-parse HEAD)
  run "$ANFS" source list </dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "a/anfs"$'\t'"unpushed"$'\t'"main"$'\t'"1"$'\t'"0"$'\t'"-"$'\t'"explicit"$'\t'"-" ]
  run "$ANFS" source list --fetch </dev/null
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "a/anfs"$'\t'"unpushed"$'\t'"main"$'\t'"1"$'\t'"2"$'\t'*"s ago"$'\t'"explicit"$'\t'"-" ]]
  [ "$(git -C "$SOURCES/a/anfs" rev-parse HEAD)" = "$head" ]
  [ -z "$(git -C "$SOURCES/a/anfs" status --porcelain)" ]
}

@test "list --columns naming none of a clone's git facts asks no git; each clone's status as before otherwise (jersey anfs-6deiy)" {
  cloned a
  cloned b
  # git, each call logged
  local real; real=$(readlink "$T/tools/git")
  rm "$T/tools/git"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s"\nexec "%s" "$@"\n' "$T/git.log" "$real" > "$T/tools/git"
  chmod +x "$T/tools/git"
  run json source list --columns source,path </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '.' <<< "$output")" = "[{\"source\":\"a/anfs\",\"path\":\"$SOURCES/a/anfs\"},{\"source\":\"b/anfs\",\"path\":\"$SOURCES/b/anfs\"}]" ] || { echo "$output"; false; }
  [ ! -e "$T/git.log" ] || { cat "$T/git.log"; false; }
  run json source list --columns source,status </dev/null
  [ "$(yq -p json -r '[.[].status] | join(" ")' <<< "$output")" = "clean clean" ] || { echo "$output"; false; }
  [ "$(grep -c -- '--porcelain=v2' "$T/git.log")" -eq 2 ]
}

@test "list --json: every key; layer, organization, origin, clone, ui a boolean, resolve, priority" {
  tool_list
  cloned a
  mkdir -p "$SOURCES/a/anfs/skills"
  upstream_commits a .anfs 1
  src a/far origin=file:///nowhere/far ref=v1 clone=false
  run json source list --fetch </dev/null
  [ "$status" -eq 0 ]
  run yq -p json -r '.[0] | to_entries | map(.key) | join(" ")' <<< "$output"
  [ "$output" = "source status branch ahead behind fetched_ago resolve priority url layer organization origin clone ui provides upstream fetched path ref hooks" ]
  run json source list </dev/null
  [ "$(yq -p json -r '[.[].source] | join(" ")' <<< "$output")" = "a/anfs a/far anfs/anfs anfs/kernel" ]
  [ "$(lkey a/anfs status)" = clean ]
  [ "$(yq -p json -r '.[] | select(.source == "a/anfs") | (.ahead | tag) + " " + (.behind | tag) + " " + (.clone | tag) + " " + (.ui | tag)' <<< "$output")" = "!!int !!int !!bool !!bool" ]
  [ "$(lkey a/anfs behind)" = 1 ]
  [ "$(lkey a/anfs upstream)" = origin/main ]
  [ "$(lkey a/anfs url)" = "$ANFS_GITHUB/a/.anfs" ]
  [ "$(lkey a/anfs origin)" = .anfs ]
  [ "$(lkey a/anfs layer)" = machine ]
  [ "$(lkey a/anfs organization)" = a ]
  [ "$(lkey a/anfs resolve)" = explicit ]
  [ "$(lkey a/anfs priority)" = null ]
  [ "$(lkey a/anfs ui)" = false ]
  [ "$(lkey a/anfs clone)" = true ]
  [ "$(lkey a/anfs ref)" = null ]
  [ "$(lkey a/anfs path)" = "$SOURCES/a/anfs" ]
  [ "$(lkey a/anfs 'provides | join(",")')" = "packages,skills,spaces" ]
  [[ "$(lkey a/anfs fetched)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$ ]]
  [ "$(lkey a/far status)" = missing ]
  [ "$(lkey a/far url)" = file:///nowhere/far ]
  [ "$(lkey a/far clone)" = false ]
  [ "$(lkey a/far ref)" = v1 ]
  [ "$(lkey anfs/kernel layer)" = default ]
  [ "$(lkey anfs/kernel origin)" = system ]
  [ "$(lkey anfs/kernel url)" = "$ANFS_GITHUB/anfs-io/system" ]
  [ "$(lkey anfs/kernel resolve)" = auto ]
  # the organisation's settings are every source's of it
  org a ui=true priority=2 resolve=auto
  run json source list </dev/null
  [ "$(lkey a/far ui)" = true ]
  [ "$(lkey a/far priority)" = 2 ]
  [ "$(lkey a/far resolve)" = auto ]
}

@test "list: a fresh clone's fetched is its clone (update's record); none known is null" {
  cloned a
  run json source list </dev/null
  [ "$(lkey a/anfs fetched)" = null ]
  mkdir -p "$ANFS_CACHE_HOME/updated/a"
  echo $(( $(date +%s) - 7200 )) > "$ANFS_CACHE_HOME/updated/a/anfs"
  run json source list </dev/null
  [ "$(lkey a/anfs fetched_ago)" = "2h ago" ]
}

@test "list: on a terminal it fits 89 columns, uncut, with no URL; next: source show" {
  tool_list
  cloned admin
  remote anfs-io system < /dev/null >/dev/null
  git clone -q "$ANFS_GITHUB/anfs-io/system" "$SOURCES/anfs/kernel"
  git -C "$SOURCES/anfs/kernel" checkout -q -b a-feature-branch
  echo x > "$SOURCES/anfs/kernel/x"
  org admin priority=10
  _ANFS_TABLE=aligned _ANFS_TABLE_WIDTH=0 run --separate-stderr "$ANFS" source list </dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "SOURCE       STATUS              BRANCH            AHEAD  BEHIND  FETCHED  RESOLVE   PRIO" ]
  local l
  # explicit (the default resolve) and a priority widen the old 80 columns: 89 with anfs/kernel
  for l in "${lines[@]}"; do [ "${#l}" -le 89 ]; done
  [[ "$output" != *"…"* && "$output" != *"file://"* ]]
  [[ "${lines[3]}" == "anfs/kernel "*"dirty, no upstream"*"a-feature-branch"*" -"* ]]
  [ "$stderr" = "next: anfs source show <source>" ]
  run --separate-stderr "$ANFS" source list </dev/null
  [ -z "$stderr" ]
}

@test "list --fetch: a remote that is gone is a warning and exit 1; the list is still shown" {
  cloned a
  cloned b
  upstream_commits b .anfs 1
  rm -rf "$T/remotes/a/.anfs"
  run --separate-stderr "$ANFS" source list --fetch </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"a/anfs: fetch failed: "* ]]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[1]}" == "b/anfs"$'\t'"clean"$'\t'"main"$'\t'"0"$'\t'"1"$'\t'* ]]
}

@test "list --fetch <pattern>: only the sources the pattern names are fetched" {
  cloned a
  cloned b
  upstream_commits a .anfs 1
  upstream_commits b .anfs 1
  run "$ANFS" source list --fetch 'a/*' </dev/null
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == "a/anfs"$'\t'*$'\t'"1"$'\t'* ]]
  run json source list </dev/null
  [ "$(lkey b/anfs behind)" = 0 ]
}

# --- show -------------------------------------------------------------------------------------

@test "show: the detail view, every section" {
  cloned a
  upstream_commits a .anfs 1
  git -C "$SOURCES/a/anfs" fetch -q
  git -C "$SOURCES/a/anfs" commit -q --allow-empty -m "my change"
  echo x >> "$SOURCES/a/anfs/packages/p1/package.yml"
  echo new > "$SOURCES/a/anfs/new"
  run "$ANFS" source show a/anfs </dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: a/anfs" ]
  [ "${lines[1]}" = "Status: dirty, unpushed (1 changed, 1 untracked)" ]
  [ "${lines[2]}" = "Layer: machine (this machine's list (~/.config/anfs/machine.yml))" ]
  [ "${lines[3]}" = "Organization: a" ]
  [ "${lines[4]}" = "Origin: .anfs" ]
  [ "${lines[5]}" = "Clone: true" ]
  [ "${lines[6]}" = "Resolve: explicit (only a full name (a/<name>) reaches its resources; none is installed by a bare one)" ]
  [ "${lines[7]}" = "Priority: none (after every numbered organisation, the tool's own last)" ]
  [ "${lines[8]}" = "Ui: false" ]
  [ "${lines[9]}" = "URL: $ANFS_GITHUB/a/.anfs" ]
  [ "${lines[10]}" = "Path: ~/.local/share/anfs/sources/a/anfs" ]
  [ "${lines[11]}" = "Branch: main" ]
  [ "${lines[12]}" = "Upstream: origin/main" ]
  [ "${lines[13]}" = "Ahead: 1" ]
  [ "${lines[14]}" = "Behind: 1" ]
  [[ "${lines[15]}" =~ ^Fetched:\ [0-9-]{10}T[0-9:]{8}Z\ \([0-9]+s\ ago\)$ ]]
  [[ "$output" == *$'\n\nLast commit:\n  SHA: '*$'\n  Subject: my change\n  Date: '* ]]
  [[ "$output" == *$'\n\nProvides:\n  - packages\n  - spaces\n'* ]]
  [[ "$output" == *$'\n\nResources:\n  Packages: 2\n  Spaces: 2' ]]
  not grep -qE '^[A-Za-z][A-Za-z ]*: {2,}' <<< "$output"
  # an organisation's name alone is its default source
  run "$ANFS" source show a </dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: a/anfs" ]
}

@test "show --json: typed (numbers, booleans, objects), the list's keys among its own" {
  cloned a
  upstream_commits a .anfs 3
  run "$ANFS" source show a/anfs --fetch --json </dev/null
  [ "$status" -eq 0 ]
  run yq -p json -o json -I0 '[.ahead, .behind, .changed, .untracked, .linked, .clone, .ui, .counts.packages, .counts.spaces, .counts.machines]' <<< "$output"
  [ "$output" = '[0,3,0,0,false,true,false,2,2,null]' ]
  run "$ANFS" source show a/anfs --json </dev/null
  run yq -p json -r '(.commit | keys | join(" ")) + "|" + .commit.subject + "|" + .status + "|" + .branch + "|" + (.provides | join(",")) + "|" + .layer + "|" + .organization + "|" + .origin' <<< "$output"
  [ "$output" = "sha subject date|init|clean|main|packages,spaces|machine|a|.anfs" ]
  local lk sk
  run json source list </dev/null
  lk=$(yq -p json -r '.[0] | keys | .[]' <<< "$output" | sort)
  run "$ANFS" source show a/anfs --json </dev/null
  sk=$(yq -p json -r 'keys | .[]' <<< "$output" | sort)
  [ -z "$(comm -23 <(echo "$lk") <(echo "$sk"))" ]
}

# declared: the installed packages' kinds, as ppm's declarations' cache holds them (kinds.sh)
declared() {
  mkdir -p "$ANFS_STATE_HOME/kinds"
  printf '%s\n' "people resource person hrm person.yml package=anfs/hrm" \
    "field-guides resource guide acme guide.md package=anfs/acme" "releases resource release vrm release.yml package=anfs/vrm" \
    "blueprints resource blueprint acme blueprint.yml package=anfs/acme" \
    "targets resource target acme target.yml package=anfs/acme" "items record item wim - store=dsm package=anfs/wim" \
    >> "$ANFS_STATE_HOME/kinds/declared"
}

@test "show: every resource kind of the register (GITSRC_DIRS) is declared and counted, the packages' too" {
  local kinds k m n=0
  declared
  kinds=$(bash -c 'source "$ANFS_LIB/paths.sh"; source "$ANFS_LIB/sources.sh"
    anfs_gitsrc_env; echo "$GITSRC_DIRS"')
  # core's three (feeds anfs's own), then the declared by their order: (anfs-k61py: pcm's, pmm's, psm's, wsm's, iso's too)
  [ "$kinds" = "packages stacks feeds skills containers machines images people field-guides releases blueprints targets spaces isos" ]
  cloned a
  for k in $kinds; do
    mkdir -p "$SOURCES/a/anfs/$k/x"
    for m in package.yml compose.yml machine.yml image.yml SKILL.md space.yml stack.yml guide.md \
      release.yml device.yml blueprint.yml target.yml person.yml feed.yml; do : > "$SOURCES/a/anfs/$k/x/$m"; done
    n=$(( n + 1 ))
  done
  printf -- '- id: one\n' > "$SOURCES/a/anfs/isos/isos.yml"
  run --separate-stderr "$ANFS" source show a/anfs </dev/null
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [[ "$output" == *$'\n\nResources:\n  Packages: 3\n'*"  Field guides: 1"*"  Releases: 1"* ]]
  run --separate-stderr "$ANFS" source show a/anfs --json </dev/null
  [ "$status" -eq 0 ]
  # a kind's - is its key's _ (field-guides: field_guides)
  [ "$(yq -p json -r '.counts | keys | join(" ")' <<< "$output")" = "${kinds//-/_}" ]
  [ "$(yq -p json -r '[.counts | del(.packages, .spaces) | .[] | select(. == 1)] | length' <<< "$output")" = $(( n - 2 )) ]
  [ "$(yq -p json -r '.counts.packages' <<< "$output")" = 3 ]
  [ "$(yq -p json -r '.counts.spaces' <<< "$output")" = 3 ]
}

@test "show: a linked source (a checkout elsewhere) says where it links to; its URL is that path" {
  tool_list
  git init -q -b main "$T/checkout"
  git -C "$T/checkout" commit -q --allow-empty -m first
  mkdir -p "$SOURCES/anfs"; ln -s "$T/checkout" "$SOURCES/anfs/kernel"
  run "$ANFS" source show anfs/kernel </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nStatus: no upstream\nLayer: default (the tool\'s own list)\nOrganization: anfs\nOrigin: system\nClone: true\nResolve: auto\n'*$'\nURL: '"$T/checkout"$'\n'*"Links to: $T/checkout"$'\nBranch: main\nUpstream: none\nFetched: never\n'* ]]
  run "$ANFS" source show anfs/kernel --json </dev/null
  [ "$(yq -p json -r '.linked' <<< "$output")" = true ]
  [ "$(yq -p json -r '.ahead' <<< "$output")" = null ]
  # never pulled, by update
  run "$ANFS" source pull anfs/kernel </dev/null
  [[ "$output" == *"Not pulling anfs/kernel: a link to $T/checkout (a local checkout)"* ]]
}

@test "show: a source not cloned yet is missing, with what its lists say; an unknown one is 69" {
  org c origin=c-io
  src c/tools origin=file:///nowhere/tools.git
  run "$ANFS" source show c/tools </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = $'Name: c/tools\nStatus: missing\nLayer: machine (this machine\'s list (~/.config/anfs/machine.yml))\nOrganization: c\nOrigin: file:///nowhere/tools.git\nClone: true\nResolve: explicit (only a full name (c/<name>) reaches its resources; none is installed by a bare one)\nPriority: none (after every numbered organisation, the tool\'s own last)\nUi: false\nURL: file:///nowhere/tools.git\nPath: ~/.local/share/anfs/sources/c/tools' ]
  run "$ANFS" source show c/anfs </dev/null
  [[ "$output" == *$'\nURL: '"$ANFS_GITHUB/c-io/.anfs"$'\n'* ]]
  run --separate-stderr "$ANFS" source show nope/x </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no source 'nope/x' (anfs source list)"* ]]
}

@test "show, list: the layers merged; the machine's override of a declared source says so" {
  tool_list
  acme_cloned
  org acme priority=2 ui=true
  src anfs/kernel ref=v1
  run "$ANFS" source show anfs/kernel </dev/null
  [[ "$output" == *$'\nLayer: default (the tool\'s own list; this machine\'s list overrides it)\n'* ]]
  [[ "$output" == *$'\nRef: v1 (not checked out yet: anfs source pull anfs/kernel)\n'* ]]
  run "$ANFS" source show acme/tools </dev/null
  [[ "$output" == *$'\nLayer: org (acme\'s organization.yml (~/.config/anfs/organizations/acme.yml))\n'* ]]
  [[ "$output" == *$'\nPriority: 2\nUi: true\n'* ]]
  run "$ANFS" source list </dev/null
  [ "$(cut -f1,7,8 <<< "$output")" = "$(printf 'acme/anfs\texplicit\t2\nacme/tools\texplicit\t2\nanfs/anfs\tauto\t-\nanfs/kernel\tauto\t-')" ]
  run json source list </dev/null
  [ "$(lkey anfs/kernel ref)" = v1 ]
  [ "$(lkey anfs/kernel layer)" = default ]
}

@test "show: a source's id completes" {
  cloned alpha
  tool_list
  run "$ANFS" __complete source show "" </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *alpha/anfs* && "$output" == *anfs/kernel* ]]
}

@test "path: a source's clone, by id or a label alone; an organisation's default source; none: the sources' directory" {
  tool_list
  acme_cloned
  git init -q -b main "$T/checkout"
  mkdir -p "$SOURCES/anfs"; ln -s "$T/checkout" "$SOURCES/anfs/kernel"
  run --separate-stderr "$ANFS" source path </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$SOURCES" ]
  run --separate-stderr "$ANFS" source path acme/tools </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$SOURCES/acme/tools" ]
  run "$ANFS" source path tools </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$SOURCES/acme/tools" ]
  run "$ANFS" source path acme </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$SOURCES/acme/anfs" ]
  # a linked source: its link, which cd follows
  run "$ANFS" source path kernel </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$SOURCES/anfs/kernel" ]
  # --json: the path as text
  run --separate-stderr "$ANFS" source path acme/tools --json </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$SOURCES/acme/tools" ]
}

@test "path: a label two organisations have is 64, naming both; unknown 69; not cloned 69 with the pull" {
  tool_list
  acme_cloned
  org beta origin=beta-io
  src beta/tools origin=file:///nowhere/tools.git
  run --separate-stderr "$ANFS" source path tools </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"'tools' is the label of 2 sources: acme/tools beta/tools"* ]]
  run --separate-stderr "$ANFS" source path nope </dev/null
  [ "$status" -eq 69 ] && [ -z "$output" ]
  [[ "$stderr" == *"no source 'nope'"* ]]
  run --separate-stderr "$ANFS" source path nope/x </dev/null
  [ "$status" -eq 69 ]
  run --separate-stderr "$ANFS" source path beta/tools </dev/null
  [ "$status" -eq 69 ] && [ -z "$output" ]
  [[ "$stderr" == *"beta/tools is not cloned here"* && "$stderr" == *"anfs source pull beta/tools"* ]]
}

@test "path, cd: a source's id completes; cd without the shell function says so" {
  cloned alpha
  tool_list
  run "$ANFS" __complete source path "" </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *alpha/anfs* && "$output" == *anfs/kernel* ]]
  run "$ANFS" __complete source cd "" </dev/null
  [[ "$output" == *alpha/anfs* ]]
  run --separate-stderr "$ANFS" source cd alpha </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *'anfs source cd needs the shell function: open a new shell (zsh: zsrc), or: cd "$(anfs source path alpha)"'* ]]
}

# --- events -----------------------------------------------------------------------------------

@test "events: the first run records the view and logs nothing; nothing changed, nothing told" {
  mkdir -p "$T/dev/a"
  org acme
  src acme/a origin="$T/dev/a"
  run "$ANFS" source list </dev/null
  [ "$status" -eq 0 ]
  [ -f "$ANFS_STATE_HOME/sources.view" ]
  [ -z "$(evs)" ]
  run "$ANFS" source list </dev/null
  run "$ANFS" source pull acme/a </dev/null
  [ "$status" -eq 0 ]
  [ -z "$(evs)" ]
}

@test "events: create and remove are source.created and source.removed, with their fields" {
  mkdir -p "$T/dev/a" "$T/dev/b"
  org acme
  src acme/a origin="$T/dev/a"
  "$ANFS" source list >/dev/null </dev/null
  run "$ANFS" source create acme/b "$T/dev/b" </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs)" = "io.anfs.source.created acme/b" ]
  [ "$(evdata 1 origin)" = "$T/dev/b" ]
  [ "$(evdata 1 url)" = "$T/dev/b" ]
  [ "$(evdata 1 ref)" = "" ]
  [ "$(evdata 1 clone)" = true ]
  [ "$(evdata 1 layer)" = machine ]
  [ "$(evdata 1 rank)" = 3 ]
  run "$ANFS" source remove --yes acme/b </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs | wc -l | tr -d ' ')" = 2 ]
  [ "$(evs | tail -1)" = "io.anfs.source.removed acme/b" ]
  [ "$(evdata 2 url)" = "$T/dev/b" ]
  [ "$(evdata 2 rank)" = null ]
}

@test "events: the very first create, with no record yet, is still an event" {
  mkdir -p "$T/dev/a"
  org acme
  run "$ANFS" source create acme/a "$T/dev/a" </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs)" = "io.anfs.source.created acme/a" ]
}

@test "events: update is source.updated, naming the keys with their new and old values" {
  mkdir -p "$T/dev/a" "$T/dev/b"
  org acme
  src acme/a origin="$T/dev/a"
  "$ANFS" source list >/dev/null </dev/null
  run "$ANFS" source update acme/a "origin=$T/dev/b" </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs)" = "io.anfs.source.updated acme/a" ]
  [ "$(evdata 1 changed)" = origin,url ]
  [ "$(evdata 1 origin)" = "$T/dev/b" ]
  [ "$(evdata 1 origin_was)" = "$T/dev/a" ]
  [ "$(evdata 1 url_was)" = "$T/dev/a" ]
  run "$ANFS" source update acme/a ref=v2 </dev/null
  [ "$(evdata 2 changed)" = ref ]
  [ "$(evdata 2 ref)" = v2 ]
  [ "$(evdata 2 ref_was)" = "" ]
  run "$ANFS" source update acme/a clone=false </dev/null
  [ "$(evdata 3 changed)" = clone ]
  [ "$(evdata 3 clone)" = false ]
  [ "$(evdata 3 clone_was)" = true ]
  [ "$(evs | wc -l | tr -d ' ')" = 3 ]
}

@test "events: a hand edit is told at the next list: changed (ref, rank), added, removed; once" {
  mkdir -p "$T/dev/a" "$T/dev/b" "$T/dev/c"
  printf 'organizations:\n  acme:\n    sources:\n      a: {origin: %s/dev/a}\n      b: {origin: %s/dev/b}\n' "$T" "$T" > "$LIST"
  "$ANFS" source list >/dev/null </dev/null
  printf 'organizations:\n  acme:\n    sources:\n      b: {origin: %s/dev/b, ref: v9}\n      a: {origin: %s/dev/a}\n      c: {origin: %s/dev/c}\n' "$T" "$T" "$T" > "$LIST"
  run "$ANFS" source list </dev/null
  [ "$status" -eq 0 ]
  [ "$(evs | sort)" = "$(printf 'io.anfs.source.created acme/c\nio.anfs.source.updated acme/a\nio.anfs.source.updated acme/b')" ]
  local n
  n=$(evs | grep -n 'updated acme/b' | cut -d: -f1)
  [ "$(evdata "$n" changed)" = "ref,rank" ]
  [ "$(evdata "$n" rank)" = 2 ]
  [ "$(evdata "$n" rank_was)" = 3 ]
  [ "$(evdata "$n" ref)" = v9 ]
  run "$ANFS" source list </dev/null
  [ "$(evs | wc -l | tr -d ' ')" = 3 ]
  printf 'organizations:\n  acme:\n    sources:\n      b: {origin: %s/dev/b, ref: v9}\n' "$T" > "$LIST"
  run "$ANFS" source pull acme/b </dev/null
  [ "$(evs | grep -c 'source.removed')" = 2 ]
}

@test "events: ANFS_EVENT_LOG=off logs nothing" {
  mkdir -p "$T/dev/a" "$T/dev/b"
  org acme
  src acme/a origin="$T/dev/a"
  "$ANFS" source list >/dev/null </dev/null
  ANFS_EVENT_LOG=off run "$ANFS" source create acme/b "$T/dev/b" </dev/null
  [ "$status" -eq 0 ]
  [ -z "$(evs)" ]
}

# --- anfs catalog: every resource kind read from the sources (anfs-ky0g6, anfs-x11ls) ------------

@test "catalog list: each organisation's blueprints, their file as JSON and their implementations" {
  declared
  cloned a
  mkdir -p "$SOURCES/a/anfs/blueprints/site/cloudflare" "$SOURCES/a/anfs/blueprints/site/notes" \
    "$SOURCES/a/anfs/blueprints/bad" "$SOURCES/a/anfs/blueprints/none"
  printf 'description: "A site"\ncategories: [web, dns]\ninputs:\n  hostname: {required: true}\n' \
    > "$SOURCES/a/anfs/blueprints/site/blueprint.yml"
  : > "$SOURCES/a/anfs/blueprints/site/cloudflare/main.tf"
  printf 'description: [unclosed\n' > "$SOURCES/a/anfs/blueprints/bad/blueprint.yml"
  run --separate-stderr "$ANFS" catalog list blueprints </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = $'blueprints\ta/bad\trefused\ta/anfs\t-\nblueprints\ta/site\tok\ta/anfs\tA site' ]
  run --separate-stderr json catalog list blueprints --organization=a </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '.[1] | [.categories, .spec.inputs.hostname.required, .implementations]' <<< "$output")" = \
    '[["web","dns"],true,{"cloudflare":["main.tf"]}]' ]
  [[ "$(yq -p json -r '.[0].error' <<< "$output")" == "its blueprint.yml cannot be read"* ]]
  [ "$(yq -p json -r '.[1].path' <<< "$output")" = "$SOURCES/a/anfs/blueprints/site" ]
  run --separate-stderr json catalog list blueprints --organization=nobody </dev/null
  [ "$output" = "[]" ]
}

@test "catalog list: a blueprint's implementations, each folder's files, its names as JSON strings (jersey anfs-6deiy)" {
  declared
  cloned a
  mkdir -p "$SOURCES/a/anfs/blueprints/site/cloudflare" "$SOURCES/a/anfs/blueprints/site/do \"x\"" \
    "$SOURCES/a/anfs/blueprints/site/empty"
  printf 'description: "A site"\n' > "$SOURCES/a/anfs/blueprints/site/blueprint.yml"
  : > "$SOURCES/a/anfs/blueprints/site/cloudflare/main.tf"
  : > "$SOURCES/a/anfs/blueprints/site/cloudflare/vars.tf"
  : > "$SOURCES/a/anfs/blueprints/site/do \"x\"/a\\b.tf"
  run --separate-stderr json catalog list blueprints </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '.[0].implementations' <<< "$output")" = \
    '{"cloudflare":["main.tf","vars.tf"],"do \"x\"":["a\\b.tf"]}' ] || { echo "$output"; false; }
}

@test "catalog list: a name two of an organisation's sources define is refused, naming both" {
  declared
  cloned a
  src a/more
  mkdir -p "$SOURCES/a/anfs/targets/prod" "$SOURCES/a/more/targets/prod"
  printf 'provider: cloudflare\n' > "$SOURCES/a/anfs/targets/prod/target.yml"
  printf 'provider: digitalocean\n' > "$SOURCES/a/more/targets/prod/target.yml"
  run --separate-stderr json catalog list targets </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[0] | [.id, .status, .provider] | join(" ")' <<< "$output")" = "a/prod refused cloudflare" ]
  [ "$(yq -p json -r '.[0].error' <<< "$output")" = \
    "defined by two of a's sources (a/anfs, a/more): refused until one of them drops it" ]
  [ "$(yq -p json -r 'length' <<< "$output")" = 1 ]
}

@test "catalog list: every resource kind, or those named; a nested kind at any depth, an entries kind's entries; no record type" {
  declared
  cloned a
  mkdir -p "$SOURCES/a/anfs/packages/p" "$SOURCES/a/anfs/spaces/top/sub" "$SOURCES/a/anfs/isos" "$SOURCES/a/anfs/skills/s"
  printf 'description: "A package"\n' > "$SOURCES/a/anfs/packages/p/package.yml"
  printf '{}\n' > "$SOURCES/a/anfs/spaces/top/space.yml"
  printf 'description: Sub\n' > "$SOURCES/a/anfs/spaces/top/sub/space.yml"
  printf -- '---\nname: s\ndescription: "A skill"\n---\n# S\n' > "$SOURCES/a/anfs/skills/s/SKILL.md"
  printf -- '- id: one\n  name: One\n  description: The first\n- id: two\n' > "$SOURCES/a/anfs/isos/isos.yml"
  # a container is found by its compose.yml, says what it is in its manifest, container.yml
  mkdir -p "$SOURCES/a/anfs/containers/c"
  printf 'services: {app: {image: a}}\n' > "$SOURCES/a/anfs/containers/c/compose.yml"
  printf 'version: 0.1.0\ndescription: A container\n' > "$SOURCES/a/anfs/containers/c/container.yml"
  run --separate-stderr "$ANFS" catalog list </dev/null
  [ "$status" -eq 0 ]
  [ "$(cut -f1-3,5 <<< "$output" | grep -E $'\ta/(p|s|c|top|top/sub|one|two)\t')" = "$(printf '%s\t%s\t%s\t%s\n' \
    packages a/p ok "A package" skills a/s ok "A skill" containers a/c ok "A container" \
    spaces a/top ok - spaces a/top/sub ok Sub isos a/one ok "The first" isos a/two ok -)" ]
  run --separate-stderr json catalog list isos </dev/null
  [ "$(yq -p json -r '[.[] | .spec.name // ""] | join(",")' <<< "$output")" = "One," ]
  run --separate-stderr "$ANFS" catalog list items </dev/null
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"items is not a resource kind (anfs kind list: packages, stacks,"*"isos)"* ]]
}

@test "kind list: the register, core's then the installed packages' declarations" {
  declared
  run --separate-stderr "$ANFS" kind list </dev/null
  [ "$status" -eq 0 ]
  [ "$(head -2 <<< "$output")" = $'packages\tresource\tpackage\tppm\tpackage.yml\tcore\nstacks\tresource\tstack\tstm\tstack.yml\tcore' ]
  [[ "$output" == *$'\ncontainers\tresource\tcontainer\tpcm\tcontainer.yml\tanfs/pcm'* ]]
  [[ "$output" == *$'\nitems\trecord\titem\twim\t-\tanfs/wim'* ]]
  run --separate-stderr json kind list </dev/null
  [ "$(yq -p json -r '.[] | select(.kind == "spaces") | .flags | join(" ")' <<< "$output")" = "installed nested" ]
  [ "$(yq -p json -r '.[] | select(.kind == "items") | .manifest' <<< "$output")" = null ]
  # the manifest and the file that marks a resource's folder (sage ndtesnoyxz Q16): a container's
  # are two, a package's one
  [ "$(yq -p json -r '.[] | select(.kind == "containers") | .manifest + " " + .marker' <<< "$output")" = "container.yml compose.yml" ]
  [ "$(yq -p json -r '.[] | select(.kind == "packages") | .manifest + " " + .marker' <<< "$output")" = "package.yml package.yml" ]
  run --separate-stderr json kind show containers </dev/null
  [ "$(yq -p json -r '.manifest + " " + .marker' <<< "$output")" = "container.yml compose.yml" ]
}

# --- -n: the plan, nothing changed (anfs-d955c) -------------------------------------------------

# Everything under $HOME: each path, a link's text, a file's bytes (a clone's .git too: a fetch,
# a pull or an index refresh shows)
home_tree() {
  (cd "$HOME" && find . | LC_ALL=C sort | while IFS= read -r p; do
    if [[ -L "$p" ]]; then echo "$p -> $(readlink "$p")"
    elif [[ -f "$p" ]]; then echo "$p: $(cksum < "$p")"
    else echo "$p"; fi
  done)
}

@test "create -n, update -n, remove -n: the plan and the list's lines; nothing changed; remove without -y: the plan, then the question" {
  acme_cloned
  home_tree > "$T/before"
  run "$ANFS" source create -n acme/extra </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "${lines[0]}" == "Plan for anfs source create acme/extra; nothing is changed (-n):" ]]
  [[ "$output" == *"add      source acme/extra on this machine's list (only this machine has it)"* ]]
  [[ "$output" == *"later    anfs source pull acme/extra clones it: nothing is cloned by add"* ]]
  [[ "$output" == *"write    ~/.config/anfs/machine.yml (this machine's list), its lines:"*"+"*"extra"* ]]
  [ "${lines[${#lines[@]} - 1]}" = "Nothing is changed (-n)" ]
  run "$ANFS" source update --dry-run acme/tools ref=v1 </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"set      source acme/tools: ref: v1 (in this machine's list, an override of the declared one)"* ]]
  [[ "$output" == *"later    anfs source pull acme/tools brings the checkout to v1"* ]]
  [[ "$output" == *"+"*"ref: v1"* ]]
  run "$ANFS" source update -n acme/tools "origin=$ANFS_GITHUB/acme/tools2" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"git      ~/.local/share/anfs/sources/acme/tools: remote set-url origin $ANFS_GITHUB/acme/tools2 (the clone's origin follows)"* ]]
  run "$ANFS" source remove -n acme/tools </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"set      source acme/tools: clone: false in this machine's list (acme's organization.yml declares it: it is no longer cloned here)"* ]]
  [[ "$output" == *"keep     ~/.local/share/anfs/sources/acme/tools (its checkout is left as it is)"* ]]
  # a refusal is the real run's, with no plan
  run "$ANFS" source remove -n acme/anfs </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"it goes with the organisation"* ]]
  [[ "$output" != *"Nothing is changed"* ]]
  # no -y, no terminal: the plan, then the question (77)
  run "$ANFS" source remove acme/tools </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"anfs source remove acme/tools will:"*"clone: false in this machine's list"* ]]
  home_tree > "$T/after"
  diff "$T/before" "$T/after"
}

@test "update -n: each source cloned or pulled (behind as of the last fetch) and why, the declaration, the hooks; nothing fetched, cloned or pulled" {
  acme
  home_tree > "$T/before"
  run "$ANFS" source pull -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "${lines[0]}" == "Plan for anfs source pull; nothing is changed (-n):" ]]
  [[ "$output" == *"clone    $ANFS_GITHUB/acme/.anfs at ~/.local/share/anfs/sources/acme/anfs (acme/anfs is not cloned here)"* ]]
  [[ "$output" == *"later    acme: once cloned, its organization.yml linked and the sources it declares cloned in the same run"* ]]
  home_tree > "$T/after"
  diff "$T/before" "$T/after"
  [ ! -e "$SOURCES/acme" ]

  "$ANFS" source pull acme/anfs </dev/null >/dev/null
  upstream_commits acme tools 2
  git -C "$SOURCES/acme/tools" fetch -q
  echo dirty > "$SOURCES/acme/anfs/scratch"
  local head
  head=$(git -C "$SOURCES/acme/tools" rev-parse HEAD)
  home_tree > "$T/before"
  run "$ANFS" source pull -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"pull     acme/tools: fetch origin/main and fast-forward (as of the last fetch: 2 behind, 0 ahead; -n fetches nothing)"* ]]
  [[ "$output" == *"skip     acme/anfs: uncommitted changes (commit or stash them first)"* ]]
  run "$ANFS" source pull -n acme/tools </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"pull     acme/tools:"* && "$output" != *"acme/anfs"* ]]
  home_tree > "$T/after"
  diff "$T/before" "$T/after"
  [ "$(git -C "$SOURCES/acme/tools" rev-parse HEAD)" = "$head" ]
}

@test "install -n: the plan, then each tool's install -n where it has one; nothing installed; without -y the same plan before the question" {
  acme_cloned
  # acme holds spaces (wsm, which takes -n here) and containers (pcm, which does not); each fake
  # records its calls, outside HOME
  rm -rf "$SOURCES/acme/anfs/packages" "$SOURCES/acme/tools/packages"
  mkdir -p "$SOURCES/acme/tools/containers/c1" "$HOME/.local/bin"
  echo 'version: 0.1.0' > "$SOURCES/acme/tools/containers/c1/container.yml"
  cat > "$HOME/.local/bin/wsm" <<SH
#!/usr/bin/env bash
echo "wsm \$*" >> "$T/calls"
[[ "\$*" != "help install" ]] || { echo "  -n, --dry-run  the plan"; exit 0; }
[[ "\$1 \$2" != "install -n" ]] || echo "wsm's plan for \${*:3}"
SH
  cat > "$HOME/.local/bin/pcm" <<SH
#!/usr/bin/env bash
echo "pcm \$*" >> "$T/calls"
SH
  chmod +x "$HOME/.local/bin/wsm" "$HOME/.local/bin/pcm"
  home_tree > "$T/before"
  run "$ANFS" source install -n acme/tools </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "${lines[0]}" == "Plan for anfs source install acme/tools; nothing is changed (-n):" ]]
  [[ "$output" == *"acme/tools: containers (pcm)"*"acme/tools: spaces (wsm)"* ]]
  [[ "$output" == *"== pcm install acme/c1 (containers; pcm install has no -n: its own plan is not shown)"* ]]
  [[ "$output" == *"== wsm install -n acme/tools"*"wsm's plan for acme/tools"* ]] || { echo "$output"; cat "$T/calls"; return 1; }
  [ "${lines[${#lines[@]} - 1]}" = "Nothing is changed (-n)" ]
  not grep -q -e 'install -y' -e '^pcm install' "$T/calls"
  grep -qx 'wsm install -n acme/tools' "$T/calls"
  # no -y, no terminal: the same plan, then the question (77)
  run "$ANFS" source install acme/tools </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"== wsm install -n acme/tools"* ]]
  not grep -q 'install -y' "$T/calls"
  home_tree > "$T/after"
  diff "$T/before" "$T/after"
}
