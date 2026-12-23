#!/usr/bin/env bats
# A store as it grows (anfs-9v6kv; synth.bash's synthetic store): dsm show answers from the
# index, reading the item and what names it, not the store; dsm lint reads what the index holds
# of the files (their references, the commits not merged, the renames since the last lint). Both
# print what they print from the files (DSM_INDEX=off), byte for byte, but for show's backlinks
# (the index's only: none from the files).
# Run: bats packages/dsm/tests/scale.bats </dev/null

load helper
load synth

setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  synth_store 90
  cd "$HOME/syn/docs"
}

# dsm show <id> from the index and from the files: --json with no backlinks; the text with no
# Backlinks section
same_show() {
  local id="$1" a b
  a=$(dsm show "$id" --json | jq -S 'del(.backlinks)') b=$(DSM_INDEX=off dsm show "$id" --json | jq -S 'del(.backlinks)')
  [ "$a" = "$b" ] || { echo "show $id --json:" >&2; diff <(echo "$a") <(echo "$b") >&2; return 1; }
  a=$(dsm show "$id" | awk '/^Backlinks:$/ { skip = 1; next } skip && /^  - / { next } { skip = 0; print }')
  b=$(DSM_INDEX=off dsm show "$id")
  # the files' text has no Backlinks section, and no blank line before it
  a=$(sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' <<< "$a") b=$(sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' <<< "$b")
  [ "$a" = "$b" ] || { echo "show $id:" >&2; diff <(echo "$a") <(echo "$b") >&2; return 1; }
}

# dsm lint --info from the index and from the files: the same findings (its last line, the
# counts and the time, left out)
same_lint() {
  local a b
  a=$(dsm lint --info 2>&1 | sed '$d') b=$(DSM_INDEX=off dsm lint --info 2>&1 | sed '$d')
  [ "$a" = "$b" ] || { diff <(echo "$a") <(echo "$b") >&2; return 1; }
  printf '%s\n' "$a"
}

@test "scale: show from the index prints what it prints from the files, every kind of item" {
  local id ids
  # the items with a branch (progress open), some done, some ready, some after others
  ids=$(git -C ../code for-each-ref refs/heads --format='%(refname:short)' | sed -n 's/-wip$//p')
  ids+=" $(dsm ls --json | jq -r '[.[] | select(.state == "done")][0:3][].id, [.[] | select(.state == "ready")][0:3][].id, [.[] | select((.after | length) > 0)][0:3][].id, [.[] | select(.state == "draft")][0:2][].id' | tr '\n' ' ')"
  for id in $ids; do same_show "$id"; done
  # an aka, and a ref that is no item: the same answer
  run dsm show syn-zzzzzz
  local a="$output" s="$status"
  DSM_INDEX=off run dsm show syn-zzzzzz
  [ "$output" = "$a" ]
  [ "$status" = "$s" ]
  # a unit (from the files still), the same
  [ "$(dsm show u1 --json)" = "$(DSM_INDEX=off dsm show u1 --json)" ]
}

@test "scale: lint from the index finds what it finds from the files" {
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
  run same_lint
  [ "$status" -eq 0 ]
  out="$output"
  for rule in xref link vocabulary items-list unmerged frozen renamed; do
    [[ "$out" == *$'\t'"$rule"$'\t'* ]] || { echo "no $rule finding: $out" >&2; return 1; }
  done
  # again: the renames from the cache, the same
  run same_lint
  [ "$status" -eq 0 ]
  [ "$output" = "$out" ]
  # a merge in the history: each ADR's commits read one by one, the same findings
  git checkout -qb side && printf 'x\n' > side.txt && git add side.txt && git commit -qm side
  git checkout -q main && git merge -q --no-ff -m merge side
  run same_lint
  [ "$status" -eq 0 ]
  [ "$output" = "$out" ]
  # what the lints' refreshes made of the references is what a rebuild makes (lint's own reading
  # of them, its bare ids and no links, never reaches the index)
  local db="$HOME/.cache/dsm/syn0store1.sqlite3" q="SELECT path, line, via, store, target FROM links ORDER BY 1, 2, 3, 4, 5; SELECT * FROM ref_bad ORDER BY 1, 2, 3;"
  local was
  was=$(sqlite3 "$db" "$q")
  [[ "$was" == *"|link|"* && "$was" == *"|prose|"* ]]
  dsm index --rebuild >/dev/null 2>&1
  [ "$(sqlite3 "$db" "$q")" = "$was" ]
}
