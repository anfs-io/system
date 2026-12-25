#!/usr/bin/env bats
# The commands other tools call instead of touching the store's files (anfs-860hm: one tool keeps
# each kind): create --body --alias --field --commit (an item a tool files), log create (a line in an item's
# log), an alias found (alias:, report:), store show --path (the store a file is in), doc create --from
# (rsm's, vrm's and cxm's documents written whole), doc create -n (where it would write: rsm's report's
# path before it is written), list --at (the items at a past commit: rsm's claims) and needs_at (the
# Needs the person line), doc list --front-matter (each document's whole: rsm's reports), store show
# with no store (the current directory's), store path (a store by its name or a space; cd's: core's
# cd.bats), and git history ls (core's git group, dsm's own: a
# window's commits, their trailers read: rsm's evidence; items, several; a Dsm-Item: above a
# blank line, and --trailer: anfs-860hm, anfs-0iq1y), git history show and git check commit-msg,
# and section (wsm create's: the dsm: block of a new space.yml, anfs-98gdy).
# The fixture is write.bats's: project acme, its source ~/docs, its code ~/code.
# Run: bats packages/dsm/tests/commands.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  export TZ=UTC DSM_NOW=1797292800   # 2026-12-15 08:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\nalias: [alpha/01]\ncreated: 2026-12-01\n" "# One\n\n## Spec\n\nIt.\n\n**Needs the person:** a key.\n"
  item acme-r3p0-a-report "id: acme-r3p0\ntitle: A report\nkind: bug\nstate: ready\nreport: r-20261201-1\ncreated: 2026-12-01\n" "# A report\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  dsm unit render >/dev/null
  git add -A && git commit -qm init
}

last_msg() { git log -1 --format=%B; }
last_files() { git show --name-only --format= HEAD | sort | tr '\n' ' '; }

@test "create --body --alias --field --commit: its text, names and fields; one commit with the trailer and the unit's list; an alias another item has is refused" {
  printf 'Filed by a tool.\n\n### What happened\n\nIt broke.\n' > "$BATS_TEST_TMPDIR/body.md"
  DSM_AGENT=process:anfs-bug DSM_ALIAS_TRY=falcon run dsm create --json --kind bug --state ready --unit alpha --alias r-20261215-2 \
    --field priority=1 --field tags=a,b --field created=2026-12-14 --body - --commit --trailer "Generated-By: a test" \
    'ppm: it broke, "quoted"' < "$BATS_TEST_TMPDIR/body.md"
  [ "$status" -eq 0 ]
  id=$(jf "$output" .result.id) f=$(jf "$output" .result.path)
  [[ "$id" =~ ^acme-[0-9a-z]{4}$ ]]
  [ -n "$(jf "$output" .result.commit)" ]
  [ "$(yq --front-matter=extract -o json -I0 '[.kind, .state, .unit, .priority, .tags, .alias, .created, .generated.by]' "$f")" = \
    '["bug","ready","alpha",1,["a","b"],["falcon","r-20261215-2"],"2026-12-14","process:anfs-bug"]' ]
  [ "$(sed -n '/^---$/,/^---$/!p' "$f")" = "$(printf '\n# ppm: it broke, "quoted"\n\nFiled by a tool.\n\n### What happened\n\nIt broke.')" ]
  # one commit: the item and its unit's list, the trailers
  [ "$(last_files)" = "${f#"$HOME/docs/"} units/alpha.md " ]
  [[ "$(last_msg)" == *"Dsm-Item: $id"*"Generated-By: a test"* ]]
  [ -z "$(git status --porcelain)" ]
  run dsm validate
  [ "$status" -eq 0 ]
  # found by its aliases: the word it was given (an active item's), the name it was given
  [ "$(dsm show r-20261215-2 --json | jq -r .id)" = "$id" ]
  [ "$(dsm show falcon --json | jq -r '"\(.id) \(.alias)"')" = "$id falcon" ]
  [ "$(dsm list --aliases=r-20261215-2 --json | jq -r '.[].id')" = "$id" ]
  # the alias again (a retry): refused, naming the item; nothing written
  run dsm create --kind bug --alias r-20261215-2 'Again'
  [ "$status" -eq 73 ]
  [[ "$output" == *"$id has it already"* ]]
  [ -z "$(git status --porcelain)" ]
  # what it takes: a field of its own option, a bad value, front matter in the body
  run dsm create --field state=done x
  [ "$status" -eq 64 ]
  run dsm create --field priority=7 x
  [ "$status" -eq 64 ]
  run dsm create --body - x <<< $'---\ntype: item\n---\n'
  [ "$status" -eq 64 ]
  run dsm create -m subject x
  [ "$status" -eq 64 ]
}

@test "report: is a name the item is found by, as alias: is (show, list --aliases)" {
  [ "$(dsm show r-20261201-1 --json | jq -r .id)" = acme-r3p0 ]
  [ "$(dsm list --aliases=r-20261201-1 --json | jq -r '.[].id')" = acme-r3p0 ]
  [ "$(dsm list --json | jq -c '.[] | select(.id == "acme-r3p0") | .aliases')" = '["r-20261201-1"]' ]
}

@test "log: a line under today's entry, --more under it; a line the log has already changes nothing; one commit" {
  run dsm log create acme-k3q7 'r-20261201-1: fixed in anfs/kernel 1a2b3c4 (2026-12-15)' --more - <<< $'The failing test:\n\n  bats x'
  [ "$status" -eq 0 ]
  f=items/acme-k3q7-build-the-one.md
  [ "$(sed -n '/^## Log$/,$p' "$f")" = "$(printf '## Log\n\n### 2026-12-15\n\n- r-20261201-1: fixed in anfs/kernel 1a2b3c4 (2026-12-15)\n  The failing test:\n\n    bats x')" ]
  [ "$(last_files)" = "items/acme-k3q7-build-the-one.md " ]
  [[ "$(last_msg)" == "acme-k3q7: log: r-20261201-1: fixed"*"Dsm-Item: acme-k3q7" ]]
  head=$(git rev-parse HEAD)
  run dsm log create acme-k3q7 -- '- r-20261201-1: fixed in anfs/kernel 1a2b3c4 (2026-12-15)'
  [ "$status" -eq 0 ]
  [[ "$output" == *"has the line already"* ]]
  [ "$(git rev-parse HEAD)" = "$head" ]
  # a second line the same day: under the same entry
  run dsm log create acme-k3q7 'another' --no-commit
  [ "$(sed -n '/^### 2026-12-15$/,$p' "$f" | grep -c '^- ')" -eq 2 ]
  [ "$(git rev-parse HEAD)" = "$head" ]
  run dsm log create acme-zzzz 'x'
  [ "$status" -eq 1 ]
  run dsm log create acme-k3q7
  [ "$status" -eq 64 ]
  run dsm validate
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

@test "doc create --from: a tool's document whole, at its type's home by --name; checked; --replace; --commit; show --front-matter reads it back" {
  doc=$'---\ntitle: acme 1.0\ndescription: "acme 1.0: 2 parts"\nrelease: acme\nversion: "1.0"\nparts: [{name: a, commit: abc}]\n---\n\n# acme 1.0\n\nFrozen.\n'
  run dsm doc create --json --type release --name acme-1.0.md --from - <<< "$doc"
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
  run dsm doc create --type release --name acme-1.0.md --from - <<< "$doc"
  [ "$status" -eq 73 ]
  run dsm doc create --json --type release --name acme-1.0.md --replace --commit -m "release: acme 1.0" --trailer "Dsm-Item: acme-k3q7" --from - <<< "${doc/Frozen./Frozen again.}"
  [ "$status" -eq 0 ]
  [ -n "$(jf "$output" .result.commit)" ]
  grep -q 'Frozen again' "$f"
  [ "$(last_files)" = "releases/acme-1.0.md " ]
  [ "$(last_msg)" = "$(printf 'release: acme 1.0\n\nDsm-Item: acme-k3q7')" ]
  # a person's type: the format's fields only; the type: must be --type's; YAML; a name, not a path
  run dsm doc create --type note --from - <<< $'---\ntitle: N\nversion: 1\n---\n\n# N\n'
  [ "$status" -eq 65 ]
  [[ "$output" == *"version: no field of a note"* ]]
  run dsm doc create --type note --from - <<< $'---\ntype: adr\ntitle: N\n---\n'
  [ "$status" -eq 64 ]
  run dsm doc create --type report --from - <<< $'---\ntitle: [unclosed\n---\n'
  [ "$status" -eq 65 ]
  run dsm doc create --type report --name ../x.md --from - <<< $'# R\n'
  [ "$status" -eq 64 ]
  # no front matter: one made from its heading (a report: dated)
  run dsm doc create --json --type report --name r.md --from - <<< $'# The weekly\n\nText.\n'
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .title, .date]' reports/r.md)" = '["report","The weekly","2026-12-15"]' ]
  # without --from a tool's type is not made
  run dsm doc create --type release 'x'
  [ "$status" -eq 64 ]
  run dsm validate
  [ "$status" -eq 0 ]
}

@test "list --at, unit list --at: the items and units as a past commit held them, from its files; no progress; each path the store's" {
  first=$(git rev-parse HEAD)
  dsm update acme-k3q7 state=done --note x >/dev/null
  dsm create --kind task --commit 'Later' >/dev/null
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

@test "git history ls: the store's repos' and its own commits in a window, the items their trailers name (an id, as progress reads them: an old name is none); an item; --json's keys" {
  local t
  for t in "1799000000 code one acme-k3q7" "1799100000 code old-name alpha/01" "1799200000 code no-trailer -" "1799300000 docs docs acme-r3p0"; do
    set -- $t
    if [ "$4" = - ]; then m="$3"; else m="$(printf '%s\n\nDsm-Item: %s' "$3" "$4")"; fi
    GIT_COMMITTER_DATE="@$1 +0000" git -C "$HOME/$2" commit -q --allow-empty -m "$m"
  done
  run dsm git history ls --json --since @1798900000
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | "\(.repository):\(.subject):\(.items | join("+")):\(.store)"] | sort | join(",")')" = \
    "code:no-trailer::false,code:old-name::false,code:one:acme-k3q7:false,docs:docs:acme-r3p0:true" ]
  # newest first
  [ "$(jf "$output" 'map(.subject) | join(",")')" = "docs,no-trailer,old-name,one" ]
  run dsm git history ls --json --since @1798900000 --until @1799250000
  [ "$(jf "$output" 'map(.subject) | sort | join(",")')" = "no-trailer,old-name,one" ]
  run dsm git history ls --json acme-k3q7
  [ "$(jf "$output" 'map(.subject) | sort | join(",")')" = "one" ]
  [ "$(jf "$output" '.[0] | [has("sha"), has("author"), has("files"), has("commit")] | all')" = true ]
  run dsm git history ls acme-zzzz
  [ "$status" -eq 1 ]
  run dsm git history ls --rev main
  [ "$status" -eq 64 ]
  # dsm commits is gone (anfs-0iq1y)
  run dsm commits
  [ "$status" -eq 64 ]
  run dsm git history ls
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme-k3q7"*"one"* ]]
}

@test "doc create -n: where it would write and whether a document is there, the write's checks made, nothing written" {
  run dsm doc create -n --json --type report --name weekly.md
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.result | "\(.path) \(.type) \(.exists)"')" = "$HOME/docs/reports/weekly.md report false" ]
  [ ! -e reports/weekly.md ]
  run dsm doc create -n --type note 'A note'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "~/docs/notes/a-note.md" ]
  [ ! -e notes/a-note.md ]
  dsm doc create --type report --name weekly.md --from - <<< $'# W\n' >/dev/null
  # there: 73 as the write is, unless --replace (exists true); with --from the document is checked
  run dsm doc create -n --type report --name weekly.md
  [ "$status" -eq 73 ]
  run dsm doc create -n --json --type report --name weekly.md --replace
  [ "$status" -eq 0 ]
  [ "$(jf "$output" .result.exists)" = true ]
  run dsm doc create -n --type note --from - <<< $'---\ntitle: N\nversion: 1\n---\n'
  [ "$status" -eq 65 ]
  run dsm doc create -n --type report
  [ "$status" -eq 64 ]
  [ "$(cat reports/weekly.md)" = "$(printf -- '---\ntype: report\ntitle: "W"\ndate: 2026-12-15\n---\n\n# W')" ]
  # its grant is the command's: a write (cli.sh has no read-if); the reads rsm calls are reads
  [ "$(dsm __grant doc create -n --type report --name x.md | tr '\0' ' ')" = "write doc create " ]
  for c in "doc list --front-matter" "list --at HEAD" "store show" "git history list acme-k3q7"; do
    [ "$(dsm __grant $c | tr '\0' ' ')" = "read $(sed -E 's/ (-|acme-).*//' <<< "$c") " ]
  done
}

@test "needs_at: the Needs the person line's number in the item's file, from the index and --at" {
  [ "$(dsm list --json | jq -c '[.[] | {id, needs_at}] | sort_by(.id)')" = '[{"id":"acme-k3q7","needs_at":18},{"id":"acme-r3p0","needs_at":null}]' ]
  [ "$(dsm list --at HEAD --json | jq -r '.[] | select(.id == "acme-k3q7") | .needs_at')" = 18 ]
  [ "$(dsm show acme-k3q7 --json | jq -r .needs_at)" = 18 ]
  [ "$(sed -n 18p items/acme-k3q7-build-the-one.md)" = "**Needs the person:** a key." ]
}

@test "doc --front-matter: each document's front matter whole in fields, nested keys too; none: {}; without it null" {
  dsm doc create --type report --name r1.md --from - <<< $'---\ntitle: R1\nentry: weekly\nwindow: {to: {at: "2026-12-15T06:00:00+08:00"}}\n---\n\n# R1\n' >/dev/null
  dsm doc create --type report --name r2.md --from - <<< $'# R2\n' >/dev/null
  file docs/notes/plain.md "# Plain\n"
  run dsm doc list --type report --front-matter --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | [.path, .fields.entry, .fields.window.to.at, .fields.title]] | sort | map(join(" ")) | join(",")')" = \
    "reports/r1.md weekly 2026-12-15T06:00:00+08:00 R1,reports/r2.md   R2" ]
  run dsm doc list --front-matter --json
  [ "$(jf "$output" '.[] | select(.path == "notes/plain.md") | .fields | tojson')" = '{}' ]
  run dsm doc list --json
  [ "$(jf "$output" '[.[].fields] | unique | tojson')" = '[null]' ]
}

@test "store show with no store: the current directory's, its files or a repo of its; none here: 1" {
  run dsm store show --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.store + " " + .source.path')" = "acme $HOME/docs" ]
  cd "$HOME/code"
  [ "$(dsm store show --json | jq -r .store)" = acme ]
  cd "$HOME"
  run dsm store show
  [ "$status" -eq 1 ]
}

@test "store path: by its name or a space (the store it reads); none: the current directory's; unknown: 1" {
  # a store whose space is not its name: org/team's, named tm
  git init -q -b main "$HOME/org/team/docs"
  wsm_repo org/team/docs ~/org/team/docs org/team
  project tm "source: {type: docs, path: ~/org/team/docs}\nprefix: tm\n"
  run --separate-stderr dsm store path acme </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$HOME/docs" ]
  run --separate-stderr dsm store path tm </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$HOME/org/team/docs" ]
  run --separate-stderr dsm store path org/team </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$HOME/org/team/docs" ]
  [ "$(dsm store show org/team --json </dev/null | jq -r .store)" = tm ]
  # --json: the path as text
  run --separate-stderr dsm store path tm --json </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$HOME/org/team/docs" ]
  # none: the current directory's (its files, or a repo of its)
  cd "$HOME/code"
  run --separate-stderr dsm store path </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "$HOME/docs" ]
  cd "$HOME"
  run --separate-stderr dsm store path </dev/null
  [ "$status" -eq 1 ] && [ -z "$output" ]
  [[ "$stderr" == *"no docs store here"* ]]
  run --separate-stderr dsm store path nope </dev/null
  [ "$status" -eq 1 ] && [ -z "$output" ]
  [[ "$stderr" == *"nope: no such store or space"* ]]
}

@test "store path, cd: the stores and the spaces complete; cd without the shell function says so" {
  git init -q -b main "$HOME/org/team/docs"
  wsm_repo org/team/docs ~/org/team/docs org/team
  project tm "source: {type: docs, path: ~/org/team/docs}\nprefix: tm\n"
  run dsm __complete store path "" </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *acme*tm*org/team* ]]
  run dsm __complete store cd "" </dev/null
  [[ "$output" == *tm* ]]
  run --separate-stderr dsm store cd acme </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"dsm store cd needs dsm's shell function"* ]]
}

@test "git history ls ITEM: several, comma-separated; the trailered commits only" {
  GIT_COMMITTER_DATE="@1799000000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'one\n\nDsm-Item: acme-k3q7')"
  GIT_COMMITTER_DATE="@1799100000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'two\n\ndsm-item: acme-r3p0')"
  GIT_COMMITTER_DATE="@1799200000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "names acme-k3q7, no trailer"
  run dsm git history ls --json acme-k3q7,r-20261201-1
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'map("\(.subject):\(.items | join("+"))") | join(",")')" = "two:acme-r3p0,one:acme-k3q7" ]
  run dsm git history ls --json acme-r3p0 --until @1799050000
  [ "$(jf "$output" 'length')" = 0 ]
  run dsm git history ls acme-k3q7,acme-zzzz
  [ "$status" -eq 1 ]
}

@test "git history ls: a Dsm-Item: in a trailer paragraph above the last (the split form) names its item; in prose, never" {
  GIT_COMMITTER_DATE="@1799000000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'split\n\nWhy.\n\nDsm-Item: acme-k3q7\n\nCo-Authored-By: A <a@example.com>')"
  GIT_COMMITTER_DATE="@1799100000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'prose\n\nSee the Dsm-Item: acme-r3p0 trailer.\n\nDsm-Item: acme-r3p0 in\na paragraph of prose')"
  GIT_COMMITTER_DATE="@1799200000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'block\n\nDsm-Item: acme-r3p0\nCo-Authored-By: A <a@example.com>')"
  run dsm git history ls --json --since @1798900000
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'map("\(.subject):\(.items | join("+"))") | join(",")')" = "block:acme-r3p0,prose:,split:acme-k3q7" ]
  run dsm git history ls --json acme-k3q7
  [ "$(jf "$output" 'map(.subject) | join(",")')" = split ]
  # progress reads them so
  [ "$(dsm list --json | jq -r '.[] | select(.id == "acme-k3q7") | "\(.progress) \(.merged)"')" = "merged 1" ]
  [ "$(dsm list --json | jq -r '.[] | select(.id == "acme-r3p0") | .merged')" = 1 ]
}

@test "git history ls --trailer KEY[=VALUE]: the commits with it (each one given), through the index (the key in any case, any trailer paragraph); a bad key 64" {
  GIT_COMMITTER_DATE="@1799000000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'one\n\nDsm-Item: acme-k3q7\nAgent-Session: https://x/s1')"
  GIT_COMMITTER_DATE="@1799100000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'two\n\nDsm-Item: acme-k3q7\n\nagent-session: https://x/s2\nCo-Authored-By: A <a@example.com>')"
  GIT_COMMITTER_DATE="@1799200000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'three\n\nAgent-Session: https://x/s1 is a sentence\nwith more')"
  GIT_COMMITTER_DATE="@1799300000 +0000" git -C "$HOME/docs" commit -q --allow-empty -m "$(printf 'docs\n\nAgent-Session: https://x/s1')"
  run "$DSM" git history ls --json --trailer Agent-Session
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'map("\(.repository):\(.subject)") | join(",")')" = "docs:docs,code:two,code:one" ]
  run "$DSM" git history ls --json --trailer AGENT-SESSION=https://x/s1
  [ "$(jf "$output" 'map(.subject) | join(",")')" = "docs,one" ]
  run "$DSM" git history ls --json --trailer "Co-Authored-By=A <a@example.com>" --since @1799050000
  [ "$(jf "$output" 'map("\(.subject):\(.items | join("+"))") | join(",")')" = "two:acme-k3q7" ]
  run "$DSM" git history ls --json --trailer Agent-Session acme-k3q7 --until @1799050000
  [ "$(jf "$output" 'map(.subject) | join(",")')" = "one" ]
  run "$DSM" git history ls --json --trailer Nope
  [ "$(jf "$output" 'length')" = 0 ]
  # given again: each one
  run "$DSM" git history ls --json --trailer Agent-Session=https://x/s2 --trailer Co-Authored-By
  [ "$(jf "$output" 'map(.subject) | join(",")')" = "two" ]
  run "$DSM" git history ls --json --trailer Agent-Session=https://x/s1 --trailer Co-Authored-By
  [ "$(jf "$output" 'length')" = 0 ]
  run dsm git history ls --trailer "bad key"
  [ "$status" -eq 64 ]
  [ "$(dsm __grant git history ls --trailer Agent-Session | tr '\0' ' ')" = "read git history list " ]
}

@test "git history show: a commit of the store or of its repos, the items its trailers name (any trailer paragraph), the store's item files too" {
  GIT_COMMITTER_DATE="@1799000000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'split\n\nWhy.\n\nDsm-Item: acme-k3q7\n\nDsm-Item: acme-r3p0\nCo-Authored-By: A <a@example.com>')"
  run dsm git history show "$(git -C "$HOME/code" rev-parse --short HEAD)" --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.subject, (.records | map("\(.record):\(.status)") | join(","))] | join(" ")')" = "split acme-k3q7:named,acme-r3p0:named" ]
  [ "$(jf "$output" '.records[0].summary')" = "$(dsm show acme-k3q7 --json | jq -r .title)" ]
  # the store's: its item's file changed, named by its trailer once
  printf '\nmore\n' >> items/acme-k3q7-build-the-one.md
  git add items && git commit -q -m "$(printf 'k3q7\n\nDsm-Item: acme-k3q7')"
  run dsm git history show HEAD --json
  [ "$(jf "$output" '.records | map("\(.record):\(.status)") | join(",")')" = "acme-k3q7:named" ]
  run dsm git history show nosuchcommit
  [ "$status" -ne 0 ]
}

@test "git check commit-msg: a Dsm-Item: above the last paragraph is refused in a repo the store counts; none at all warned; elsewhere nothing" {
  local m="$BATS_TEST_TMPDIR/msg"
  printf 'split\n\nDsm-Item: acme-k3q7\n\nCo-Authored-By: A <a@example.com>\n' > "$m"
  cd "$HOME/code"
  run dsm git check commit-msg "$m"
  [ "$status" -eq 1 ]
  [[ "$output" == *"trailer.block"*"fail"*"acme"*"--trailer"* ]] || { echo "$output"; false; }
  printf 'block\n\nDsm-Item: acme-k3q7\nCo-Authored-By: A <a@example.com>\n' > "$m"
  run dsm git check commit-msg "$m"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  printf 'none\n' > "$m"
  run dsm git check commit-msg "$m"
  [ "$status" -eq 0 ] && [[ "$output" == *"trailer.none"*"warn"*"names no item"* ]]
  printf 'Merge x\n\nDsm-Item: a\n\nB: c\n' > "$m"
  run dsm git check commit-msg "$m"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  # a repo no store counts
  git init -q "$HOME/elsewhere" && cd "$HOME/elsewhere"
  printf 'split\n\nDsm-Item: acme-k3q7\n\nCo-Authored-By: A <a@example.com>\n' > "$m"
  run dsm git check commit-msg "$m"
  [ "$status" -eq 0 ] && [ -z "$output" ]
}

@test "section: the whole dsm: block, keyless; its own store keeps the default's register, the default's notices kept; the parent's, null" {
  # declared: package.yml's meta.section, a schema whose title is the block's comment
  [ "$(yq -r '.meta.section' "$BATS_TEST_DIRNAME/../package.yml")" = section.schema.yml ]
  [ "$(yq -r '.title' "$BATS_TEST_DIRNAME/../section.schema.yml")" = "the space's docs store, its register, the notices it takes" ]
  [ "$(yq -r '.properties | keys | join(",")' "$BATS_TEST_DIRNAME/../section.schema.yml")" = "stores,notices" ]
  run dsm section show --questions
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.key) \(.tool) \(.default)"')" = "dsm dsm null" ]
  [ "$(jf "$output" '.questions | map(.id + "=" + (.default | tostring)) | join(",")')" = "store=parent,docs=docs" ]
  # its own store: {stores: {docs}}; the parent's: null
  run dsm section show --answers '{"store": "own", "docs": "records"}'
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.key')" = dsm ]
  [ "$(jf "$output" '.value | tojson')" = '{"stores":{"docs":"records"}}' ]
  run dsm section show --answers '{"store": "parent"}'
  [ "$(jf "$output" '.value')" = null ]
  # the default in force is the block: its stores asked from, its notices kept
  def='{"stores": {"docs": "d", "register": "reg"}, "notices": {"demand": ["all"]}}'
  run dsm section show --questions --defaults "$def"
  [ "$(jf "$output" '.questions | map(.id + "=" + (.default | tostring)) | join(",")')" = "store=own,docs=d" ]
  [ "$(jf "$output" '.default | tojson')" = '{"stores":{"docs":"d","register":"reg"},"notices":{"demand":["all"]}}' ]
  run dsm section show --defaults "$def" --answers '{"store": "parent"}'
  [ "$(jf "$output" '.value | tojson')" = '{"notices":{"demand":["all"]}}' ]
  # the old keyed form is no argument it takes
  run dsm section show stores
  [ "$status" -eq 64 ]
}
