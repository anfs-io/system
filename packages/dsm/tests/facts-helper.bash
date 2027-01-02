# Shared setup for dsm's facts tests (dsm fact list|reconcile, dsm activity show: facts/; rsm's
# helper moved, beret 1z8u88k7lm).
#
# dsm's helper (helper.bash) first: a HOME in the test's temp directory, this checkout's dsm, the
# stubs (anfs source ls, wsm repo list, wsm ls). Then what the facts ask besides dsm: wim and
# quire (the items and units at a commit: wim list --at, wim stats show, until they are dsm's),
# ppm and stm (the version bumps: their git history list), this checkout's, linked into the
# HOME as ppm links them. The reports kind (a record type dsm keeps: its reports' window) in the
# kinds register's cache. The usual fixture: acme, a space with its store and a code repo.

# dsm's own package (this file's), whoever's tests load it (vrm's do: the gate's facts)
_FA_PKG=$(cd -P "${BASH_SOURCE[0]%/*}/.." && pwd -P)
# shellcheck source=helper.bash
source "$_FA_PKG/tests/helper.bash"
_FA_WIM="${WIM_TEST_PKG:-$_FA_PKG/../wim}"
_FA_QUIRE="${QUIRE_TEST_PKG:-$_FA_PKG/../quire}"

T0=1797264000   # 2026-12-15 00:00 +08

facts_setup() {
  dsm_setup || return 1  # stopped: nothing of the caller's written (vjrs9p6vf0)
  PKG="$_FA_PKG"
  CORE=$(cd -P "$PKG/../.." && pwd -P)
  # dsm_setup linked dsm from the package the test is in: dsm's own, instead
  local dsm
  dsm=$(cd -P "$_FA_PKG" && pwd -P)
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -sfn "$dsm/home/.local/lib/anfs/tools/dsm" "$HOME/.local/lib/anfs/tools/dsm"
  ln -sfn "$dsm/home/.local/bin/dsm" "$HOME/.local/bin/dsm"
  DSM="$HOME/.local/bin/dsm"
  local wim
  wim=$(cd -P "$_FA_WIM" && pwd -P)
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -sfn "$wim/home/.local/lib/anfs/tools/wim" "$HOME/.local/lib/anfs/tools/wim"
  ln -sfn "$wim/home/.local/bin/wim" "$HOME/.local/bin/wim"
  # quire, the item type wim reads (quire show item)
  local quire
  quire=$(cd -P "$_FA_QUIRE" && pwd -P)
  mkdir -p "$HOME/.local/share/anfs/tools"
  ln -sfn "$quire/home/.local/bin/quire" "$HOME/.local/bin/quire"
  ln -sfn "$quire/home/.local/share/anfs/tools/quire" "$HOME/.local/share/anfs/tools/quire"
  # the facts call dsm and wim by name, as they are installed (~/.local/bin on PATH)
  export PATH="$HOME/.local/bin:$PATH"
  # the reports, a record type dsm keeps (their kind's declaration), as ppm's install declares it
  BATS_TEST_TMPDIR=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P) seed_kinds rsm
  # ppm and stm, this checkout's (the facts read the version bumps from their git history list)
  ln -s "$CORE/distro/bin/ppm" "$HOME/.local/bin/ppm"
  ln -s "$CORE/distro/bin/stm" "$HOME/.local/bin/stm"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources"
  unset "${!ANFS_PCM_@}"
  export TZ='<+08>-8' _DSM_NOW=$(( T0 + 6 * 3600 )) _DSM_HOST=testhost COLUMNS=80
  # the sources: the test's own organisation (mine) first, then this checkout as organisation
  # anfs's kernel source (the tool's own list, a temp one: sources/anfs/kernel)
  mkdir -p "$HOME/mine" "$HOME/.local/share/anfs/sources/mine" "$HOME/.local/share/anfs/sources/anfs"
  printf 'organizations:\n  anfs: {origin: anfs-io, resolve: auto, sources: {kernel: {origin: "%s"}}}\n' "$CORE" > "$HOME/default-machine.yml"
  export _ANFS_MACHINE_DEFAULT="$HOME/default-machine.yml"
  printf 'organizations:\n  mine: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$HOME/mine" > "$HOME/.config/anfs/machine.yml"
  ln -sfn "$HOME/mine" "$HOME/.local/share/anfs/sources/mine/anfs"
  ln -sfn "$CORE" "$HOME/.local/share/anfs/sources/anfs/kernel"
}


# A commit in ~/<repo> at T0 + <seconds>, with <message>, writing each <path> <content> given
commit_at() {
  local r="$HOME/$1" t=$(( T0 + $2 )) msg="$3"
  shift 3
  while [[ $# -ge 2 ]]; do
    mkdir -p "$(dirname "$r/$1")"
    printf '%b' "$2" > "$r/$1"
    git -C "$r" add -- "$1"
    shift 2
  done
  GIT_AUTHOR_DATE="@$t +0800" GIT_COMMITTER_DATE="@$t +0800" git -C "$r" commit -q --allow-empty -m "$msg"
}

# An item file's text: <id> <title> <kind> <state> [more front matter lines, \n-escaped] [body]
item() { printf -- '---\\ntype: item\\nid: %s\\ntitle: %s\\nkind: %s\\nstate: %s\\n%s---\\n\\n%s\\n' "$1" "$2" "$3" "$4" "${5:-}" "${6:-# $2}"; }

# A space <id> at ~/spaces/<id> with its docs store (prefix <prefix>), its space.yml's other lines
# (\n-escaped) after its dsm: block (the store), and wsm's record of both
space() {
  local id="$1" prefix="$2" more="${3:-}" d="spaces/$1"
  mkdir -p "$HOME/$d"
  [[ -d "$HOME/$d/docs/.git" ]] || git init -q -b main "$HOME/$d/docs"
  file "$d/docs/store.yml" "id: $(printf '%s' "$id" | shasum | tr '0189' 'abcd' | cut -c1-10)\nprefix: $prefix\n"
  GIT_AUTHOR_DATE="@$(( T0 - 86400 )) +0800" GIT_COMMITTER_DATE="@$(( T0 - 86400 )) +0800" \
    git -C "$HOME/$d/docs" add -A
  GIT_AUTHOR_DATE="@$(( T0 - 86400 )) +0800" GIT_COMMITTER_DATE="@$(( T0 - 86400 )) +0800" \
    git -C "$HOME/$d/docs" commit -q --allow-empty -m "store"
  file "$d/space.yml" "repositories: []\ndsm:\n  stores:\n    docs: docs\n$more"
  wsm_repo "$id/docs" "$d/docs" "$id"
  wsm_space "$id" "$d" "$d/space.yml"
}

# A code repo <name> of space <id>, at ~/spaces/<id>/<name>, with a first commit before the window
code_repo() {
  local d="spaces/$1/$2"
  git init -q -b main "$HOME/$d"
  commit_at "$d" -7200 "start" README.md 'start\n'
  wsm_repo "$1/$2" "$d" "$1"
}

# The usual fixture: space acme (prefix acme) with its store and one code repo, app; in the window
# 00:00 → 06:00 of 15 Dec 2026 (+08): an item done with its commit (acme-d0n1), one done with none
# (acme-n0ev), a commit with no trailer, a decision, an item added that waits on the owner
acme() {
  space acme acme "${1:-}"
  code_repo acme app
  local s=spaces/acme/docs a=spaces/acme/app
  commit_at "$s" -3600 "items" \
    records/core.md '---\ntype: unit\nid: core\nobjective: the core\nstate: active\n---\n\n# core\n' \
    records/acme-d0n1-the-api.md "$(item acme-d0n1 'The API' plan ready 'unit_id: core\n')" \
    records/acme-n0ev-the-cli.md "$(item acme-n0ev 'The CLI' plan ready 'unit_id: core\n')" \
    records/acme-0pen-later.md "$(item acme-0pen 'Later' plan draft 'unit_id: core\n')"
  commit_at "$a" 3600 "$(printf 'the api\n\nDsm-Item: acme-d0n1')" src/api.rb 'api\n' docs/api.md '# API\n'
  commit_at "$a" 5400 "a fix with no item" src/fix.rb 'fix\n'
  commit_at "$s" 7200 "$(printf 'acme-d0n1, acme-n0ev: done; decided\n\nDsm-Item: acme-d0n1')" \
    records/acme-d0n1-the-api.md "$(item acme-d0n1 'The API' plan done 'unit_id: core\n')" \
    records/acme-n0ev-the-cli.md "$(item acme-n0ev 'The CLI' plan done 'unit_id: core\n')" \
    records/acme-w41t-the-key.md "$(item acme-w41t 'The key' task ready 'needs: person\n' '**Needs the person:** the key, from their vault.')" \
    records/core.md '---\ntype: unit\nid: core\nobjective: the core\nstate: active\n---\n\n# core\n\n## Decisions\n\n### D1. One API\n\n*Decided 2026-12-15 by human:person.*\n'
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
  cd "$HOME/spaces/acme/docs" || return 1
}
