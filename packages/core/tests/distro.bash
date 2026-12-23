# The installed anfs of a test whose ppm is a stub (load distro; then stub_distro after writing the
# stub at ~/.local/bin/ppm): a distro tree of the test's own, its lib/ this checkout's, its
# bin/anfs the real one and bin/ppm the stub (a link to ~/.local/bin/ppm, so a rewritten stub is
# what runs). anfs runs its own ppm (lib/anfs/paths.sh's anfs_tool_bin), so ANFS_LIB names this
# tree: its bin/ is the ppm anfs runs.
stub_distro() {
  local repo d="$BATS_TEST_TMPDIR/distro"
  repo="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  mkdir -p "$d/bin" "$d/lib"
  ln -sfn "$repo/distro/lib/anfs" "$d/lib/anfs"
  ln -sfn "$repo/distro/lib/ppm" "$d/lib/ppm"
  ln -sfn "$repo/distro/bin/anfs" "$d/bin/anfs"
  ln -sfn "$HOME/.local/bin/ppm" "$d/bin/ppm"
  export ANFS_LIB="$d/lib/anfs"
}
