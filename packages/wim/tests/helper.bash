# Shared setup for wim's tests.
#
# Every test runs wim and dsm (wim reads and writes the store through dsm's commands) linked into
# a HOME in the per-test temp directory, as ppm links them, with every XDG_* directory inside it:
# dsm's helper's setup (its stubs of anfs and wsm, repo, file, project, governed, and the kinds
# register's cache: dsm's kinds and wim's, which dsm keeps because wim's package says store: dsm),
# then wim's package (this checkout's, else WIM_TEST_PKG's).

_WIM_PKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
_WIM_DSM="${DSM_TEST_PKG:-$_WIM_PKG/../dsm}"
_WIM_QUIRE="${QUIRE_TEST_PKG:-$_WIM_PKG/../quire}"
# shellcheck source=/dev/null
source "$_WIM_DSM/tests/helper.bash"

wim_setup() {
  dsm_setup || return 1  # stopped: nothing of the caller's written (vjrs9p6vf0)
  PKG="$_WIM_PKG"
  # dsm_setup linked dsm from the package the test is in: dsm's own, instead
  local dsm
  dsm=$(cd -P "$_WIM_DSM" && pwd -P)
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -sfn "$dsm/home/.local/lib/anfs/tools/dsm" "$HOME/.local/lib/anfs/tools/dsm"
  ln -sfn "$dsm/home/.local/bin/dsm" "$HOME/.local/bin/dsm"
  DSM="$HOME/.local/bin/dsm"
  ln -s "$PKG/home/.local/lib/anfs/tools/wim" "$HOME/.local/lib/anfs/tools/wim"
  ln -s "$PKG/home/.local/bin/wim" "$HOME/.local/bin/wim"
  WIM="$HOME/.local/bin/wim"
  # quire, the item type wim reads (quire show item), linked as ppm links it
  quire_link "$_WIM_QUIRE"
  # wim calls dsm by name, as it is installed
  export PATH="$HOME/.local/bin:$PATH"
}

wim() { "$WIM" "$@"; }

# quire's command and its data, from the package <dir>, into the test's HOME (rsm's helper too)
quire_link() {
  local q
  q=$(cd -P "$1" && pwd -P)
  mkdir -p "$HOME/.local/bin" "$HOME/.local/share/anfs/tools"
  ln -sfn "$q/home/.local/bin/quire" "$HOME/.local/bin/quire"
  ln -sfn "$q/home/.local/share/anfs/tools/quire" "$HOME/.local/share/anfs/tools/quire"
}
