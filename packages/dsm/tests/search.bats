#!/usr/bin/env bats
# dsm search (anfs-k5trr): the work it does, counted (snippets made only for the rows kept; the
# one-phrase note linear in the output), the filters in SQL, an item's id and aliases indexed, title:
# and body:, the parse's errors, the events' OR and NOT (anfs-r06oj), --grep (rg), dsm index show, and a source no store owns (anfs-3smkn). The sources are plain
# git directories under ~ (no store has them: --source), the events the machine scope's.
# Run: bats packages/dsm/tests/search.bats </dev/null

load helper
bats_require_minimum_version 1.5.0
setup() { dsm_setup; }

# <dir> <n> <title>: a source of n items in ~/<dir>, every other one a bug, each titled <title> <k>
many() {
  local d="$HOME/$1" n="$2" t="$3" k kind
  mkdir -p "$d/records" "$d/.anfs"
  printf 'prefix: tst\n' > "$d/store.yml"
  for (( k = 1; k <= n; k++ )); do
    kind=plan
    (( k % 2 )) || kind=bug
    printf -- '---\ntype: item\nid: tst-%04d\ntitle: %s %d\nkind: %s\nstate: ready\nunit_id: brand\n---\n\n# %s %d\n\nThe brand kit, number %d.\n' \
      "$k" "$t" "$k" "$kind" "$t" "$k" "$k" > "$d/records/tst-$(printf '%04d' "$k")-item.md"
  done
  git init -q "$d"
  git -C "$d" add -A
  git -C "$d" commit -qm items
}

# A small source: ~/s, an item with an alias, a unit, a note, a question
small() {
  local d="$HOME/s"
  file s/store.yml 'prefix: tst\n'
  file s/records/tst-a1b2-brand-kit.md '---\ntype: item\nid: tst-a1b2\ntitle: The brand kit\nkind: plan\nstate: ready\nunit_id: brand\nname: falcon\n---\n\n# The brand kit\n\nThe logo and its backlog. Code: `_sr_cmd` and a->>b.\n'
  file s/records/tst-c3d4-backlog.md '---\ntype: item\nid: tst-c3d4\ntitle: The backlog\nkind: bug\nstate: draft\nunit_id: brand\n---\n\n# The backlog\n\nIt names tst-a1b2, the kit.\n'
  file s/records/brand.md '---\ntype: unit\nid: brand\nobjective: One brand\nstate: active\n---\n\n# brand\n\nThe kit lives here.\n'
  file s/records/voice00001-voice.md '---\ntype: document\nkind: note\nid: voice00001\ntitle: Our voice\n---\n\n# Our voice\n\nPlain words; the brand speaks like a person.\n'
  file s/records/tst-a1b2.qa.yml "type: qa\nitem: tst-a1b2\nrounds:\n  - round: 1\n    questions:\n      - id: Q1\n        prompt: 'Q1: which logo?'\n        type: text\n        state: open\n      - id: Q2\n        prompt: 'Q2: which typeface for the kit?'\n        type: text\n        state: open\n"
  git init -q "$d"
  git -C "$d" add -A
  git -C "$d" commit -qm docs
}

@test "work: snippets only for the rows kept; filters in SQL before the limit; the one-phrase note linear" {
  many m 300 "Kit backlog gears"
  run --separate-stderr dsm -d search --here --source "$HOME/m" --type item --limit 5 kit
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 5 ]
  [[ "$stderr" == *"search: 5 rows kept, 5 snippets made"* ]]
  # no limit given: every match (anfs-2osq0)
  run --separate-stderr dsm -d search --here --source "$HOME/m" --type item kit
  [ "${#lines[@]}" -eq 300 ]
  [[ "$stderr" == *"search: 300 rows kept, 300 snippets made"* ]]
  # a filter is SQL: only what passes is ranked and snipped, the limit counted after it
  run --separate-stderr dsm -d search --here --source "$HOME/m" --type item --kind bug --limit 3 kit
  [ "${#lines[@]}" -eq 3 ] && [[ "$stderr" == *"search: 3 rows kept, 3 snippets made"* ]]
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | sed 's/^tst-0*//' | awk '$1 % 2' | wc -l | tr -d ' ')" = 0 ]
  run --separate-stderr dsm -d search --here --source "$HOME/m" --type item --kind plan --state 'rea*' kit
  [ "${#lines[@]}" -eq 150 ] && [[ "$stderr" == *"search: 150 rows kept, 150 snippets made"* ]]
  # a [...] glob is SQL's too; one SQL cannot say (\) is filtered in bash: the same rows
  run --separate-stderr dsm -d search --here --source "$HOME/m" --type item --kind 'b[u]g' kit
  [ "${#lines[@]}" -eq 150 ] && [[ "$stderr" == *"search: 150 rows kept"* ]]
  run --separate-stderr dsm -d search --here --source "$HOME/m" --type item --kind 'b\ug' kit
  [ "${#lines[@]}" -eq 150 ] && [[ "$stderr" == *"search: 300 rows kept"* ]]
  # one quoted phrase that finds 300 rows: no note, and no pass over the output that grows with
  # its square (anfs-tbopc: 25 s at 768 rows)
  run --separate-stderr timeout 30 "$DSM" search --here --source "$HOME/m" --type item 'kit backlog gears'
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 300 ] && [ -z "$stderr" ]
  run --separate-stderr dsm search --here --source "$HOME/m" 'gears backlog kit'
  [ -z "$output" ] && [[ "$stderr" == *'nothing has "gears backlog kit" as one phrase'* ]]
}

@test "pages (anfs-2osq0): --limit and --after in SQL, with the filters; one SQL cannot say pages in bash" {
  many m 30 "Kit backlog gears"
  cd "$HOME/m"
  local all
  all=$(dsm search --here --json --type item kit | jq -r '[.[].ref] | join(",")')
  [ "$(tr , '\n' <<< "$all" | wc -l | tr -d ' ')" = 30 ]
  # page by page, 7 at a time: the same rows in the same order, next_cursor until the last
  local got="" cur="" n=0 out
  while :; do
    out=$(dsm search --here --json --type item --limit 7 ${cur:+--after "$cur"} kit)
    got+="$(jq -r '[.rows[].ref] | join(",")' <<< "$out"),"
    cur=$(jq -r '.next_cursor // empty' <<< "$out")
    n=$(( n + 1 ))
    [[ -n "$cur" ]] || break
  done
  [ "$n" = 5 ] && [ "${got%,}" = "$all" ]
  # by --offset (anfs-gptfs Q18): the same rows, the total every match
  out=$(dsm search --here --json --type item --limit 7 --offset 7 kit)
  [ "$(jq -r '[.rows[].ref] | join(",")' <<< "$out")" = "$(tr , '\n' <<< "$all" | sed -n 8,14p | paste -sd, -)" ]
  [ "$(jq -c '[.total, .offset, (.next_cursor | length > 0)]' <<< "$out")" = '[30,7,true]' ]
  [ "$(dsm search --here --json --type item --offset 28 kit | jq -c '[(.rows | length), .total, has("next_cursor")]')" = '[2,30,false]' ]
  # with a filter: the page is of what passes
  run dsm search --here --json --kind bug --limit 4 kit
  [ "$(jf "$output" '[.rows[].kind] | unique | join(",")')" = bug ] && [ "$(jf "$output" '.rows | length')" = 4 ]
  cur=$(jf "$output" .next_cursor)
  run dsm search --here --json --kind bug --after "$cur" kit
  [ "$(jf "$output" '.rows | length')" = 11 ] && [ "$(jf "$output" 'has("next_cursor")')" = false ]
  # a filter SQL cannot say: anfs_table pages (by MATCH), the same rows
  run dsm search --here --json --kind 'b\ug' --limit 4 kit
  [ "$(jf "$output" '.rows | length')" = 4 ]
  run dsm search --here --json --kind 'b\ug' --after "$(jf "$output" .next_cursor)" kit
  [ "$(jf "$output" '.rows | length')" = 11 ]
  # piped: the rows, and the next page's flag on stderr
  run --separate-stderr dsm search --here --type item --limit 2 kit
  [ "${#lines[@]}" -eq 2 ] && [[ "$stderr" == *"next: dsm search … --after "* ]]
  # a cursor of another list, or none: a usage error; --limit is a number from 1
  run dsm search --here --after nonsense kit
  [ "$status" -eq 64 ] && [[ "$output" == *"not a cursor"* ]]
  run dsm search --here --limit 0 kit
  [ "$status" -eq 64 ]
}

@test "an item's id and name are indexed; title: and body: are its fields; the parse's errors" {
  small
  cd "$HOME/s"
  run dsm search --here --json --type item a1b2
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "tst-a1b2,tst-c3d4" ]
  # the id is the ref, never the snippet: the title when nothing else matched
  [ "$(jf "$output" '.[0].snippet')" = "The brand kit" ]
  run dsm search --here --json --type item falcon
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "tst-a1b2" ]
  run dsm search --here --json title:backlog
  [ "$(jf "$output" '[.[] | .type + ":" + .ref] | join(",")')" = "item:tst-c3d4" ]
  run dsm search --here --json --type item body:logo
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "tst-a1b2" ]
  run dsm search --here --json --type item title:logo
  [ "$output" = "[]" ]
  # a unit's title is its objective, a question's its prompt
  run dsm search --here --json --type unit,qa title:brand OR title:typeface
  [ "$(jf "$output" '[.[] | .type + ":" + .ref] | sort | join(",")')" = "qa:tst-a1b2#Q2,unit:brand" ]
  # two operators in a row: named, before FTS5 sees them
  run dsm search --here kit NOT NOT logo
  [ "$status" -eq 64 ] && [[ "$output" == *"two operators in a row (NOT NOT)"*"--grep"* ]]
  # no letter or digit: nothing the index holds
  run dsm search --here -- '->>'
  [ "$status" -eq 64 ] && [[ "$output" == *"no word the index holds"*"dsm search --grep"* ]]
  run --separate-stderr dsm search --here --json --type item logo '->>'
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "tst-a1b2" ] && [[ "$stderr" == *"left out: ->>"* ]]
  # a quote typed in a word is dropped (a phrase is the word)
  run dsm search --here --json --type item 'kit"'
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "tst-a1b2,tst-c3d4" ]
}

@test "events: OR and NOT as FTS5 reads them (anfs-r06oj); title: is their type and subject" {
  small
  mkdir -p "$HOME/.local/state/anfs/events/machine"
  printf '%s\n' \
    '{"id":"ev-1","time":"2026-12-19T01:00:00Z","type":"io.anfs.container.started","subject":"web","data":{"what":"the container started"}}' \
    '{"id":"ev-2","time":"2026-12-19T02:00:00Z","type":"io.anfs.container.stopped","subject":"web","data":{"what":"the container stopped"}}' \
    '{"id":"ev-3","time":"2026-12-19T03:00:00Z","type":"io.anfs.machine.booted","subject":"vm","data":{"what":"booted"}}' \
    > "$HOME/.local/state/anfs/events/machine/2026-12.jsonl"
  cd "$HOME/s"
  run dsm search --here --json --type event container
  [ "$(jf "$output" '[.[].ref] | sort | join(",")')" = "ev-1,ev-2" ]
  run dsm search --here --json --type event container NOT started
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "ev-2" ]
  run dsm search --here --json --type event started OR booted
  [ "$(jf "$output" '[.[].ref] | sort | join(",")')" = "ev-1,ev-3" ]
  run dsm search --here --json --type event booted OR container NOT stopped
  [ "$(jf "$output" '[.[].ref] | sort | join(",")')" = "ev-1,ev-3" ]
  run dsm search --here --json --type event container started
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "ev-1" ]
  run dsm search --here --json --type event title:vm
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "ev-3" ]
  run dsm search --here --json --type event NOT started
  [ "$status" -eq 0 ]
}

@test "temporary files: mktemp in dsm's own cache (tmp/, mode 700), never a guessable name in TMPDIR; none left (anfs-2qwi5)" {
  command -v rg >/dev/null || skip "no rg"
  small
  cd "$HOME/s"
  dsm index >/dev/null
  # a TMPDIR dsm cannot write: search and --grep never touch it
  mkdir -p "$HOME/shared"
  chmod 555 "$HOME/shared"
  TMPDIR="$HOME/shared" run dsm search --here --json kit
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[].ref] | index("tst-a1b2") != null')" = true ]
  TMPDIR="$HOME/shared" run dsm search --here --json --grep 'lo[g]o'
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0].ref')" = tst-a1b2 ]
  chmod 755 "$HOME/shared"
  [ -z "$(ls -A "$HOME/shared")" ]
  local t="$XDG_CACHE_HOME/anfs/tools/dsm/tmp"
  [ -d "$t" ]
  [ "$(stat -f %Lp "$t" 2>/dev/null || stat -c %a "$t")" = 700 ]
  [ -z "$(ls -A "$t")" ]
}

@test "--grep: a regex over the stores' files, each row its file's keys; no index: search is refused, naming --grep" {
  command -v rg >/dev/null || skip "no rg"
  small
  cd "$HOME/s"
  run dsm search --here --json --grep 'lo[g]o|typeface'
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | .type + ":" + .ref] | join(",")')" = "item:tst-a1b2,qa:tst-a1b2#Q1" ]
  [ "$(jf "$output" '.[0] | .title + "|" + .kind + "|" + .state + "|" + .unit_id')" = "The brand kit|plan|ready|brand" ]
  [ "$(jf "$output" '.[0].snippet')" = "The «logo» and its backlog. Code: \`_sr_cmd\` and a->>b." ]
  [ "$(jf "$output" '.[1].title')" = "Q1: which logo?" ]
  # what FTS5 cannot: a code token, punctuation, a substring
  run dsm search --here --grep -- '->>'
  [ "${lines[0]}" = "tst-a1b2"$'\t'"item"$'\t'"-"$'\t'"The logo and its backlog. Code: \`_sr_cmd\` and a«->>»b." ]
  run dsm search --here --json --grep _sr_cmd
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "tst-a1b2" ]
  run dsm search --here --json --grep oice
  [ "$(jf "$output" '[.[] | .type + ":" + .ref + ":" + .title + ":" + .kind] | join(",")')" = "doc:records/voice00001-voice.md:Our voice:note" ]
  # the list's filters and the limit
  run dsm search --here --json --grep --kind bug kit
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "tst-c3d4" ]
  run dsm search --here --json --grep --type unit kit
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "brand" ]
  run dsm search --here --json --grep --limit 1 kit
  [ "$(jf "$output" '.rows | length')" = 1 ] && [ "$(jf "$output" '.next_cursor | length > 0')" = true ]
  run dsm search --here --json --grep --limit 1 --after "$(jf "$output" .next_cursor)" kit
  [ "$(jf "$output" '.rows | length')" = 1 ]
  ANFS_DSM_UI_URL=http://ui.test run dsm search --here --json --grep --type item backlog
  [ "$(jf "$output" '[.[].url] | join(",")')" = "http://ui.test/admin/items/tst-a1b2,http://ui.test/admin/items/tst-c3d4" ]
  # rg's errors name what it cannot read; --since is the index's
  run dsm search --here --grep 'bad('
  [ "$status" -eq 64 ] && [[ "$output" == *"not one rg reads"* ]]
  run dsm search --here --grep --since 7d kit
  [ "$status" -eq 64 ]
  # no index (not a git work tree's top): refused, naming --grep (search reads the index only)
  mv .git .git.off
  run dsm search --here kit
  mv .git.off .git
  [ "$status" -eq 1 ] && [[ "$output" == *"--grep"* ]]
}

@test "index show: per store, rows by type, size, when built, its kind and how long, current; a source no store owns (anfs-3smkn)" {
  small
  # a source no store owns: its index named for its directory
  run dsm index "$HOME/s"
  [ "$status" -eq 0 ]
  run dsm index show --json "$HOME/s"
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'length')" = 1 ]
  [ "$(jf "$output" '.[0] | [.exists, .current, .schema_version, .rows.record, .rows.doc, .rows.qa, .build_kind] | map(tostring) | join(",")')" = "true,true,19,3,1,2,full" ]
  [[ "$(jf "$output" '.[0].db')" == "$HOME/.cache/anfs/tools/dsm/s-"*.sqlite3 ]]
  [ "$(jf "$output" '.[0].bytes > 0 and .[0].build_ms >= 0 and .[0].age_s >= 0')" = true ]
  [ "$(jf "$output" '.[0] | has("sample")')" = false ]
  file s/records/tst-e5f6-new.md '---\ntype: item\nid: tst-e5f6\ntitle: New\nkind: idea\nstate: draft\n---\n'
  run dsm index show "$HOME/s"
  [[ "${lines[0]}" == *" stale" ]]
  [[ "${lines[1]}" == "  rows: 3 records, 1 documents,"* ]]
  [[ "$output" == *"schema 19; built "*" ago), in "*" ms (full)"* ]]
  [[ "$output" != *"sample"* ]]
  run dsm search --source "$HOME/s" --json --type item new
  [ "$(jf "$output" '[.[].ref] | join(",")')" = "tst-e5f6" ]
  run dsm index show --json "$HOME/s"
  [ "$(jf "$output" '.[0] | [.current, .rows.record, .build_kind] | map(tostring) | join(",")')" = "true,4,update" ]
}
