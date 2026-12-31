#!/usr/bin/env bats
# wim's cache ($XDG_CACHE_HOME/anfs/tools/wim, wim.sh): what a read the views do not answer loaded
# of the store (its records, as a script; their files' tree; the list's rows) is kept under the
# store's version (dsm index --json's, dsm record show --json's) and read again while the store
# is at it; so are a show's lines from the views (every item's, <name>.show, under the version and
# the views' sum). A commit, an edit not committed, a file added: the version moves, and the next
# read reads the store again. A cache of another wim is not read; deleting it loses nothing.
# Run: bats packages/wim/tests/cache.bats </dev/null

load helper

item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  wim_setup
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml 'prefix: acme\nformat: "3.1"\n'
  file docs/units/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\nname: falcon\ncreated_at: 2026-12-01\n" "# One\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: Two\nkind: bug\nstate: draft\nunit_id: alpha\nname: heron\nblocked_by_ids: [acme-k3q7]\nneeds: person\n" "**Needs the person:** a key.\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
  wim render >/dev/null
  git add -A && git commit -qm init
  C="$XDG_CACHE_HOME/anfs/tools/wim"
}

# The list's rows and a show, as wim says them now (the views); a unit's show (wim's load)
reads() {
  wim list --json | jq -c '[.[] | {id, state, title, blocked, blocked_by_ids}]'
  wim show acme-x9z2 --json | jq -c '{id, state, title, blocked, blocked_by_ids}'
  wim show alpha --json | jq -c '{id, state, title}'
  wim list --kind unit --json | jq -c '[.[] | {unit, state, open}]'
}

@test "a read keeps what it read, under the store's version; the next read of the same version reads it, and says the same" {
  rm -rf "$C"
  first=$(reads)
  # the load's script and tree; the show's lines: the first line of each the version's
  ls "$C"/*.sh "$C"/*.tree "$C"/*.show >/dev/null
  v=$(dsm index --json | jq -r .result.version)
  [[ "$(head -1 "$C"/*.sh)" == "# wim "*" $v "* ]]
  [[ "$(head -1 "$C"/*.show)" == "# wim views "*" $v" ]]
  # read again from the cache: the same; a show of another item reads its lines alone
  [ "$(reads)" = "$first" ]
  [ "$(wim show falcon --json | jq -r .id)" = acme-k3q7 ]
  # deleting it loses nothing
  rm -rf "$C"
  [ "$(reads)" = "$first" ]
}

@test "the version moves: a commit, an edit not committed, a new file; the next read loads the store again" {
  reads >/dev/null
  # a commit (wim's own write)
  wim update acme-k3q7 state=done --note shipped >/dev/null
  [ "$(wim list --json | jq -r '.[] | select(.id == "acme-k3q7") | .state')" = done ]
  [ "$(wim show acme-x9z2 --json | jq -r .blocked)" = false ]
  # an edit, not committed
  sed -i.bak 's/^title: Two$/title: Two again/' items/acme-x9z2-two.md && rm items/acme-x9z2-two.md.bak
  [ "$(wim list --json | jq -r '.[] | select(.id == "acme-x9z2") | .title')" = "Two again" ]
  [ "$(wim show acme-x9z2 --json | jq -r .title)" = "Two again" ]
  # a new file
  item acme-n3w1-new "id: acme-n3w1\ntitle: New\nkind: idea\nstate: draft\nname: osprey\n"
  [ "$(wim list --json | jq -r '[.[].id] | join(" ")')" = "acme-k3q7 acme-n3w1 acme-x9z2" ]
  [ "$(wim show osprey --json | jq -r .title)" = New ]
  [ "$(wim list --kind unit --json | jq -r '.[0] | "\(.unit) \(.open)"')" = "alpha 1" ]
}

@test "a cache another wim wrote (its first line not this one's) is not read: the store is read again" {
  first=$(reads)
  for f in "$C"/*.sh "$C"/*.show; do { printf '# wim 0 other\n'; tail -n +2 "$f"; } > "$f.new" && mv "$f.new" "$f"; done
  # what it holds is not this store's now: a read that took it would say so
  for f in "$C"/*.sh "$C"/*.show; do sed -i.bak 's/Two/Stale/; s/The first unit/Stale/; s/Alpha/Stale/' "$f" && rm "$f.bak"; done
  [ "$(reads)" = "$first" ]
  [[ "$(head -1 "$C"/*.sh)" != "# wim 0 other"* ]]
  [[ "$(head -1 "$C"/*.show)" != "# wim 0 other"* ]]
}
