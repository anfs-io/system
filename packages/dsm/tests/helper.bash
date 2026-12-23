# Shared setup for dsm's tests.
#
# Every test runs the package's scripts linked into a HOME in the per-test temp directory, as ppm
# links them (~/.local/bin/dsm, ~/.local/lib/dsm), with every XDG_* directory inside it, so
# nothing reaches the real ~/.config/dsm or its caches. anfs's libraries are this checkout's
# (../../distro/lib/anfs), else ANFS_TEST_LIB's, else the installed ones, linked in. PATH is the stubs', bash's, git's, yq's and jq's directories and the system's. Git
# repositories are made in the test (repo, worktree); none has a remote but the one a test adds.

# this helper's directory (rsm's and cxm's helpers source it from theirs)
_DSM_TESTS=$(cd -P "${BASH_SOURCE[0]%/*}" && pwd -P)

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
  mkdir -p "$BATS_TEST_TMPDIR/home" "$BATS_TEST_TMPDIR/bin"
  # BATS_TEST_TMPDIR sits under /var on macOS, a symlink to /private/var: HOME canonical, so the
  # paths dsm prints and stores compare equal
  HOME=$(cd "$BATS_TEST_TMPDIR/home" && pwd -P)
  [[ "$HOME" != "$_DSM_REAL_HOME" && "$HOME" != "$_DSM_REAL_HOME"/* ]] || { echo "HOME is not a temp dir" >&2; return 1; }
  XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_DEBUG ANFS_TABLE ANFS_JSON
  unset DSM_CONFIG_HOME DSM_DATA_HOME DSM_STATE_HOME DSM_CACHE_HOME DSM_AGENT DSM_SESSION DSM_NOW DSM_LIB DSM_UI_URL DSM_INDEX
  unset PPM_STATE_HOME
  unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
  unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's
  unset COLUMNS NO_COLOR GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
  export HOME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  export USER=tester
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
  export GIT_CONFIG_NOSYSTEM=1
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin"
  export ANFS_LIB="$(cd "$lib" && pwd)"
  ln -s "$PKG/home/.local/lib/dsm" "$HOME/.local/lib/dsm"
  ln -s "$PKG/home/.local/bin/dsm" "$HOME/.local/bin/dsm"
  DSM="$HOME/.local/bin/dsm"
  stubs
  PATH="$BATS_TEST_TMPDIR/bin:$(dirname "$(command -v bash)"):$(dirname "$(command -v git)"):$(dirname "$(command -v yq)"):$(dirname "$(command -v jq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH
  cd "$HOME" || return 1
}

dsm() { "$DSM" "$@"; }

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
  "repo list") cat "$STUB/wsm.json" ;;
  "role list") [[ -f "$STUB/roles.json" ]] || exit 64; cat "$STUB/roles.json" ;;
  # wsm ls --json: what the test registered (and the spaces of the repos it registered), with each
  # space's id, sections and parent read from its space.yml at the call, as wsm gives them
  # (tests/ls-sections)
  "ls "*|"list "*) "$_DSM_TESTS/ls-sections" "$STUB/spaces.json" "$STUB/wsm.json" ;;
  # wsm migrate <space>: said in migrate.log; the file \$STUB/migrate.file names rewritten as wsm
  # does it (stores.also and guard.also into a source: entry each)
  "migrate "*) echo "\$*" >> "$STUB/migrate.log"
    f=\$(cat "$STUB/migrate.file" 2>/dev/null) || exit 0
    yq -i '.repositories = ((.repositories // []) + ([(.stores.also // []), (.guard.also // [])] | flatten | unique | map({"source": .}))) | del(.stores.also) | del(.guard.also)' "\$f" ;;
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
  rm -f "$HOME/.cache/dsm/stores.tsv"
}

# A wsm repository: <id> (<space>/<path>) <dir, ~-relative or absolute; - not cloned> [role]
# [space] (default: the id's first segment)
wsm_repo() {
  local d="$2" id="$1" role="${3:-code}" space="${4:-${1%%/*}}"
  [[ "$d" == - || "$d" == /* ]] || d="$HOME/${d#\~/}"
  jq --arg r "$id" --arg d "$d" --arg role "$role" --arg sp "$space" '. + [{repository: $r, status: (if $d == "-" then "not installed" else "clean" end),
      space: $sp, path: ($r | ltrimstr($sp + "/")), dir: (if $d == "-" then null else $d end), role: $role}]' \
    "$STUB/wsm.json" > "$STUB/wsm.tmp" && mv "$STUB/wsm.tmp" "$STUB/wsm.json"
  rm -f "$HOME/.cache/dsm/stores.tsv"
}

# What wsm role ls --role=docs says: <space> <the repository its docs resolve to> [from] [parent]
# (the space's parent, wsm 0.21.0's: none at the top); the stub answers role list only once one is
# given (a wsm before 0.20.0 has none)
wsm_role() {
  [[ -f "$STUB/roles.json" ]] || printf '[]\n' > "$STUB/roles.json"
  jq --arg s "$1" --arg r "$2" --arg f "${3:-own}" --arg p "${4:-}" \
    '. + [{space: $s, role: "docs", repository: $r, from: $f, dir: "", parent: (if $p == "" then null else $p end)}]' \
    "$STUB/roles.json" > "$STUB/roles.tmp" && mv "$STUB/roles.tmp" "$STUB/roles.json"
  rm -f "$HOME/.cache/dsm/stores.tsv"
}

# What wsm ls says of an installed space: <space> <dir, ~-relative or absolute> (its space.yml's
# directory) [its space.yml: wsm 0.23's file, by which the finder reads the space's stores:]; the
# stub answers ls only once one is given
wsm_space() {
  local d="$2" f="${3:-}"
  [[ "$d" == /* ]] || d="$HOME/${d#\~/}"
  [[ -z "$f" || "$f" == /* ]] || f="$HOME/${f#\~/}"
  [[ -f "$STUB/spaces.json" ]] || printf '[]\n' > "$STUB/spaces.json"
  jq --arg s "$1" --arg d "$d" --arg f "$f" '. + [{space: $s, status: "installed", dir: $d} + (if $f == "" then {} else {file: $f} end)]' "$STUB/spaces.json" > "$STUB/spaces.tmp" &&
    mv "$STUB/spaces.tmp" "$STUB/spaces.json"
  rm -f "$HOME/.cache/dsm/stores.tsv"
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
# of role docs (the one at that directory, else <name>/<its directory's name>, in the space <name>
# whose directory is the one above it), the space's space.yml naming it (stores: {docs: <its path>})
# and the repos, each path a repo the stubs know (made a source when none): a source is one of the
# space's repositories, {source: <id>} (anfs-mtsyn), the stub wsm listing it as wsm does (the
# space's <id>, source: <id>, not linked: no dir; the stub wsm still says role docs, as a wsm
# before 0.23 does), the store's .anfs/store.yml its prefix (default the name, its label).
# project_v1 writes the old file instead
project() {
  local name="$1" y sp p out sid space path spdir st
  y=$(printf '%b' "$2")
  sp=$(yq -r '.source.path // ""' <<< "$y")
  sp="${sp/#\~/$HOME}"
  mkdir -p "$sp/.anfs"
  sid=$(jq -r --arg d "$sp" 'map(select(.dir == $d)) | .[0].repository // empty' "$STUB/wsm.json")
  if [[ -n "$sid" ]]; then
    jq --arg r "$sid" 'map(if .repository == $r then .role = "docs" else . end)' "$STUB/wsm.json" > "$STUB/wsm.tmp" &&
      mv "$STUB/wsm.tmp" "$STUB/wsm.json"
  else
    sid="$name/${sp##*/}"
    wsm_repo "$sid" "$sp" docs "$name"
  fi
  space=$(jq -r --arg r "$sid" 'map(select(.repository == $r)) | .[0].space' "$STUB/wsm.json")
  path=$(jq -r --arg r "$sid" 'map(select(.repository == $r)) | .[0].path' "$STUB/wsm.json")
  spdir="${sp%/"$path"}"
  out="prefix: $(yq -r ".prefix // \"$name\"" <<< "$y")"$'\n'
  # what the test wrote there before (format:, docs:) kept
  [[ ! -f "$sp/.anfs/store.yml" ]] || out+="$(grep -v '^prefix:' "$sp/.anfs/store.yml" || true)"
  printf '%s\n' "${out%$'\n'}" > "$sp/.anfs/store.yml"
  # its id (.anfs/id, read from its default branch): committed where the store is a git clone
  if [[ ! -f "$sp/.anfs/id" ]]; then
    printf '%s\n' "$(printf '%s' "$name" | shasum | tr '0189' 'abcd' | cut -c1-10)" > "$sp/.anfs/id"
    if git -C "$sp" rev-parse -q --verify HEAD >/dev/null 2>&1; then
      git -C "$sp" add .anfs/id && git -C "$sp" commit -q -m "store id" -- .anfs/id
    fi
  fi
  # its space.yml: stores: names it; each source among the repos a repositories entry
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
  printf 'stores:\n  docs: %s\n' "$path" >> "$spdir/space.yml"
  rm -f "$HOME/.cache/dsm/stores.tsv"
}

# A store as its settings were before dsm, in the old file (chorus.yml: name, prefix, level, repos,
# report.repos; read until dsm migrate), at its source, a repo the stubs know (made a source when none)
project_v1() {
  local name="$1" y sp p tag out
  y=$(printf '%b' "$2")
  sp=$(yq -r '.source.path // ""' <<< "$y")
  sp="${sp/#\~/$HOME}"
  mkdir -p "$sp"
  repo_id "$sp" >/dev/null
  out="name: $name"$'\n'
  p=$(yq -r '.prefix // ""' <<< "$y"); [[ -z "$p" ]] || out+="prefix: $p"$'\n'
  tag=$(yq -r '.level | tag' <<< "$y")
  [[ "$tag" == '!!null' ]] || out+="level: $(yq -r '.level' <<< "$y")"$'\n'
  p=$(_ids_yaml repos "$(yq -o=json -I=0 '.repos' <<< "$y")" "")
  [[ -z "$p" ]] || out+="$p"$'\n'
  if [[ "$(yq -r '.report | tag' <<< "$y")" != '!!null' ]]; then
    out+="report:"$'\n'"$(_ids_yaml repos "$(yq -o=json -I=0 '.report.repos' <<< "$y")" "  ")"$'\n'
  fi
  printf '%s' "$out" > "$sp/chorus.yml"
  rm -f "$HOME/.cache/dsm/stores.tsv"
}

# <key> <JSON value> <indent>: the key with each path made an id (a list), or the value as it is
_ids_yaml() {
  local key="$1" v="$2" ind="$3" p
  case "$v" in
    null) ;;
    \[*)
      printf '%s%s:\n' "$ind" "$key"
      if [[ "$v" == "[]" ]]; then printf '%s  []\n' "$ind"; return 0; fi
      while IFS= read -r p; do
        if [[ "$p" == "~"* || "$p" == /* ]]; then p="${p/#\~/$HOME}"; p=$(repo_id "$p"); fi
        printf '%s  - %s\n' "$ind" "$p"
      done < <(jq -r '.[] | tostring' <<< "$v") ;;
    *)
      p=$(jq -r 'tostring' <<< "$v")
      if [[ "$p" == "~"* || "$p" == /* ]]; then p="${p/#\~/$HOME}"; p=$(repo_id "$p"); fi
      printf '%s%s: %s\n' "$ind" "$key" "$p" ;;
  esac
}

# A docs store taken away: its space's repository is no longer role: docs (an edit of its
# space.yml, which the cache watches: written again, the cache older)
unstore() {
  local d
  jq 'map(if .role == "docs" then .role = "code" else . end)' "$STUB/wsm.json" > "$STUB/wsm.tmp" &&
    mv "$STUB/wsm.tmp" "$STUB/wsm.json"
  for d in $(jq -r '.[] | .dir // empty' "$STUB/wsm.json"); do [[ ! -f "${d%/*}/space.yml" ]] || touch "${d%/*}/space.yml"; done
  [[ ! -f "$HOME/.cache/dsm/stores.tsv" ]] || touch -t 200001010000 "$HOME/.cache/dsm/stores.tsv"
}

# The usual fixture: ~/repo, whose commits count for store anfs (a source of its space), its
# source ~/docs (a git repository; its .anfs/store.yml its prefix)
governed() {
  repo repo
  repo docs
  project anfs "source: {type: docs, path: ~/docs}\nrepos:\n  - ~/repo\nlevel: ${1:-block}\n"
}

# A JSON field of <json>: <json> <jq filter>
jf() { jq -r "$2" <<< "$1"; }

