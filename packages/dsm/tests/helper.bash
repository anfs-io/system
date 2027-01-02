# Shared setup for dsm's tests.
#
# Every test runs the package's scripts linked into a HOME in the per-test temp directory, as ppm
# links them (~/.local/bin/dsm, ~/.local/lib/anfs/tools/dsm), with every XDG_* directory inside it, so
# nothing reaches the real ~/.config/anfs/tools/dsm or its caches. anfs's libraries are this checkout's
# (../../distro/lib/anfs), else ANFS_TEST_LIB's, else the installed ones, linked in. PATH is the stubs', bash's, git's, yq's and jq's directories and the system's. Git
# repositories are made in the test (repo, worktree); none has a remote but the one a test adds.

# this helper's directory (rsm's and cxm's helpers source it from theirs)
_DSM_TESTS=$(cd -P "${BASH_SOURCE[0]%/*}" && pwd -P)
# core's seed_kinds: the kinds register's cache in the test's state
# shellcheck source=../../core/tests/kinds.bash
source "$_DSM_TESTS/../../core/tests/kinds.bash"

# not <command> [args...]: succeeds when the command fails. A bare `! command` fails a test only as
# its last line (bash's errexit ignores a negated command); a call to not fails it anywhere.
not() { ! "$@"; }

_DSM_REAL_HOME="${_DSM_REAL_HOME:-$HOME}"

dsm_setup() {
  PKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
  local lib="${ANFS_TEST_LIB:-$PKG/../../distro/lib/anfs}"
  [[ -f "$lib/bash.sh" ]] || lib="$HOME/.local/lib/anfs"
  [[ -f "$lib/bash.sh" && -f "$lib/table.sh" ]] || skip "anfs's libraries are not installed at $lib"
  lib=$(cd -P "$lib" && pwd -P)
  # BATS_TEST_TMPDIR sits under /var on macOS, a symlink to /private/var: HOME canonical, so the
  # paths dsm prints and stores compare equal. Checked before anything is set or written
  # (vjrs9p6vf0): a setup stopped here leaves the caller's HOME, XDG_* and PATH as they were
  local t r
  r=$(cd -P "$_DSM_REAL_HOME" 2>/dev/null && pwd -P) || r="$_DSM_REAL_HOME"
  [[ -n "${BATS_TEST_TMPDIR:-}" ]] && t=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P) &&
    [[ "$t/home" != "$_DSM_REAL_HOME" && "$t/home" != "$_DSM_REAL_HOME"/* && "$t/home" != "$r" && "$t/home" != "$r"/* ]] ||
    { echo "HOME is not a temp dir" >&2; return 1; }
  mkdir -p "$t/home" "$BATS_TEST_TMPDIR/bin"
  HOME="$t/home"
  XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset XDG_RUNTIME_DIR ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_DEBUG _ANFS_TABLE ANFS_JSON
  unset ANFS_DSM_CONFIG_HOME ANFS_DSM_DATA_HOME ANFS_DSM_STATE_HOME ANFS_DSM_CACHE_HOME _DSM_NOW _DSM_ID_TRY _DSM_ALIAS_TRY ANFS_DSM_LIB_HOME ANFS_DSM_UI_URL
  unset ANFS_PPM_STATE_HOME
  unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
  unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's
  unset COLUMNS NO_COLOR GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
  export HOME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  export USER=tester
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
  export GIT_CONFIG_NOSYSTEM=1
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin"
  export ANFS_LIB="$(cd "$lib" && pwd)"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  # -n: a second setup in one test replaces the link, never writes one into the package
  ln -sfn "$PKG/home/.local/lib/anfs/tools/dsm" "$HOME/.local/lib/anfs/tools/dsm"
  ln -sfn "$PKG/home/.local/bin/dsm" "$HOME/.local/bin/dsm"
  DSM="$HOME/.local/bin/dsm"
  stubs
  # quire, the document types wim and vrm still read (quire show), linked as ppm links
  # it, and found on the test's PATH
  dsm_quire_link "${QUIRE_TEST_PKG:-$PKG/../quire}"
  # the catalog dsm finds its schemas in (schemas/): this checkout as organisation anfs's kernel
  # source, as anfs source update links it
  dsm_catalog
  PATH="$BATS_TEST_TMPDIR/bin:$(dirname "$(command -v bash)"):$(dirname "$(command -v git)"):$(dirname "$(command -v yq)"):$(dirname "$(command -v jq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH
  # the kinds register's cache, as ppm's installs write it: dsm's kinds (its items and units among
  # them: the fixtures' records)
  BATS_TEST_TMPDIR=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P) seed_kinds dsm
  # the items' meaning, as their kind's tool (wim type show) gives it: Quire's states and an
  # active one (meaning.bats asks a stub tool instead)
  export _DSM_ITEM_TYPE="$_DSM_TESTS/item-type.json"
  cd "$HOME" || return 1
}

dsm() { "$DSM" "$@"; }

# The sources: dsm's own checkout (its schemas/) as organisation anfs's kernel source, and
# <org> <dir>... more, each a source <org>/<its directory's name> (its schemas/ a test's own), as
# anfs source update lists and links them (the machine's defaults and its machine.yml)
dsm_catalog() {
  local core org d y
  core=$(cd -P "$_DSM_TESTS/../../.." && pwd -P)
  mkdir -p "$HOME/.local/share/anfs/sources/anfs" "$HOME/.config/anfs"
  printf 'organizations:\n  anfs: {origin: anfs-io, resolve: auto, sources: {kernel: {origin: "%s"}}}\n' "$core" > "$HOME/default-machine.yml"
  export _ANFS_MACHINE_DEFAULT="$HOME/default-machine.yml"
  ln -sfn "$core" "$HOME/.local/share/anfs/sources/anfs/kernel"
  (( $# )) || return 0
  y="organizations:"$'\n'
  while (( $# >= 2 )); do
    org="$1" d="$2"; shift 2
    [[ "$d" == /* ]] || d="$HOME/$d"
    mkdir -p "$d/schemas" "$HOME/.local/share/anfs/sources/$org"
    y+="  $org: {resolve: auto, sources: {${d##*/}: {origin: \"$d\"}}}"$'\n'
    ln -sfn "$d" "$HOME/.local/share/anfs/sources/$org/${d##*/}"
  done
  printf '%s' "$y" > "$HOME/.config/anfs/machine.yml"
}

# quire's command and its data, from the package <dir>, into the test's HOME as ppm links them,
# and on the stubs' PATH a link to the HOME's command (its data beside it, as quire finds it by
# its own path): a test that takes the HOME's quire away has none on PATH either
dsm_quire_link() {
  local q
  q=$(cd -P "$1" && pwd -P)
  mkdir -p "$HOME/.local/bin" "$HOME/.local/share/anfs/tools" "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/share/anfs/tools"
  ln -sfn "$q/home/.local/bin/quire" "$HOME/.local/bin/quire"
  ln -sfn "$q/home/.local/share/anfs/tools/quire" "$HOME/.local/share/anfs/tools/quire"
  ln -sfn "$HOME/.local/bin/quire" "$BATS_TEST_TMPDIR/bin/quire"
  ln -sfn "$HOME/.local/share/anfs/tools/quire" "$BATS_TEST_TMPDIR/share/anfs/tools/quire"
}

# A file in the test HOME: <path relative to ~> <content, \n-escaped>
file() {
  mkdir -p "$(dirname "$HOME/$1")"
  printf '%b' "$2" > "$HOME/$1"
}

# A git repository at ~/<path>, on <branch> (default main), with one commit
repo() {
  git init -q -b "${2:-main}" "$HOME/$1"
  git -C "$HOME/$1" commit -q --allow-empty -m init
}

# --- The repositories anfs knows (dsm finds stores among them: anfs-daqw) --------------------
# Stub anfs and wsm, reading what the test registered: `anfs source ls --json` prints
# $STUB/src.json ({source, path}), `wsm repo list --json` $STUB/wsm.json (wsm's keys; filters
# ignored: dsm filters), `anfs event ...` $STUB/events.jsonl
stubs() {
  STUB="$BATS_TEST_TMPDIR/stub"
  mkdir -p "$STUB" "$BATS_TEST_TMPDIR/bin"
  printf '[]\n' > "$STUB/src.json"
  printf '[]\n' > "$STUB/wsm.json"
  cat > "$BATS_TEST_TMPDIR/bin/anfs" <<STUBEOF
#!/usr/bin/env bash
case "\$1 \${2:-}" in
  "source ls"|"source list") cat "$STUB/src.json" ;;
  event*) [[ ! -f "$STUB/events.jsonl" ]] || cat "$STUB/events.jsonl" ;;
  *) exit 64 ;;
esac
STUBEOF
  cat > "$BATS_TEST_TMPDIR/bin/wsm" <<STUBEOF
#!/usr/bin/env bash
case "\$1 \${2:-}" in
  # \$STUB/repo-no-sources: a repo list with no source: entry's row (dsm reads ls's sources alone)
  "repo list") if [[ -f "$STUB/repo-no-sources" ]]; then jq '[.[] | select((.source // "") == "")]' "$STUB/wsm.json"; else cat "$STUB/wsm.json"; fi ;;
  # wsm ls --json: what the test registered (and the spaces of the repos it registered), with each
  # space's id, sections and parent read from its space.yml at the call, as wsm gives them
  # (tests/ls-sections)
  "ls "*|"list "*) "$_DSM_TESTS/ls-sections" "$STUB/spaces.json" "$STUB/wsm.json" "$STUB/src.json" ;;
  *) exit 64 ;;
esac
STUBEOF
  chmod +x "$BATS_TEST_TMPDIR/bin/anfs" "$BATS_TEST_TMPDIR/bin/wsm"
  export STUB
}

# A source anfs knows: <id> (<org>/<label>) <dir, ~-relative or absolute>
src() {
  local d="$2"
  [[ "$d" == /* ]] || d="$HOME/${d#\~/}"
  jq --arg s "$1" --arg p "$d" '. + [{source: $s, status: "clean", path: $p}]' "$STUB/src.json" > "$STUB/src.tmp" &&
    mv "$STUB/src.tmp" "$STUB/src.json"
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
}

# A wsm repository: <id> (<space>/<path>) <dir, ~-relative or absolute; - not cloned> [space]
# (default: the id's first segment). Its role is code, as wsm gives every repository: a space's
# stores are its space.yml's dsm.stores (wsm ls's sections.dsm)
wsm_repo() {
  local d="$2" id="$1" space="${3:-${1%%/*}}"
  [[ "$d" == - || "$d" == /* ]] || d="$HOME/${d#\~/}"
  jq --arg r "$id" --arg d "$d" --arg sp "$space" '. + [{repository: $r, status: (if $d == "-" then "not installed" else "clean" end),
      space: $sp, path: ($r | ltrimstr($sp + "/")), dir: (if $d == "-" then null else $d end), role: "code", name: ($r | ltrimstr($sp + "/")), source: null}]' \
    "$STUB/wsm.json" > "$STUB/wsm.tmp" && mv "$STUB/wsm.tmp" "$STUB/wsm.json"
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
}

# What wsm ls says of an installed space: <space> <dir, ~-relative or absolute> (its space.yml's
# directory) [its space.yml, when not <dir>/space.yml]: wsm ls --json's file, by which the finder
# reads the space's dsm.stores (a space only a repository of names is listed without it, ls-sections)
wsm_space() {
  local d="$2" f="${3:-}"
  [[ "$d" == /* ]] || d="$HOME/${d#\~/}"
  [[ -z "$f" || "$f" == /* ]] || f="$HOME/${f#\~/}"
  [[ -f "$STUB/spaces.json" ]] || printf '[]\n' > "$STUB/spaces.json"
  jq --arg s "$1" --arg d "$d" --arg f "$f" '. + [{space: $s, status: "installed", dir: $d} + (if $f == "" then {} else {file: $f} end)]' "$STUB/spaces.json" > "$STUB/spaces.tmp" &&
    mv "$STUB/spaces.tmp" "$STUB/spaces.json"
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
}

# The id of the repo at <dir> (absolute) the stubs know, else it is made a source: its path under
# ~, / made - (~/space/docs: space-docs)
repo_id() {
  local d="$1" id
  id=$(jq -r --arg d "$d" 'map(select(.dir == $d)) | .[0].repository // empty' "$STUB/wsm.json")
  [[ -n "$id" ]] || id=$(jq -r --arg d "$d" 'map(select(.path == $d)) | .[0].source // empty' "$STUB/src.json")
  if [[ -z "$id" ]]; then
    id="${d#"$HOME"/}" id="${id//\//-}"
    src "$id" "$d"
  fi
  printf '%s\n' "$id"
}

# A docs store: <name> <yaml, \n-escaped: source.path, repos (paths), prefix; level and report are
# a workflow layer's, ignored>. Written as dsm has it (FORMAT.md 2.6): the source a wsm repository
# (the one at that directory, else <name>/<its directory's name>, in the space <name> whose
# directory is the one above it), the space's space.yml naming it (dsm: {stores: {docs: <its path>}})
# and the repos, each path a repo the stubs know (made a source when none): a source is one of the
# space's repositories, {source: <id>} (anfs-mtsyn), the stub wsm listing it as wsm does (the
# space's <id>, source: <id>, not linked: no dir), the store's store.yml its id and prefix (default
# the name, its label)
project() {
  local name="$1" y sp p out sid space path spdir st
  y=$(printf '%b' "$2")
  sp=$(yq -r '.source.path // ""' <<< "$y")
  sp="${sp/#\~/$HOME}"
  mkdir -p "$sp"
  sid=$(jq -r --arg d "$sp" 'map(select(.dir == $d)) | .[0].repository // empty' "$STUB/wsm.json")
  if [[ -z "$sid" ]]; then
    sid="$name/${sp##*/}"
    wsm_repo "$sid" "$sp" "$name"
  fi
  space=$(jq -r --arg r "$sid" 'map(select(.repository == $r)) | .[0].space' "$STUB/wsm.json")
  path=$(jq -r --arg r "$sid" 'map(select(.repository == $r)) | .[0].path' "$STUB/wsm.json")
  spdir="${sp%/"$path"}"
  # its store.yml (FORMAT.md 2.6): its id (10 of a-z0-9 from its name, unless the test wrote one),
  # its prefix, and what the test wrote there before (format:, docs:) kept
  local sidv
  sidv=$(printf '%s' "$name" | shasum | tr '0189' 'abcd' | cut -c1-10)
  if [[ -f "$sp/.anfs/store.yml" && ! -f "$sp/store.yml" ]]; then
    # a store before format 4 (a migration's test wrote its .anfs/store.yml): its old files, the
    # id in .anfs/id (committed where the store is a git clone)
    out="prefix: $(yq -r ".prefix // \"$name\"" <<< "$y")"$'\n'
    out+="$(grep -v '^prefix:' "$sp/.anfs/store.yml" || true)"
    printf '%s\n' "${out%$'\n'}" > "$sp/.anfs/store.yml"
    if [[ ! -f "$sp/.anfs/id" ]]; then
      printf '%s\n' "$sidv" > "$sp/.anfs/id"
      if git -C "$sp" rev-parse -q --verify HEAD >/dev/null 2>&1; then
        git -C "$sp" add .anfs/id && git -C "$sp" commit -q -m "store id" -- .anfs/id
      fi
    fi
    sidv=""
  fi
  [[ -z "$sidv" ]] || {
  [[ ! -f "$sp/store.yml" ]] || ! grep -q '^id:' "$sp/store.yml" || sidv=$(sed -n 's/^id:[[:space:]]*//p' "$sp/store.yml" | head -1)
  out="id: $sidv"$'\n'"prefix: $(yq -r ".prefix // \"$name\"" <<< "$y")"$'\n'
  [[ ! -f "$sp/store.yml" ]] || out+="$(grep -v '^prefix:\|^id:' "$sp/store.yml" || true)"
  printf '%s\n' "${out%$'\n'}" > "$sp/store.yml"
  }
  # its space.yml: dsm.stores names it; each source among the repos a repositories entry
  local rp rid rs=""
  while IFS= read -r rp; do
    [[ -n "$rp" ]] || continue
    rp="${rp/#\~/$HOME}"
    rid=$(repo_id "$rp")
    [[ "$rid" != */* ]] || continue
    rs+="  - {source: $rid}"$'\n'
    jq --arg r "$space/$rid" --arg sp "$space" --arg s "$rid" '. + [{repository: $r, status: "not linked", space: $sp, path: $s, dir: null, role: "code", name: $s, source: $s}]' \
      "$STUB/wsm.json" > "$STUB/wsm.tmp" && mv "$STUB/wsm.tmp" "$STUB/wsm.json"
  done < <(yq -r '.repos // [] | .[] | tostring' <<< "$y")
  if [[ -n "$rs" ]]; then printf 'repositories:\n%s' "$rs" > "$spdir/space.yml"; else printf 'repositories: []\n' > "$spdir/space.yml"; fi
  printf 'dsm:\n  stores:\n    docs: %s\n' "$path" >> "$spdir/space.yml"
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
}

# The usual fixture: ~/repo, whose commits count for store anfs (a source of its space), its
# source ~/docs (a git repository; its store.yml its id and prefix)
governed() {
  repo repo
  repo docs
  project anfs "source: {type: docs, path: ~/docs}\nrepos:\n  - ~/repo\nlevel: ${1:-block}\n"
}

# A JSON field of <json>: <json> <jq filter>
jf() { jq -r "$2" <<< "$1"; }


# kinds_tool <tool> <kind> [key=value...]: the kinds register's <kind> kept by <tool> (a test's
# stub), each key its command (list=list,--json: the cache's form, as kinds.sh writes it) in
# place of the declaration's. dsm keeps items and units itself (beret, 1z8u88k7lm); what asks a
# kind's tool (anfs-l2a6f, anfs-akuyt) is tested with another tool keeping them
kinds_tool() {
  local tool="$1" kind="$2" cache="${ANFS_STATE_HOME:-$XDG_STATE_HOME/anfs}/kinds/declared"
  shift 2
  [[ -f "$cache" ]] || return 1
  awk -v t="$tool" -v k="$kind" -v extra="$*" '
    $1 != k { print; next }
    { n = split(extra, e, " "); $4 = t
      for (i = 1; i <= n; i++) { key = e[i]; sub(/=.*/, "", key); found = 0
        for (j = 5; j <= NF; j++) if (index($j, key "=") == 1) { $j = e[i]; found = 1 }
        if (!found) $(NF + 1) = e[i] }
      print }' "$cache" > "$cache.tmp" && mv "$cache.tmp" "$cache"
}

# wim_stub: a wim first on PATH answering what dsm asks the kinds' tool (anfs-l2a6f), the items
# and units kept by it (kinds_tool): list --json (each item's id and state, from the current
# store's records/*.md), list --kind decision --json (each unit's ### D<n>. as its ref,
# records/<unit>.md#d<n>); anything else, 64. dsm's own answers are the item engine's tests'
# (items.bats, features.bats): these read the answers' shape only
wim_stub() {
  kinds_tool wim items list=list,--json
  kinds_tool wim units decisions=list,--kind,decision,--json
  cat > "$BATS_TEST_TMPDIR/bin/wim" <<'SH'
#!/usr/bin/env bash
set -u
case "$*" in
  "list --json")
    for f in records/*.md; do
      [ -f "$f" ] || continue
      yq --front-matter=extract -o json -I0 'select(.type == "item") | {"id": .id, "state": .state}' "$f"
    done | jq -s . ;;
  "list --kind decision --json")
    for f in records/*.md; do
      [ -f "$f" ] || continue
      [ "$(yq --front-matter=extract '.type' "$f")" != item ] || continue
      grep -oE '^### D[0-9]+\. ' "$f" | sed -E "s|^### D([0-9]+)\. |$f#d\1|"
    done | jq -R . | jq -s 'map({ref: .})' ;;
  *) exit 64 ;;
esac
SH
  chmod +x "$BATS_TEST_TMPDIR/bin/wim"
}

# dsm validate [args] on a store before format 4 (its settings in .anfs/): its one fail is [lint:
# migrate]'s (not migrated: dsm migrate --to <its next format>); output the rest, as validate says them
old_validate() {
  run dsm validate "$@"
  [ "$status" -eq 1 ] && [[ "$output" == *$'\tmigrate\tfail\t'*"dsm migrate --to "* ]] || { echo "$output" >&2; return 1; }
  output=$(grep -v $'\tmigrate\tfail\t' <<< "$output" || true)
  [[ "$output" != *$'\tfail\t'* ]] || { echo "$output" >&2; return 1; }
}
