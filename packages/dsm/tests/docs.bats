#!/usr/bin/env bats
# dsm format 2.1: a source's documents (FORMAT.md 2.9): typed by front matter or by their place,
# dsm document list and decision list (the ADRs; the units' D<n> are wim list --kind decision's: wim's
# decisions.bats), show <path> with both directions of every relation, a record's documents, the
# 2.1 validate rules (opt-in), doc create, doc create --attach, migrate --to 2.1, and
# store.yml's docs: (adr: its alias). The fixture is project acme's (prefix acme).
# Run: bats packages/dsm/tests/docs.bats </dev/null

load helper

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }
last_msg() { git log -1 --format=%B; }
last_files() { git show --name-only --format= HEAD | sort | tr '\n' ' '; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/README.md "# Docs\n"
  file docs/store.yml "format: \"5\"\n"
  file docs/records/u000000001-alpha.md "---\ntype: unit\nid: u000000001\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\nWhat alpha is.\n\n## Decisions\n\n### D1. Files, not a database\n\n*Decided 2026-12-01 by human:person.*\n\n### D2. Plain files\n\n*Decided 2026-12-10 by human:person; supersedes D1.*\n"
  file docs/records/u000000002-beta.md "---\ntype: unit\nid: u000000002\nname: beta\nobjective: The second\nstate: idea\n---\n\n# Beta\n\n## Decisions (with the person, 2026-11-20)\n\n1. **Beta waits.** Not before alpha.\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: u000000001\nname: falcon\n" "# One\n\nThe rules: [the standard](../records/std0000001-files.md).\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: Two\nkind: idea\nstate: draft\nunit_id: u000000002\nname: heron\n"
  file docs/records/acme-k3q7-build-the-one.research.md "---\ntype: document\nkind: research\ncreated_at: \"2026-12-02T00:00:00+00:00\"\ndescription: \"Files win: three tools agree.\"\n---\n\n# Research: one\n"
  file docs/records/acme-k3q7-build-the-one.review.md "# Review of one\n"
  file docs/records/acme-k3q7-build-the-one.log.md "## 2026-12-15\n\nStarted.\n"
  file docs/records/adr0000001-acme-001-files.md "---\ntype: document\nkind: adr\nid: adr0000001\ntitle: Files\ncreated_at: \"2026-12-03T00:00:00+00:00\"\nstatus: superseded\n---\n\n# ADR acme-001: Files\n"
  file docs/records/adr0000002-acme-002-plain-files.md "---\ntype: document\nkind: adr\nid: adr0000002\ntitle: Plain files\ncreated_at: \"2026-12-11T00:00:00+00:00\"\nstatus: accepted\nsuperseded_ids: [records/adr0000001-acme-001-files.md]\nunit_id: u000000001\n---\n\n# ADR acme-002: Plain files\n"
  file docs/records/std0000001-files.md "---\ntype: document\nkind: standard\nid: std0000001\ntitle: Files\nunit_id: u000000001\ndecision_ids: [records/adr0000002-acme-002-plain-files.md, records/u000000001-alpha.md#d2]\nitem_ids: [acme-k3q7]\ndescription: How files are named.\n---\n\n# Files\n\nFor developers: how files are named.\n"
  file docs/records/note000001-idea.md "---\ntype: document\nkind: note\nid: note000001\ntitle: An idea\ntags: [proposal]\n---\n\n# An idea\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  # the units' decisions, as their tool answers (dsm reads none itself)
  wim_stub
  cd "$HOME/docs"
}

@test "docs: every document, typed by front matter or by its place; logs only when asked; --json's keys" {
  run dsm document list
  [ "$status" -eq 0 ]
  [[ "$output" == *$'records/acme-k3q7-build-the-one.research.md\tresearch\t2026-12-02\t-\tu000000001\tResearch: one'* ]]
  # an attachment with no front matter: its part name types it, its item gives its unit
  [[ "$output" == *$'records/acme-k3q7-build-the-one.review.md\treview\t-\t-\tu000000001\tReview of one'* ]]
  [[ "$output" == *$'records/std0000001-files.md\tstandard\t-\t-\tu000000001\tFiles'* ]]
  [[ "$output" != *".log.md"* ]]
  run dsm document list --kind log
  [[ "$output" == *$'records/acme-k3q7-build-the-one.log.md\tlog'* ]]
  run dsm document list --kind review,research --json
  [ "$(jf "$output" 'length')" = 2 ]
  [ "$(jf "$output" 'map(select(.kind == "research"))[0] | "\(.description) \(.attached_to) \(.attached_kind) \(.typed)"')" = "Files win: three tools agree. acme-k3q7 item true" ]
  [ "$(jf "$output" 'map(select(.kind == "review"))[0].typed')" = false ]
  run dsm document list --json
  [ "$(jf "$output" 'map(select(.path == "records/adr0000001-acme-001-files.md"))[0] | "\(.superseded_by) \(.frozen)"')" = '["records/adr0000002-acme-002-plain-files.md"] false' ]
  [ "$(jf "$output" 'map(select(.path == "records/adr0000002-acme-002-plain-files.md"))[0] | "\(.justifies) \(.frozen)"')" = '["records/std0000001-files.md"] true' ]
  [ "$(jf "$output" 'map(select(.path == "records/std0000001-files.md"))[0] | "\(.linked_from) \(.item_ids) \(.updated != null)"')" = '["records/acme-k3q7-build-the-one.md"] ["acme-k3q7"] true' ]
}

@test "show <path>: a document's fields and both directions of every relation; a record's documents" {
  run dsm show records/std0000001-files.md --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.type) \(.kind) \(.unit_id) \(.description)"')" = "document standard u000000001 How files are named." ]
  [ "$(jf "$output" '.decision_ids | join(" ")')" = "records/adr0000002-acme-002-plain-files.md records/u000000001-alpha.md#d2" ]
  [ "$(jf "$output" '.linked_from | join(" ")')" = "records/acme-k3q7-build-the-one.md" ]
  [[ "$(jf "$output" '.body')" == "# Files"* ]]
  run dsm show records/adr0000001-acme-001-files.md
  [[ "$output" == *"Superseded by:"*"records/adr0000002-acme-002-plain-files.md"* ]]
  run dsm show "$HOME/docs/records/adr0000002-acme-002-plain-files.md" --json
  [ "$(jf "$output" '"\(.status) \(.frozen) \(.superseded_ids) \(.justifies)"')" = 'accepted true ["records/adr0000001-acme-001-files.md"] ["records/std0000001-files.md"]' ]
  # an item's attachment is shown as the document it is
  run dsm show records/acme-k3q7-build-the-one.research.md --json
  [ "$(jf "$output" '"\(.type) \(.kind) \(.attached_to)"')" = "document research acme-k3q7" ]
  run dsm show acme-k3q7 --json
  [ "$(jf "$output" '.documents | map("\(.path) \(.kind) \(.relation)") | sort | join(", ")')" = "records/acme-k3q7-build-the-one.research.md research attached, records/acme-k3q7-build-the-one.review.md review attached, records/std0000001-files.md standard names" ]
  # a unit's: those that name it (its items' attachments are wim show's: wim's docs.bats)
  run dsm show alpha --json
  [ "$(jf "$output" '.documents | map(.path) | sort | join(" ")')" = "records/adr0000002-acme-002-plain-files.md records/std0000001-files.md" ]
  [[ "$(jf "$output" '.body')" == *"What alpha is."* ]]
  run dsm show nope/x.md
  [ "$status" -eq 66 ]
}

@test "decisions: every ADR, newest first; superseded ones said; the units' D<n> are wim's" {
  run dsm decision list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = "$(printf 'acme-002-plain-files\t2026-12-11\taccepted\tu000000001\tPlain files')" ]
  [ "${lines[1]}" = "$(printf 'acme-001-files\t2026-12-03\tsuperseded\t-\tFiles')" ]
  run dsm decision list --json
  [ "$(jf "$output" 'map(select(.ref == "records/adr0000002-acme-002-plain-files.md"))[0] | "\(.kind) \(.supersedes) \(.justifies)"')" = 'adr ["records/adr0000001-acme-001-files.md"] ["records/std0000001-files.md"]' ]
  [ "$(jf "$output" 'map(select(.ref == "records/adr0000001-acme-001-files.md"))[0].superseded_by | tojson')" = '["records/adr0000002-acme-002-plain-files.md"]' ]
}

@test "validate: clean; then doc-type, doc-required, enum, ref, untyped, superseded and field" {
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" == *"format 5, clean (4 records, 6 documents)"* ]]
  file docs/records/adr0000003-acme-003-x.md "---\ntype: document\nkind: note\nid: adr0000003\ntitle: X\n---\n\n# X\n"
  file docs/records/note000005-bad.md "---\ntype: document\nkind: standard\nid: note000005\ntitle: Bad\nstatus: final\nunit_id: nope\nitem_ids: [acme-zzzz]\ndecision_ids: [records/u000000001-alpha.md#d9]\ncolour: red\nx-mine: 1\n---\n\n# Bad\n"
  file docs/records/note000004-odd.md "---\ntype: document\nkind: canon\nid: note000004\n---\n\nNo heading.\n"
  file docs/records/note000003-old.md "---\ntype: note\ntitle: Old\n---\n\n# Old\n"
  file docs/notes/plain.md "# Plain\n"
  file docs/releases/acme-0.2.0.md "---\ntype: document\nkind: release\ntitle: acme 0.2.0\ncreated_at: \"2026-12-15T00:00:00+00:00\"\nrelease: acme\nversion: 0.2.0\ntag: v0.2.0\nwindow: {to: {at: \"2026-12-15T00:00:00+00:00\"}}\nparts: []\ngate: {passed: true, blocking: 0, minor: 0}\nsteps: []\nfrozen_at: \"2026-12-15T00:00:00+00:00\"\nrecorded_at: \"2026-12-15T00:00:00+00:00\"\n---\n\n# acme 0.2.0\n"
  file docs/context/2026-12-15T0600-acme.md "---\ntype: document\nkind: context\ntitle: Context of acme\ncreated_at: \"2026-12-15T00:00:00+00:00\"\nspace: acme\ndigest: sha256:x\nfacts: {store: {open: 1}}\n---\n\n# Context: acme\n"
  file docs/records/ctx0000001-plain.md "# Plain\n"
  file docs/records/acme-k3q7-build-the-one.findings.md "---\ntype: document\nkind: research\nstatus: draft\n---\n\n# F\n"
  sed -i.bak 's/^status: superseded$/status: superseded/; s/^superseded_ids: .*$//' records/adr0000002-acme-002-plain-files.md && rm -f adr/*.bak
  run dsm validate
  [ "$status" -eq 1 ]
  # a typed document outside records/ (FORMAT.md 1)
  [[ "$output" == *$'releases/acme-0.2.0.md\tdoc-type\tfail\ttype: document outside records/'* ]]
  # the schemas' rules, by reflection: the kind (one of the store's schemas' kinds, in their order), the fields its kind requires, has and their values
  [[ "$output" == *$'records/note000004-odd.md\tdoc-type\tfail\tkind: canon is not one of '* ]]
  [[ "$output" == *$'records/note000004-odd.md\tdoc-required\twarn\tno title and no # heading'* ]]
  [[ "$output" == *$'records/acme-k3q7-build-the-one.findings.md\tdoc-type\twarn\tkind: research, and its part name says findings'* ]]
  [[ "$output" == *$'records/acme-k3q7-build-the-one.findings.md\tdoc-required\tfail\tno created_at'* ]]
  [[ "$output" == *$'records/acme-k3q7-build-the-one.findings.md\tfield\twarn\tstatus: kind research has none'* ]]
  [[ "$output" == *$'records/note000005-bad.md\tenum\tfail\tstatus: one of draft, stable, deprecated'* ]]
  # written before Quire 3: read as its kind, a warning
  # (a store at 3.2 or later: an error, its documents moved)
  [[ "$output" == *$'records/note000003-old.md\tdoc-type\tfail\ttype: note is Quire 2\'s: a document is type: document, kind: note'* ]]
  [[ "$output" == *$'records/note000005-bad.md\tref\tfail\tunit_id: nope is no unit'* ]]
  [[ "$output" == *$'records/note000005-bad.md\tref\tfail\titem_ids: acme-zzzz is no item'* ]]
  [[ "$output" == *$'records/note000005-bad.md\tref\tfail\tdecision_ids: records/u000000001-alpha.md#d9'* ]]
  [[ "$output" == *$'records/note000005-bad.md\tfield\tfail\tunknown field: colour'* ]]
  [[ "$output" != *"x-mine"* ]]
  # a release's and a context's fields are the tool's that wrote it (2.9.2): not unknown here
  [[ "$output" != *$'releases/acme-0.2.0.md\tfield\tfail\tunknown field'* ]]
  [[ "$output" != *$'context/2026-12-15T0600-acme.md\tfield\tfail\tunknown field'* ]]
  [[ "$output" == *$'records/ctx0000001-plain.md\tuntyped\twarn'* ]]
  # an untyped file outside records/ is the project's own (FORMAT.md 1)
  [[ "$output" != *$'notes/plain.md\tuntyped'* ]]
  [[ "$output" == *$'records/adr0000001-acme-001-files.md\tsuperseded\twarn\tstatus: superseded, and no document'* ]]
  # a store's own type and its words (store.yml docs:)
  printf 'docs:\n  types: [canon]\n  status: {canon: [ground-truth, draft]}\n' >> store.yml
  run dsm validate
  [[ "$output" != *"kind: canon is not one of"* ]]
}

@test "validate: an accepted ADR's body changed after it was accepted is frozen" {
  run dsm validate
  [ "$status" -eq 0 ]
  printf '\nA later thought.\n' >> records/adr0000002-acme-002-plain-files.md
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" == *$'records/adr0000002-acme-002-plain-files.md\tfrozen\twarn'* ]]
  # its status may change: not an edit of its body
  git checkout -q records/adr0000002-acme-002-plain-files.md
  sed -i.bak 's/^status: accepted$/status: deprecated/' records/adr0000002-acme-002-plain-files.md && rm -f adr/*.bak
  run dsm validate
  [[ "$output" != *frozen* ]]
}

@test "new doc: an ADR numbered past the highest, status proposed; a standard at standards/; the project's pattern" {
  export _DSM_NOW=1797264000 TZ=UTC
  run dsm document create --kind adr "Sessions are leases"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^~/docs/records/([0-9a-z]{10})-acme-003-sessions-are-leases\.md$ ]]
  a="records/${BASH_REMATCH[1]}-acme-003-sessions-are-leases.md"
  # its id the store engine's, its name its title's words (thistle, anfs-mdzl4); an ADR's number
  # in its file's name after its id (FORMAT.md 1)
  grep -Eq "^id: ${BASH_REMATCH[1]}$" "$a"
  [ "$(sed -n 1,9p "$a" | grep -v '^id: ')" = "$(printf -- '---\ntype: document\nkind: adr\nname: sessions-are-leases\ntitle: "Sessions are leases"\ncreated_at: "2026-12-14T16:00:00+00:00"\nstatus: proposed\n---')" ]
  grep -q '^## Decision Outcome$' "$a"
  run dsm document create --kind standard --unit alpha --items acme-k3q7 --description "How ids are made." "Ids"
  # a standard's file is {id}-{slug}
  [[ "${lines[0]}" =~ ^~/docs/records/[0-9a-z]{10}-ids\.md$ ]]
  f="${lines[0]#\~/docs/}"
  grep -q '^status: draft$' "$f" && grep -q '^unit_id: alpha$' "$f" && grep -q '^item_ids: \[acme-k3q7\]$' "$f"
  run dsm document create --kind context "x"
  [ "$status" -eq 64 ]
  run dsm document create --kind standard --unit nope "y"
  [ "$status" -eq 1 ]
  # a project whose ADRs are numbered by their own pattern (docs.adr's): in records/ too
  printf 'docs:\n  adr: {pattern: "[0-9][0-9][0-9][0-9]-*.md"}\n' >> store.yml
  printf -- '---\ntype: document\nkind: adr\nid: adr0000008\ntitle: 8\nstatus: accepted\ncreated_at: "2026-12-01T00:00:00+00:00"\n---\n\n# 8\n' > records/adr0000008-0008-sessions.md
  run dsm document create --kind adr "Next one"
  [[ "${lines[0]}" =~ ^~/docs/records/[0-9a-z]{10}-0009-next-one\.md$ ]]
}

@test "new doc: an ADR's number from the ADRs alone, their file names else their titles; never a note's dated name (9d7df4ea)" {
  # another kind's file names are no ADR numbers: a note's dated name, one whose name is <prefix>-NNN
  printf -- '---\ntype: document\nkind: note\nid: note000002\ntitle: Feedback\n---\n\n# Feedback\n' > records/note000002-acme-2026-12-16-feedback.md
  git add -A && git commit -qm note
  run dsm document create -n --kind adr "Leases"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^~/docs/records/[0-9a-z]{10}-acme-003-leases\.md$ ]]
  # a project's pattern (docs.adr's), its ADRs' numbers in their titles only (dsm migrate --to 4
  # left them out of their files' names), a note's name dated: the next after the titles
  printf 'docs:\n  adr: {pattern: "[0-9][0-9][0-9][0-9]-*.md"}\n' >> store.yml
  rm records/adr000000*.md
  printf -- '---\ntype: document\nkind: adr\nid: adr0000003\ntitle: "ADR 0003: Tenancy"\nstatus: accepted\ncreated_at: "2026-12-01T00:00:00+00:00"\n---\n\n# ADR 0003: Tenancy\n' > records/adr0000003-tenancy.md
  printf -- '---\ntype: document\nkind: adr\nid: adr0000008\ntitle: Engines\nstatus: accepted\ncreated_at: "2026-12-02T00:00:00+00:00"\n---\n\n# ADR 0008: Engines\n' > records/adr0000008-engines.md
  printf -- '---\ntype: document\nkind: note\nid: note000003\ntitle: Feedback\n---\n\n# Feedback\n' > records/note000003-2026-10-24-feedback.md
  git add -A && git commit -qm adrs
  run dsm document create -n --kind adr "x"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^~/docs/records/[0-9a-z]{10}-0009-x\.md$ ]]
  # no ADR: the first
  rm records/adr000000*.md && git add -A && git commit -qm none
  run dsm document create -n --kind adr "x"
  [[ "${lines[0]}" =~ ^~/docs/records/[0-9a-z]{10}-0001-x\.md$ ]]
}

@test "doc create --attach: a typed attachment of a record, its front matter (type, date, description)" {
  export _DSM_NOW=1797264000 TZ=UTC
  run dsm document create --attach review acme-x9z2 "Two holds up: one gap."
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "~/docs/records/acme-x9z2-two.review.md" ]
  [ "$(sed -n 1,6p records/acme-x9z2-two.review.md)" = "$(printf -- '---\ntype: document\nkind: review\ncreated_at: "2026-12-14T16:00:00+00:00"\ndescription: "Two holds up: one gap."\n---')" ]
  run dsm document create --attach review acme-x9z2
  [ "$status" -eq 73 ]
  run dsm document create --attach log acme-x9z2
  [ "$status" -eq 64 ]
  run dsm document create --attach research acme-nope
  [ "$status" -eq 1 ]
  run dsm validate
  [ "$status" -eq 0 ]
}

@test "doc create --attach: -n writes nothing; --from the document given, its front matter merged; --replace; --commit; a document's options refused" {
  export _DSM_NOW=1797264000 TZ=UTC
  f=records/acme-x9z2-two.research.md
  # -n: where it would write, nothing written; the checks made (an item, a type)
  run dsm document create -n --json --attach research acme-x9z2 "Files win."
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.result | "\(.id) \(.path) \(.kind) \(.exists)"')" = "acme-x9z2 $HOME/docs/$f research false" ]
  [ ! -e "$f" ]
  run dsm document create -n --attach research acme-x9z2
  [ "$status" -eq 0 ] && [ "${lines[0]}" = "~/docs/$f" ] && [[ "$output" == *"would write it"* ]]
  [ ! -e "$f" ]
  run dsm document create -n --attach research acme-nope
  [ "$status" -eq 1 ]
  # --from: the document given, its type, date and the description added to its own front matter
  printf -- '---\ntitle: "Research: two"\n---\n\n# Research: two\n\nThree tools agree.\n' > "$BATS_TEST_TMPDIR/r.md"
  run dsm document create --attach research acme-x9z2 "Files win." --from "$BATS_TEST_TMPDIR/r.md"
  [ "$status" -eq 0 ] && [ "${lines[0]}" = "~/docs/$f" ]
  [ "$(cat "$f")" = "$(printf -- '---\ntype: document\nkind: research\ntitle: "Research: two"\ndescription: "Files win."\ncreated_at: "2026-12-14T16:00:00+00:00"\n---\n\n# Research: two\n\nThree tools agree.')" ]
  # there: 73, also -n's; --replace writes over it, -n --replace says so
  run dsm document create --attach research acme-x9z2 --from "$BATS_TEST_TMPDIR/r.md"
  [ "$status" -eq 73 ]
  run dsm document create -n --attach research acme-x9z2 --from "$BATS_TEST_TMPDIR/r.md"
  [ "$status" -eq 73 ]
  run dsm document create -n --json --attach research acme-x9z2 --replace
  [ "$status" -eq 0 ] && [ "$(jf "$output" .result.exists)" = true ]
  # no front matter: one made; one with a description and one given: 64; stdin
  run dsm document create --attach research acme-x9z2 --replace --from - <<< $'# Again\n\nNew.\n'
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind, .title, .created_at]' "$f")" = '["document","research","Again","2026-12-14T16:00:00+00:00"]' ]
  grep -q '^New\.$' "$f"
  run dsm document create --attach research acme-x9z2 --replace "Given." --from - <<< $'---\ndescription: Its own.\n---\n\n# A\n'
  [ "$status" -eq 64 ]
  run dsm document create --attach research acme-x9z2 --replace --from - <<< $'---\ntype: document\nkind: review\n---\n\n# A\n'
  [ "$status" -eq 64 ]
  grep -q '^New\.$' "$f"
  # --replace is --from's; a document's own options are not an attachment's
  run dsm document create --attach research acme-x9z2 --replace
  [ "$status" -eq 64 ]
  for o in "--type note" "--name x.md" "--unit alpha" "--items acme-k3q7"; do
    run dsm document create --attach review acme-x9z2 $o --from "$BATS_TEST_TMPDIR/r.md"
    [ "$status" -eq 64 ]
  done
  [ ! -e records/acme-x9z2-two.review.md ]
  # --commit: committed, Dsm-Item: its id, --trailer's after; -m its subject
  run dsm document create --json --attach review acme-x9z2 --description "Holds up." --commit -m "review: two" --trailer "Refs: x" --from - <<< $'# Review: two\n'
  [ "$status" -eq 0 ] && [ -n "$(jf "$output" .result.commit)" ]
  [ "$(last_files)" = "records/acme-x9z2-two.review.md " ]
  [ "$(last_msg)" = "$(printf 'review: two\n\nDsm-Item: acme-x9z2\nRefs: x')" ]
  [ "$(yq --front-matter=extract '.description' records/acme-x9z2-two.review.md)" = "Holds up." ]
  run dsm document create --attach findings acme-x9z2 -m "x"
  [ "$status" -eq 64 ]
  run dsm validate
  [ "$status" -eq 0 ]
}

@test "ui links: ANFS_DSM_UI_URL set, doc create and --attach print the record's page; show --url; --json url; unset, none" {
  mkdir -p "$HOME/.config/anfs/tools/dsm" && ln -s "$PKG/home/.config/anfs/tools/dsm/dsm.env" "$HOME/.config/anfs/tools/dsm/dsm.env"
  run dsm show acme-k3q7 --url
  [ "$status" -eq 69 ] && [[ "$output" == *"ANFS_DSM_UI_URL is empty"* ]]
  run dsm show acme-k3q7 --json
  [ "$(jf "$output" .url)" = null ]
  run dsm document create --kind note "No link"
  [ "${#lines[@]}" -eq 2 ] && [[ "${lines[1]}" == next:* ]]
  run dsm config set ANFS_DSM_UI_URL=https://ui.example.ts.net/
  [ "$status" -eq 0 ]
  # a store is a wsm repository (its space's dsm.stores.docs), the docs store of space acme: its pages
  # are at the space's path (anfs-r569a), with no ?repo= (the ui knows the store from the path)
  [ "$(dsm store list --json | jq -r '.[0].source_id + " " + .[0].space')" = "acme/docs acme" ]
  local q=""
  run dsm show acme-k3q7 --url
  [ "$status" -eq 0 ] && [ "$output" = "https://ui.example.ts.net/acme/items/acme-k3q7$q" ]
  run dsm show alpha --url
  [ "$output" = "https://ui.example.ts.net/acme/units/u000000001$q" ]
  run dsm show records/note000001-idea.md --url
  [ "$output" = "https://ui.example.ts.net/acme/docs/records/note000001-idea.md$q" ]
  run dsm show records/acme-k3q7-build-the-one.research.md --url
  [ "$output" = "https://ui.example.ts.net/acme/docs/records/acme-k3q7-build-the-one.research.md$q" ]
  run dsm show acme-k3q7 --json
  [ "$(jf "$output" .url)" = "https://ui.example.ts.net/acme/items/acme-k3q7$q" ]
  run dsm show acme-k3q7
  [[ "$output" == *"URL: https://ui.example.ts.net/acme/items/acme-k3q7$q"* ]]
  run dsm list --json
  [ "$(jf "$output" '.[] | select(.id == "acme-x9z2") | .url')" = "https://ui.example.ts.net/acme/items/acme-x9z2$q" ]
  run dsm document list --json
  [ "$(jf "$output" '.[] | select(.path == "records/std0000001-files.md") | .url')" = "https://ui.example.ts.net/acme/docs/records/std0000001-files.md$q" ]
  run dsm list --json
  [ "$(jf "$output" '.[] | select(.id == "u000000002") | .url')" = "https://ui.example.ts.net/acme/units/u000000002$q" ]
  # doc create, --attach: the path, then the link; --json: url
  run dsm document create --kind note "A linked note"
  [[ "${lines[0]}" =~ ^~/docs/records/([0-9a-z]{10})-a-linked-note\.md$ ]] && [ "${lines[1]}" = "https://ui.example.ts.net/acme/docs/records/${BASH_REMATCH[1]}-a-linked-note.md$q" ]
  run dsm document create --kind guide "A guide" --json
  [[ "$(jf "$output" .result.url)" =~ ^https://ui\.example\.ts\.net/acme/docs/records/[0-9a-z]{10}-a-guide\.md ]]
  run dsm document create --attach review acme-x9z2 "Holds up."
  [ "${lines[1]}" = "https://ui.example.ts.net/acme/docs/records/acme-x9z2-two.review.md$q" ]
  # the environment wins; empty: no link
  ANFS_DSM_UI_URL= run dsm document create --kind note "Quiet"
  [ "${#lines[@]}" -eq 2 ] && [[ "${lines[1]}" == next:* ]]
}
