# Shared setup for wim's tests.
#
# Every test runs wim and dsm (wim reads and writes the store through dsm's commands) linked into
# a HOME in the per-test temp directory, as ppm links them, with every XDG_* directory inside it:
# dsm's helper's setup (its stubs of anfs and wsm, repo, file, project, governed), then wim's
# package (this checkout's, else WIM_TEST_PKG's) and the kinds it declares in the register's
# cache (seed_kinds: dsm keeps items and units because wim's package says store: dsm).

_WIM_PKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
_WIM_DSM="${DSM_TEST_PKG:-$_WIM_PKG/../dsm}"
# shellcheck source=/dev/null
source "$_WIM_DSM/tests/helper.bash"
# shellcheck source=/dev/null
source "$_WIM_PKG/../core/tests/kinds.bash"

wim_setup() {
  dsm_setup
  PKG="$_WIM_PKG"
  # dsm_setup linked dsm from the package the test is in: dsm's own, instead
  local dsm
  dsm=$(cd -P "$_WIM_DSM" && pwd -P)
  ln -sfn "$dsm/home/.local/lib/dsm" "$HOME/.local/lib/dsm"
  ln -sfn "$dsm/home/.local/bin/dsm" "$HOME/.local/bin/dsm"
  DSM="$HOME/.local/bin/dsm"
  ln -s "$PKG/home/.local/lib/wim" "$HOME/.local/lib/wim"
  ln -s "$PKG/home/.local/bin/wim" "$HOME/.local/bin/wim"
  WIM="$HOME/.local/bin/wim"
  # wim calls dsm by name, as it is installed
  export PATH="$HOME/.local/bin:$PATH"
  # the register's cache, as ppm's install of wim writes it (dsm's helper resolved HOME's links:
  # the temp directory's, alike)
  BATS_TEST_TMPDIR=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P) seed_kinds wim
}

wim() { "$WIM" "$@"; }
