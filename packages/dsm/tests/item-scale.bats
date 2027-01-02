#!/usr/bin/env bats
# A store as it grows (anfs-9v6kv; synth.bash's synthetic store): dsm item show says what dsm item list
# says of each kind of item; dsm validate's findings (the units' lists, the commits not merged),
# the same again from wim's cache and after a merge.
# Run: bats packages/dsm/tests/item-scale.bats </dev/null

load helper
load synth

setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  synth_store 90
  cd "$HOME/syn/docs"
}

# dsm item show <id> from the index: --json says of it what dsm item list's row says (its state, progress,
# commits and what the graph derives), the text its id, state and progress
show_agrees() {
  local id="$1" a b
  a=$(dsm item show "$id" --json | jq -c '{id, state, progress: (.progress // "-"), merged, unmerged, blocked, depth, unblocks}')
  b=$(jq -c --arg id "$id" '.[] | select(.id == $id) | {id, state, progress: (.progress // "-"), merged, unmerged, blocked, depth, unblocks}' <<< "$LIST")
  [ "$a" = "$b" ] || { echo "show $id --json: $a; list: $b" >&2; return 1; }
  a=$(dsm item show "$id")
  [[ "$a" == *"Id: $id"*"State: $(jq -r .state <<< "$b")"* ]] || { echo "show $id: $a" >&2; return 1; }
}

# dsm validate's rows, every one (piped: the info ones too, ok), whatever its exit
validate_rows() { dsm validate 2>&1 || true; }

@test "scale: show from the index says what the list says, every kind of item" {
  local id ids
  LIST=$(dsm item ls --json)
  # the items with a branch (progress open), some done, some ready, some after others
  ids=$(git -C ../code for-each-ref refs/heads --format='%(refname:short)' | sed -n 's/-wip$//p')
  ids+=" $(jq -r '[.[] | select(.state == "done")][0:3][].id, [.[] | select(.state == "ready")][0:3][].id, [.[] | select((.after | length) > 0)][0:3][].id, [.[] | select(.state == "draft")][0:2][].id' <<< "$LIST" | tr '\n' ' ')"
  for id in $ids; do show_agrees "$id"; done
  # a ref that is no item: not found
  run dsm item show syn-zzzzzz
  [ "$status" -eq 1 ] && [[ "$output" == *"syn-zzzzzz: no item, unit or feature"* ]]
  # a unit (from the files still)
  [ "$(dsm item show u1 --json | jq -r .id)" = u1 ]
}

@test "scale: validate from the index: each rule's finding, the same again from its cache and after a merge" {
  local id f out
  # a title changed with no unit sync; an item done with its branch not merged
  sed -i.bak -e 's/^title: .*/title: Retitled/' "$(ls records/syn-*.md | grep -v '\..*\.md$' | sed -n 9p)" && rm -f records/*.bak
  id=$(git -C ../code for-each-ref refs/heads --format='%(refname:short)' | sed -n 's/-wip$//p' | head -1)
  sed -i.bak 's/^state: .*/state: done/' records/"$id"-*.md && rm -f records/*.bak
  git add -A && git commit -qm edits
  run validate_rows
  [ "$status" -eq 0 ]
  out="$output"
  for rule in items-list unmerged; do
    [[ "$out" == *$'\t'"$rule"$'\t'* ]] || { echo "no $rule finding: $out" >&2; return 1; }
  done
  # again: from wim's cache, the same
  run validate_rows
  [ "$status" -eq 0 ]
  [ "$output" = "$out" ]
  # a merge in the history: the same findings
  git checkout -qb side && printf 'x\n' > side.txt && git add side.txt && git commit -qm side
  git checkout -q main && git merge -q --no-ff -m merge side
  run validate_rows
  [ "$status" -eq 0 ]
  [ "$output" = "$out" ]
}
