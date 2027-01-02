#!/usr/bin/env bats
# The commands other tools call instead of touching the store's files (anfs-860hm: one tool keeps
# each kind): store show --path (the store a file is in), doc create --from (rsm's, vrm's and cxm's
# documents written whole), doc create -n (where it would write: a tool's document's path before
# it is written), doc list --front-matter (each document's whole: cxm's contexts), store show with no
# store (the current directory's), store path (a store by its name or a space; cd's: core's
# cd.bats), and git history ls (core's git group, dsm's own: a window's commits, their trailers
# read: rsm's evidence; items, several; a Dsm-Item: above a blank line, and --trailer:
# anfs-860hm, anfs-0iq1y), git history show and git check commit-msg, and section (wsm create's:
# the dsm: block of a new space.yml, anfs-98gdy). The items' commands (create, log, list --at,
# needs_at) are wim's: its commands.bats.
# The fixture: project acme, its source ~/docs, its code ~/code.
# Run: bats packages/dsm/tests/commands.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/records/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\ncreated_at: 2026-12-01\n" "# One\n\n## Spec\n\nIt.\n\n**Needs the person:** a key.\n"
  item acme-r3p0-a-report "id: acme-r3p0\ntitle: A report\nkind: bug\nstate: ready\ncreated_at: 2026-12-01\n" "# A report\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  git add -A && git commit -qm init
}

last_msg() { git log -1 --format=%B; }
# rec <name>: the record of records/ named <name> (its file <id>-<name>: FORMAT.md 1)
rec() { local f; for f in records/*-"$1"; do [ -e "$f" ] && { printf '%s' "$f"; return 0; }; done; return 1; }
last_files() { git show --name-only --format= HEAD | sort | tr '\n' ' '; }

@test "store show --path: the store a file is in, a file not made yet too; none: exit 68 (no store)" {
  run dsm store show --path "$HOME/docs/BACKLOG.md" --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.store + " " + .source.path')" = "acme $HOME/docs" ]
  run dsm store show --path "$HOME/docs/notes/new/not-yet.md" --json
  [ "$(jf "$output" .store)" = acme ]
  cd "$HOME"
  run dsm store show --path "$HOME/code/README.md" --json
  [ "$status" -eq 68 ]
  run dsm store show --path "$HOME/elsewhere/x.md"
  [ "$status" -eq 68 ]
  run dsm store show acme --path "$HOME/docs/x.md"
  [ "$status" -eq 64 ]
}

@test "doc create --from: a tool's document whole, at its type's home by --name; checked; --replace; --commit; show --front-matter reads it back" {
  doc=$'---\ntitle: acme 1.0\ndescription: "acme 1.0: 2 parts"\nrelease: acme\nversion: "1.0"\nparts: [{part: a, repo: acme/a, tag: v1.0, commit: abc}]\ntag: v1.0\nwindow: {to: {at: "2026-12-15T00:00:00+00:00"}}\ngate: {passed: true, blocking: 0, minor: 0}\nsteps: []\nfrozen_at: "2026-12-15T00:00:00+00:00"\nrecorded_at: "2026-12-15T00:00:00+00:00"\n---\n\n# acme 1.0\n\nFrozen.\n'
  # what Quire's release requires, missing: refused, naming it
  nl=$'\n'
  run dsm document create --kind release --name acme-1.0.md --from - <<< "${doc/tag: v1.0$nl/}"
  [ "$status" -eq 65 ]
  [[ "$output" == *"no tag (a release"* ]]
  run dsm document create --json --kind release --name acme-1.0.md --from - <<< "$doc"
  [ "$status" -eq 0 ]
  [[ "$(jf "$output" .result.path)" =~ ^$HOME/docs/records/([0-9a-z]{10})-acme-1-0\.md$ ]]
  rid="${BASH_REMATCH[1]}" f="records/${BASH_REMATCH[1]}-acme-1-0.md"
  # type: document and its kind first, its id and name, the date (a dated kind's) added; the rest as written
  [ "$(cat "$f")" = "$(printf -- '---\ntype: document\nkind: release\nid: %s\ntitle: acme 1.0\ndescription: "acme 1.0: 2 parts"\nrelease: acme\nversion: "1.0"\nparts: [{part: a, repo: acme/a, tag: v1.0, commit: abc}]\ntag: v1.0\nwindow: {to: {at: "2026-12-15T00:00:00+00:00"}}\ngate: {passed: true, blocking: 0, minor: 0}\nsteps: []\nfrozen_at: "2026-12-15T00:00:00+00:00"\nrecorded_at: "2026-12-15T00:00:00+00:00"\ncreated_at: "2026-12-15T00:00:00+00:00"\n---\n\n# acme 1.0\n\nFrozen.' "$rid")" ]
  [ "$(dsm show "$f" --json | jq -r '.type + " " + .kind + " " + .title')" = "document release acme 1.0" ]
  # read back whole, its own keys nested (show --front-matter: a document's only)
  [ "$(dsm show "$f" --front-matter | jq -c '[.version, .parts]')" = '["1.0",[{"part":"a","repo":"acme/a","tag":"v1.0","commit":"abc"}]]' ]
  run dsm show acme-k3q7 --front-matter
  [ "$status" -eq 64 ]
  # there already: refused; --replace writes over it; --commit commits it with its trailers
  run dsm document create --kind release --name acme-1.0.md --from - <<< "$doc"
  [ "$status" -eq 73 ]
  run dsm document create --json --kind release --name acme-1.0.md --replace --commit -m "release: acme 1.0" --trailer "Dsm-Item: acme-k3q7" --from - <<< "${doc/Frozen./Frozen again.}"
  [ "$status" -eq 0 ]
  [ -n "$(jf "$output" .result.commit)" ]
  grep -q 'Frozen again' "$f"
  [ "$(last_files)" = "$f " ]
  [ "$(last_msg)" = "$(printf 'release: acme 1.0\n\nDsm-Item: acme-k3q7')" ]
  # a person's kind: Quire's fields only; the kind: must be --kind's, the type: document (Quire 2's
  # type: <kind> refused); YAML; a name, not a path
  run dsm document create --kind note --from - <<< $'---\ntitle: N\nversion: 1\n---\n\n# N\n'
  [ "$status" -eq 65 ]
  [[ "$output" == *"version: kind note has none"* ]]
  run dsm document create --kind note --from - <<< $'---\ntype: document\nkind: adr\ntitle: N\n---\n'
  [ "$status" -eq 64 ]
  run dsm document create --kind note --from - <<< $'---\ntype: note\ntitle: N\n---\n'
  [ "$status" -eq 65 ]
  [[ "$output" == *"type: note is Quire 2's"* ]]
  run dsm document create --json --kind note --name n2.md --from - <<< $'---\ntype: document\ntitle: N2\n---\n'
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind]' "$(rec n2.md)")" = '["document","note"]' ]
  run dsm document create --kind context --from - <<< $'---\ntitle: [unclosed\n---\n'
  [ "$status" -eq 65 ]
  run dsm document create --kind context --name ../x.md --from - <<< $'# R\n'
  [ "$status" -eq 64 ]
  # no front matter: one made from its heading (a context: dated)
  run dsm document create --json --kind context --name r.md --from - <<< $'# The weekly\n\nText.\n'
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind, .title, .created_at]' "$(rec r.md)")" = '["document","context","The weekly","2026-12-15T00:00:00+00:00"]' ]
  # Quire 3's shape (type: document, its kind --kind's: a context): read as its kind
  run dsm document create --kind context --name q.md --from - <<< $'---\ntype: document\nkind: context\ntitle: Q\n---\n\n# Q\n'
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind]' "$(rec q.md)")" = '["document","context"]' ]
  [ "$(dsm document list --kind context --json | jq -r '[.[].path] | sort | join(" ")')" = "$(printf '%s\n' "$(rec q.md)" "$(rec r.md)" | sort | paste -sd ' ' -)" ]
  run dsm document create --kind context --name k.md --from - <<< $'---\ntype: document\nkind: release\ntitle: K\n---\n'
  [ "$status" -eq 64 ]
  [[ "$output" == *"its kind: is release, not --kind's context"* ]]
  # a report is a document of kind report (anfs/report's; no record kind of its own: beret)
  run dsm document create --json --kind report --name rep.md --from - <<< $'# R\n'
  [ "$status" -eq 0 ]
  [ "$(dsm document list --kind report --json | jq -r '.[].path')" = "$(rec rep.md)" ]
  # without --from a tool's type is not made
  run dsm document create --kind release 'x'
  [ "$status" -eq 64 ]
  run dsm validate
  [ "$status" -eq 0 ]
}

@test "doc create --from and doc list: Quire 3's document (type: document, kind: <kind>) is a document of its kind" {
  doc=$'---\ntype: document\nkind: release\ntitle: acme 1.0\ncreated_at: "2026-12-15T00:00:00+00:00"\nrelease: acme\nversion: "1.0"\ntag: v1.0\nwindow: {to: {at: "2026-12-15T00:00:00+00:00"}}\nparts: []\ngate: {passed: true, blocking: 0, minor: 0}\nsteps: []\nfrozen_at: "2026-12-15T00:00:00+00:00"\nrecorded_at: "2026-12-15T00:00:00+00:00"\n---\n\n# acme 1.0\n'
  run dsm document create --json --kind release --name acme-1.0.md --from - <<< "$doc"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  f=$(rec acme-1-0.md)
  # written as given: its type and kind kept
  [ "$(yq --front-matter=extract -r '"\(.type) \(.kind)"' "$f")" = "document release" ]
  [ "$(dsm document list --kind release --json | jq -r '.[] | "\(.path) \(.kind)"')" = "$f release" ]
  [ "$(dsm show "$f" --json | jq -r '.type + " " + .kind')" = "document release" ]
  # a kind that is not --kind's: refused
  run dsm document create --kind release --name b.md --from - <<< "${doc/kind: release/kind: context}"
  [ "$status" -eq 64 ]
  [[ "$output" == *"its kind: is context, not --kind's release"* ]]
  run dsm validate
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" != *"$f"* ]] || { echo "$output"; false; }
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
  run dsm document create -n --json --kind context --name weekly.md
  [ "$status" -eq 0 ]
  [[ "$(jf "$output" '.result | "\(.path) \(.kind) \(.exists)"')" =~ ^$HOME/docs/records/[0-9a-z]{10}-weekly\.md\ context\ false$ ]]
  ! rec weekly.md
  run dsm document create -n --kind note 'A note'
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^~/docs/records/[0-9a-z]{10}-a-note\.md$ ]]
  ! rec a-note.md
  dsm document create --kind context --name weekly.md --from - <<< $'# W\n' >/dev/null
  # there: 73 as the write is, unless --replace (exists true); with --from the document is checked
  run dsm document create -n --kind context --name weekly.md
  [ "$status" -eq 73 ]
  run dsm document create -n --json --kind context --name weekly.md --replace
  [ "$status" -eq 0 ]
  [ "$(jf "$output" .result.exists)" = true ]
  run dsm document create -n --kind note --from - <<< $'---\ntitle: N\nversion: 1\n---\n'
  [ "$status" -eq 65 ]
  run dsm document create -n --kind context
  [ "$status" -eq 64 ]
  w=$(rec weekly.md)
  [ "$(cat "$w")" = "$(printf -- '---\ntype: document\nkind: context\nid: %s\ntitle: "W"\ncreated_at: "2026-12-15T00:00:00+00:00"\n---\n\n# W' "$(basename "$w" | cut -c1-10)")" ]
  # its grant is the command's: a write (cli.sh has no read-if); the reads the report skills make are reads
  [ "$(dsm __grant document create -n --kind context --name x.md | tr '\0' ' ')" = "write document create " ]
  for c in "document list --front-matter" "list --at HEAD" "store show" "git history list acme-k3q7"; do
    [ "$(dsm __grant $c | tr '\0' ' ')" = "read $(sed -E 's/ (-|acme-).*//' <<< "$c") " ]
  done
}

@test "doc --front-matter: each document's front matter whole in fields, nested keys too; none: {}; without it null" {
  dsm document create --kind context --name r1.md --from - <<< $'---\ntitle: R1\nentry: weekly\nwindow: {to: {at: "2026-12-15T06:00:00+08:00"}}\n---\n\n# R1\n' >/dev/null
  dsm document create --kind context --name r2.md --from - <<< $'# R2\n' >/dev/null
  file docs/records/acme-k3q7-build-the-one.review.md "# Review\n"
  run dsm document list --kind context --front-matter --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | [.path, .fields.entry, .fields.window.to.at, .fields.title]] | sort | map(join(" ")) | join(",")')" = \
    "$(printf '%s weekly 2026-12-15T06:00:00+08:00 R1\n%s   R2\n' "$(rec r1.md)" "$(rec r2.md)" | sort | paste -sd , -)" ]
  run dsm document list --front-matter --json
  [ "$(jf "$output" '.[] | select(.path == "records/acme-k3q7-build-the-one.review.md") | .fields | tojson')" = '{}' ]
  run dsm document list --json
  [ "$(jf "$output" '[.[].fields] | unique | tojson')" = '[null]' ]
}

@test "store show with no store: the current directory's, its files or a repo of its; none here: 68 (no store)" {
  run dsm store show --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.store + " " + .source.path')" = "acme $HOME/docs" ]
  cd "$HOME/code"
  [ "$(dsm store show --json | jq -r .store)" = acme ]
  cd "$HOME"
  run dsm store show
  [ "$status" -eq 68 ]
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
  [[ "$stderr" == *"no document store here"* ]]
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
  [ "$status" -eq 69 ]
  [[ "$stderr" == *'dsm store cd needs the shell function: open a new shell (zsh: zsrc), or: cd "$(dsm store path acme)"'* ]]
}

@test "git history ls ITEM: several, comma-separated; the trailered commits only" {
  GIT_COMMITTER_DATE="@1799000000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'one\n\nDsm-Item: acme-k3q7')"
  GIT_COMMITTER_DATE="@1799100000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'two\n\ndsm-item: acme-r3p0')"
  GIT_COMMITTER_DATE="@1799200000 +0000" git -C "$HOME/code" commit -q --allow-empty -m "names acme-k3q7, no trailer"
  run dsm git history ls --json acme-k3q7,acme-r3p0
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
  # the records' commits read them so (what wim's progress counts)
  [ "$(dsm list --keys git --json | jq -r '.[] | select(.id == "acme-k3q7") | .git.commits | map(.subject) | join(",")')" = split ]
  [ "$(dsm list --keys git --json | jq -r '.[] | select(.id == "acme-r3p0") | .git.commits | map(.subject) | join(",")')" = block ]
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
  printf '\nmore\n' >> records/acme-k3q7-build-the-one.md
  git add records && git commit -q -m "$(printf 'k3q7\n\nDsm-Item: acme-k3q7')"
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
  [ "$(yq -r '.meta.section.schema' "$BATS_TEST_DIRNAME/../package.yml")" = section.schema.yml ]
  [ "$(yq -r '.title' "$BATS_TEST_DIRNAME/../section.schema.yml")" = "the space's document store, its register, the notices it takes" ]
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
