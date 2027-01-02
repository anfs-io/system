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
  # a test's own state only: never the person's. Compared as canonical paths: a TMPDIR through a
  # link (/tmp and /var are /private's on macOS; a job's TMPDIR is /tmp/anfs-job-...) and a HOME a
  # helper made canonical (pwd -P) are the same directory (0ric1quwe8)
  local tmp real
  tmp=$(_seed_kinds_canon "${BATS_TEST_TMPDIR:-}") && real=$(_seed_kinds_canon "$cache") &&
    [[ -n "$tmp" && "$real" == "$tmp"/* ]] ||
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

# _seed_kinds_canon <path>: the path with its deepest existing directory resolved (cd -P), the
# rest as given; fails on an empty or relative path, a .. in it or a link that leads nowhere (what
# they name is not known until it exists)
_seed_kinds_canon() {
  local p="$1" rest="" d
  [[ "$p" == /* && "/$p/" != */../* ]] || return 1
  p="${p%/}"
  while [[ -n "$p" && ! -d "$p" ]]; do
    [[ ! -L "$p" ]] || return 1
    rest="/${p##*/}$rest"
    p="${p%/*}"
  done
  d=$(cd -P "${p:-/}" && pwd -P) || return 1
  printf '%s%s\n' "${d%/}" "$rest"
}
