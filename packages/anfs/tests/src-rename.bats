#!/usr/bin/env bats
# `anfs src rename <old> <new>` (lib/anfs/rename.sh, anfs-3p0x): a source with packages installed
# by the real ppm (one claimed by a package of another source, one by a stack's label) is renamed:
# the clone, the list, every tracker, by: label and claim, the stack, psm, pmm and callback records
# and every link follow; nothing is removed and no hook runs. Also the clone already moved by hand
# (sources/<old> a link to sources/<new>, a tracker under both names), -n, --json and the
# refusals. The real anfs and ppm in a temp HOME (every XDG directory in it).
# Run: bats packages/anfs/tests/src-rename.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL ANFS_RECORD_HELD $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

load not

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  W=$(cd "$packages" && pwd)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  S="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$tools" "$S" "$HOME/.cache/anfs/updated"
  ln -s "$W/anfs/home/.local/lib/anfs" "$HOME/.local/lib/anfs"
  ln -s "$W/ppm/home/.local/lib/ppm" "$HOME/.local/lib/ppm"
  for t in bash git yq perl; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS PPM_STATE_HOME PSM_STATE_HOME PMM_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" WSM_SPACES_HOME="$HOME/spaces"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_EVENTS=off ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  ST="$XDG_STATE_HOME"
  MARK="$T/hooks"
  : > "$MARK"
  cat > "$HOME/.config/anfs/user.yml" <<'YML'
# mine
sources:
  core: {url: file:///x/core.git}
  user: {url: file:///x/user.git}
YML
  printf 'sources: {}\n' > "$HOME/.config/anfs/system.yml"
  date +%s > "$HOME/.cache/anfs/updated/user"; date +%s > "$HOME/.cache/anfs/updated/core"

  # user/lib: a file, hooks that leave a mark; user/app depends on it and has a directory link;
  # core/consumer, a higher source's, depends on it too (a dependency is in its own source or a
  # lower one)
  pkg user lib; put user packages/lib/home/.config/lib/rc lib; hooks user lib
  pkg user app "depends: [lib]"$'\n'"links: [.local/lib/app/]"
  put user packages/app/home/.config/app/rc app; put user packages/app/home/.local/lib/app/a.sh a
  pkg core consumer "depends: [lib]"; put core packages/consumer/home/.config/consumer/rc c
  put user skills/sk/SKILL.md "# sk"
  put user spaces/space.yml "id: abcdefghij"
  put user spaces/notes.md notes
  for t in user core; do git init -q -b main "$S/$t"; git -C "$S/$t" add -A; git -C "$S/$t" commit -qm init; done

  P install -y user/app core/consumer
  P install -y --by stack:user/s user/lib
  [ "$(yq -r '.by | join(" ")' "$ST/ppm/installed/user/lib.yml")" = "dep:core/consumer dep:user/app manual stack:user/s" ] ||
    [ "$(yq -r '.by | sort | join(" ")' "$ST/ppm/installed/user/lib.yml")" = "dep:core/consumer dep:user/app stack:user/s" ]

  # what the other tools recorded (as each writes it)
  mkdir -p "$ST/anfs/stacks/user" "$ST/anfs/callbacks" "$ST/psm" "$XDG_DATA_HOME/pmm/machines/user-vm" \
    "$HOME/.agents/skills" "$HOME/spaces/user" "$ST/ppm/backup"
  cat > "$ST/anfs/stacks/user/s.yml" <<'YML'
stack: user/s
version: "0.1.0"
resources:
  - { kind: packages, resource: "user/lib", from: "user/s" }
  - { kind: packages, resource: "core/consumer", from: "user/s" }
YML
  printf 'user/lib: lib_changed\ncore/consumer: c_changed\n' > "$ST/anfs/callbacks/ppm.yml"
  cat > "$ST/psm/skills.yml" <<YML
skills:
  - {address: user/sk, asked: [user/sk, sk], name: sk, how: link, scope: user, dir: $S/user/skills/sk, by: [manual, "stack:user/s"]}
  - {address: user/repo, name: "*", how: npx, scope: user, repo: user/repo, by: [manual]}
YML
  ln -s ../../.local/share/anfs/sources/user/skills/sk "$HOME/.agents/skills/sk"
  printf 'image: user/img\narch: arm64\nfile: %s/user/machines/vm/machine.yml\n' "$S" > "$XDG_DATA_HOME/pmm/machines/user-vm/state.yml"
  chmod 600 "$XDG_DATA_HOME/pmm/machines/user-vm/state.yml"
  printf '.config/extra/rc:\n  claimant: user/app\n  owner: core/consumer\n' > "$ST/ppm/installed/claims.yml"
  printf 'user/lib\t.config/lib/old\n' > "$ST/ppm/backup/manifest"
  ln -s ../../.local/share/anfs/sources/user/spaces/space.yml "$HOME/spaces/user/space.yml"
  ln -s ../../.local/share/anfs/sources/user/spaces/notes.md "$HOME/spaces/user/notes.md"
  echo mine > "$HOME/spaces/user/scratch.txt"
}

P() { bash "$W/ppm/home/.local/bin/ppm" "$@" </dev/null; }
A() { bash "$W/anfs/home/.local/bin/anfs" "$@" </dev/null; }

# packages/<name> in source <src>, package.yml with [extra lines]
pkg() { mkdir -p "$S/$1/packages/$2"; printf 'version: 0.1.0\n%s\n' "${3:-}" > "$S/$1/packages/$2/package.yml"; }
put() { mkdir -p "$(dirname "$S/$1/$2")"; printf '%s\n' "$3" > "$S/$1/$2"; }
hooks() {
  cat > "$S/$1/packages/$2/install.sh" <<EOF
pre_remove() { echo pre_remove $1/$2 >> "$MARK"; }
lib_changed() { :; }
post_remove() { echo post_remove $1/$2 >> "$MARK"; }
EOF
}

# Everything under $HOME but the sources: each path, a link's text, a file's bytes
snapshot() {
  (cd "$HOME" && find . -path ./.local/share/anfs/sources -prune -o -print | LC_ALL=C sort | while IFS= read -r p; do
    if [[ -L "$p" ]]; then echo "$p -> $(readlink "$p")"
    elif [[ -f "$p" ]]; then echo "$p: $(cksum < "$p")"
    else echo "$p"; fi
  done)
  ls -la "$S"
}

# Every link under $HOME (the sources but) that goes through sources/user
old_links() {
  (cd "$HOME" && find . -path ./.local/share/anfs/sources -prune -o -type l -print | while IFS= read -r p; do
    case "$(readlink "$p")" in *sources/user/*|*sources/user) echo "$p" ;; esac
  done)
}

# What the state still says about user/: file and line (the event log and run logs are history; an
# npx skill's user/repo is GitHub's)
old_state() {
  grep -rnE '(^|[^A-Za-z0-9_.-])user/|sources/user' "$ST" "$XDG_DATA_HOME/pmm" "$HOME/.config/anfs" 2>/dev/null |
    grep -v -e '/anfs/events/' -e '/anfs/runs/' -e '\.log:' -e 'how: npx' || true
}

# The links that ppm made, each checked to resolve into sources/mine, relative
links_follow() {
  local l t
  for l in .config/lib/rc .config/app/rc .local/lib/app .config/consumer/rc .agents/skills/sk spaces/mine/space.yml; do
    [ -L "$HOME/$l" ] || { echo "not a link: $l"; return 1; }
    t=$(readlink "$HOME/$l")
    [[ "$t" != /* ]] || { echo "absolute: $l -> $t"; return 1; }
    [ -e "$HOME/$l" ] || { echo "dangling: $l -> $t"; return 1; }
  done
  [[ "$(readlink "$HOME/.config/lib/rc")" == ../../.local/share/anfs/sources/mine/packages/lib/home/.config/lib/rc ]]
  [[ "$(readlink "$HOME/.local/lib/app")" == ../share/anfs/sources/mine/packages/app/home/.local/lib/app ]]
  [[ "$(readlink "$HOME/.agents/skills/sk")" == ../../.local/share/anfs/sources/mine/skills/sk ]]
}

records_follow() {
  local I="$ST/ppm/installed"
  [ -f "$I/mine/lib.yml" ] && [ -f "$I/mine/app.yml" ] && [ -f "$I/core/consumer.yml" ] && [ ! -e "$I/user" ]
  [ "$(yq -r '.by | sort | join(" ")' "$I/mine/lib.yml")" = "dep:core/consumer dep:mine/app stack:mine/s" ] ||
    [ "$(yq -r '.by | sort | join(" ")' "$I/mine/lib.yml")" = "dep:core/consumer dep:mine/app manual stack:mine/s" ]
  [ "$(yq -r '.version' "$I/mine/lib.yml")" = 0.1.0 ]
  [ "$(yq -r '.[".config/extra/rc"].claimant' "$I/claims.yml")" = mine/app ]
  [ "$(cut -f1 "$ST/ppm/backup/manifest")" = mine/lib ]
  [ "$(yq -r 'keys | join(" ")' "$ST/anfs/callbacks/ppm.yml")" = "mine/lib core/consumer" ]
  [ "$(yq -r '.stack + " " + ([.resources[] | .resource + "<" + .from] | join(" "))' "$ST/anfs/stacks/mine/s.yml")" = \
    "mine/s mine/lib<mine/s core/consumer<mine/s" ]
  [ ! -e "$ST/anfs/stacks/user" ]
  [ "$(yq -r '.skills[0] | .address + " " + (.asked | join(",")) + " " + (.by | join(","))' "$ST/psm/skills.yml")" = "mine/sk mine/sk,sk manual,stack:mine/s" ]
  [ "$(yq -r '.skills[0].dir' "$ST/psm/skills.yml")" = "$S/mine/skills/sk" ]
  # an npx skill's owner/repo is GitHub's
  [ "$(yq -r '.skills[1].address' "$ST/psm/skills.yml")" = user/repo ]
  [ "$(yq -r '.image + " " + .file' "$XDG_DATA_HOME/pmm/machines/user-vm/state.yml")" = "mine/img $S/mine/machines/vm/machine.yml" ]
  [ "$(stat -c %a "$XDG_DATA_HOME/pmm/machines/user-vm/state.yml" 2>/dev/null || stat -f %Lp "$XDG_DATA_HOME/pmm/machines/user-vm/state.yml")" = 600 ]
}

@test "-n prints the plan and changes nothing" {
  local before
  before=$(snapshot)
  run A src rename -n user mine
  [ "$status" -eq 0 ]
  [[ "$output" == *"sources/user"*"move"*"sources/mine"* ]]
  [[ "$output" == *"installed/user/"*"move"*"2 trackers"* ]]
  [[ "$output" == *"links"*"relink"* ]]
  [[ "$output" == *"Would rename user to mine"* ]]
  [ "$(snapshot)" = "$before" ]
}

@test "a renamed source: clone, list, records, claims and links follow; nothing removed, no hook" {
  local files_before
  files_before=$(cd "$S/user" && find . -path ./.git -prune -o -type f -print | sort)
  run A src rename user mine
  [ "$status" -eq 0 ]
  [[ "$output" == *"Renamed user to mine"*"nothing removed"* ]]
  # the clone moved whole, and the old name is gone
  [ -d "$S/mine/.git" ] && [ ! -e "$S/user" ] && [ ! -L "$S/user" ]
  [ "$(cd "$S/mine" && find . -path ./.git -prune -o -type f -print | sort)" = "$files_before" ]
  [ -f "$HOME/.cache/anfs/updated/mine" ] && [ ! -e "$HOME/.cache/anfs/updated/user" ]
  [ "$(yq -r '.sources | keys | join(" ")' "$HOME/.config/anfs/user.yml")" = "core mine" ]
  grep -q '^# mine' "$HOME/.config/anfs/user.yml"
  records_follow
  links_follow
  # the spaces directory moved, with what is yours in it
  [ "$(cat "$HOME/spaces/mine/scratch.txt")" = mine ] && [ ! -e "$HOME/spaces/user" ]
  [ -z "$(old_links)" ]
  [ -z "$(old_state)" ]
  # no hook ran, nothing was removed
  [ ! -s "$MARK" ]
  # ppm sees the new names, installed, with their claims
  ANFS_TABLE=json run --separate-stderr P list --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.[] | select(.status == "installed") | .package] | sort | join(" ")' <<< "$output")" = "core/consumer mine/app mine/lib" ]
  # a remove by hand keeps it: the renamed claims still ask for it
  run P remove -y mine/lib
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   mine/lib: still asked for by dep:mine/app,dep:core/consumer,stack:mine/s"* ]]
  [ -f "$ST/ppm/installed/mine/lib.yml" ] && [ -L "$HOME/.config/lib/rc" ]
  [ ! -s "$MARK" ]
  # once more: nothing names user
  run A src rename user mine
  [ "$status" -eq 69 ]
}

@test "the clone moved by hand (sources/user a link to mine, a tracker under both): finished, merged" {
  mv "$S/user" "$S/mine"
  ln -s mine "$S/user"
  mv "$HOME/.cache/anfs/updated/user" "$HOME/.cache/anfs/updated/mine"
  yq -i '.sources |= with_entries(select(.key == "user").key = "mine")' "$HOME/.config/anfs/user.yml"
  # install -f under the new name, as was done by hand: a second tracker for lib
  P install -y -f mine/lib
  [ -f "$ST/ppm/installed/mine/lib.yml" ] && [ -f "$ST/ppm/installed/user/lib.yml" ]
  run A src rename -n user mine
  [ "$status" -eq 0 ]
  [[ "$output" == *"1 merged into the one mine has (lib)"* ]]
  [[ "$output" == *"sources/user"*"unlink"* ]]
  run A src rename user mine
  [ "$status" -eq 0 ]
  [ -d "$S/mine/.git" ] && [ ! -L "$S/user" ] && [ ! -e "$S/user" ]
  records_follow
  # the merged tracker asks as both did
  [[ " $(yq -r '.by | join(" ")' "$ST/ppm/installed/mine/lib.yml") " == *" manual "* ]]
  links_follow
  [ -z "$(old_links)" ]
  [ -z "$(old_state)" ]
  [ ! -s "$MARK" ]
}

@test "--json: one line per change, then the summary" {
  run A --json src rename user mine
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | grep '^{"item"' | sed 's/.*"status":"\([a-z]*\)".*/\1/' | sort -u | tr '\n' ' ')" = "moved relinked rewritten unlinked " ]
  [[ "$(printf '%s\n' "$output" | tail -1)" == '{"summary":"Renamed user to mine:'*'"exit":0}' ]]
}

@test "refused: <new> is another clone, another source's URL, an old-format list; nothing changes" {
  local before
  git init -q -b main "$S/other"
  mv "$S/other" "$S/mine"
  before=$(snapshot)
  run A src rename user mine
  [ "$status" -eq 1 ]
  [[ "$output" == *"refused"*"is there already: a different source"* ]]
  [ "$(snapshot)" = "$before" ]
  rm -rf "$S/mine"

  yq -i '.sources.mine = {"url": "file:///x/other.git"}' "$HOME/.config/anfs/user.yml"
  run A src rename user mine
  [ "$status" -eq 1 ]
  [[ "$output" == *"mine is a different source"* ]]
  yq -i 'del(.sources.mine)' "$HOME/.config/anfs/user.yml"

  printf 'file:///x/user.git  user\n' > "$HOME/.config/anfs/user.list"
  rm "$HOME/.config/anfs/user.yml"
  before=$(snapshot)
  run A src rename user mine
  [ "$status" -eq 1 ]
  [[ "$output" == *"user.list is a source list in the old format: write it as user.yml"* ]]
  [ "$(snapshot)" = "$before" ]

  run A src rename core core
  [ "$status" -eq 1 ]
}
