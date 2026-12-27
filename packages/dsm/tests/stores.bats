#!/usr/bin/env bats
# dsm's store finder's cache (stores.tsv, stores.sh's _pj_discover): what was not here when it was
# made is watched where it will appear, so the cache is found again once it does (anfs-qqh1n: a
# space moved, then installed, kept its store out of dsm store list until the cache was deleted).
# The spaces live in the spaces home, as wsm puts them: organizations/<org>/spaces/<rest>, its space.yml a link to
# its source's, its docs store a clone there.
# Run: bats packages/dsm/tests/stores.bats </dev/null

load helper

setup() {
  dsm_setup
  SH="$XDG_DATA_HOME/anfs/organizations"
  CACHE="$HOME/.cache/anfs/tools/dsm/stores.tsv"
  # the source's space.yml: org/tech's docs store is its docs
  file src/org/spaces/tech/space.yml 'repositories: []\ndsm: {stores: {docs: docs}}\n'
  SRCFILE="$HOME/src/org/spaces/tech/space.yml"
}

# What the stub wsm says, written as wsm would say it now, the cache left as it is: org/tech
# <installed|not installed>, its docs <a clone's dir|-: none>
wsm_says() {
  local inst="$1" d="$2"
  if [[ "$inst" == installed ]]; then
    jq -n --arg d "$SH/org/spaces/tech" --arg f "$SRCFILE" '[{space: "org/tech", status: "ok", dir: $d, file: $f}]' > "$STUB/spaces.json"
  else
    jq -n --arg f "$SRCFILE" '[{space: "org/tech", status: "not installed", dir: "", file: $f}]' > "$STUB/spaces.json"
  fi
  jq -n --arg d "$d" '[{repository: "org/tech/docs", status: (if $d == "-" then "not installed" else "clean" end), space: "org/tech",
    path: "docs", dir: (if $d == "-" then null else $d end), role: "code", name: "docs", source: null}]' > "$STUB/wsm.json"
}

# wsm install's work: the space's link, and its docs store cloned there with its settings
install_space() {
  mkdir -p "$SH/org/spaces/tech"
  ln -s "$SRCFILE" "$SH/org/spaces/tech/space.yml"
}
clone_docs() {
  repo .local/share/anfs/organizations/org/spaces/tech/docs
  file .local/share/anfs/organizations/org/spaces/tech/docs/.anfs/store.yml 'prefix: tech\n'
}

@test "a space not installed when the cache was made: once installed and its store cloned, store list has it, the cache found again once" {
  # the space's directory already there (a move by hand: its parent's mtime is not what changes)
  mkdir -p "$SH/org/spaces/tech"
  wsm_says "not installed" -
  run dsm store list --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'length')" = 0 ]
  [ -f "$CACHE" ]
  # where its link will be is watched
  grep -qxF "#a $SH/org/spaces/tech/space.yml" "$CACHE"
  # the cache stays fresh until something changes: made once
  local made; made=$(cksum < "$CACHE")
  run dsm store list --json
  [ "$(cksum < "$CACHE")" = "$made" ]
  # installed and cloned, the cache left as it was
  install_space
  clone_docs
  wsm_says installed "$SH/org/spaces/tech/docs"
  run dsm store list --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'map(.store + " " + .space) | join(",")')" = "tech org/tech" ]
  run dsm store show --space org/tech --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.store')" = tech ]
  # the space's place in the tree has its directory now
  grep -q $'^#t org/tech\x1f.*\x1f'"$SH/org/spaces/tech"'$' "$CACHE"
  # and nothing stays watched for appearing: the cache stays fresh
  made=$(cksum < "$CACHE")
  run dsm store list --json
  [ "$(cksum < "$CACHE")" = "$made" ]
}

@test "an installed space whose docs store was not cloned when the cache was made: once cloned, store list has it" {
  install_space
  wsm_says installed -
  run dsm store list --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'length')" = 0 ]
  # where its clone will be (wsm repo list's dir: <space>/<path> with its .git) is watched
  grep -qxF "#a $SH/org/spaces/tech/docs/.git" "$CACHE"
  # its directory made first, its clone after (a move: the clone's .git is what appears)
  mkdir -p "$SH/org/spaces/tech/docs"
  run dsm store list --json
  [ "$(jf "$output" 'length')" = 0 ]
  clone_docs
  wsm_says installed "$SH/org/spaces/tech/docs"
  run dsm store list --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'map(.store + " " + .space) | join(",")')" = "tech org/tech" ]
}

@test "a store cloned without its settings: listed, and its .anfs/store.yml read once written" {
  install_space
  repo .local/share/anfs/organizations/org/spaces/tech/docs
  wsm_says installed "$SH/org/spaces/tech/docs"
  run dsm store list --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'map(.space) | join(",")')" = org/tech ]
  file .local/share/anfs/organizations/org/spaces/tech/docs/.anfs/store.yml 'prefix: tech\n'
  run dsm store list --json
  [ "$(jf "$output" 'map(.store + " " + .space) | join(",")')" = "tech org/tech" ]
}
