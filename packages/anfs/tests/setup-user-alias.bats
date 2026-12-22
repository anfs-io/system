#!/usr/bin/env bats
# There is no magic `user` source alias (anfs-xyil, the person's decision on anfs-khyn): a user
# source's alias is its name (its own declaration's entry for it, sources.yml at its top, else the
# repo's name, or --as), at onboarding and going forward, so a second source in the machine's list
# stays unique. An old-shape host (old install.sh registered --repo as `user`) is migrated by
# itself when it is upgraded: anfs setup --repo, or anfs src update, renames the `user` source to
# its name with anfs src rename (records, links, trackers, the machine's sources.yml), one line.
# In a temp $HOME with the XDG variables inside it, the real anfs setup, anfs and ppm (as
# setup-repo-layer.bats); brew, mise and the service managers are stubs.
# Run: bats packages/anfs/tests/setup-user-alias.bats

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL ANFS_RECORD_HELD $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
unset ANFS_LIB ANFS_SETUP_SOURCES ANFS_SETUP_REPO ANFS_SETUP_AS ANFS_INSTALL_SOURCES ANFS_INSTALL_REPO ANFS_INSTALL_PACKAGES ANFS_INSTALL_AS "${!PPM_@}" "${!PCM_@}" "${!PSM_@}"

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  # the tool's own list (core, stack): --sources links both from DIR, so nothing is cloned
  unset ANFS_SOURCES_DEFAULT
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  # the home's layout, chosen (ANFS_PACKAGE_ROOT=~): the package root is root.bats's and setup.bats's
  export ANFS_PACKAGE_ROOT="$HOME"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null ANFS_LOG=off ANFS_EVENTS=off
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export PPM_BREW_PREFIXES="$T/no-brew"
  DIR="$T/src" TOOLS="$T/tools" S="$HOME/.local/share/anfs/sources" ST="$HOME/.local/state"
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
  URL="file://$T/lcuser.git"
  W="$T/lcuser-work"
}

# lcuser's commit <alias its own declaration gives it, or none> [old]: anfs-dev's fixtures/lifecycle
# (old: anfs.conf; new: anfs.env), sources.yml, packages/hello; pushed to $URL's main
lcuser() {
  local own="$1" shape="${2:-new}" a="$W/packages/anfs"
  [ -d "$W/.git" ] || { git init -q -b main "$W"; git init -q --bare -b main "$T/lcuser.git"; }
  rm -rf "$W/packages"
  mkdir -p "$a/home/.config/anfs" "$W/packages/hello/home/.local/bin"
  echo "version: 0.1.$([ "$shape" = old ] && echo 0 || echo 1)" > "$a/package.yml"
  if [ "$shape" = old ]; then echo "# lcuser, old" > "$a/home/.config/anfs/anfs.conf"
  else echo "# lcuser" > "$a/home/.config/anfs/anfs.env"; fi
  if [ "$own" = none ]; then printf 'sources: {}\n' > "$W/sources.yml"
  else printf 'sources:\n  %s: {url: "%s"}\n' "$own" "$URL" > "$W/sources.yml"; fi
  echo "version: 0.1.0" > "$W/packages/hello/package.yml"
  printf '#!/bin/sh\necho hello from lcuser\n' > "$W/packages/hello/home/.local/bin/lc-hello"
  chmod +x "$W/packages/hello/home/.local/bin/lc-hello"
  git -C "$W" add -A
  git -C "$W" commit -q -m "$shape"
  git -C "$W" push -q -f "$T/lcuser.git" main
}

setup_anfs() { timeout 300 anfs setup --sources "$DIR" "$@" </dev/null; }

# The host as old core's install.sh --repo left it (bp1's, anfs-khyn's lifecycle upgrade): the
# toolkit, the repo cloned as sources/user, listed as `user`, its anfs package (anfs.conf) and
# hello installed as user/anfs and user/hello
old_shape() {
  lcuser user old
  run setup_anfs
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  git clone -q "$URL" "$S/user"
  printf 'sources:\n  user: {url: "%s", priority: 1}\n' "$URL" > "$HOME/.config/anfs/sources.yml"
  run timeout 120 ppm install -y -f user/anfs user/hello </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -f "$ST/ppm/installed/user/anfs.yml" ] && [ -f "$ST/ppm/installed/user/hello.yml" ]
  [ -L "$HOME/.config/anfs/anfs.conf" ]
}

# What still names the alias user: ppm check's rows, trackers, the sources, the list, links
user_left() {
  local c
  c=$(timeout 120 ppm check --all </dev/null 2>&1 | grep -E '(^|[[:space:]])user/' || true)
  [ -z "$c" ] || echo "ppm check: $c"
  [ ! -e "$ST/ppm/installed/user" ] || echo "trackers: $(ls "$ST/ppm/installed/user")"
  [ ! -e "$S/user" ] && [ ! -L "$S/user" ] || echo "sources/user is there"
  ! yq -e '.sources | has("user")' "$HOME/.config/anfs/sources.yml" >/dev/null 2>&1 || echo "sources.yml lists user"
  find "$HOME" -path "$S" -prune -o -type l -lname '*sources/user/*' -print
}

@test "old shape (alias user), the repo's list now names it: anfs setup --repo renames it, ppm check clean of user/*" {
  old_shape
  # the person's push moves lcuser to its new shape; bp1's way: git pull, then anfs setup --repo
  lcuser lcuser
  git -C "$S/user" pull -q --ff-only
  run setup_anfs --repo "$URL"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(grep -c "renamed the source 'user' to 'lcuser'" <<<"$output")" -eq 1 ] || { echo "$output"; return 1; }
  [ -d "$S/lcuser/.git" ]
  [ -z "$(user_left)" ] || { user_left; return 1; }
  [ -f "$ST/ppm/installed/lcuser/hello.yml" ]
  # the old anfs.conf (user/anfs's) is gone with the reinstall of lcuser/anfs; anfs.env is linked
  [ ! -e "$HOME/.config/anfs/anfs.conf" ] && [ ! -L "$HOME/.config/anfs/anfs.conf" ]
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# lcuser" ]
  run timeout 120 ppm check </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # a rerun: nothing to rename, nothing said
  run setup_anfs --repo "$URL"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"renamed the source"* ]]
  [ -z "$(user_left)" ]
}

@test "old shape, its list still names it user: anfs src update renames it to the repo's name, list and all" {
  old_shape
  run timeout 120 anfs src update </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(grep -c "renamed the source 'user' to 'lcuser'" <<<"$output")" -eq 1 ] || { echo "$output"; return 1; }
  [ -z "$(user_left)" ] || { user_left; return 1; }
  # the machine's list names it lcuser now, and so does its own declaration: commit that there
  [ "$(yq -r '.sources | keys | .[0]' "$HOME/.config/anfs/sources.yml")" = lcuser ]
  [ "$(yq -r '.sources | keys | .[0]' "$S/lcuser/sources.yml")" = lcuser ]
  [[ "$output" == *"commit"* ]]
  yq -e '.by[] | select(. == "manual")' "$ST/ppm/installed/lcuser/hello.yml" >/dev/null
  # the person commits it, as the line says (a source with changes is not pulled)
  git -C "$S/lcuser" commit -qam "sources.yml: lcuser"
  run timeout 120 anfs src update </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"renamed the source"* ]]
}

@test "old shape, the repo's name taken by another source: stops, says what to do, nothing changed" {
  old_shape
  git init -q "$S/lcuser"
  run timeout 120 anfs src update </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"lcuser"*"anfs src rename user <alias>"* ]] || { echo "$output"; return 1; }
  [ -d "$S/user/.git" ] && [ -f "$ST/ppm/installed/user/hello.yml" ]
}

@test "anfs setup --repo: a repo whose declaration names no source for it is its repo's name, never user" {
  lcuser none
  run setup_anfs --repo "$URL"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -d "$S/lcuser/.git" ] && [ ! -e "$S/user" ]
  [ -f "$ST/ppm/installed/lcuser/anfs.yml" ]
}

@test "anfs setup --repo --as: the alias given, its declaration's entry for it named so" {
  lcuser user
  run setup_anfs --repo "$URL" --as mine
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -d "$S/mine/.git" ] && [ ! -e "$S/user" ] && [ ! -e "$S/lcuser" ]
  [ "$(yq -r '.sources | keys | join(" ")' "$HOME/.config/anfs/sources.yml")" = mine ]
  [ "$(yq -r '.sources.mine.priority' "$HOME/.config/anfs/sources.yml")" = 1 ]
  [ "$(yq -r '.sources | keys | join(" ")' "$S/mine/sources.yml")" = mine ]
  [ -f "$ST/ppm/installed/mine/anfs.yml" ]
}
