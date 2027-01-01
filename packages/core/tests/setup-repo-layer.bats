#!/usr/bin/env bats
# anfs setup --repo, run for real end to end (anfs-ymo3, anfs-khyn's lifecycle run 4): a user source
# whose core package ships anfs.env (a layer of anfs/core's) keeps that link, recorded in its
# tracker, after the whole install (the base packages, the repo's -f install, `stm install system`).
# In a temp $HOME with the XDG variables inside it: --sources DIR links anfs/kernel (this checkout)
# and an empty anfs/extensions (DIR/anfs/kernel, DIR/anfs/extensions); --repo is a file:// bare repo built here. Real git, yq, anfs and ppm; brew, mise and
# the service managers are stubs that log (nothing reaches this machine's Homebrew or launchd).
# Run: bats packages/core/tests/setup-repo-layer.bats

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset ANFS_LIB _ANFS_SETUP_SOURCES _ANFS_SETUP_REPO _ANFS_SETUP_AS _ANFS_INSTALL_SOURCES _ANFS_INSTALL_REPO _ANFS_INSTALL_PACKAGES "${!ANFS_PPM_@}" "${!ANFS_PCM_@}" "${!ANFS_PSM_@}"

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  # the home's layout, chosen (ANFS_PACKAGE_ROOT=~): the package root is root.bats's and setup.bats's
  export ANFS_PACKAGE_ROOT="$HOME"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  export PPM_BREW_PREFIXES="$T/no-brew"
  # the dashboard (anfs/ui, the agents layer's) finds no Ruby: never Homebrew's, nor a bundle
  # install from the network
  export _ANFS_UI_BREW_PREFIXES="$T/no-brew"
  unset ANFS_UI_RUBY
  DIR="$T/src" TOOLS="$T/tools"
  # DIR laid out as the sources: the organisation anfs's default source (DIR/anfs/anfs, empty), its
  # sources kernel (this checkout) and extensions (empty); all linked, so nothing is cloned
  mkdir -p "$HOME" "$DIR/anfs/anfs" "$DIR/anfs/extensions/packages" "$TOOLS"
  ln -s "$REPO" "$DIR/anfs/kernel"
  # the tool's own list's shape (the organisation anfs, kernel and extensions), at URLs nothing
  # can clone (ANFS_GITHUB): a source DIR lacks fails here, never reaches the network
  export _ANFS_MACHINE_DEFAULT="$T/machine.yml" ANFS_SETUP_CORE_URL="file://$T/nowhere/system.git"
  export ANFS_GITHUB="file://$T/nowhere"
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n      extensions: {origin: anfs-extensions}\n' > "$_ANFS_MACHINE_DEFAULT"
  local t
  for t in brew mise launchctl systemctl loginctl sudo podman npm npx curl wget; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\nexit 0\n' "$t" "$T" > "$TOOLS/$t"
    chmod +x "$TOOLS/$t"
  done
  for t in git yq jq; do ln -s "$(command -v "$t")" "$TOOLS/$t"; done
  # the installed anfs, as the formula puts it on PATH: core's distro/
  for t in anfs ppm; do ln -s "$REPO/distro/bin/$t" "$TOOLS/$t"; done
  export PATH="$HOME/.local/bin:$TOOLS:/usr/bin:/bin:/usr/sbin:/sbin"

  # lcuser: a person's source, as anfs-dev's fixtures/lifecycle new/ (its core package a layer of
  # anfs/anfs: anfs.env)
  URL="file://$T/lcuser.git"
  local w="$T/lcuser-work" a="$T/lcuser-work/packages/core"
  mkdir -p "$a/home/.config/anfs"
  echo "version: 0.1.0" > "$a/package.yml"
  echo "# lcuser" > "$a/home/.config/anfs/anfs.env"
  git init -q -b main "$w"
  git -C "$w" add -A
  git -C "$w" -c user.name=t -c user.email=t@localhost commit -q -m lcuser
  git clone -q --bare "$w" "$T/lcuser.git"
}

tracks() { yq -e ".files[] | select(. == \"$2\")" "$HOME/.local/state/anfs/tools/ppm/installed/$1.yml" >/dev/null; }

@test "anfs setup --repo, then stm install system: the repo's anfs.env stays linked and tracked (anfs-ymo3)" {
  run timeout 300 anfs setup --sources "$DIR" --repo "$URL" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$HOME/.config/anfs/anfs.env" ] || { ls -l "$HOME/.config/anfs"; return 1; }
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# lcuser" ]
  tracks lcuser/core .config/anfs/anfs.env
  not tracks anfs/core .config/anfs/anfs.env

  # the reinstall as the lifecycle's next step does it: unchanged
  run timeout 300 anfs setup --sources "$DIR" --repo "$URL" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# lcuser" ]
  tracks lcuser/core .config/anfs/anfs.env
}

@test "ppm install: a higher layer installed after a lower one in the same run is not skipped by the lower's skip of its link" {
  run timeout 300 anfs setup --sources "$DIR" --repo "$URL" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # anfs/core named, lcuser/core reached through anfs/podman's bare `core`: core's layer first
  run timeout 120 ppm install -n --by stack:anfs/system anfs/core anfs/podman </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Install anfs/core"*"Install lcuser/core"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"keep      ~/.config/anfs/anfs.env"* ]] || { echo "$output"; return 1; }
  run timeout 120 ppm install -r --by stack:anfs/system anfs/core anfs/podman </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# lcuser" ]
  tracks lcuser/core .config/anfs/anfs.env
}

@test "ppm install: a higher layer after a lower one in the same run takes over the lower's link of the path" {
  run timeout 300 anfs setup --sources "$DIR" --repo "$URL" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # as run 4 left it, with core's anfs.env linked instead: core's tracker holds it, lcuser's not
  ln -sfn "$REPO/packages/core/home/.config/anfs/anfs.env" "$HOME/.config/anfs/anfs.env"
  local st="$HOME/.local/state/anfs/tools/ppm/installed"
  yq -i 'del(.files[] | select(. == ".config/anfs/anfs.env"))' "$st/lcuser/core.yml"
  yq -i '.files += [".config/anfs/anfs.env"]' "$st/anfs/core.yml"
  run timeout 120 ppm install -r --by stack:anfs/system anfs/core anfs/podman </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# lcuser" ]
  tracks lcuser/core .config/anfs/anfs.env
  not tracks anfs/core .config/anfs/anfs.env
}
