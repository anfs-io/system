# Shared setup for cxm's tests.
#
# rsm's helper (and dsm's under it): a temp HOME with every XDG_* directory inside it, this
# checkout's anfs libraries, dsm and rsm linked as ppm links them, stubs for anfs and wsm, and the
# fixture space acme (its docs store and a code repo, in the window 00:00 → 06:00 of 15 Dec 2026,
# +08). cxm is linked beside them. No agent and no model is ever called.

_CXM_PKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
_CXM_RSM="${RSM_TEST_PKG:-$_CXM_PKG/../rsm}"
# shellcheck source=/dev/null
source "$_CXM_RSM/tests/helper.bash"

cxm_setup() {
  rsm_setup || return 1  # stopped: nothing of the caller's written (vjrs9p6vf0)
  # rsm_setup linked rsm from the package the test is in (cxm's): rsm's own, instead
  local rsm
  rsm=$(cd -P "$_CXM_RSM" && pwd -P)
  rm -f "$HOME/.local/lib/anfs/tools/rsm" "$HOME/.local/bin/rsm" "$HOME/.config/anfs/tools/rsm/rsm.env"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -s "$rsm/home/.local/lib/anfs/tools/rsm" "$HOME/.local/lib/anfs/tools/rsm"
  ln -s "$rsm/home/.local/bin/rsm" "$HOME/.local/bin/rsm"
  ln -s "$rsm/home/.config/anfs/tools/rsm/rsm.env" "$HOME/.config/anfs/tools/rsm/rsm.env"
  RSM="$HOME/.local/bin/rsm"
  CPKG="$_CXM_PKG"
  ln -s "$CPKG/home/.local/lib/anfs/tools/cxm" "$HOME/.local/lib/anfs/tools/cxm"
  ln -s "$CPKG/home/.local/bin/cxm" "$HOME/.local/bin/cxm"
  mkdir -p "$HOME/.config/anfs/tools/cxm"
  ln -s "$CPKG/home/.config/anfs/tools/cxm/cxm.env" "$HOME/.config/anfs/tools/cxm/cxm.env"
  unset "${!ANFS_CXM_@}"
  export _CXM_NOW="$_RSM_NOW"
  CXM="$HOME/.local/bin/cxm"
  case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac
}

cxm() { "$CXM" "$@"; }

# acme with a cxm.context (its space.yml's other lines: <\n-escaped>, default a cxm: block of its
# own) and its space.yml in a source repo (~/src, linked into the space as wsm links it), committed
acme_context() {
  local def="\n# cxm: what the space's context gathers\ncxm:\n  context:\n    schedule: daily 06:00\n    since: 2d\n"
  acme "${1-$def}"
  local d="$HOME/spaces/acme"
  mkdir -p "$HOME/src/spaces/acme"
  { printf 'id: acmeid0001\n'; cat "$d/space.yml"; } > "$HOME/src/spaces/acme/space.yml"
  rm -f "$d/space.yml"
  ln -s "$HOME/src/spaces/acme/space.yml" "$d/space.yml"
  printf '# acme\n\nacme makes the API and the CLI that people use to reach it.\n\n## Rules\n\n- one\n' > "$HOME/src/spaces/acme/AGENTS.md"
  git init -q -b main "$HOME/src"
  git -C "$HOME/src" add -A
  git -C "$HOME/src" commit -q -m source
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
}
