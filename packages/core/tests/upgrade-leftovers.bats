#!/usr/bin/env bats
# An old host's leftovers, cleared by the upgrade itself (anfs-k1hm, from anfs-khyn's lifecycle
# run 7), with no question asked and one line each:
# - a package no source has any more (anfs/op, renamed anfs/acme): its links that still
#   point into where it was (dangling or not) and its tracker go; no hook runs; a file at one of
#   its paths that is not such a link is left and named; a path another package claims now stays
# - a plain skill directory from before psm in a harness's folder, named as a source's skill:
#   a copy of the skill (as it is, or an older version from its source's history, as old psm
#   copied it), it is moved into psm's backup and `psm install`ed (linked); anything else (the
#   person's own change) is left and named
# `ppm upgrade` does both, and anfs setup's rerun (`ppm __tidy`). In a temp $HOME with the XDG
# variables inside it, the real anfs setup, anfs, ppm and psm; brew,
# mise and the service managers are stubs.
# Run: timeout 600 bats packages/core/tests/upgrade-leftovers.bats </dev/null

load not
load orgs

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_RECORD_HELD $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
unset ANFS_LIB _ANFS_SETUP_SOURCES _ANFS_SETUP_REPO _ANFS_SETUP_AS _ANFS_INSTALL_SOURCES _ANFS_INSTALL_REPO _ANFS_INSTALL_PACKAGES ANFS_INSTALL_AS "${!ANFS_PPM_@}" "${!ANFS_PCM_@}" "${!ANFS_PSM_@}"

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
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n      extensions: {origin: anfs-extensions}\n' > "$T/default.yml"
  export _ANFS_MACHINE_DEFAULT="$T/default.yml" ANFS_GITHUB="file://$T/nowhere"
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
# source to anfs/acme, which now has ~/.config/zsh/op.zsh and is installed; a harness whose
# skills folder is ~/.acme-agent/skills; three skill dirs there from before psm, a copy of stack's
# probe-hello, core's pmm-images as it was on 2026-11-29 (bp1's, old psm's copy), a copy of
# core's pcm-containers the person changed; the person's own widget.env
old_host() {
  pkg op .local/bin/widget .config/mise/conf.d/op.toml .config/zsh/op.zsh .config/zsh/ssh/op.zsh .config/widget/widget.env
  pkg harness
  printf 'version: 0.1.0\nmeta:\n  agent: {acme-agent: Acme Agent}\n  skills:\n    user: "~/.acme-agent/skills"\n' > "$DIR/anfs/extensions/packages/harness/package.yml"
  mkdir -p "$DIR/anfs/extensions/skills/probe-hello"
  printf -- '---\nname: probe-hello\ndescription: test\n---\nhello\n' > "$DIR/anfs/extensions/skills/probe-hello/SKILL.md"
  run setup_anfs
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run timeout 120 ppm install -y anfs/op anfs/harness </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$HOME/.config/zsh/op.zsh" ] && [ -f "$ST/ppm/installed/anfs/op.yml" ]
  mkdir -p "$HOME/.acme-agent/skills"
  cp -R "$DIR/anfs/extensions/skills/probe-hello" "$HOME/.acme-agent/skills/probe-hello"
  cp -R "$REPO/skills/pcm-containers" "$HOME/.acme-agent/skills/pcm-containers"
  git -C "$REPO" archive 00c99a7 skills/pmm-images | tar -x -C "$T"
  not diff -rq "$T/skills/pmm-images" "$REPO/skills/pmm-images" >/dev/null
  mv "$T/skills/pmm-images" "$HOME/.acme-agent/skills/pmm-images"
  echo "my own note" >> "$HOME/.acme-agent/skills/pcm-containers/SKILL.md"
  # the person made widget.env their own file
  rm "$HOME/.config/widget/widget.env"
  echo "WIDGET_X=1" > "$HOME/.config/widget/widget.env"
  # the rename (anfs-zxqi): anfs/op gone, anfs/acme has op.zsh
  rm -rf "$DIR/anfs/extensions/packages/op"
  pkg acme .config/zsh/op.zsh
  rm "$HOME/.config/zsh/op.zsh"
  run timeout 120 ppm install -y anfs/acme </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$HOME/.config/zsh/op.zsh" ] && [ -L "$HOME/.local/bin/widget" ] && [ ! -e "$HOME/.local/bin/widget" ]
}

# Every link under $HOME that points where anfs/op was
op_links() {
  find "$HOME" -path "$S" -prune -o -type l -print | while IFS= read -r l; do
    [[ "$(readlink "$l")" != *packages/op/* ]] || echo "$l"
  done
}

# What upgrading left: the links, the tracker, ppm installation validate; the skills
cleared() {
  [ -z "$(op_links)" ] || { echo "links into anfs/op: $(op_links)"; return 1; }
  [ ! -e "$ST/ppm/installed/anfs/op.yml" ] || { echo "anfs/op's tracker is there"; return 1; }
  [ "$(cat "$HOME/.config/widget/widget.env")" = "WIDGET_X=1" ] || { echo "widget.env changed"; return 1; }
  [ "$(cat "$HOME/.config/zsh/op.zsh")" = ".config/zsh/op.zsh" ] &&
    [[ "$(readlink "$HOME/.config/zsh/op.zsh")" == *packages/acme/* ]] || { echo "acme's op.zsh touched"; return 1; }
  run timeout 120 ppm installation validate </dev/null
  [ "$status" -eq 0 ] || { echo "ppm installation validate: $output"; return 1; }
  [ -L "$HOME/.acme-agent/skills/probe-hello" ] || { echo "probe-hello not linked"; return 1; }
  [ "$(cd -P "$HOME/.acme-agent/skills/probe-hello" && pwd)" = "$DIR/anfs/extensions/skills/probe-hello" ]
  [ "$(cat "$ST"/psm/backup/*/.acme-agent/skills/probe-hello/SKILL.md)" = "$(cat "$DIR/anfs/extensions/skills/probe-hello/SKILL.md")" ] ||
    { echo "probe-hello not in psm's backup"; return 1; }
  [ "$(cd -P "$HOME/.acme-agent/skills/pmm-images" && pwd)" = "$(cd -P "$REPO/skills/pmm-images" && pwd)" ] || { echo "pmm-images not linked"; return 1; }
  [ "$(git -C "$REPO" show 00c99a7:skills/pmm-images/SKILL.md)" = "$(cat "$ST"/psm/backup/*/.acme-agent/skills/pmm-images/SKILL.md)" ] ||
    { echo "pmm-images not in psm's backup"; return 1; }
  [ -d "$HOME/.acme-agent/skills/pcm-containers" ] && [ ! -L "$HOME/.acme-agent/skills/pcm-containers" ] &&
    grep -q "my own note" "$HOME/.acme-agent/skills/pcm-containers/SKILL.md" || { echo "pcm-containers touched"; return 1; }
}

# One line naming each thing, in <output>
said() {
  [ "$(grep -c 'anfs/op' <<<"$1")" -eq 1 ] || { echo "anfs/op's lines: $1"; return 1; }
  grep 'anfs/op' <<<"$1" | grep -q 'widget.env' || { echo "widget.env not named: $1"; return 1; }
  [ "$(grep -c 'probe-hello' <<<"$1")" -eq 1 ] || { echo "probe-hello's lines: $1"; return 1; }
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
  [[ "$output" != *anfs/op* && "$output" != *probe-hello* && "$output" != *pmm-images* ]] || { echo "$output"; return 1; }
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
  [[ "$output" == *widget.env* ]] || { echo "$output"; return 1; }
  [ -z "$(op_links)" ]
  [ ! -e "$ST/ppm/installed/anfs/op.yml" ]
  [ "$(cat "$HOME/.config/widget/widget.env")" = "WIDGET_X=1" ]
  [ "$(cat "$HOME/.config/zsh/op.zsh")" = ".config/zsh/op.zsh" ]
}
