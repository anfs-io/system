#!/usr/bin/env bats
# An old host's leftovers, cleared by the upgrade itself (anfs-k1hm, from anfs-khyn's lifecycle
# run 7), with no question asked and one line each:
# - a package no source has any more (anfs/op, renamed anfs/1password): its links that still
#   point into where it was (dangling or not) and its tracker go; no hook runs; a file at one of
#   its paths that is not such a link is left and named; a path another package claims now stays
# - a plain skill directory from before psm in a harness's folder, named as a source's skill:
#   a copy of the skill (as it is, or an older version from its source's history, as old psm
#   copied it), it is moved into psm's backup and `psm add`ed (linked); anything else (the
#   person's own change) is left and named
# `ppm upgrade` does both, and anfs setup's rerun (`ppm __tidy`). In a temp $HOME with the XDG
# variables inside it, the real anfs setup, anfs, ppm and psm; brew,
# mise and the service managers are stubs.
# Run: timeout 600 bats packages/anfs/tests/upgrade-leftovers.bats </dev/null

load not
load orgs

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL ANFS_RECORD_HELD $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
unset ANFS_LIB ANFS_SETUP_SOURCES ANFS_SETUP_REPO ANFS_SETUP_AS ANFS_INSTALL_SOURCES ANFS_INSTALL_REPO ANFS_INSTALL_PACKAGES ANFS_INSTALL_AS "${!PPM_@}" "${!PCM_@}" "${!PSM_@}"

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null ANFS_LOG=off ANFS_EVENT_LOG=off
  export PPM_BREW_PREFIXES="$T/no-brew"
  DIR="$T/src" TOOLS="$T/tools" S="$HOME/.local/share/anfs/sources" ST="$HOME/.local/state"
  [[ "$HOME" == "$T"/* ]] || return 1
  # --sources DIR, laid out as the sources are: the tool's own organisation anfs, its sources
  # kernel (this checkout) and extensions at DIR/anfs/<label>
  mkdir -p "$HOME" "$DIR/anfs/extensions/packages" "$TOOLS"
  ln -s "$REPO" "$DIR/anfs/kernel"
  # the tool's own list (setup_suite exports it empty): the organisation anfs, kernel and
  # extensions; its default source anfs/anfs at a URL nothing can clone (ANFS_GITHUB)
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n      extensions: {origin: stack}\n' > "$T/default.yml"
  export ANFS_MACHINE_DEFAULT="$T/default.yml" ANFS_GITHUB="file://$T/nowhere"
  local t
  for t in brew mise launchctl systemctl loginctl sudo podman npm npx curl wget; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\nexit 0\n' "$t" "$T" > "$TOOLS/$t"
    chmod +x "$TOOLS/$t"
  done
  for t in git yq jq; do ln -s "$(command -v "$t")" "$TOOLS/$t"; done
  # the installed anfs, as the formula puts it on PATH: core's distro/
  for t in anfs ppm; do ln -s "$REPO/distro/bin/$t" "$TOOLS/$t"; done
  export PATH="$HOME/.local/bin:$TOOLS:/usr/bin:/bin:/usr/sbin:/sbin"
  # an old host: its packages are in the home (the old layout, ANFS_PACKAGE_ROOT=~)
  export ANFS_PACKAGE_ROOT="$HOME"
}

setup_anfs() { timeout 300 anfs setup --sources "$DIR" "$@" </dev/null; }

# stack's packages <name> with files <rel>... (each a line naming itself), version 0.1.0
pkg() {
  local p="$DIR/anfs/extensions/packages/$1" f
  shift
  mkdir -p "$p"
  echo "version: 0.1.0" > "$p/package.yml"
  for f in "$@"; do mkdir -p "$p/home/$(dirname "$f")"; echo "$f" > "$p/home/$f"; done
}

# The host bp1's upgrade met: the toolkit; anfs/op installed (its 5 files), then renamed in its
# source to anfs/1password, which now has ~/.config/zsh/op.zsh and is installed; a harness whose
# skills folder is ~/.claude/skills; three skill dirs there from before psm, a copy of stack's
# chorus-hello, core's pmm-images as it was on 2026-11-29 (bp1's, old psm's copy), a copy of
# core's pcm-containers the person changed; the person's own opm.env
old_host() {
  pkg op .local/bin/opm .config/mise/conf.d/op.toml .config/zsh/op.zsh .config/zsh/ssh/op.zsh .config/opm/opm.env
  pkg harness
  printf 'version: 0.1.0\nmeta:\n  agent: claude-code\n  skills:\n    user: "~/.claude/skills"\n' > "$DIR/anfs/extensions/packages/harness/package.yml"
  mkdir -p "$DIR/anfs/extensions/skills/chorus-hello"
  printf -- '---\nname: chorus-hello\ndescription: test\n---\nhello\n' > "$DIR/anfs/extensions/skills/chorus-hello/SKILL.md"
  run setup_anfs
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run timeout 120 ppm install -y anfs/op anfs/harness </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$HOME/.config/zsh/op.zsh" ] && [ -f "$ST/ppm/installed/anfs/op.yml" ]
  mkdir -p "$HOME/.claude/skills"
  cp -R "$DIR/anfs/extensions/skills/chorus-hello" "$HOME/.claude/skills/chorus-hello"
  cp -R "$REPO/skills/pcm-containers" "$HOME/.claude/skills/pcm-containers"
  git -C "$REPO" archive 00c99a7 skills/pmm-images | tar -x -C "$T"
  not diff -rq "$T/skills/pmm-images" "$REPO/skills/pmm-images" >/dev/null
  mv "$T/skills/pmm-images" "$HOME/.claude/skills/pmm-images"
  echo "my own note" >> "$HOME/.claude/skills/pcm-containers/SKILL.md"
  # the person made opm.env their own file
  rm "$HOME/.config/opm/opm.env"
  echo "OPM_X=1" > "$HOME/.config/opm/opm.env"
  # the rename (anfs-zxqi): anfs/op gone, anfs/1password has op.zsh
  rm -rf "$DIR/anfs/extensions/packages/op"
  pkg 1password .config/zsh/op.zsh
  rm "$HOME/.config/zsh/op.zsh"
  run timeout 120 ppm install -y anfs/1password </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$HOME/.config/zsh/op.zsh" ] && [ -L "$HOME/.local/bin/opm" ] && [ ! -e "$HOME/.local/bin/opm" ]
}

# Every link under $HOME that points where anfs/op was
op_links() {
  find "$HOME" -path "$S" -prune -o -type l -print | while IFS= read -r l; do
    [[ "$(readlink "$l")" != *packages/op/* ]] || echo "$l"
  done
}

# What upgrading left: the links, the tracker, ppm check; the skills
cleared() {
  [ -z "$(op_links)" ] || { echo "links into anfs/op: $(op_links)"; return 1; }
  [ ! -e "$ST/ppm/installed/anfs/op.yml" ] || { echo "anfs/op's tracker is there"; return 1; }
  [ "$(cat "$HOME/.config/opm/opm.env")" = "OPM_X=1" ] || { echo "opm.env changed"; return 1; }
  [ "$(cat "$HOME/.config/zsh/op.zsh")" = ".config/zsh/op.zsh" ] &&
    [[ "$(readlink "$HOME/.config/zsh/op.zsh")" == *packages/1password/* ]] || { echo "1password's op.zsh touched"; return 1; }
  run timeout 120 ppm check </dev/null
  [ "$status" -eq 0 ] || { echo "ppm check: $output"; return 1; }
  [ -L "$HOME/.claude/skills/chorus-hello" ] || { echo "chorus-hello not linked"; return 1; }
  [ "$(cd -P "$HOME/.claude/skills/chorus-hello" && pwd)" = "$DIR/anfs/extensions/skills/chorus-hello" ]
  [ "$(cat "$ST"/psm/backup/*/.claude/skills/chorus-hello/SKILL.md)" = "$(cat "$DIR/anfs/extensions/skills/chorus-hello/SKILL.md")" ] ||
    { echo "chorus-hello not in psm's backup"; return 1; }
  [ "$(cd -P "$HOME/.claude/skills/pmm-images" && pwd)" = "$(cd -P "$REPO/skills/pmm-images" && pwd)" ] || { echo "pmm-images not linked"; return 1; }
  [ "$(git -C "$REPO" show 00c99a7:skills/pmm-images/SKILL.md)" = "$(cat "$ST"/psm/backup/*/.claude/skills/pmm-images/SKILL.md)" ] ||
    { echo "pmm-images not in psm's backup"; return 1; }
  [ -d "$HOME/.claude/skills/pcm-containers" ] && [ ! -L "$HOME/.claude/skills/pcm-containers" ] &&
    grep -q "my own note" "$HOME/.claude/skills/pcm-containers/SKILL.md" || { echo "pcm-containers touched"; return 1; }
}

# One line naming each thing, in <output>
said() {
  [ "$(grep -c 'anfs/op' <<<"$1")" -eq 1 ] || { echo "anfs/op's lines: $1"; return 1; }
  grep 'anfs/op' <<<"$1" | grep -q 'opm.env' || { echo "opm.env not named: $1"; return 1; }
  [ "$(grep -c 'chorus-hello' <<<"$1")" -eq 1 ] || { echo "chorus-hello's lines: $1"; return 1; }
  [ "$(grep -c 'pmm-images' <<<"$1")" -eq 1 ] || { echo "pmm-images' lines: $1"; return 1; }
  [ "$(grep -c 'pcm-containers' <<<"$1")" -eq 1 ] || { echo "pcm-containers' lines: $1"; return 1; }
}

@test "ppm upgrade: a gone package's links into its old path and its tracker go, no hook; a pre-psm copy is linked, a changed one kept" {
  old_host
  : > "$T/calls"
  run timeout 300 ppm upgrade </dev/null
  said "$output"
  cleared
  # a rerun: nothing left to clear, nothing said of them
  run timeout 300 ppm upgrade </dev/null
  [[ "$output" != *anfs/op* && "$output" != *chorus-hello* && "$output" != *pmm-images* ]] || { echo "$output"; return 1; }
  # the changed copy is still named, every time, until the person moves it
  [ "$(grep -c 'pcm-containers' <<<"$output")" -eq 1 ]
}

@test "anfs setup's rerun clears them too" {
  old_host
  run setup_anfs
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  said "$output"
  cleared
}

@test "ppm remove of a gone package leaves a file at its path and a path another package claims" {
  old_host
  run timeout 120 ppm remove -y anfs/op </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *opm.env* ]] || { echo "$output"; return 1; }
  [ -z "$(op_links)" ]
  [ ! -e "$ST/ppm/installed/anfs/op.yml" ]
  [ "$(cat "$HOME/.config/opm/opm.env")" = "OPM_X=1" ]
  [ "$(cat "$HOME/.config/zsh/op.zsh")" = ".config/zsh/op.zsh" ]
}

# anfs work moved from anfs-dev/dev to anfs/anfs (anfs-7834). anfs-dev/dev at <version>, as a
# local-path source anfs-dev, with anfs-devtool and, given `work`, anfs-work (each a line naming it)
dev_at() {
  local p="$T/anfs-dev/packages/dev"
  rm -rf "$p"
  mkdir -p "$p/home/.local/bin"
  echo "version: $1" > "$p/package.yml"
  printf '#!/bin/sh\necho dev-tool\n' > "$p/home/.local/bin/anfs-devtool"
  [[ "${2:-}" != work ]] || printf '#!/bin/sh\necho dev-work\n' > "$p/home/.local/bin/anfs-work"
  chmod +x "$p"/home/.local/bin/*
}

# A host before the move: the toolkit, and anfs-dev/dev 0.1.0 installed with its anfs-work, which
# anfs/anfs's tracker does not hold (anfs/anfs did not ship it)
dev_host() {
  run setup_anfs
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  dev_at 0.1.0 work
  # the organisation anfs-dev, its default source a local path linked at sources/anfs-dev/anfs
  mkdir -p "$S/anfs-dev"
  ln -s "$T/anfs-dev" "$S/anfs-dev/anfs"
  src anfs-dev/anfs origin="$T/anfs-dev"
  run timeout 120 ppm install -f -y anfs-dev/dev </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  yq -i 'del(.files[] | select(. == ".local/bin/anfs-work"))' "$ST/ppm/installed/anfs/anfs.yml"
  [ "$("$HOME/.local/bin/anfs-work")" = dev-work ]
}

# ~/.local/bin/anfs-work is a link to this checkout's anfs/anfs's (whatever the checkout's directory
# is named: a worktree's is not core)
core_work() {
  [ -L "$HOME/.local/bin/anfs-work" ] && [ "$HOME/.local/bin/anfs-work" -ef "$REPO/packages/anfs/home/.local/bin/anfs-work" ]
}

# After anfs/anfs's install: its link, off dev's tracker; then dev's new version, without it
moved() {
  core_work || { echo "anfs-work -> $(readlink "$HOME/.local/bin/anfs-work")"; return 1; }
  not grep -q "anfs-work" "$ST/ppm/installed/anfs-dev/dev.yml" || { cat "$ST/ppm/installed/anfs-dev/dev.yml"; return 1; }
  run timeout 120 ppm check </dev/null
  [ "$status" -eq 0 ] || { echo "ppm check, old dev: $output"; return 1; }
  dev_at 0.2.0
  run timeout 120 ppm install -y anfs-dev/dev </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  core_work
  [ "$(ls "$HOME"/.local/bin/ | grep -c '^anfs-work')" -eq 1 ]
  [ -L "$HOME/.local/bin/anfs-devtool" ]
  run timeout 120 ppm check </dev/null
  [ "$status" -eq 0 ] || { echo "ppm check, new dev: $output"; return 1; }
  run timeout 60 anfs work list </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "anfs-work moves from anfs-dev/dev to anfs/anfs: ppm install anfs/anfs takes the link, dev's new version drops it (anfs-7834)" {
  dev_host
  run timeout 300 ppm install -y anfs/anfs </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q 'anfs-work' "$ST/ppm/installed/anfs/anfs.yml"
  moved
}

@test "anfs-work moves from anfs-dev/dev to anfs/anfs: anfs setup's rerun takes the link too (anfs-7834)" {
  dev_host
  run setup_anfs
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  moved
}
