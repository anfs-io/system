#!/usr/bin/env bats
# The commands other tools call instead of touching the store's files (anfs-860hm: one tool keeps
# each kind): new item --body --aka --field --commit (anfs bug's item), log (a line in an item's
# log), an alias found (aka, report:), store show --path (the store a file is in), new doc --from
# (rsm's, vrm's and cxm's documents written whole), list --at (the items at a past commit: rsm's
# claims) and commits (a window's commits, their trailers read: rsm's evidence). The fixture is
# write.bats's: project acme, its source ~/docs, its code ~/code.
# Run: bats packages/dsm/tests/commands.bats </dev/null

load helper

item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  export TZ=UTC DSM_NOW=1797292800   # 2026-12-15 08:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\naka: [alpha/01]\ncreated: 2026-12-01\n" "# One\n\n## Spec\n\nIt.\n\n**Needs the person:** a key.\n"
  item acme-r3p0-a-report "id: acme-r3p0\ntitle: A report\nkind: bug\nstate: ready\nreport: r-20261201-1\ncreated: 2026-12-01\n" "# A report\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  dsm unit sync >/dev/null
  git add -A && git commit -qm init
}

last_msg() { git log -1 --format=%B; }
last_files() { git show --name-only --format= HEAD | sort | tr '\n' ' '; }

@test "new item --body --aka --field --commit: its text, names and fields; one commit with the trailer and the unit's list; an alias another item has is refused" {
  printf 'Filed with anfs bug.\n\n### What happened\n\nIt broke.\n' > "$BATS_TEST_TMPDIR/body.md"
  DSM_AGENT=process:anfs-bug run dsm new item --json --kind bug --state ready --unit alpha --aka r-20261215-2 \
    --field priority=1 --field tags=a,b --field created=2026-12-14 --body - --commit --trailer "Generated-By: a test" \
    'anfs bug: it broke, "quoted"' < "$BATS_TEST_TMPDIR/body.md"
  [ "$status" -eq 0 ]
  id=$(jf "$output" .result.id) f=$(jf "$output" .result.path)
  [[ "$id" =~ ^acme-[0-9a-z]{4}$ ]]
  [ -n "$(jf "$output" .result.commit)" ]
  [ "$(yq --front-matter=extract -o json -I0 '[.kind, .state, .unit, .priority, .tags, .aka, .created, .generated.by]' "$f")" = \
    '["bug","ready","alpha",1,["a","b"],["r-20261215-2"],"2026-12-14","process:anfs-bug"]' ]
  [ "$(sed -n '/^---$/,/^---$/!p' "$f")" = "$(printf '\n# anfs bug: it broke, "quoted"\n\nFiled with anfs bug.\n\n### What happened\n\nIt broke.')" ]
  # one commit: the item and its unit's list, the trailers
  [ "$(last_files)" = "${f#"$HOME/docs/"} units/alpha.md " ]
  [[ "$(last_msg)" == *"Dsm-Item: $id"*"Generated-By: a test"* ]]
  [ -z "$(git status --porcelain)" ]
  run dsm lint --warn-ok
  [ "$status" -eq 0 ]
  # found by its alias
  [ "$(dsm show r-20261215-2 --json | jq -r .id)" = "$id" ]
  [ "$(dsm list --aka=r-20261215-2 --json | jq -r '.[].id')" = "$id" ]
  # the alias again (a retry): refused, naming the item; nothing written
  run dsm new item --kind bug --aka r-20261215-2 'Again'
  [ "$status" -eq 73 ]
  [[ "$output" == *"$id has it already"* ]]
  [ -z "$(git status --porcelain)" ]
  # what it takes: a field of its own option, a bad value, front matter in the body
  run dsm new item --field state=done x
  [ "$status" -eq 64 ]
  run dsm new item --field priority=7 x
  [ "$status" -eq 64 ]
  run dsm new item --body - x <<< $'---\ntype: item\n---\n'
  [ "$status" -eq 64 ]
  run dsm new item -m subject x
  [ "$status" -eq 64 ]
}

@test "report: is a name the item is found by, as aka: (show, list --aka), from the index and from the files" {
  [ "$(dsm show r-20261201-1 --json | jq -r .id)" = acme-r3p0 ]
  [ "$(DSM_INDEX=off dsm show r-20261201-1 --json | jq -r .id)" = acme-r3p0 ]
  [ "$(dsm list --aka=r-20261201-1 --json | jq -r '.[].id')" = acme-r3p0 ]
  [ "$(DSM_INDEX=off dsm list --aka=r-20261201-1 --json | jq -r '.[].id')" = acme-r3p0 ]
  [ "$(dsm list --json | jq -c '.[] | select(.id == "acme-r3p0") | .aka')" = '["r-20261201-1"]' ]
}

@test "log: a line under today's entry, --more under it; a line the log has already changes nothing; one commit" {
  run dsm log acme-k3q7 'r-20261201-1: fixed in anfs/kernel 1a2b3c4 (2026-12-15)' --more - <<< $'The failing test:\n\n  bats x'
  [ "$status" -eq 0 ]
  f=items/acme-k3q7-build-the-one.md
  [ "$(sed -n '/^## Log$/,$p' "$f")" = "$(printf '## Log\n\n### 2026-12-15\n\n- r-20261201-1: fixed in anfs/kernel 1a2b3c4 (2026-12-15)\n  The failing test:\n\n    bats x')" ]
  [ "$(last_files)" = "items/acme-k3q7-build-the-one.md " ]
  [[ "$(last_msg)" == "acme-k3q7: log: r-20261201-1: fixed"*"Dsm-Item: acme-k3q7" ]]
  head=$(git rev-parse HEAD)
  run dsm log acme-k3q7 -- '- r-20261201-1: fixed in anfs/kernel 1a2b3c4 (2026-12-15)'
  [ "$status" -eq 0 ]
  [[ "$output" == *"has the line already"* ]]
  [ "$(git rev-parse HEAD)" = "$head" ]
  # a second line the same day: under the same entry
  run dsm log acme-k3q7 'another' --no-commit
  [ "$(sed -n '/^### 2026-12-15$/,$p' "$f" | grep -c '^- ')" -eq 2 ]
  [ "$(git rev-parse HEAD)" = "$head" ]
  run dsm log acme-zzzz 'x'
  [ "$status" -eq 1 ]
  run dsm log acme-k3q7
  [ "$status" -eq 64 ]
  run dsm lint --warn-ok
  [ "$status" -eq 0 ]
}

@test "store show --path: the store a file is in, a file not made yet too; none: exit 1" {
  run dsm store show --path "$HOME/docs/BACKLOG.md" --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.store + " " + .source.path')" = "acme $HOME/docs" ]
  run dsm store show --path "$HOME/docs/notes/new/not-yet.md" --json
  [ "$(jf "$output" .store)" = acme ]
  cd "$HOME"
  run dsm store show --path "$HOME/code/README.md" --json
  [ "$status" -eq 1 ]
  run dsm store show --path "$HOME/elsewhere/x.md"
  [ "$status" -eq 1 ]
  run dsm store show acme --path "$HOME/docs/x.md"
  [ "$status" -eq 64 ]
}

@test "new doc --from: a tool's document whole, at its type's home by --name; checked; --replace; --commit; show --front-matter reads it back" {
  doc=$'---\ntitle: acme 1.0\ndescription: "acme 1.0: 2 parts"\nrelease: acme\nversion: "1.0"\nparts: [{name: a, commit: abc}]\n---\n\n# acme 1.0\n\nFrozen.\n'
  run dsm new doc --json --type release --name acme-1.0.md --from - <<< "$doc"
  [ "$status" -eq 0 ]
  [ "$(jf "$output" .result.path)" = "$HOME/docs/releases/acme-1.0.md" ]
  f=releases/acme-1.0.md
  # its type: first, the date (a dated type's) added; the rest as written
  [ "$(cat "$f")" = "$(printf -- '---\ntype: release\ntitle: acme 1.0\ndescription: "acme 1.0: 2 parts"\nrelease: acme\nversion: "1.0"\nparts: [{name: a, commit: abc}]\ndate: 2026-12-15\n---\n\n# acme 1.0\n\nFrozen.')" ]
  [ "$(dsm show "$f" --json | jq -r '.type + " " + .title')" = "release acme 1.0" ]
  # read back whole, its own keys nested (show --front-matter: a document's only)
  [ "$(dsm show "$f" --front-matter | jq -c '[.version, .parts]')" = '["1.0",[{"name":"a","commit":"abc"}]]' ]
  run dsm show acme-k3q7 --front-matter
  [ "$status" -eq 64 ]
  # there already: refused; --replace writes over it; --commit commits it with its trailers
  run dsm new doc --type release --name acme-1.0.md --from - <<< "$doc"
  [ "$status" -eq 73 ]
  run dsm new doc --json --type release --name acme-1.0.md --replace --commit -m "release: acme 1.0" --trailer "Dsm-Item: acme-k3q7" --from - <<< "${doc/Frozen./Frozen again.}"
  [ "$status" -eq 0 ]
  [ -n "$(jf "$output" .result.commit)" ]
  grep -q 'Frozen again' "$f"
  [ "$(last_files)" = "releases/acme-1.0.md " ]
  [ "$(last_msg)" = "$(printf 'release: acme 1.0\n\nDsm-Item: acme-k3q7')" ]
  # a person's type: the format's fields only; the type: must be --type's; YAML; a name, not a path
  run dsm new doc --type note --from - <<< $'---\ntitle: N\nversion: 1\n---\n\n# N\n'
  [ "$status" -eq 65 ]
  [[ "$output" == *"version: no field of a note"* ]]
  run dsm new doc --type note --from - <<< $'---\ntype: adr\ntitle: N\n---\n'
  [ "$status" -eq 64 ]
  run dsm new doc --type report --from - <<< $'---\ntitle: [unclosed\n---\n'
  [ "$status" -eq 65 ]
  run dsm new doc --type report --name ../x.md --from - <<< $'# R\n'
  [ "$status" -eq 64 ]
  # no front matter: one made from its heading (a report: dated)
  run dsm new doc --json --type report --name r.md --from - <<< $'# The weekly\n\nText.\n'
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .title, .date]' reports/r.md)" = '["report","The weekly","2026-12-15"]' ]
  # without --from a tool's type is not made
  run dsm new doc --type release 'x'
  [ "$status" -eq 64 ]
  run dsm lint --warn-ok
  [ "$status" -eq 0 ]
}

@test "list --at, unit list --at: the items and units as a past commit held them, from its files; no progress; each path the store's" {
  first=$(git rev-parse HEAD)
  dsm state acme-k3q7 done --note x >/dev/null
  dsm new item --kind task --commit 'Later' >/dev/null
  run dsm list --at "$first" --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | .id + ":" + .state] | sort | join(",")')" = "acme-k3q7:ready,acme-r3p0:ready" ]
  [ "$(jf "$output" '.[] | select(.id == "acme-k3q7") | .needs_line')" = "**Needs the person:** a key." ]
  [ "$(jf "$output" '.[] | select(.id == "acme-k3q7") | .path')" = "$HOME/docs/items/acme-k3q7-build-the-one.md" ]
  [ "$(jf "$output" '[.[].progress] | unique | join(",")')" = "" ]
  [ "$(dsm list --json | jq -r '.[] | select(.id == "acme-k3q7") | .state')" = done ]
  # the units then: alpha's counts as its items were
  file docs/units/beta.md "---\ntype: unit\nid: beta\nobjective: Later\nstate: active\n---\n\n# Beta\n"
  git add units/beta.md && git commit -qm beta
  [ "$(dsm unit list --at "$first" --json | jq -c '[.[] | [.unit, .open, .done]]')" = '[["alpha","1","0"]]' ]
  [ "$(dsm unit list --at "$first" --json | jq -r '.[0].path')" = "$HOME/docs/units/alpha.md" ]
  [ "$(dsm unit list --json | jq -r '[.[].unit] | join(",")')" = "alpha,beta" ]
  run dsm list --at nosuchrev
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$XDG_CACHE_HOME/dsm/tmp")" ]
}

@test "commits: the store's repos' and its own commits in a window, the items their trailers name (an id, as progress reads them: an old name is none); --item; --json's keys" {
  local t
  for t in "1799000000 code one acme-k3q7" "1799100000 code old-name alpha/01" "1799200000 code no-trailer -" "1799300000 docs docs acme-r3p0"; do
    set -- $t
    if [ "$4" = - ]; then m="$3"; else m="$(printf '%s\n\nDsm-Item: %s' "$3" "$4")"; fi
    GIT_COMMITTER_DATE="@$1 +0000" git -C "$HOME/$2" commit -q --allow-empty -m "$m"
  done
  run dsm commits --json --since @1798900000
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | "\(.repository):\(.subject):\(.items | join("+")):\(.store)"] | sort | join(",")')" = \
    "code:no-trailer::false,code:old-name::false,code:one:acme-k3q7:false,docs:docs:acme-r3p0:true" ]
  # newest first
  [ "$(jf "$output" 'map(.subject) | join(",")')" = "docs,no-trailer,old-name,one" ]
  run dsm commits --json --since @1798900000 --until @1799250000
  [ "$(jf "$output" 'map(.subject) | sort | join(",")')" = "no-trailer,old-name,one" ]
  run dsm commits --json --item acme-k3q7
  [ "$(jf "$output" 'map(.subject) | sort | join(",")')" = "one" ]
  [ "$(jf "$output" '.[0] | [has("sha"), has("author"), has("files"), has("short")] | all')" = true ]
  run dsm commits --item acme-zzzz
  [ "$status" -eq 1 ]
  run dsm commits
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme-k3q7"*"one"* ]]
}
