#!/usr/bin/env bats
# anfs migrate (lib/anfs/migrate.sh; anfs-384f5, planet): the frame and core's passes. A fake host
# in a temp HOME (every XDG directory in it): two organisations' spaces with subspaces, a space's
# links to the sources, a clone in a space, a job with worktrees of a source's clone and of a
# space's clone, a library's absolute link into a space (a local gem's), a relative link into a job,
# a service's unit and a settings file naming the old places, the event log. The steps are the
# fixture's (fixtures/migrate/step), declared through _ANFS_MIGRATE_DECLARED; no service, ppm, podman
# or network is reached.
# Run: bats packages/core/tests/migrate.bats

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  STEP="$BATS_TEST_DIRNAME/fixtures/migrate/step"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  LIB="$(cd -P "$packages/../distro/lib/anfs" && pwd -P)"
  export ANFS_LIB="$LIB"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/bin" "$tools"
  for t in bash git yq jq perl; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME _ANFS_SOURCES_DIR
  unset $(compgen -v | grep -E '^ANFS_[A-Z]+_[A-Z]+_HOME$') ANFS_PCM_CONFIG_HOME ANFS_PCM_DATA_HOME ANFS_PCM_STATE_HOME ANFS_PCM_CACHE_HOME
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv _ANFS_MACHINE_DEFAULT= GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export _ANFS_MIGRATE_SERVICES=""
  export _ANFS_MIGRATE_DECLARED="[{\"package\":\"t/jobs\",\"status\":\"installed\",\"value\":{\"order\":20,\"run\":[\"$STEP\",\"jobs\"]}},
    {\"package\":\"t/spaces\",\"status\":\"installed\",\"value\":{\"order\":10,\"run\":[\"$STEP\",\"spaces\"]}},
    {\"package\":\"t/other\",\"status\":null,\"value\":{\"order\":5}}]"
  D="$HOME/.local/share/anfs"
  O="$D/organizations"
}

# The host as it was before planet
old_host() {
  git init -q "$D/sources/o1/kernel"
  git -C "$D/sources/o1/kernel" commit -q --allow-empty -m init
  mkdir -p "$D/spaces/o1/tech" "$D/spaces/o2/web/sub"
  : > "$D/spaces/o1/space.yml"; : > "$D/spaces/o1/tech/space.yml"; : > "$D/spaces/o2/web/space.yml"; : > "$D/spaces/o2/web/sub/space.yml"
  ln -s ../../../sources/o1/kernel "$D/spaces/o1/tech/kernel"
  git init -q "$D/spaces/o1/tech/site"
  git -C "$D/spaces/o1/tech/site" commit -q --allow-empty -m init
  mkdir -p "$D/spaces/o1/tech/site/lib"
  mkdir -p "$D/jobs/j1"
  echo o1 > "$D/jobs/j1/org"
  git -C "$D/sources/o1/kernel" worktree add -q -b j1 "$D/jobs/j1/kernel"
  git -C "$D/spaces/o1/tech/site" worktree add -q -b j1 "$D/jobs/j1/site"
  printf 'branch: j1\nrepos:\n  - {name: kernel, origin: %s}\n  - {name: site, origin: %s}\n' \
    "$D/sources/o1/kernel" "$D/spaces/o1/tech/site" > "$D/jobs/j1/.job.yml"
  mkdir -p "$HOME/.local/share/gems"
  ln -s "$D/spaces/o1/tech/site/lib" "$HOME/.local/share/gems/site-lib"
  ln -s ../share/anfs/jobs/j1/kernel "$HOME/.local/bin/jl"
  ln -s "$D/spaces/gone" "$HOME/.local/bin/dangling"
  mkdir -p "$HOME/Library/LaunchAgents" "$HOME/.config/anfs/tools/x" "$HOME/.local/state/anfs/events"
  printf '<string>%s</string>\n<string>%s/sources/o1/kernel</string>\n' "$D/spaces/o1/tech" "$D" > "$HOME/Library/LaunchAgents/io.anfs.ui.plist"
  printf 'X_DIR=%s\nX_SPACES=%s\n' "$D/jobs/j1" "$D/spaces-other" > "$HOME/.config/anfs/tools/x/x.local.env"
  printf '{"cwd":"%s"}\n' "$D/spaces/o1/tech" > "$HOME/.local/state/anfs/events/log.jsonl"
}

@test "migrate -n: every move and rewrite listed, the steps in order, nothing changed" {
  old_host
  run --separate-stderr "$ANFS" migrate -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == "Plan for anfs migrate; nothing is changed (-n):"* ]]
  [[ "$output" == *"spaces/o1"*"move"*"organizations/o1/spaces (its spaces)"* ]]
  [[ "$output" == *"spaces/o2"*"move"*"organizations/o2/spaces"* ]]
  [[ "$output" == *"jobs/j1"*"move"*"organizations/o1/jobs/j1"* ]]
  [[ "$output" == *".job.yml"* ]]
  [[ "$output" == *"links"*"relink"* ]]
  [[ "$output" == *"git worktrees"*"rewrite"* ]]
  [[ "$output" == *"io.anfs.ui.plist"*"rewrite"* && "$output" == *"x.local.env"*"rewrite"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  # the steps ran in their order, -n; the undeclared one never
  [ "$(cat "$HOME/steps.log")" = "$(printf 'spaces -n\njobs -n')" ]
  [ -d "$D/spaces/o1/tech" ] && [ -d "$D/jobs/j1/kernel" ] && [ ! -e "$O" ]
  grep -q "$D/spaces/o1/tech" "$HOME/Library/LaunchAgents/io.anfs.ui.plist"
}

@test "migrate: the data moves; every link, worktree, .job.yml, unit and setting follows; history stays" {
  old_host
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ -d "$O/o1/spaces/tech/site/.git" ] && [ -f "$O/o2/spaces/web/sub/space.yml" ] && [ -f "$O/o1/spaces/space.yml" ]
  [ -d "$O/o1/jobs/j1/kernel" ] && [ ! -e "$D/spaces" ] && [ ! -e "$D/jobs" ]
  # the space's relative link to the sources, made again from its deeper place
  [ "$(readlink "$O/o1/spaces/tech/kernel")" = "../../../../sources/o1/kernel" ]
  [ "$(cd -P "$O/o1/spaces/tech/kernel" && pwd -P)" = "$(cd -P "$D/sources/o1/kernel" && pwd -P)" ]
  # a library's absolute link into a space (a local gem's), a relative link into a job
  [ "$(readlink "$HOME/.local/share/gems/site-lib")" = "$O/o1/spaces/tech/site/lib" ]
  [ "$(cd -P "$HOME/.local/bin/jl" && pwd -P)" = "$(cd -P "$O/o1/jobs/j1/kernel" && pwd -P)" ]
  # a link naming no moved place is left as it is
  [ "$(readlink "$HOME/.local/bin/dangling")" = "$D/spaces/gone" ]
  # both worktrees work: of a source's clone and of a space's clone (both ends moved)
  [ "$(git -C "$O/o1/jobs/j1/kernel" rev-parse --abbrev-ref HEAD)" = j1 ]
  [ "$(git -C "$O/o1/jobs/j1/site" rev-parse --abbrev-ref HEAD)" = j1 ]
  [[ "$(git -C "$D/sources/o1/kernel" worktree list)" == *"$O/o1/jobs/j1/kernel"* ]]
  [[ "$(git -C "$O/o1/spaces/tech/site" worktree list)" == *"$O/o1/jobs/j1/site"* ]]
  [[ "$(git -C "$O/o1/spaces/tech/site" worktree list)" != *prunable* ]]
  # the job's record, the service's unit, the settings
  grep -q "origin: $O/o1/spaces/tech/site" "$O/o1/jobs/j1/.job.yml"
  grep -q "origin: $D/sources/o1/kernel" "$O/o1/jobs/j1/.job.yml"
  [ "$(head -1 "$HOME/Library/LaunchAgents/io.anfs.ui.plist")" = "<string>$O/o1/spaces/tech</string>" ]
  grep -qx "X_DIR=$O/o1/jobs/j1" "$HOME/.config/anfs/tools/x/x.local.env"
  # a path that only begins like an old place is not one
  grep -qx "X_SPACES=$D/spaces-other" "$HOME/.config/anfs/tools/x/x.local.env"
  # the event log is history
  grep -q "$D/spaces/o1/tech" "$HOME/.local/state/anfs/events/log.jsonl"
  # the map kept
  ls "$HOME/.local/state/anfs/migrate/"*.tsv
  [ "$status" -eq 0 ]
}

@test "migrate never moves the updater's place (lib.updater): a move of it or of what holds it refused; its copy, link and unit untouched" {
  old_host
  local U="$HOME/.local/lib/anfs/updater" unit="$HOME/.config/systemd/user/anfs-updater.service"
  mkdir -p "$U" "${unit%/*}"
  # the copy and its unit name an old place the spaces step moves: neither is rewritten
  printf '#!/bin/sh\n# anfs-updater\nX=%s\n' "$D/spaces/o1/tech" > "$U/anfs-updater"
  ln -s "$U/anfs-updater" "$HOME/.local/bin/anfs-updater"
  printf '[Service]\nExecStart=%s service run\nEnvironment="X=%s"\n' "$U/anfs-updater" "$D/spaces/o1/tech" > "$unit"
  cp "$U/anfs-updater" "$T/copy.before"; cp "$unit" "$T/unit.before"
  export _ANFS_MIGRATE_DECLARED="[{\"package\":\"t/spaces\",\"status\":\"installed\",\"value\":{\"order\":10,\"run\":[\"$STEP\",\"spaces\"]}},
    {\"package\":\"t/never\",\"status\":\"installed\",\"value\":{\"order\":20,\"run\":[\"$STEP\",\"never\"]}}]"
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 1 ] || { echo "$output $stderr"; false; }
  [[ "$output" == *"~/.local/lib/anfs/updater"*"refused"*"lib.updater, which anfs migrate never moves"* ]] || { echo "$output"; false; }
  [[ "$output" == *"~/.local/lib/anfs"*"refused"*"lib.updater"* ]]
  [[ "$stderr" == *"t/never's migrate step failed"* ]]
  # the spaces moved; the updater's copy, its link and its unit as they were
  [ -f "$O/o1/spaces/tech/space.yml" ]
  [ -d "$U" ] && [ ! -e "$HOME/.local/lib/anfs/elsewhere" ] && [ ! -e "$HOME/.local/lib/anfs2" ]
  cmp -s "$U/anfs-updater" "$T/copy.before"
  cmp -s "$unit" "$T/unit.before"
  [ "$(readlink "$HOME/.local/bin/anfs-updater")" = "$U/anfs-updater" ]
}

@test "migrate: a local.env's old names rewritten, its mode kept (macOS's chmod takes -- before the mode)" {
  old_host
  mkdir -p "$HOME/.config/anfs/tools/y"
  printf 'PCM_CACHE_HOME=/c\nOTHER=1\n' > "$HOME/.config/anfs/tools/y/y.local.env"
  chmod 600 "$HOME/.config/anfs/tools/y/y.local.env"
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [[ "$output" == *"y.local.env"*"rewritten"* ]]
  [[ "$output" != *"could not rewrite"* ]]
  grep -qx "ANFS_PCM_CACHE_HOME=/c" "$HOME/.config/anfs/tools/y/y.local.env"
  grep -qx "OTHER=1" "$HOME/.config/anfs/tools/y/y.local.env"
  [ "$(stat -f %Lp "$HOME/.config/anfs/tools/y/y.local.env" 2>/dev/null || stat -c %a "$HOME/.config/anfs/tools/y/y.local.env")" = 600 ]
  ! ls "$HOME/.config/anfs/tools/y/"*.migrate.* 2>/dev/null
  [ "$status" -eq 0 ]
}

@test "migrate again: nothing to move, nothing changed" {
  old_host
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 0 ]
  run --separate-stderr "$ANFS" migrate -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nothing to move"* ]]
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *moved* && "$output" != *relinked* && "$output" != *rewritten* ]]
  [ "$(readlink "$O/o1/spaces/tech/kernel")" = "../../../../sources/o1/kernel" ]
}

@test "migrate: a step's ~/ path is the home's, else the package root's; in neither it is skipped (anfs-walj8)" {
  local root="$HOME/.local/share/anfs/extensions"
  mkdir -p "$root/.local/lib/x.d/p"
  ln -s "$STEP" "$root/.local/lib/x.d/p/migrate"
  export _ANFS_MIGRATE_DECLARED='[{"package":"t/p","status":"installed","value":{"order":10,"run":["~/.local/lib/x.d/p/migrate","spaces"]}}]'
  # under the root: the root's copy runs
  run --separate-stderr env ANFS_PACKAGE_ROOT="$root" "$ANFS" migrate -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [[ "$stderr" != *skipped* ]] || { echo "$stderr"; false; }
  [ "$(cat "$HOME/steps.log")" = "spaces " ]
  # the home's wins over the root's
  mkdir -p "$HOME/.local/lib/x.d/p"
  printf '#!/bin/sh\ncase " $* " in *" --check "*) exit 0 ;; esac\necho home >> "$HOME/steps.log"\n' > "$HOME/.local/lib/x.d/p/migrate"
  chmod +x "$HOME/.local/lib/x.d/p/migrate"
  run --separate-stderr env ANFS_PACKAGE_ROOT="$root" "$ANFS" migrate -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(tail -n 1 "$HOME/steps.log")" = home ]
  # without the root, a step only the root has is not here
  rm -r "$HOME/.local/lib/x.d"
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"t/p's migrate step"*"is not here: skipped"* ]] || { echo "$stderr"; false; }
}

@test "migrate refuses while something runs: every stop said, nothing moved (75)" {
  old_host
  echo jobs > "$HOME/up"
  run --separate-stderr env _ANFS_MIGRATE_SERVICES="ui anfsd" "$ANFS" migrate -y </dev/null
  [ "$status" -eq 75 ]
  [[ "$stderr" == *'stop: the service ui (launchctl bootout gui/$(id -u)/io.anfs.ui; anfs service restart ui after)'* ]]
  [[ "$stderr" == *"stop: the service anfsd"* ]]
  [[ "$stderr" == *"stop: the jobs step's thing (jobs stop)"* ]]
  [[ "$stderr" == *"nothing was moved"* ]]
  [ -d "$D/spaces/o1" ] && [ -d "$D/jobs/j1" ] && [ ! -e "$O" ] && [ ! -e "$HOME/steps.log" ]
  rm "$HOME/up"
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 0 ]
  [ -d "$O/o1/jobs/j1" ]
}

@test "migrate: a target there already is refused, and the run says it did not finish" {
  old_host
  mkdir -p "$O/o2/spaces" && : > "$O/o2/spaces/x"
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"spaces/o2"*"refused"*"is there already"* ]]
  [[ "$stderr" == *"did not finish"* ]]
  [ -d "$D/spaces/o2/web" ]
}

@test "installation validate: what is left at an old place fails, legacy under tools/ warns" {
  mkdir -p "$D/spaces/o1" "$D/tools/pmm/machines/m" "$D/tools/pcm/volumes/postgres" "$D/tools/psm/services/x" \
    "$D/tools/nats/v2" "$HOME/.cache/anfs/jobs/old/scratch"
  : > "$D/spaces/o1/space.yml"
  _ANFS_TABLE= run --separate-stderr "$ANFS" installation validate --json </dev/null
  [ "$(jq -r '[.[] | select(.rule == "layout" and .status == "fail") | .thing] | sort | join(" ")' <<< "$output")" = \
    "~/.local/share/anfs/spaces ~/.local/share/anfs/tools/pcm/volumes ~/.local/share/anfs/tools/pmm/machines" ]
  [ "$(jq -r '[.[] | select(.rule == "layout" and .status == "warn") | .thing] | sort | join(" ")' <<< "$output")" = \
    "~/.cache/anfs/jobs ~/.local/share/anfs/tools/psm/services" ]
  rm -rf "$D/spaces" "$D/tools/pmm/machines" "$D/tools/pcm/volumes"
  _ANFS_TABLE= run --separate-stderr "$ANFS" installation validate --json </dev/null
  [ "$(jq -r '[.[] | select(.rule == "layout") | .status] | unique | join(" ")' <<< "$output")" = "ok warn" ]
}

@test "migrate refuses while machine.yml moves a root there is no more" {
  old_host
  printf 'paths:\n  data.jobs: %s/fast\n' "$T" > "$HOME/.config/anfs/machine.yml"
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 75 ]
  [[ "$stderr" == *"moves a root there is no more"* ]]
  [ -d "$D/spaces/o1" ]
}

@test "migrate fails on what is left at an old place, and only on that: validate's other rows are said" {
  old_host
  mkdir -p "$D/tools/pcm/volumes/left"
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"something is left at an old place"* ]]
  rm -rf "$D/tools/pcm/volumes"
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
}

@test "migrate: an old place holding only Finder's litter goes with it; validate counts it empty (anfs-384f5)" {
  old_host
  : > "$D/spaces/.DS_Store"; : > "$D/jobs/.DS_Store"
  [[ "$(uname -s)" != Darwin ]] || : > "$D/spaces/._o1"
  # a target holding only litter is empty: used
  mkdir -p "$O/o2/spaces" && : > "$O/o2/spaces/.DS_Store"
  run --separate-stderr "$ANFS" migrate -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [ ! -e "$D/spaces" ] && [ ! -e "$D/jobs" ] && [ -f "$O/o2/spaces/web/space.yml" ]
  # left at an old place but litter: no layout fail, no jobs cache warning
  mkdir -p "$D/spaces" "$HOME/.cache/anfs/jobs"
  : > "$D/spaces/.DS_Store"; : > "$HOME/.cache/anfs/jobs/.DS_Store"
  _ANFS_TABLE= run --separate-stderr "$ANFS" installation validate --json </dev/null
  [ "$(jq -r '[.[] | select(.rule == "layout") | "\(.status) \(.thing)"] | join(",")' <<< "$output")" = "ok layout" ] || { echo "$output"; false; }
  # anything else there still fails (a ._ file is a file but on macOS)
  : > "$D/spaces/notes.txt"
  _ANFS_TABLE= run --separate-stderr "$ANFS" installation validate --json </dev/null
  [ "$(jq -r '[.[] | select(.rule == "layout" and .status == "fail") | .thing] | join(" ")' <<< "$output")" = "~/.local/share/anfs/spaces" ]
}

@test "anfs_migrate_empty: .DS_Store anywhere, ._ files on macOS only, a directory or link never litter" {
  source "$LIB/bash.sh"; source "$LIB/paths.sh"; source "$LIB/log.sh"; source "$LIB/migrate.sh"
  mkdir -p "$T/e"
  anfs_migrate_empty "$T/e"
  : > "$T/e/.DS_Store"
  anfs_migrate_empty "$T/e"
  : > "$T/e/._x"
  _ANFS_MIGRATE_OS=Darwin anfs_migrate_empty "$T/e"
  ! _ANFS_MIGRATE_OS=Linux anfs_migrate_empty "$T/e"
  rm "$T/e/._x"; mkdir "$T/e/.DS_Store.d"
  ! anfs_migrate_empty "$T/e"
  rmdir "$T/e/.DS_Store.d"; ln -s /nonexistent "$T/e/._y"
  ! _ANFS_MIGRATE_OS=Darwin anfs_migrate_empty "$T/e"
  rm "$T/e/._y"
  anfs_migrate_rmdir "$T/e"
  [ ! -e "$T/e" ]
}
