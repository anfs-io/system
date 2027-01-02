# Shared setup for rsm's tests.
#
# Every test runs the package's scripts linked into a HOME in the per-test temp directory, as ppm
# links them (~/.local/bin/rsm, ~/.local/lib/anfs/tools/rsm), with every XDG_* directory inside it. anfs's
# libraries, dsm, wim and quire (their commands: rsm reads the stores, their items and units, and
# what a report is through them) are this checkout's (../anfs, ../dsm, ../wim, ../quire), else
# ANFS_TEST_LIB's, DSM_TEST_PKG's, WIM_TEST_PKG's and QUIRE_TEST_PKG's. rsm's record kind (reports)
# and its view are in the kinds register's and the declared cache, as ppm's install writes them.
# The sources are this checkout (core: its report-definitions/) and the test's own (a source
# "mine"), listed and linked as anfs source update does. anfs and wsm are stubs (dsm's helper: they print what the test registered); no
# narrative command runs but the stub here, which never calls a model.

# dsm's helper: not, file, repo, the stubs (anfs source ls, wsm repo list, wsm ls), wsm_repo, wsm_space
_RSM_PKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
# rsm's own package (this file's), whoever's tests load it (cxm's do)
_RSM_SELF=$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
_RSM_DSM="${DSM_TEST_PKG:-$_RSM_PKG/../dsm}"
_RSM_WIM="${WIM_TEST_PKG:-$_RSM_PKG/../wim}"
_RSM_QUIRE="${QUIRE_TEST_PKG:-$_RSM_PKG/../quire}"
# shellcheck source=/dev/null
source "$_RSM_DSM/tests/helper.bash"

T0=1797264000   # 2026-12-15 00:00 +08

rsm_setup() {
  dsm_setup || return 1  # stopped: nothing of the caller's written (vjrs9p6vf0)
  PKG="$_RSM_PKG"
  CORE=$(cd -P "$PKG/../.." && pwd -P)
  # dsm_setup linked dsm from the package the test is in: dsm's own, instead
  local dsm
  dsm=$(cd -P "$_RSM_DSM" && pwd -P)
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -sfn "$dsm/home/.local/lib/anfs/tools/dsm" "$HOME/.local/lib/anfs/tools/dsm"
  ln -sfn "$dsm/home/.local/bin/dsm" "$HOME/.local/bin/dsm"
  DSM="$HOME/.local/bin/dsm"
  local wim
  wim=$(cd -P "$_RSM_WIM" && pwd -P)
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -sfn "$wim/home/.local/lib/anfs/tools/wim" "$HOME/.local/lib/anfs/tools/wim"
  ln -sfn "$wim/home/.local/bin/wim" "$HOME/.local/bin/wim"
  # quire, the item type wim reads and the report type rsm reads (quire show item|report)
  local quire
  quire=$(cd -P "$_RSM_QUIRE" && pwd -P)
  mkdir -p "$HOME/.local/share/anfs/tools"
  ln -sfn "$quire/home/.local/bin/quire" "$HOME/.local/bin/quire"
  ln -sfn "$quire/home/.local/share/anfs/tools/quire" "$HOME/.local/share/anfs/tools/quire"
  # rsm calls dsm and wim by name, as they are installed (~/.local/bin on PATH)
  export PATH="$HOME/.local/bin:$PATH"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -s "$PKG/home/.local/lib/anfs/tools/rsm" "$HOME/.local/lib/anfs/tools/rsm"
  ln -s "$PKG/home/.local/bin/rsm" "$HOME/.local/bin/rsm"
  # rsm's kinds (its record type reports, kept by dsm) and its view, as ppm's install declares them
  BATS_TEST_TMPDIR=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P) seed_kinds rsm
  mkdir -p "$XDG_STATE_HOME/anfs/declared"
  printf 'anfs/rsm\t%s\t{"sql":"home/.local/lib/anfs/tools/rsm/views.sql","rows":"rsm_report_list_json"}\n' "$_RSM_SELF" \
    > "$XDG_STATE_HOME/anfs/declared/dsm.view"
  # ppm and stm, this checkout's (rsm reads the version bumps from their git history list)
  ln -s "$CORE/distro/bin/ppm" "$HOME/.local/bin/ppm"
  ln -s "$CORE/distro/bin/stm" "$HOME/.local/bin/stm"
  mkdir -p "$HOME/.config/anfs/tools/rsm" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources"
  ln -s "$PKG/home/.config/anfs/tools/rsm/rsm.env" "$HOME/.config/anfs/tools/rsm/rsm.env"
  unset "${!ANFS_RSM_@}"
  unset "${!ANFS_PCM_@}"
  export TZ='<+08>-8' _RSM_NOW=$(( T0 + 6 * 3600 )) _RSM_HOST=testhost COLUMNS=80
  RSM="$HOME/.local/bin/rsm"
  # the sources: the test's own organisation (mine) first, then this checkout as organisation
  # anfs's kernel source (the tool's own list, a temp one: sources/anfs/kernel)
  mkdir -p "$HOME/mine/report-definitions" "$HOME/.local/share/anfs/sources/mine" "$HOME/.local/share/anfs/sources/anfs"
  printf 'organizations:\n  anfs: {origin: anfs-io, resolve: auto, sources: {kernel: {origin: "%s"}}}\n' "$CORE" > "$HOME/default-machine.yml"
  export _ANFS_MACHINE_DEFAULT="$HOME/default-machine.yml"
  printf 'organizations:\n  mine: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$HOME/mine" > "$HOME/.config/anfs/machine.yml"
  ln -sfn "$HOME/mine" "$HOME/.local/share/anfs/sources/mine/anfs"
  ln -sfn "$CORE" "$HOME/.local/share/anfs/sources/anfs/kernel"
}

rsm() { "$RSM" "$@"; }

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
  file "$d/docs/.anfs/store.yml" "prefix: $prefix\n"
  file "$d/docs/.anfs/id" "$(printf '%s' "$id" | shasum | tr '0189' 'abcd' | cut -c1-10)\n"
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
    units/core.md '---\ntype: unit\nid: core\nobjective: the core\nstate: active\n---\n\n# core\n' \
    items/acme-d0n1-the-api.md "$(item acme-d0n1 'The API' plan ready 'unit_id: core\n')" \
    items/acme-n0ev-the-cli.md "$(item acme-n0ev 'The CLI' plan ready 'unit_id: core\n')" \
    items/acme-0pen-later.md "$(item acme-0pen 'Later' plan draft 'unit_id: core\n')"
  commit_at "$a" 3600 "$(printf 'the api\n\nDsm-Item: acme-d0n1')" src/api.rb 'api\n' docs/api.md '# API\n'
  commit_at "$a" 5400 "a fix with no item" src/fix.rb 'fix\n'
  commit_at "$s" 7200 "$(printf 'acme-d0n1, acme-n0ev: done; decided\n\nDsm-Item: acme-d0n1')" \
    items/acme-d0n1-the-api.md "$(item acme-d0n1 'The API' plan done 'unit_id: core\n')" \
    items/acme-n0ev-the-cli.md "$(item acme-n0ev 'The CLI' plan done 'unit_id: core\n')" \
    items/acme-w41t-the-key.md "$(item acme-w41t 'The key' task ready 'needs: person\n' '**Needs the person:** the key, from their vault.')" \
    units/core.md '---\ntype: unit\nid: core\nobjective: the core\nstate: active\n---\n\n# core\n\n## Decisions\n\n### D1. One API\n\n*Decided 2026-12-15 by human:person.*\n'
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
  cd "$HOME/spaces/acme/docs" || return 1
}

# The narrative stub (ANFS_RSM_NARRATIVE): keeps each prompt (prompt-1, ...), its environment's ANFS_RSM_*
# and its directory, prints NARRATIVE's file (or a body naming only facts)
narrator() {
  cat > "$BATS_TEST_TMPDIR/bin/narrate" <<'STUB'
#!/usr/bin/env bash
n=1; while [[ -e "$BATS_TEST_TMPDIR/prompt-$n" ]]; do n=$((n + 1)); done
cat > "$BATS_TEST_TMPDIR/prompt-$n"
pwd > "$BATS_TEST_TMPDIR/narrate-pwd"
env | grep '^RSM_\(REPORT\|ENTRY\|AUDIENCE\)=' | sort > "$BATS_TEST_TMPDIR/narrate-env"
if [[ -n "${NARRATIVE:-}" ]]; then cat "$NARRATIVE"; else printf '## Highlights\n\n- **The interface is in.**\n'; fi
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/narrate"
  export BATS_TEST_TMPDIR ANFS_RSM_NARRATIVE="$BATS_TEST_TMPDIR/bin/narrate" ANFS_RSM_RETRIES=0
}

# A body for the narrative stub to print: <body, \n-escaped>
narrative() {
  printf '%b' "$1" > "$BATS_TEST_TMPDIR/narrative.md"
  export NARRATIVE="$BATS_TEST_TMPDIR/narrative.md"
}
