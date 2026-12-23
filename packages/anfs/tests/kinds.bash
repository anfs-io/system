# The kinds this checkout's packages declare (anfs-k61py: core's kinds file names only packages
# and stacks; pcm's containers, pmm's machines and images, psm's skills, wsm's spaces, iso's isos
# are their packages' meta.kinds), as ppm's installed packages' declarations would be: written to
# the register's cache, $ANFS_STATE_HOME/kinds/declared, with package=anfs/<name>, so a test that
# runs anfs, stm or a tool with no package installed by ppm knows them (kinds.sh reads a cache as it
# is while there is no ppm tracker). seed_kinds [package...]: only those (default: every package
# of this checkout that declares a kind), appended to what the cache has. Load it, then call
# seed_kinds after HOME (and ANFS_STATE_HOME) are set.
seed_kinds() {
  local repo cache p yml
  repo="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  cache="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/kinds/declared"
  # a test's own state only: never the person's
  [[ -n "${BATS_TEST_TMPDIR:-}" && "$cache" == "$BATS_TEST_TMPDIR"/* ]] ||
    { echo "seed_kinds: $cache is not in the test's temp directory" >&2; return 1; }
  mkdir -p "${cache%/*}"
  local -a pkgs=("$@")
  if (( ${#pkgs[@]} == 0 )); then
    for yml in "$repo"/packages/*/package.yml; do
      grep -q '^  kinds:' "$yml" && pkgs+=("$(basename "$(dirname "$yml")")")
    done
  fi
  (
    # shellcheck source=/dev/null
    source "$repo/distro/lib/anfs/kinds.sh"
    for p in "${pkgs[@]}"; do
      P="$p" yq -r '(.meta.kinds // []) as $v | strenv(P) as $p | '"$_ANFS_KINDS_EXPR" "$repo/packages/$p/package.yml" |
        sed -E "s| -- | package=anfs/$p -- |; / package=/!s|\$| package=anfs/$p|"
    done
  ) >> "$cache"
}
