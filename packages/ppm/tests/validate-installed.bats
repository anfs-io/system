#!/usr/bin/env bats
# ppm validate installed (the validate group's, anfs-g2buy; lib/ppm/validate-installed.sh): every
# installed package's links, read-only, a row each (rule link): ok; missing, wrong, in the way,
# missing src a fail; gone a warn; the layer rule (a higher installed layer's link is ok for the
# lower one); the names given; exit 1 on a fail. ppm's libs and anfs's are sourced from this
# clone; HOME, the sources and the trackers are the test's.
# Run: timeout 120 bats packages/ppm/tests/validate-installed.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  T="$BATS_TEST_TMPDIR"
  ANFS_SOURCES_HOME="$HOME/.local/share/anfs/sources"
  mkdir -p "$ANFS_SOURCES_HOME"
  GITSRC_LIST="$T/machine.yml"
  GITSRC_DEFAULT_LIST="$T/default.yml"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  # Priority order: user, stack
  printf 'organizations:\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/user.git"}}}\n  stack: {resolve: auto, sources: {anfs: {origin: "file:///x/stack.git"}}}\n' > "$GITSRC_LIST"

  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/table.sh"
  source "$anfs/link.sh"
  export ANFS_LOG=off
  CLI_TOOL=ppm
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  source "$lib/validate-installed.sh"
  collect_repos() {
    anfs_sources packages
    REPO_NAMES=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"})
    REPO_URLS=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  }
  PPM_INSTALLED_DIR="$HOME/.local/state/ppm/installed"
  mkdir -p "$PPM_INSTALLED_DIR"
  # the group's sub-command, as cli.sh declares it
  cli_cmd "validate installed" "Links" --arg "[name...]" --opt "-a --all: Every row" --opt "--strict: A warn fails" \
    --table "$_CLI_VALIDATE_TABLE"
}

check() { cli_run "validate installed" "$@"; }

# pkg <repo> <name> <file>...: a package in a source with those files under home/
pkg() {
  local d="$ANFS_SOURCES_HOME/$1/anfs/packages/$2" f
  mkdir -p "$d/home"
  echo "version: 1.0.0" > "$d/package.yml"
  shift 2
  for f in "$@"; do mkdir -p "$(dirname "$d/home/$f")"; echo "$f" > "$d/home/$f"; done
}

# installed <repo> <name> <file>...: its tracker, holding those files
installed() {
  mkdir -p "$PPM_INSTALLED_DIR/$1"
  { echo "version: \"1.0.0\""; echo "files:"; local f; for f in "${@:3}"; do echo "  - \"$f\""; done; } \
    > "$PPM_INSTALLED_DIR/$1/$2.yml"
}

# link <repo> <name> <file>: the link ppm makes
link() { anfs_link_one "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/home/$3" "$HOME/$3"; }

# fixture: stack/git and stack/zsh installed, every link in place
fixture() {
  pkg stack git .gitconfig .config/git/ignore
  pkg stack zsh .zshrc
  installed stack git .gitconfig .config/git/ignore
  installed stack zsh .zshrc
  link stack git .gitconfig; link stack git .config/git/ignore; link stack zsh .zshrc
}

# the row of package <q>'s path <p>: its state (ok, or the detail's word after the path) and the layer
# that holds it (-: none)
state() {
  jq -r --arg q "$1" --arg f "$HOME/$2" '.[] | select(.thing == $q and .file == $f) | .detail as $d
    | if ($d | test(": held by the layer of ")) then "ok " + ($d | sub(".*: held by the layer of "; ""))
      elif ($d | test(": ")) then ($d | sub("^[^:]*: "; "") | sub(" \\(.*$"; "")) + " -"
      else "ok -" end' <<< "$output"
}

@test "every link in place is ok, exit 0; a terminal lists none, the summary counts them" {
  fixture
  ANFS_TABLE=json run check
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.[] | .status] | unique | join(",")' <<< "$output")" = ok ]
  [ "$(jq -r 'length' <<< "$output")" = 3 ]
  [ "$(jq -r '[.[] | .rule + " " + .field] | unique | join(",")' <<< "$output")" = "link files" ]
  ANFS_TABLE=aligned run check
  [ "$status" -eq 0 ]
  # (and the time, a second or more in: the test's shell has run that long)
  [[ "$output" == "ppm validate installed: 3 ok" || "$output" == "ppm validate installed: 3 ok in "* ]]
}

@test "missing, wrong, in the way: fails, listed with their fixes, exit 1; nothing is changed" {
  fixture
  rm "$HOME/.zshrc"
  rm "$HOME/.gitconfig"; ln -s /nowhere "$HOME/.gitconfig"
  rm "$HOME/.config/git/ignore"; echo mine > "$HOME/.config/git/ignore"
  ANFS_TABLE=json run check
  [ "$status" -eq 1 ]
  [ "$(state stack/zsh .zshrc)" = "missing -" ]
  [ "$(state stack/git .gitconfig)" = "wrong -" ]
  [ "$(state stack/git .config/git/ignore)" = "in the way -" ]
  [ "$(readlink "$HOME/.gitconfig")" = /nowhere ]
  [ "$(cat "$HOME/.config/git/ignore")" = mine ]
  [ ! -e "$HOME/.zshrc" ] && [ ! -L "$HOME/.zshrc" ]
  [ "$(jq -r '.[] | select(.thing == "stack/git") | .fix' <<< "$output" | sort -u | tr '\n' ' ')" = "ppm install -f stack/git ppm install -r stack/git " ]
  ANFS_TABLE=aligned run check
  [ "$status" -eq 1 ]
  [[ "$output" == *"ppm validate installed: 3 fail"* ]]
  [[ "$output" == *"~/.zshrc: missing"* ]]
}

@test "names are packages: what they cover decides the exit; the list flags filter" {
  fixture
  rm "$HOME/.gitconfig"
  ANFS_TABLE=tsv run check zsh
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | sort -u)" = stack/zsh ]
  ANFS_TABLE=tsv run check stack/git
  [ "$status" -eq 1 ]
  ANFS_TABLE=tsv run check stack/
  [ "$(cut -f1 <<< "$output" | sort -u | tr '\n' ' ')" = "stack/git stack/zsh " ]
  ANFS_TABLE=tsv run check --status=warn,fail,skip
  [ "$status" -eq 1 ]
  [ "$output" = "$(printf 'stack/git\tlink\tfail\t~/.gitconfig: missing')" ]
}

@test "a higher installed layer's link is ok for the lower one (layer: its source)" {
  fixture
  pkg user git .gitconfig
  installed user git .gitconfig
  rm "$HOME/.gitconfig"; link user git .gitconfig
  ANFS_TABLE=json run check
  [ "$status" -eq 0 ]
  [ "$(state stack/git .gitconfig)" = "ok user" ]
  [ "$(state user/git .gitconfig)" = "ok -" ]
}

@test "a lower layer's link where the higher layer's goes is wrong for the higher one" {
  fixture
  pkg user git .gitconfig
  installed user git .gitconfig
  ANFS_TABLE=json run check
  [ "$status" -eq 1 ]
  [ "$(state user/git .gitconfig)" = "wrong -" ]
  [ "$(state stack/git .gitconfig)" = "ok -" ]
}

@test "a layer the lists do not place holds its link as installed (anfs-d7ro)" {
  fixture
  pkg mine git .gitconfig
  installed mine git .gitconfig
  rm "$HOME/.gitconfig"; link mine git .gitconfig
  ANFS_TABLE=json run check
  [ "$status" -eq 0 ]
  [ "$(state stack/git .gitconfig)" = "ok mine" ]
}

@test "another package's link is wrong, not a layer" {
  fixture
  rm "$HOME/.zshrc"; ln -s "$ANFS_SOURCES_HOME/stack/anfs/packages/git/home/.gitconfig" "$HOME/.zshrc"
  ANFS_TABLE=json run check
  [ "$status" -eq 1 ]
  [ "$(state stack/zsh .zshrc)" = "wrong -" ]
}

@test "missing src (the package dropped the file) and gone (no source has the package)" {
  fixture
  rm "$ANFS_SOURCES_HOME/stack/anfs/packages/zsh/home/.zshrc"
  installed old tool .toolrc
  ANFS_TABLE=json run check
  [ "$status" -eq 1 ]
  [ "$(state stack/zsh .zshrc)" = "missing src -" ]
  [ "$(state old/tool .toolrc)" = "gone -" ]
  [ "$(jq -r '.[] | select(.thing == "old/tool") | .status + " " + .fix' <<< "$output")" = "warn ppm remove old/tool" ]
}

@test "links out of the tree (links: {dest, src}) by their src; a seed tracker is no install" {
  fixture
  mkdir -p "$T/vault"
  printf 'version: "1.0.0"\nlinks:\n  - {dest: "vaults/apex", src: "%s"}\n' "$T/vault" > "$PPM_INSTALLED_DIR/stack/notes.yml"
  printf 'resources:\n  x: [y]\n' > "$PPM_INSTALLED_DIR/stack/seed.yml"
  ANFS_TABLE=json run check
  [ "$status" -eq 1 ]

  [ "$(jq -r '.[] | select(.thing == "stack/notes") | .status + " " + .field + " " + .detail' <<< "$output")" = \
    "fail links ~/vaults/apex -> $T/vault: missing" ] || { echo "$output"; false; }
  [ "$(jq -r '[.[] | select(.thing == "stack/seed")] | length' <<< "$output")" = 0 ]
  anfs_link_one "$T/vault" "$HOME/vaults/apex"
  ANFS_TABLE=json run check
  [ "$status" -eq 0 ]
}

@test "no tracker: nothing to validate, a skip row, exit 0" {
  ANFS_TABLE=tsv run check
  [ "$status" -eq 0 ]
  [ "$output" = $'ppm\tinstalled\tskip\tnothing to validate' ]
}
