#!/usr/bin/env bats
# A store as it grows (anfs-9v6kv; synth.bash's synthetic store): dsm show answers from the
# index, reading the item and what names it, not the store; dsm validate reads what the index holds
# of the files (their references, the commits not merged, the renames since the last validate), the
# same findings again from what it cached.
# Run: bats packages/dsm/tests/scale.bats </dev/null

load helper
load synth

setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  synth_store 90
  cd "$HOME/syn/docs"
}

# dsm show <id> from the index: --json says of it what dsm list's row says (its state, progress,
# commits and what the graph derives), the text its id, state and progress
show_agrees() {
  local id="$1" a b
  a=$(dsm show "$id" --json | jq -c '{id, state, progress: (.progress // "-"), merged, unmerged, blocked, depth, unblocks}')
  b=$(jq -c --arg id "$id" '.[] | select(.id == $id) | {id, state, progress: (.progress // "-"), merged, unmerged, blocked, depth, unblocks}' <<< "$LIST")
  [ "$a" = "$b" ] || { echo "show $id --json: $a; list: $b" >&2; return 1; }
  a=$(dsm show "$id")
  [[ "$a" == *"Id: $id"*"State: $(jq -r .state <<< "$b")"* ]] || { echo "show $id: $a" >&2; return 1; }
}

# dsm validate's rows, every one (piped: the info ones too, ok), whatever its exit
validate_rows() { dsm validate 2>&1 || true; }

@test "scale: show from the index says what the list says, every kind of item" {
  local id ids
  LIST=$(dsm ls --json)
  # the items with a branch (progress open), some done, some ready, some after others
  ids=$(git -C ../code for-each-ref refs/heads --format='%(refname:short)' | sed -n 's/-wip$//p')
  ids+=" $(jq -r '[.[] | select(.state == "done")][0:3][].id, [.[] | select(.state == "ready")][0:3][].id, [.[] | select((.after | length) > 0)][0:3][].id, [.[] | select(.state == "draft")][0:2][].id' <<< "$LIST" | tr '\n' ' ')"
  for id in $ids; do show_agrees "$id"; done
  # a ref that is no item: not found
  run dsm show syn-zzzzzz
  [ "$status" -eq 1 ] && [[ "$output" == *"syn-zzzzzz: no item, unit or document"* ]]
  # a unit (from the files still)
  [ "$(dsm show u1 --json | jq -r .id)" = u1 ]
}

@test "scale: validate from the index: each rule's finding, the same again from its cache and after a merge" {
  local id f out
  # an item's refs: a reference that is none, one to an id no store has; a link to no file; a
  # word the glossary avoids; a title changed with no unit sync
  f=$(ls items/syn-*.md | grep -v '\..*\.md$' | sed -n 5p)
  awk 'NR > 1 && /^---$/ && !d { print "refs: [syn-zzzzzz, \"two words\", \"nostore:syn-aaaa\"]"; d = 1 } { print }' "$f" > "$f.new" && mv "$f.new" "$f"
  printf '\nSee [this](../nosuch.md), a workstream.\n' >> "$f"
  sed -i.bak -e 's/^title: .*/title: Retitled/' "$(ls items/syn-*.md | grep -v '\..*\.md$' | sed -n 9p)" && rm -f items/*.bak
  # an item done with its branch not merged
  id=$(git -C ../code for-each-ref refs/heads --format='%(refname:short)' | sed -n 's/-wip$//p' | head -1)
  sed -i.bak 's/^state: .*/state: done/' items/"$id"-*.md && rm -f items/*.bak
  # an accepted ADR's body changed; an item renamed to another id
  printf '\nA later edit.\n' >> adr/syn-001-decision-1.md
  f=$(ls items/syn-*.md | grep -v '\..*\.md$' | sed -n 12p)
  git mv "$f" items/syn-newid1-renamed.md
  git add -A && git commit -qm edits
  run validate_rows
  [ "$status" -eq 0 ]
  out="$output"
  for rule in xref link vocabulary items-list unmerged frozen renamed; do
    [[ "$out" == *$'\t'"$rule"$'\t'* ]] || { echo "no $rule finding: $out" >&2; return 1; }
  done
  # again: the renames from the cache, the same
  run validate_rows
  [ "$status" -eq 0 ]
  [ "$output" = "$out" ]
  # a merge in the history: each ADR's commits read one by one, the same findings
  git checkout -qb side && printf 'x\n' > side.txt && git add side.txt && git commit -qm side
  git checkout -q main && git merge -q --no-ff -m merge side
  run validate_rows
  [ "$status" -eq 0 ]
  [ "$output" = "$out" ]
  # what the validates' refreshes made of the references is what a rebuild makes (validate's own reading
  # of them, its bare ids and no links, never reaches the index)
  local db="$HOME/.cache/dsm/syn0store1.sqlite3" q="SELECT path, line, via, store, target FROM links ORDER BY 1, 2, 3, 4, 5; SELECT * FROM ref_bad ORDER BY 1, 2, 3;"
  local was
  was=$(sqlite3 "$db" "$q")
  [[ "$was" == *"|link|"* && "$was" == *"|prose|"* ]]
  dsm index --rebuild >/dev/null 2>&1
  [ "$(sqlite3 "$db" "$q")" = "$was" ]
}
