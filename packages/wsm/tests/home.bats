#!/usr/bin/env bats
# wsm home (anfs-46eb9): the spaces' home and the work home default to XDG, beside the sources
# ($XDG_DATA_HOME/anfs/spaces and .../work); a machine whose files are still at the old defaults,
# ~/spaces and ~/work, keeps using them (old) until `wsm home move` moves both: one rename each,
# then the links in them and into them, the git worktrees (real ones: a job's of a space's clone,
# one by hand of a source's checkout, one elsewhere of a space's clone), a job's .job.yml, anfsd's
# record, agm's (agm __home_move) and a harness adapter's records point at the new place, and
# nothing names the old. Silent when done, -n the plan and nothing changed, --back the way back
# (the setting as it was), --to another place (WSM_SPACES_HOME set), refused when the new place is
# taken.
# Run: bats packages/wsm/tests/home.bats

bats_require_minimum_version 1.5.0
load helper
setup() {
  wsm_setup
  unset WSM_SPACES_HOME WSM_SPACES_HOME_SHELL ANFS_WORK_HOME
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  NEWS="$HOME/.local/share/anfs/spaces" NEWW="$HOME/.local/share/anfs/work"
  WEB=$(mkbare web)
  mksource acme >/dev/null
  # a source's checkout with a git history (a worktree of it is made by hand in ~/work)
  KSRC=$(mksource acme/kernel)
  git -C "$KSRC" init -q -b main && echo k > "$KSRC/README" && git -C "$KSRC" add -A && git -C "$KSRC" commit -q -m k
  space_def acme <<EOF
repositories:
  - url: file://$WEB
EOF
  space_def acme mkt <<<'repositories: []'
  space_file acme notes.md
  # installed the way the old default did: into ~/spaces
  mkdir -p "$HOME/spaces"
  WSM_SPACES_HOME="$HOME/spaces" wsm install -y acme/ >/dev/null 2>&1
  [ -L "$HOME/spaces/acme/space.yml" ]
  [ -d "$HOME/spaces/acme/web/.git" ]
  OLDW="$HOME/spaces/acme/web"
  # a job of the space's clone, a worktree by hand of the source's, one elsewhere
  mkdir -p "$HOME/work/j1"
  git -C "$OLDW" worktree add -q -b j1 "$HOME/work/j1/web" HEAD
  printf 'branch: j1\nnumber: 1\nrepos:\n  - {name: web, origin: "%s", base: x, main: main}\n' "$OLDW" > "$HOME/work/j1/.job.yml"
  git -C "$KSRC" worktree add -q -b hand "$HOME/work/hand-kernel" HEAD
  git -C "$OLDW" worktree add -q -b far "$T/elsewhere/web-far" HEAD
  # a link elsewhere into the spaces (mise's trust), anfsd's record of a space.yml
  mkdir -p "$XDG_STATE_HOME/mise/trusted-configs" "$ANFSD_STATE_HOME/policy"
  echo '[tools]' > "$HOME/spaces/acme/mise.toml"
  ln -s "$HOME/spaces/acme/mise.toml" "$XDG_STATE_HOME/mise/trusted-configs/acme-mise.toml"
  printf '{\n  "space": "acme",\n  "file": "%s/spaces/acme/space.yml"\n}\n' "$HOME" > "$ANFSD_STATE_HOME/policy/x.json"
  # a record of agm's naming a file in the spaces (agm __home_move is agm's part)
  mkdir -p "$HOME/.local/bin" "$XDG_STATE_HOME/agm"
  ln -s "$BATS_TEST_DIRNAME/../../agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  printf '{"links":["%s/spaces/acme/notes.md"]}\n' "$HOME" > "$XDG_STATE_HOME/agm/r.json"
  # a harness adapter: it says what it would move and records what it moved
  mkdir -p "$HOME/.local/lib/wsm.d/fake"
  cat > "$HOME/.local/lib/wsm.d/fake/home" <<'EOF'
#!/usr/bin/env bash
printf '%s\t%s\n' "$2/rec" "$3/rec"
[[ "$1" != move ]] || echo "$2 $3" >> "$HOME/fake.moves"
EOF
  chmod +x "$HOME/.local/lib/wsm.d/fake/home"
}

# Every link under <dir> resolves (none dangling)
no_dangling() { [ -z "$(find "$1" -type l ! -exec test -e {} \; -print 2>/dev/null)" ]; }
# git works in <worktree>, and its repository lists it at <path>
wt_ok() {
  git -C "$1" status --short >/dev/null
  [ "$(git -C "$1" rev-parse --show-toplevel)" = "$(cd -P "$1" && pwd -P)" ]
  git -C "$1" worktree list --porcelain | grep -qxF "worktree $(cd -P "$1" && pwd -P)"
}

@test "the defaults are XDG's; the old places are used while the files are there" {
  run wsm home ls --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.home == "spaces") | .status' <<< "$output")" = old ]
  [ "$(yq -p json -r '.[] | select(.home == "work") | .status' <<< "$output")" = old ]
  [ "$(yq -p json -r '.[] | select(.home == "spaces") | .default' <<< "$output")" = "$NEWS" ]
  [ "$(wsm home path)" = "$HOME/spaces" ]
  # the work home has no job of agm's here by hand only: old for the move, the default for agm
  [ "$(wsm home path work)" = "$HOME/work" ]
  # a fresh machine: nothing in home outside XDG
  rm -rf "$HOME/spaces" "$HOME/work"
  [ "$(wsm home path)" = "$NEWS" ] && [ "$(wsm home path work)" = "$NEWW" ]
}

@test "a fresh machine: wsm install puts the spaces in XDG data, and nothing in home outside XDG" {
  rm -rf "$HOME/spaces" "$HOME/work" "$HOME/.local/lib/wsm.d"
  run wsm install -y acme/
  [ "$status" -eq 0 ]
  [ -L "$NEWS/acme/space.yml" ] && [ -d "$NEWS/acme/web/.git" ] && [ -f "$NEWS/acme/mkt/space.yml" ]
  [ -z "$(ls -A "$HOME" | grep -vxE '\.config|\.local|\.cache')" ]
}

@test "the environment wins; wsm's own shell export, and a stale ~/spaces, do not" {
  [ "$(WSM_SPACES_HOME=/x wsm home path)" = /x ]
  [ "$(WSM_SPACES_HOME=/x WSM_SPACES_HOME_SHELL=/x wsm home path)" = "$HOME/spaces" ]
  mv "$HOME/spaces" "$T/gone"
  [ "$(WSM_SPACES_HOME="$HOME/spaces" wsm home path)" = "$HOME/spaces" ]
  mkdir -p "$NEWS"
  [ "$(WSM_SPACES_HOME="$HOME/spaces" wsm home path)" = "$NEWS" ]
}

@test "home move -n: every step, nothing changed" {
  run wsm home move -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"spaces"*"move"*"~/spaces -> ~/.local/share/anfs/spaces"* ]]
  [[ "$output" == *"work"*"move"*"~/work -> ~/.local/share/anfs/work"* ]]
  [[ "$output" == *"/acme/space.yml"*"link"* ]]
  [[ "$output" == *"trusted-configs/acme-mise.toml"*"link"* ]]
  [[ "$output" == *"j1/web"*"repair"* && "$output" == *"hand-kernel"*"repair"* ]]
  [[ "$output" == *"j1/.job.yml"*"edit"* && "$output" == *"policy/x.json"*"edit"* ]]
  [[ "$output" == *"agm/r.json"*"edit"*"agm's"* ]]
  grep -qF "$HOME/spaces/acme" "$XDG_STATE_HOME/agm/r.json"
  [[ "$output" == *"~/spaces/rec"*"move"*"(fake's)"* ]]
  [ -d "$HOME/spaces" ] && [ -d "$HOME/work" ] && [ ! -e "$NEWS" ] && [ ! -e "$HOME/fake.moves" ]
  run wsm home move -n --json
  [ "$status" -eq 0 ]
  while IFS= read -r l; do jq -e . <<< "$l" >/dev/null; done <<< "$output"
}

@test "home move: both homes, and nothing names the old places" {
  run wsm home move
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -e "$HOME/spaces" ] && [ ! -e "$HOME/work" ]
  [ -L "$NEWS/acme/space.yml" ] && [ -f "$NEWS/acme/notes.md" ]
  no_dangling "$NEWS" && no_dangling "$XDG_STATE_HOME"
  [ "$(readlink "$XDG_STATE_HOME/mise/trusted-configs/acme-mise.toml")" = "$NEWS/acme/mise.toml" ]
  # the spaces are installed where they are now
  [ "$(ls_field acme status)" = ok ] && [ "$(ls_field acme missing)$(ls_field acme wrong)" = 00 ]
  [ "$(wsm path acme)" = "$NEWS/acme" ]
  # git: the job's worktree, the one by hand, the one elsewhere
  wt_ok "$NEWW/j1/web" && wt_ok "$NEWW/hand-kernel" && wt_ok "$T/elsewhere/web-far"
  [ "$(git -C "$NEWW/j1/web" rev-parse --git-common-dir)" = "$NEWS/acme/web/.git" ]
  # the records
  [ "$(yq -r '.repos[0].origin' "$NEWW/j1/.job.yml")" = "$NEWS/acme/web" ]
  [ "$(jq -r .file "$ANFSD_STATE_HOME/policy/x.json")" = "$NEWS/acme/space.yml" ]
  [ "$(jq -r '.links[0]' "$XDG_STATE_HOME/agm/r.json")" = "$NEWS/acme/notes.md" ]
  [ "$(cat "$HOME/fake.moves")" = "$HOME/spaces $NEWS"$'\n'"$HOME/work $NEWW" ]
  run grep -rlF -e "$HOME/spaces" -e "$HOME/work/" "$NEWW/j1/.job.yml" "$ANFSD_STATE_HOME" "$NEWS/acme/web/.git/worktrees"
  [ -z "$output" ]
  # the defaults: no setting written
  [ ! -e "$WSM_CONFIG_HOME/wsm.local.env" ] || ! grep -q WSM_SPACES_HOME "$WSM_CONFIG_HOME/wsm.local.env"
  run wsm home ls --json
  [ "$(yq -p json -r '[.[].status] | join(" ")' <<< "$output")" = "default default" ]
  [ "$(yq -p json -r '.[0].previous' <<< "$output")" = "$HOME/spaces" ]
  # again: nothing to do
  run wsm home move -v
  [ "$status" -eq 0 ]
  [[ "$output" == *"spaces"*"kept"*"already"* ]]
}

@test "home move --back: each home where it was, everything with it" {
  wsm home move
  run wsm home move --back
  [ "$status" -eq 0 ]
  [ -L "$HOME/spaces/acme/space.yml" ] && [ ! -e "$NEWS" ] && [ ! -e "$NEWW" ]
  no_dangling "$HOME/spaces" && no_dangling "$XDG_STATE_HOME"
  wt_ok "$HOME/work/j1/web" && wt_ok "$HOME/work/hand-kernel" && wt_ok "$T/elsewhere/web-far"
  [ "$(yq -r '.repos[0].origin' "$HOME/work/j1/.job.yml")" = "$OLDW" ]
  [ "$(wsm home path)" = "$HOME/spaces" ]
  [ "$(ls_field acme status)" = ok ] && [ "$(ls_field acme missing)$(ls_field acme wrong)" = 00 ]
}

@test "home move spaces --to DIR: the setting follows, and --back takes it out" {
  run wsm home move spaces --to "$HOME/ws"
  [ "$status" -eq 0 ]
  grep -qx 'WSM_SPACES_HOME=~/ws' "$WSM_CONFIG_HOME/wsm.local.env"
  [ "$(wsm home path)" = "$HOME/ws" ]
  [ "$(wsm home ls --json | yq -p json -r '.[0].status')" = setting ]
  [ -d "$HOME/work/j1" ]
  wt_ok "$HOME/work/j1/web"
  run wsm home move --back spaces
  [ "$status" -eq 0 ]
  ! grep -q WSM_SPACES_HOME "$WSM_CONFIG_HOME/wsm.local.env"
  [ "$(wsm home path)" = "$HOME/spaces" ]
  run wsm home move work --to "$HOME/w2"
  [ "$status" -eq 64 ]
}

@test "home move refuses a place that is taken, and moves nothing" {
  mkdir -p "$NEWS/x"
  run wsm home move
  [ "$status" -eq 73 ]
  [ -d "$HOME/spaces/acme" ] && [ -d "$HOME/work/j1" ]
}

@test "home move -n: an adapter with nothing to move for a home is no failure" {
  cat > "$HOME/.local/lib/wsm.d/fake/home" <<'SH'
#!/usr/bin/env bash
# plans nothing for either home (as a harness's real adapter does for a work home no session used)
exit 0
SH
  chmod +x "$HOME/.local/lib/wsm.d/fake/home"
  run wsm home move -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"work"*"move"*"~/work -> ~/.local/share/anfs/work"* ]]
}
