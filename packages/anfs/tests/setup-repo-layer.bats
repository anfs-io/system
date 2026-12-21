#!/usr/bin/env bats
# anfs setup --repo, run for real end to end (anfs-ymo3, anfs-khyn's lifecycle run 4): a user source
# whose anfs package ships anfs.env (a layer of core/anfs's) keeps that link, recorded in its
# tracker, after the whole install (the base packages, the repo's -f install, `anfs install system`).
# In a temp $HOME with the XDG variables inside it: --sources DIR links core (this checkout) and an
# empty stack; --repo is a file:// bare repo built here. Real git, yq, anfs and ppm; brew, mise and
# the service managers are stubs that log (nothing reaches the host's Homebrew or launchd).
# Run: bats packages/anfs/tests/setup-repo-layer.bats

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)
unset ANFS_LIB ANFS_SETUP_SOURCES ANFS_SETUP_REPO ANFS_SETUP_AS ANFS_INSTALL_SOURCES ANFS_INSTALL_REPO ANFS_INSTALL_PACKAGES "${!PPM_@}" "${!PCM_@}" "${!PSM_@}"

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
  DIR="$T/src" TOOLS="$T/tools"
  mkdir -p "$HOME" "$DIR/stack/packages" "$TOOLS"
  ln -s "$REPO" "$DIR/core"
  local t
  for t in brew mise launchctl systemctl loginctl sudo podman npm npx curl wget; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\nexit 0\n' "$t" "$T" > "$TOOLS/$t"
    chmod +x "$TOOLS/$t"
  done
  for t in git yq jq; do ln -s "$(command -v "$t")" "$TOOLS/$t"; done
  # the installed anfs, as the formula puts it on PATH: core's distro/
  for t in anfs ppm; do ln -s "$REPO/distro/bin/$t" "$TOOLS/$t"; done
  export PATH="$HOME/.local/bin:$TOOLS:/usr/bin:/bin:/usr/sbin:/sbin"

  # lcuser: a person's source, as anfs-dev's fixtures/lifecycle new/ (its anfs package a layer of
  # core/anfs: user.yml listing itself by its URL, anfs.env)
  URL="file://$T/lcuser.git"
  local w="$T/lcuser-work" a="$T/lcuser-work/packages/anfs"
  mkdir -p "$a/home/.config/anfs"
  echo "version: 0.1.0" > "$a/package.yml"
  echo "# lcuser" > "$a/home/.config/anfs/anfs.env"
  printf 'sources:\n  lcuser: {url: "%s"}\n' "$URL" > "$a/home/.config/anfs/user.yml"
  git init -q -b main "$w"
  git -C "$w" add -A
  git -C "$w" -c user.name=t -c user.email=t@localhost commit -q -m lcuser
  git clone -q --bare "$w" "$T/lcuser.git"
}

tracks() { yq -e ".files[] | select(. == \"$2\")" "$HOME/.local/state/ppm/installed/$1.yml" >/dev/null; }

@test "anfs setup --repo, then anfs install system: the repo's anfs.env stays linked and tracked (anfs-ymo3)" {
  run timeout 300 anfs setup --sources "$DIR" --repo "$URL" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$HOME/.config/anfs/anfs.env" ] || { ls -l "$HOME/.config/anfs"; return 1; }
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# lcuser" ]
  tracks lcuser/anfs .config/anfs/anfs.env
  tracks lcuser/anfs .config/anfs/user.yml
  not tracks core/anfs .config/anfs/anfs.env

  # the reinstall as the lifecycle's next step does it: unchanged
  run timeout 300 anfs setup --sources "$DIR" --repo "$URL" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# lcuser" ]
  tracks lcuser/anfs .config/anfs/anfs.env
}

@test "ppm install: a higher layer installed after a lower one in the same run is not skipped by the lower's skip of its link" {
  run timeout 300 anfs setup --sources "$DIR" --repo "$URL" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # core/anfs named, lcuser/anfs reached through core/podman's bare `anfs`: core's layer first
  run timeout 120 ppm install -n --by stack:core/system core/anfs core/podman </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Install core/anfs"*"Install lcuser/anfs"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"keep      ~/.config/anfs/anfs.env"* ]] || { echo "$output"; return 1; }
  run timeout 120 ppm install -r --by stack:core/system core/anfs core/podman </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# lcuser" ]
  tracks lcuser/anfs .config/anfs/anfs.env
}

@test "ppm install: a higher layer after a lower one in the same run takes over the lower's link of the path" {
  run timeout 300 anfs setup --sources "$DIR" --repo "$URL" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # as run 4 left it, with core's anfs.env linked instead: core's tracker holds it, lcuser's not
  ln -sfn "$REPO/packages/anfs/home/.config/anfs/anfs.env" "$HOME/.config/anfs/anfs.env"
  local st="$HOME/.local/state/ppm/installed"
  yq -i 'del(.files[] | select(. == ".config/anfs/anfs.env"))' "$st/lcuser/anfs.yml"
  yq -i '.files += [".config/anfs/anfs.env"]' "$st/core/anfs.yml"
  run timeout 120 ppm install -r --by stack:core/system core/anfs core/podman </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# lcuser" ]
  tracks lcuser/anfs .config/anfs/anfs.env
  not tracks core/anfs .config/anfs/anfs.env
}
