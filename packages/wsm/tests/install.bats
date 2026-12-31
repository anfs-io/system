#!/usr/bin/env bats
# install: a space is a directory of a source's spaces/ with a space.yml, at any depth; its files
# (those whose nearest space it is) are linked into their organisation's spaces/ ($ORGS/<org>/spaces/<path>; sp <id>), dependencies
# first, then its repositories are cloned. Everything clones over file:// from bare repos in the
# test temp dir — no network.
# Run: bats packages/wsm/tests/install.bats

load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
}

# --- spaces, by space.yml ------------------------------------------------------------------

@test "a space at any depth: the root space and a/b/c, not the directories between" {
  space_def acme <<<'repositories: []'
  space_def acme a/b/c <<<'repositories: []'
  space_file acme a/x.md
  space_file acme a/b/c/c.md
  run wsm ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | tr '\n' ' ')" = "acme acme/a/b/c " ]
  run wsm install acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"space acme -> ~/.local/share/anfs/organizations/acme/spaces"*"linked 2 of 2 file(s)"* ]]
  [ -L "$ORGS/acme/spaces/a/x.md" ] && [ -L "$ORGS/acme/spaces/space.yml" ]
  # a child space's files are its own
  [ ! -e "$ORGS/acme/spaces/a/b/c" ]
  run wsm install acme/a/b/c
  [ "$status" -eq 0 ]
  [ -L "$ORGS/acme/spaces/a/b/c/c.md" ] && [ -L "$ORGS/acme/spaces/a/b/c/space.yml" ]
  # a link per file: the directories are real
  [ -d "$ORGS/acme/spaces/a/b" ] && [ ! -L "$ORGS/acme/spaces/a/b" ]
  [ "$(cat "$ORGS/acme/spaces/a/b/c/c.md")" = a/b/c/c.md ]
}

@test "an explicit source's space: its full id installs it, a bare path does not reach it" {
  mksource org >/dev/null
  # the sources, org explicit (anfs-xe2c)
  printf 'organizations:\n  acme: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n  org: {sources: {anfs: {origin: "%s"}}}\n' \
    "$BATS_TEST_TMPDIR/srcs/acme" "$BATS_TEST_TMPDIR/srcs/org" > "$HOME/.config/anfs/machine.yml"
  space_def org solana <<<'repositories: []'
  run wsm install solana
  [ "$status" -ne 0 ]
  [ ! -e "$ORGS/org/spaces/solana" ]
  run wsm install org/solana
  [ "$status" -eq 0 ]
  [ -L "$ORGS/org/spaces/solana/space.yml" ]
}

@test "a file under no space is not linked, and is warned about once" {
  space_def acme a/b/c <<<'repositories: []'
  space_file acme a/x.md
  space_file acme a/y.md
  run wsm install acme/a/b/c
  [ "$status" -eq 0 ]
  [ "$(grep -c 'not in any space' <<< "$output")" -eq 1 ]
  [[ "$output" == *"not in any space, not linked: acme/a/x.md (and 1 more)"* ]]
  [ ! -e "$ORGS/acme/spaces/a/x.md" ]
}

@test "a file belongs to the nearest space above it; a new space.yml takes the files below it" {
  space_def acme a/b/c <<<'repositories: []'
  space_file acme a/b/c/top.md
  space_file acme a/b/c/d/deep.md
  wsm install acme/a/b/c >/dev/null
  [ -L "$ORGS/acme/spaces/a/b/c/d/deep.md" ]
  space_def acme a/b/c/d <<<'repositories: []'
  run wsm ls
  [[ "$output" == *$'acme/a/b/c\tpartial'*"1 leftover"* || "$output" == *$'acme/a/b/c\tok'* ]]
  run wsm install acme/a/b/c/d
  [ "$status" -eq 0 ]
  # its link was already right: only space.yml is new
  [[ "$output" == *"space acme/a/b/c/d"*"linked 1 of 2 file(s)"* ]]
  run wsm ls --json
  [ "$(yq -p json -r '.[] | select(.space == "acme/a/b/c") | .status' <<< "$output")" = ok ]
  [ "$(yq -p json -r '.[] | select(.space == "acme/a/b/c/d") | .status' <<< "$output")" = ok ]
}

@test "hidden directories are content, and a space.yml makes one a space" {
  space_def acme <<<'repositories: []'
  space_file acme .config/thing
  space_def acme .hidden/s <<<'repositories: []'
  run wsm install acme
  [ "$status" -eq 0 ]
  [ -L "$ORGS/acme/spaces/.config/thing" ]
  run wsm ls
  [[ "$output" == *"acme/.hidden/s"* ]]
}

# --- specs ---------------------------------------------------------------------------------

@test "a prefix is every space at or under it; an id that space, and the ones above it not installed" {
  space_def acme <<<'repositories: []'
  space_def acme a/b/c <<<'repositories: []'
  space_def acme z <<<'repositories: []'
  # a prefix is asked about: no terminal and no -y is 77, nothing linked; -n does not ask
  run wsm install acme/a/ </dev/null
  [ "$status" -eq 77 ]
  [ ! -e "$ORGS/acme/spaces/space.yml" ]
  run wsm install -n acme/a/ </dev/null
  [ "$status" -eq 0 ]
  [ "$(ninstalled)" -eq 0 ]
  run wsm install -y acme/a/
  [ "$status" -eq 0 ]
  [ "$(installed | tr '\n' ' ')" = "acme acme/a/b/c " ]
  run wsm install acme/z
  [ "$(installed | tr '\n' ' ')" = "acme acme/a/b/c acme/z " ]
}

@test "installing a space installs the spaces above it that are not, the root first (anfs-imyze R13)" {
  space_def acme <<<'repositories: []'
  space_def acme team <<<'repositories: []'
  space_def acme team/web <<<'repositories: []'
  space_file acme top.md
  run wsm install -n acme/team/web
  [ "$status" -eq 0 ]
  [[ "$output" == *"install acme: the space above acme/team/web"*"install acme/team: the space above acme/team/web"* ]] || { echo "$output"; false; }
  [ "$(ninstalled)" -eq 0 ]
  run wsm install acme/team/web
  [ "$status" -eq 0 ]
  [ "$(installed | tr '\n' ' ')" = "acme acme/team acme/team/web " ]
  [ -L "$ORGS/acme/spaces/top.md" ] && [ -L "$ORGS/acme/spaces/team/web/space.yml" ]
  # one above already installed is left as it is
  rm "$ORGS/acme/spaces/top.md"
  run wsm install acme/team/web
  [ "$status" -eq 0 ]
  [[ "$output" != *"the space above"* ]] || { echo "$output"; false; }
  [ ! -e "$ORGS/acme/spaces/top.md" ]
}

@test "several specs in one run" {
  mksource other >/dev/null
  space_def acme tech <<<'repositories: []'
  space_def other ops <<<'repositories: []'
  run wsm install -y acme/ other/ops
  [ "$status" -eq 0 ]
  [ -L "$ORGS/acme/spaces/tech/space.yml" ] && [ -L "$ORGS/other/spaces/ops/space.yml" ]
}

@test "a bare path comes from the highest-priority source that has it" {
  mksource other >/dev/null
  space_def acme main/tech <<<'repositories: []'
  space_def other main/tech <<<'# other'
  space_def other main/ops <<<'repositories: []'
  run wsm install main/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"space acme/main/tech"* ]]
  [[ "$(cat "$ORGS/acme/spaces/main/tech/space.yml")" == *$'\nrepositories: []' ]]
  # a bare prefix: the first source with a space under it
  run wsm install -y main/
  [ "$status" -eq 0 ]
  [ ! -e "$ORGS/other/spaces" ]
}

@test "an organisation's label that is also another's top-level directory names the organisation" {
  mksource other >/dev/null
  space_def acme other/x <<<'repositories: []'
  space_def other x <<<'repositories: []'
  run wsm install other/x
  [ "$status" -eq 0 ]
  [[ "$output" == *"space other/x"* ]]
  [ ! -e "$ORGS/acme/spaces" ]
}

@test "a spec that names nothing fails before anything is created" {
  space_def acme a <<<'repositories: []'
  run wsm install acme/a nowhere
  [ "$status" -eq 1 ]
  [[ "$output" == *"no space matches 'nowhere'"* ]]
  [ ! -e "$SPACES" ]
  # a source with no root space.yml: its label alone is no space
  run wsm install acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/ is every space in it"* ]]
}

@test "a spec that reads as a directory is refused: there is no DIR" {
  space_def acme a <<<'repositories: []'
  run wsm install acme/a "$HOME/x"
  [ "$status" -eq 64 ]
  run wsm install .
  [ "$status" -eq 64 ]
  [[ "$output" == *"'.' is a directory, not a space"* ]]
  for bad in .. acme/./a acme//a /abs '~/x' 'acme/m*'; do
    run wsm install "$bad"
    [ "$status" -eq 64 ]
  done
  [ ! -e "$SPACES" ]
}

# --- depends: (gone, units/machines/08) --------------------------------------------------

@test "depends: is gone: the space is invalid, saying so, and nothing is installed" {
  space_def acme main/org <<<'repositories: []'
  space_def acme main/tech <<<'depends: [main/org]'
  run wsm install acme/main/tech
  [ "$status" -eq 1 ]
  [[ "$output" == *"invalid space.yml, acme/main/tech not installed"* ]]
  [[ "$output" == *"depends: is gone (no space used it): install each space you need"* ]]
  [ ! -e "$ORGS/acme/spaces/main/org/space.yml" ]
  run wsm ls acme/main/tech
  [[ "$output" == *$'\tinvalid\t'*"depends: is gone"* ]]
}

# --- the root ------------------------------------------------------------------------------

@test "the spaces' home is XDG's, no setting: WSM_SPACES_HOME is not read; a link there is followed" {
  space_def acme a <<<'repositories: []'
  WSM_SPACES_HOME="$HOME/ws" run wsm install acme/a
  [ "$status" -eq 0 ]
  [ -L "$ORGS/acme/spaces/a/space.yml" ] && [ ! -e "$HOME/ws" ]
  wsm remove -y acme/a >/dev/null
  # elsewhere is the person's own link
  rm -rf "$SPACES"
  mkdir -p "$HOME/ws"
  ln -s "$HOME/ws" "$SPACES"
  run wsm install acme/a
  [ "$status" -eq 0 ]
  [ -L "$HOME/ws/acme/spaces/a/space.yml" ]
  run wsm ls acme/a --json
  [ "$(yq -p json -r '.[0] | .status + " " + .dir' <<< "$output")" = "ok $HOME/ws/acme/spaces/a" ]
}

@test "a fresh machine: the spaces go in XDG data, nothing in home outside XDG; ~/spaces is not read" {
  WEB=$(mkbare web)
  space_def acme <<EOF
repositories:
  - url: file://$WEB
EOF
  space_def acme mkt <<<'repositories: []'
  # what an old install left at the old default changes nothing
  mkdir -p "$HOME/spaces/acme"
  ln -s "$BATS_TEST_TMPDIR/srcs/acme/spaces/space.yml" "$HOME/spaces/acme/space.yml"
  run wsm install -y acme/
  [ "$status" -eq 0 ]
  [ "$SPACES" = "$HOME/.local/share/anfs/organizations" ]
  [ -L "$ORGS/acme/spaces/space.yml" ] && [ -d "$ORGS/acme/spaces/web/.git" ] && [ -f "$ORGS/acme/spaces/mkt/space.yml" ]
  rm -rf "$HOME/spaces"
  [ -z "$(ls -A "$HOME" | grep -vxE '\.config|\.local|\.cache')" ]
}

@test "a root inside a source checkout is refused" {
  space_def acme a <<<'repositories: []'
  mkdir -p "$BATS_TEST_TMPDIR/srcs/acme/inside" "${SPACES%/*}"
  ln -s "$BATS_TEST_TMPDIR/srcs/acme/inside" "$SPACES"
  run wsm install acme/a
  [ "$status" -ne 0 ]
  [[ "$output" == *"is inside the source acme"* ]]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/srcs/acme/inside")" ]
}

# --- linking -------------------------------------------------------------------------------

@test "links: absolute, to the source's canonical file; README and LICENSE kept, a re-run finds them linked" {
  local sd
  space_def acme a <<<'repositories: []'
  space_file acme a/README.md
  space_file acme a/LICENSE.txt
  wsm install acme/a >/dev/null
  sd=$(cd -P "$BATS_TEST_TMPDIR/srcs/acme/spaces" && pwd)
  [ "$(readlink "$ORGS/acme/spaces/a/space.yml")" = "$sd/a/space.yml" ]
  [ "$(readlink "$ORGS/acme/spaces/a/README.md")" = "$sd/a/README.md" ]
  [ -L "$ORGS/acme/spaces/a/LICENSE.txt" ]
  run wsm install acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"linked 0 of 3 file(s)"* ]]
}

@test "anything in the way fails the space before anything is linked, every file named" {
  space_def acme a <<<'repositories: []'
  space_file acme a/README.md
  space_file acme a/docs/n.md
  mkdir -p "$ORGS/acme/spaces/a/docs"
  echo mine > "$ORGS/acme/spaces/a/README.md"
  echo mine > "$ORGS/acme/spaces/a/docs/n.md"
  run wsm install acme/a
  [ "$status" -ne 0 ]
  [[ "$output" == *"in the way: ~/.local/share/anfs/organizations/acme/spaces/a/README.md"* ]]
  [[ "$output" == *"in the way: ~/.local/share/anfs/organizations/acme/spaces/a/docs/n.md"* ]]
  [[ "$output" == *"wsm install -f acme/a moves them aside"* ]]
  [ ! -e "$ORGS/acme/spaces/a/space.yml" ]
  [ "$(cat "$ORGS/acme/spaces/a/README.md")" = mine ]
}

@test "-f moves a file, a directory and a foreign link aside and links; remove leaves the backups" {
  local bk="$XDG_STATE_HOME/anfs/tools/wsm/backup/acme/a"
  space_def acme a <<<'repositories: []'
  space_file acme a/README.md
  space_file acme a/notes.md
  space_file acme a/link.md
  mkdir -p "$ORGS/acme/spaces/a/notes.md"
  echo mine > "$ORGS/acme/spaces/a/README.md"
  echo inside > "$ORGS/acme/spaces/a/notes.md/x"
  ln -s /etc/hosts "$ORGS/acme/spaces/a/link.md"
  run wsm install -f acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"moved aside ~/.local/share/anfs/organizations/acme/spaces/a/README.md -> ~/.local/state/anfs/tools/wsm/backup/acme/a/README.md"* ]] ||
    [[ "$output" == *"moved aside ~/.local/share/anfs/organizations/acme/spaces/a/README.md"* ]]
  [ "$(cat "$bk/README.md")" = mine ]
  [ "$(cat "$bk/notes.md/x")" = inside ]
  [ "$(readlink "$bk/link.md")" = /etc/hosts ]
  [ -L "$ORGS/acme/spaces/a/README.md" ] && [ -L "$ORGS/acme/spaces/a/notes.md" ] && [ -L "$ORGS/acme/spaces/a/link.md" ]
  # a second one goes beside the first
  rm "$ORGS/acme/spaces/a/README.md" && echo again > "$ORGS/acme/spaces/a/README.md"
  wsm install -f acme/a >/dev/null
  [ "$(cat "$bk/README.md.1")" = again ]
  run wsm remove -y acme/a
  [ "$status" -eq 0 ]
  [ "$(cat "$bk/README.md")" = mine ]
  [ ! -e "$ORGS/acme/spaces/a/README.md" ]
}

@test "a link into the source at a renamed path is replaced; a file gone from the source is unlinked" {
  local src="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  space_def acme a <<<'repositories: []'
  space_file acme a/gone.md
  space_file acme a/other.md
  space_file acme a/keep.md
  wsm install acme/a >/dev/null
  # keep.md's link points at another file of the space, as after a rename in the source
  rm "$ORGS/acme/spaces/a/keep.md"
  ln -s "../../../../sources/acme/spaces/a/other.md" "$ORGS/acme/spaces/a/keep.md"
  rm "$src/a/gone.md"
  space_file acme a/NEW.md
  run wsm install acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"linked 2 of 4 file(s), unlinked 1 leftover(s)"* ]]
  [ -L "$ORGS/acme/spaces/a/NEW.md" ]
  [ ! -e "$ORGS/acme/spaces/a/gone.md" ] && [ ! -L "$ORGS/acme/spaces/a/gone.md" ]
  [ "$(cat "$ORGS/acme/spaces/a/keep.md")" = a/keep.md ]
}

@test "a relative link (wsm before 0.52) is rewritten absolute on a re-run; an absolute one right stays" {
  local sd
  space_def acme a <<<'repositories: []'
  space_file acme a/README.md
  sd=$(cd -P "$BATS_TEST_TMPDIR/srcs/acme/spaces" && pwd)
  mkdir -p "$ORGS/acme/spaces/a"
  # as wsm 0.51 wrote them: relative, through where anfs keeps the source
  ln -s ../../../../sources/acme/anfs/spaces/a/space.yml "$ORGS/acme/spaces/a/space.yml"
  ln -s ../../../../sources/acme/anfs/spaces/a/README.md "$ORGS/acme/spaces/a/README.md"
  [ "$(cat "$ORGS/acme/spaces/a/README.md")" = a/README.md ]
  # read as installed (its space.yml a link to it), as before
  [ "$(installed)" = acme/a ]
  run wsm install acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"linked 2 of 2 file(s)"* ]]
  [ "$(readlink "$ORGS/acme/spaces/a/space.yml")" = "$sd/a/space.yml" ]
  [ "$(readlink "$ORGS/acme/spaces/a/README.md")" = "$sd/a/README.md" ]
  # idempotent: nothing rewritten
  local before
  before=$(ls -li "$ORGS/acme/spaces/a/space.yml" | awk '{print $1}')
  run wsm install acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"linked 0 of 2 file(s)"* ]]
  [ "$(ls -li "$ORGS/acme/spaces/a/space.yml" | awk '{print $1}')" = "$before" ]
  # an absolute link to the file another way (through where anfs keeps the source) stays
  rm "$ORGS/acme/spaces/a/README.md"
  ln -s "$HOME/.local/share/anfs/sources/acme/anfs/spaces/a/README.md" "$ORGS/acme/spaces/a/README.md"
  run wsm install acme/a
  [ "$status" -eq 0 ]
  [ "$(readlink "$ORGS/acme/spaces/a/README.md")" = "$HOME/.local/share/anfs/sources/acme/anfs/spaces/a/README.md" ]
  # what is not a link is never overwritten
  rm "$ORGS/acme/spaces/a/README.md"; echo mine > "$ORGS/acme/spaces/a/README.md"
  run wsm install acme/a
  [ "$status" -ne 0 ]
  [ "$(cat "$ORGS/acme/spaces/a/README.md")" = mine ]
}

@test "an installed space's directory moved to another depth keeps its links (rws -> rws/technical)" {
  space_def acme a <<<'repositories: []'
  space_file acme a/docs/n.md
  wsm install acme/a >/dev/null
  mkdir -p "$ORGS/acme/spaces/deep/er"
  mv "$ORGS/acme/spaces/a" "$ORGS/acme/spaces/deep/er/a"
  [ "$(cat "$ORGS/acme/spaces/deep/er/a/docs/n.md")" = a/docs/n.md ]
  grep -q '^id:' "$ORGS/acme/spaces/deep/er/a/space.yml"
}

@test "--dry-run reports but links, clones, moves and removes nothing" {
  local a
  a=$(mkbare alpha)
  space_def acme a <<YML
repositories:
  - url: $a
    path: repos/alpha
YML
  run wsm install acme/a --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"would link 1 of 1 file(s)"* ]]
  [[ "$output" == *"would clone repos/alpha"* ]]
  [ ! -e "$SPACES" ]
  mkdir -p "$ORGS/acme/spaces/a" && echo mine > "$ORGS/acme/spaces/a/space.yml"
  run wsm install -n -f acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"would move aside ~/.local/share/anfs/organizations/acme/spaces/a/space.yml"* ]]
  [ "$(cat "$ORGS/acme/spaces/a/space.yml")" = mine ]
  [ ! -e "$XDG_STATE_HOME/anfs/tools/wsm" ]
}

@test "install with no SPEC installs the space at ., which must hold a space.yml" {
  space_def acme a <<<'repositories: []'
  space_def acme a/b <<<'repositories: []'
  cd "$BATS_TEST_TMPDIR/srcs/acme/spaces/a/b"
  run wsm install
  [ "$status" -eq 0 ]
  [[ "$output" == *"install acme/a/b"* ]]
  # the space above it with it (anfs-imyze R13)
  [ -L "$ORGS/acme/spaces/a/space.yml" ]
  cd "$ORGS/acme/spaces"
  run wsm install
  [ "$status" -eq 64 ]
  cd "$ORGS/acme/spaces/a/b"
  run wsm install
  [ "$status" -eq 0 ]
  [[ "$output" == *"install acme/a/b"* ]]
}

# --- repositories --------------------------------------------------------------------------

@test "every installed space clones its own repositories, into the root, never the source" {
  local a b
  a=$(mkbare alpha) b=$(mkbare beta)
  printf 'repositories:\n  - url: %s\n    path: org-repo\n' "$a" | space_def acme
  printf 'repositories:\n  - url: %s\n    path: repos/beta\n' "$b" | space_def acme a/b
  run wsm install acme/a/b
  [ "$status" -eq 0 ]
  [ -f "$ORGS/acme/spaces/a/b/repos/beta/README" ]
  # the root space above it, installed with it, clones its own
  [ -d "$ORGS/acme/spaces/org-repo/.git" ]
  [ ! -e "$BATS_TEST_TMPDIR/srcs/acme/spaces/a/b/repos" ] && [ ! -e "$BATS_TEST_TMPDIR/srcs/acme/spaces/org-repo" ]
  run wsm install acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"present org-repo"* ]]
}

@test "a repository inside a child space, or holding one, is invalid" {
  local a
  a=$(mkbare alpha)
  space_def acme <<YML
repositories:
  - url: $a
    path: a/b/inside
  - url: $a
    path: a
YML
  space_def acme a/b <<<'repositories: []'
  run wsm install acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid repository acme/a/b/inside: inside the space acme/a/b"* ]]
  [[ "$output" == *"invalid repository acme/a: holds the space acme/a/b"* ]]
  [ ! -e "$ORGS/acme/spaces/a" ]
  run wsm repo ls --json
  [ "$(yq -p json -r '[.[] | .status] | join(" ")' <<< "$output")" = "invalid invalid" ]
}

@test "a repository's ref: is gone: the space is invalid, nothing cloned" {
  local a
  a=$(mkbare alpha other)
  space_def acme a <<YML
repositories:
  - url: $a
    path: repos/alpha
    ref: other
YML
  run wsm install acme/a
  [ "$status" -eq 1 ]
  [[ "$output" == *"repositories: $a: ref: is gone"* ]]
  [ ! -e "$ORGS/acme/spaces/a/repos/alpha" ]
}

@test "re-running keeps clones and never pulls" {
  local a
  a=$(mkbare alpha)
  space_def acme a <<YML
repositories:
  - url: $a
    path: repos/alpha
YML
  wsm install acme/a >/dev/null
  echo "local work" > "$ORGS/acme/spaces/a/repos/alpha/SCRATCH"
  run wsm install acme/a
  [ "$status" -eq 0 ]
  [[ "$output" == *"0 cloned, 1 present"* ]]
  [ -f "$ORGS/acme/spaces/a/repos/alpha/SCRATCH" ]
}

@test "a repository path that escapes its space is refused, and a failed clone leaves nothing" {
  space_def acme a <<'YML'
repositories:
  - url: file:///nowhere.git
    path: ../escaped
  - url: file:///definitely/not/a/repo.git
    path: repos/nope
YML
  run wsm install acme/a
  [ "$status" -ne 0 ]
  [[ "$output" == *"a path inside the space is needed"* ]]
  [[ "$output" == *"clone failed"* ]]
  [ ! -e "$ORGS/acme/spaces/escaped" ]
  [ ! -e "$ORGS/acme/spaces/a/repos/nope" ]
}

@test "a clone it has no access to says so in plain words, git's own words before it" {
  space_def acme mkt <<'YML'
repositories:
  - url: git@github.com:acme/private.git
YML
  # git as a host refusing it: no network, no ssh
  mkdir -p "$BATS_TEST_TMPDIR/fake"
  printf '#!/usr/bin/env bash\n[[ " $* " == *" clone "* ]] || exec %q "$@"\necho "ERROR: Repository not found." >&2\necho "fatal: Could not read from remote repository." >&2\nexit 128\n' \
    "$(command -v git)" > "$BATS_TEST_TMPDIR/fake/git"
  chmod +x "$BATS_TEST_TMPDIR/fake/git"
  PATH="$BATS_TEST_TMPDIR/fake:$PATH" run wsm install acme/mkt
  [ "$status" -ne 0 ]
  [[ "$output" == *"Repository not found."*"clone failed: git@github.com:acme/private.git: no access to it (a private repository"*"ask its owner for access, then wsm install acme/mkt again"* ]] || { echo "$output"; false; }
  [ ! -e "$ORGS/acme/spaces/mkt/private" ]
}

@test "a repository with no path clones where git clone would; two in one place fail the second" {
  local a b
  a=$(mkbare alpha) b=$(mkbare beta)
  space_def acme a <<YML
repositories:
  - url: $a
  - url: $b/
YML
  run wsm install acme/a
  [ "$status" -eq 0 ]
  [ -d "$ORGS/acme/spaces/a/alpha/.git" ] && [ -d "$ORGS/acme/spaces/a/beta/.git" ]
  run wsm repo ls acme/a
  [[ "$output" == *"acme/a/alpha"$'\t'clean* ]]

  mkdir -p "$BATS_TEST_TMPDIR/other"
  git clone -q --bare "$a" "$BATS_TEST_TMPDIR/other/alpha.git"
  space_def acme a <<YML
repositories:
  - url: $a
  - url: $BATS_TEST_TMPDIR/other/alpha.git
YML
  run wsm install acme/a
  [ "$status" -ne 0 ]
  [[ "$output" == *"two repositories in alpha"* ]]
}

# --- speed ---------------------------------------------------------------------------------

@test "a clone of 5000 files inside a space is never walked by ls or install" {
  local bin="$BATS_TEST_TMPDIR/bin" i
  space_def acme a <<<'repositories: []'
  space_file acme a/x.md
  wsm install acme/a >/dev/null
  mkdir -p "$ORGS/acme/spaces/a/big/.git" "$ORGS/acme/spaces/a/big/d"
  for i in $(seq 1 5000); do : > "$ORGS/acme/spaces/a/big/d/f$i"; done
  mkdir -p "$bin"
  printf '#!/bin/sh\necho "$*" >> "%s/finds"\nexec %s "$@"\n' "$BATS_TEST_TMPDIR" "$(command -v find)" > "$bin/find"
  chmod +x "$bin/find"
  PATH="$bin:$PATH" run wsm ls
  [ "$status" -eq 0 ]
  [[ "$output" == *$'acme/a\tok'* ]]
  PATH="$bin:$PATH" run wsm install acme/a
  [ "$status" -eq 0 ]
  run cat "$BATS_TEST_TMPDIR/finds"
  [ -n "$output" ]
  [[ "$output" != *"$SPACES"* ]]
}

# --- pcm.containers and pmm.machines (units/machines/08, anfs-98gdy) ------------------------

@test "pcm.containers and pmm.machines are their packages' blocks: in ls --json's sections, never started; the old keys are invalid" {
  space_def acme tech <<'YML'
pcm: {containers: [postgres, anfs/valkey]}
pmm: {machines: [debian-13]}
YML
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [ "$(wsm ls acme/tech --json | yq -p json -r '.[0].sections.pcm.containers | join(",")')" = "postgres,anfs/valkey" ]
  [ "$(wsm ls acme/tech --json | yq -p json -r '.[0].sections.pmm.machines | join(",")')" = "debian-13" ]
  [ "$(wsm ls acme/tech --json | yq -p json -r '.[0] | has("containers") or has("machines")')" = false ]
  [ "$(wsm show acme/tech --json | yq -p json -r 'has("containers") or has("machines")')" = false ]
  space_def acme ops <<'YML'
containers: [postgres]
machines: [debian-13]
YML
  run wsm install acme/ops
  [ "$status" -eq 1 ]
  [[ "$output" == *"containers: is the old shape: pcm.containers now (wsm migrate)"* ]]
  [[ "$output" == *"machines: is the old shape: pmm.machines now (wsm migrate)"* ]]
  [[ "$output" == *"next: wsm migrate acme/ops"* ]]
}

# --- organisations: another source mounts at its own name (anfs-t0r8s) -----------------------

# lgat: its default source (a root space, x) and its source lgat/marketing (a root space,
# social), each with a file
_org_tree() {
  mksource lgat >/dev/null
  mksource lgat/marketing >/dev/null
  space_def lgat <<<'repositories: []'
  space_def lgat x <<<'repositories: []'
  space_def lgat/marketing <<<'repositories: []'
  space_def lgat/marketing social <<<'repositories: []'
  space_file lgat/marketing social/post.md
}

@test "another source's spaces are <org>/<name>/<path>, installed at that path under the root" {
  _org_tree
  run wsm ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | grep '^lgat' | tr '\n' ' ')" = "lgat lgat/x lgat/marketing lgat/marketing/social " ]
  run wsm install lgat/marketing/social
  [ "$status" -eq 0 ]
  [[ "$output" == *"space lgat/marketing/social -> ~/.local/share/anfs/organizations/lgat/spaces/marketing/social"* ]]
  [ "$(cat "$ORGS/lgat/spaces/marketing/social/post.md")" = social/post.md ]
  # the spaces above it with it (anfs-imyze R13); a prefix: the other source's spaces, the
  # organisation's: all four
  [ "$(installed | tr '\n' ' ')" = "lgat lgat/marketing lgat/marketing/social " ]
  run wsm install -y lgat/marketing/
  [ "$(installed | tr '\n' ' ')" = "lgat lgat/marketing lgat/marketing/social " ]
  run wsm install -y lgat/
  [ "$(ninstalled)" -eq 4 ]
  [ -L "$ORGS/lgat/spaces/space.yml" ] && [ -L "$ORGS/lgat/spaces/marketing/space.yml" ]
  # the default source's leftovers walk does not take the other source's links for its own
  run wsm ls lgat
  [[ "$output" == $'lgat\tok\t'* ]]
  # a bare path finds it in the organisation's tree
  run wsm path marketing/social
  [ "$output" = "$ORGS/lgat/spaces/marketing/social" ]
  run wsm path -s lgat/marketing/social
  [ "$output" = "$HOME/.local/share/anfs/sources/lgat/marketing/spaces/social" ]
  # remove leaves the other source's spaces
  run wsm remove -y lgat/marketing/
  [ "$status" -eq 0 ]
  [ "$(installed | tr '\n' ' ')" = "lgat lgat/x " ]
  [ ! -e "$ORGS/lgat/spaces/marketing" ]
}

@test "the space at . in another source's tree; wsm create under its name creates it in that source" {
  _org_tree
  wsm install lgat/marketing/social >/dev/null
  cd "$ORGS/lgat/spaces/marketing/social"
  run wsm install
  [ "$status" -eq 0 ]
  [[ "$output" == "install lgat/marketing/social"* ]]
  run wsm create lgat/marketing/fresh
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/srcs/lgat/marketing/spaces/fresh/space.yml" ]
  [ ! -e "$BATS_TEST_TMPDIR/srcs/lgat/spaces/marketing" ]
  run wsm create lgat/plain
  [ -f "$BATS_TEST_TMPDIR/srcs/lgat/spaces/plain/space.yml" ]
}

@test "a default source's space under another source's label is not served: warned, and validate's error" {
  _org_tree
  space_def lgat marketing/old <<<'repositories: []'
  space_file lgat marketing/old/old.md
  run wsm ls
  [ "$status" -eq 0 ]
  [[ "$output" == *"lgat/marketing: the source lgat/marketing is mounted there, so lgat's spaces under marketing/ are not served"* ]]
  [[ "$(cut -f1 <<< "$output")" != *lgat/marketing/old* ]]
  run wsm validate lgat/marketing/old
  [ "$status" -eq 1 ]
  [[ "$output" == *$'lgat/marketing/old\terror\tspace\tthe source lgat/marketing is mounted there'*"another source's label may not be a space of the default source's"* ]]
  # a prefix: the error row beside the served spaces' rows
  run wsm validate lgat/
  [ "$status" -eq 1 ]
  [[ "$output" == *$'lgat/marketing/social\tok'* && "$output" == *$'lgat/marketing/old\terror'* ]]
  # nor may a default source's repository sit where the other source mounts
  space_def lgat <<<'repositories: [{url: "file:///x/r.git", path: marketing/r}]'
  run wsm validate lgat
  [ "$status" -eq 1 ]
  [[ "$output" == *"invalid repository lgat/marketing/r: inside the source lgat/marketing"* ]]
}
