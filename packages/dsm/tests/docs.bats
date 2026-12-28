#!/usr/bin/env bats
# dsm format 2.1: a source's documents (FORMAT.md 2.9): typed by front matter or by their place,
# dsm doc list and decision list (the ADRs; the units' D<n> are wim decision list's: wim's
# decisions.bats), show <path> with both directions of every relation, a record's documents, the
# 2.1 validate rules (opt-in), doc create, doc create --attach, migrate --to 2.1, and
# .anfs/store.yml's docs: (adr: its alias). The fixture is project acme's (prefix acme).
# Run: bats packages/dsm/tests/docs.bats </dev/null

load helper

item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }
last_msg() { git log -1 --format=%B; }
last_files() { git show --name-only --format= HEAD | sort | tr '\n' ' '; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/README.md "# Docs\n"
  file docs/.anfs/store.yml "format: \"2.1\"\n"
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\nWhat alpha is.\n\n## Decisions\n\n### D1. Files, not a database\n\n*Decided 2026-12-01 by human:person.*\n\n### D2. Plain files\n\n*Decided 2026-12-10 by human:person; supersedes D1.*\n"
  file docs/units/beta.md "---\ntype: unit\nid: beta\nobjective: The second\nstate: idea\n---\n\n# Beta\n\n## Decisions (with the person, 2026-11-20)\n\n1. **Beta waits.** Not before alpha.\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\n" "# One\n\nThe rules: [the standard](../standards/files.md).\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: Two\nkind: idea\nstate: draft\nunit: beta\n"
  file docs/items/acme-k3q7-build-the-one.research.md "---\ntype: research\ndate: 2026-12-02\ndescription: \"Files win: three tools agree.\"\n---\n\n# Research: one\n"
  file docs/items/acme-k3q7-build-the-one.review.md "# Review of one\n"
  file docs/items/acme-k3q7-build-the-one.log.md "## 2026-12-15\n\nStarted.\n"
  file docs/adr/acme-001-files.md "---\ntype: adr\ntitle: Files\ndate: 2026-12-03\nstatus: superseded\n---\n\n# ADR acme-001: Files\n"
  file docs/adr/acme-002-plain-files.md "---\ntype: adr\ntitle: Plain files\ndate: 2026-12-11\nstatus: accepted\nsupersedes: [adr/acme-001-files.md]\nunit: alpha\n---\n\n# ADR acme-002: Plain files\n"
  file docs/standards/files.md "---\ntype: standard\ntitle: Files\nunit: alpha\ndecisions: [adr/acme-002-plain-files.md, units/alpha.md#d2]\nitems: [acme-k3q7]\ndescription: How files are named.\n---\n\n# Files\n\nFor developers: how files are named.\n"
  file docs/notes/idea.md "---\ntype: note\ntitle: An idea\ntags: [proposal]\n---\n\n# An idea\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
}

@test "docs: every document, typed by front matter or by its place; logs only when asked; --json's keys" {
  run dsm doc list
  [ "$status" -eq 0 ]
  [[ "$output" == *$'items/acme-k3q7-build-the-one.research.md\tresearch\t2026-12-02\t-\talpha\tResearch: one'* ]]
  # an attachment with no front matter: its part name types it, its item gives its unit
  [[ "$output" == *$'items/acme-k3q7-build-the-one.review.md\treview\t-\t-\talpha\tReview of one'* ]]
  [[ "$output" == *$'standards/files.md\tstandard\t-\t-\talpha\tFiles'* ]]
  [[ "$output" != *".log.md"* ]]
  run dsm doc list --type log
  [[ "$output" == *$'items/acme-k3q7-build-the-one.log.md\tlog'* ]]
  run dsm doc list --type review,research --json
  [ "$(jf "$output" 'length')" = 2 ]
  [ "$(jf "$output" 'map(select(.type == "research"))[0] | "\(.description) \(.attached_to) \(.attached_kind) \(.typed)"')" = "Files win: three tools agree. acme-k3q7 item true" ]
  [ "$(jf "$output" 'map(select(.type == "review"))[0].typed')" = false ]
  run dsm doc list --json
  [ "$(jf "$output" 'map(select(.path == "adr/acme-001-files.md"))[0] | "\(.superseded_by) \(.frozen)"')" = '["adr/acme-002-plain-files.md"] false' ]
  [ "$(jf "$output" 'map(select(.path == "adr/acme-002-plain-files.md"))[0] | "\(.justifies) \(.frozen)"')" = '["standards/files.md"] true' ]
  [ "$(jf "$output" 'map(select(.path == "standards/files.md"))[0] | "\(.linked_from) \(.items) \(.updated != null)"')" = '["items/acme-k3q7-build-the-one.md"] ["acme-k3q7"] true' ]
}

@test "show <path>: a document's fields and both directions of every relation; a record's documents" {
  run dsm show standards/files.md --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.kind) \(.type) \(.unit) \(.description)"')" = "document standard alpha How files are named." ]
  [ "$(jf "$output" '.decisions | join(" ")')" = "adr/acme-002-plain-files.md units/alpha.md#d2" ]
  [ "$(jf "$output" '.linked_from | join(" ")')" = "items/acme-k3q7-build-the-one.md" ]
  [[ "$(jf "$output" '.body')" == "# Files"* ]]
  run dsm show adr/acme-001-files.md
  [[ "$output" == *"Superseded by:"*"adr/acme-002-plain-files.md"* ]]
  run dsm show "$HOME/docs/adr/acme-002-plain-files.md" --json
  [ "$(jf "$output" '"\(.status) \(.frozen) \(.supersedes) \(.justifies)"')" = 'accepted true ["adr/acme-001-files.md"] ["standards/files.md"]' ]
  # an item's attachment is shown as the document it is
  run dsm show items/acme-k3q7-build-the-one.research.md --json
  [ "$(jf "$output" '"\(.kind) \(.type) \(.attached_to)"')" = "document research acme-k3q7" ]
  run dsm show acme-k3q7 --json
  [ "$(jf "$output" '.documents | map("\(.path) \(.type) \(.relation)") | sort | join(", ")')" = "items/acme-k3q7-build-the-one.research.md research attached, items/acme-k3q7-build-the-one.review.md review attached, standards/files.md standard names" ]
  # a unit's: those that name it (its items' attachments are wim show's: wim's docs.bats)
  run dsm show alpha --json
  [ "$(jf "$output" '.documents | map(.path) | sort | join(" ")')" = "adr/acme-002-plain-files.md standards/files.md" ]
  [[ "$(jf "$output" '.body')" == *"What alpha is."* ]]
  run dsm show nope/x.md
  [ "$status" -eq 1 ]
}

@test "decisions: every ADR, newest first; superseded ones said; the units' D<n> are wim's" {
  run dsm decision list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = "$(printf 'acme-002-plain-files\t2026-12-11\taccepted\talpha\tPlain files')" ]
  [ "${lines[1]}" = "$(printf 'acme-001-files\t2026-12-03\tsuperseded\t-\tFiles')" ]
  run dsm decision list --json
  [ "$(jf "$output" 'map(select(.ref == "adr/acme-002-plain-files.md"))[0] | "\(.kind) \(.supersedes) \(.justifies)"')" = 'adr ["adr/acme-001-files.md"] ["standards/files.md"]' ]
  [ "$(jf "$output" 'map(select(.ref == "adr/acme-001-files.md"))[0].superseded_by | tojson')" = '["adr/acme-002-plain-files.md"]' ]
}

@test "validate 2.1: clean; then doc-type, doc-required, enum, ref, untyped, superseded and field; a 2.0 source is not asked" {
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" == *"format 2.1, clean (4 records, 6 documents)"* ]]
  file docs/adr/acme-003-x.md "---\ntype: note\ntitle: X\n---\n\n# X\n"
  file docs/notes/bad.md "---\ntype: standard\ntitle: Bad\nstatus: final\nunit: nope\nitems: [acme-zzzz]\ndecisions: [units/alpha.md#d9]\ncolour: red\nx-mine: 1\n---\n\n# Bad\n"
  file docs/notes/odd.md "---\ntype: canon\n---\n\nNo heading.\n"
  file docs/notes/plain.md "# Plain\n"
  file docs/reports/2026-12-15T0600-weekly.md "---\ntype: report\ntitle: Weekly\ndate: 2026-12-15\nwindow: {to: {at: x}}\nscores: {coverage: 1}\n---\n\n# Weekly\n"
  file docs/releases/acme-0.2.0.md "---\ntype: release\ntitle: acme 0.2.0\ndate: 2026-12-15\nversion: 0.2.0\nsteps: []\n---\n\n# acme 0.2.0\n"
  file docs/context/2026-12-15T0600-acme.md "---\ntype: context\ntitle: Context of acme\ndate: 2026-12-15\nspace: acme\ndigest: sha256:x\nfacts: {store: {open: 1}}\n---\n\n# Context: acme\n"
  file docs/context/plain.md "# Plain\n"
  file docs/items/acme-k3q7-build-the-one.findings.md "---\ntype: research\nstatus: draft\n---\n\n# F\n"
  sed -i.bak 's/^status: superseded$/status: superseded/; s/^supersedes: .*$//' adr/acme-002-plain-files.md && rm -f adr/*.bak
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'adr/acme-003-x.md\tdoc-type\tfail\ttype: note in adr/'* ]]
  [[ "$output" == *$'notes/bad.md\tdoc-type\tfail\ttype: standard outside standards/'* ]]
  [[ "$output" == *$'notes/odd.md\tdoc-type\twarn\ttype: canon is none'* ]]
  [[ "$output" == *$'notes/odd.md\tdoc-required\twarn\tno title and no # heading'* ]]
  [[ "$output" == *$'items/acme-k3q7-build-the-one.findings.md\tdoc-type\twarn\ttype: research, and its part name says findings'* ]]
  [[ "$output" == *$'items/acme-k3q7-build-the-one.findings.md\tdoc-required\twarn\tno date'* ]]
  [[ "$output" == *$'items/acme-k3q7-build-the-one.findings.md\tenum\twarn\tstatus: a research has none'* ]]
  [[ "$output" == *$'notes/bad.md\tenum\tfail\tstatus: final is not one of draft stable deprecated'* ]]
  [[ "$output" == *$'notes/bad.md\tref\tfail\tunit: nope is no unit'* ]]
  [[ "$output" == *$'notes/bad.md\tref\tfail\titems: acme-zzzz is no item'* ]]
  [[ "$output" == *$'notes/bad.md\tref\tfail\tdecisions: units/alpha.md#d9'* ]]
  [[ "$output" == *$'notes/bad.md\tfield\twarn\tunknown field: colour'* ]]
  [[ "$output" != *"x-mine"* ]]
  # a report's and a release's fields are the tool's that wrote it (2.9.2): not unknown here
  [[ "$output" != *"reports/"*"unknown field"* ]]
  [[ "$output" != *"releases/"* ]]
  [[ "$output" != *"context/2026"* ]]
  [[ "$output" == *$'context/plain.md\tuntyped\twarn'* ]]
  [[ "$output" == *$'notes/plain.md\tuntyped\twarn'* ]]
  [[ "$output" == *$'adr/acme-001-files.md\tsuperseded\twarn\tstatus: superseded, and no document'* ]]
  # a store's own type and its words (store.yml docs:)
  printf 'docs:\n  types: [canon]\n  status: {canon: [ground-truth, draft]}\n' >> .anfs/store.yml
  run dsm validate
  [[ "$output" != *"type: canon is none"* ]]
  # 2.0: none of it
  sed -i.bak 's/^format: "2.1"$/format: "2"/' .anfs/store.yml && rm -f .anfs/store.yml.bak
  run dsm validate --json
  [ "$(jf "$output" 'map(select(.rule | test("^doc-|untyped|superseded"))) | length')" = 0 ]
}

@test "validate 2.1: an accepted ADR's body changed after the source declared 2.1 is frozen" {
  run dsm validate
  [ "$status" -eq 0 ]
  printf '\nA later thought.\n' >> adr/acme-002-plain-files.md
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" == *$'adr/acme-002-plain-files.md\tfrozen\twarn'* ]]
  # its status may change: not an edit of its body
  git checkout -q adr/acme-002-plain-files.md
  sed -i.bak 's/^status: accepted$/status: deprecated/' adr/acme-002-plain-files.md && rm -f adr/*.bak
  run dsm validate
  [[ "$output" != *frozen* ]]
}

@test "new doc: an ADR numbered past the highest, status proposed; a standard at standards/; the project's pattern" {
  export _DSM_NOW=1797264000 TZ=UTC
  run dsm doc create --type adr "Sessions are leases"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "~/docs/adr/acme-003-sessions-are-leases.md" ]
  [ "$(sed -n 1,6p adr/acme-003-sessions-are-leases.md)" = "$(printf -- '---\ntype: adr\ntitle: "Sessions are leases"\ndate: 2026-12-14\nstatus: proposed\n---')" ]
  grep -q '^## Decision Outcome$' adr/acme-003-sessions-are-leases.md
  run dsm doc create --type standard --unit alpha --items acme-k3q7 --description "How ids are made." "Ids"
  [ "${lines[0]}" = "~/docs/standards/ids.md" ]
  grep -q '^status: draft$' standards/ids.md && grep -q '^unit: alpha$' standards/ids.md && grep -q '^items: \[acme-k3q7\]$' standards/ids.md
  run dsm doc create --type report "x"
  [ "$status" -eq 64 ]
  run dsm doc create --type standard --unit nope "y"
  [ "$status" -eq 1 ]
  # a project whose ADRs are published under their own names (docs.adr, adr: its alias)
  printf 'docs:\n  adr: {dir: adrs, pattern: "[0-9][0-9][0-9][0-9]-*.md"}\n' >> .anfs/store.yml
  mkdir adrs && printf '# 8\n' > adrs/0008-sessions.md
  run dsm doc create --type adr "Next one"
  [ "${lines[0]}" = "~/docs/adrs/0009-next-one.md" ]
  run dsm validate --json
  [ "$(jf "$output" 'map(select(.file == "adrs/0008-sessions.md" and .rule == "untyped")) | length')" = 1 ]
}

@test "doc create --attach: a typed attachment of a record, its front matter (type, date, description)" {
  export _DSM_NOW=1797264000 TZ=UTC
  run dsm doc create --attach review acme-x9z2 "Two holds up: one gap."
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "~/docs/items/acme-x9z2-two.review.md" ]
  [ "$(sed -n 1,5p items/acme-x9z2-two.review.md)" = "$(printf -- '---\ntype: review\ndate: 2026-12-14\ndescription: "Two holds up: one gap."\n---')" ]
  run dsm doc create --attach review acme-x9z2
  [ "$status" -eq 73 ]
  run dsm doc create --attach log acme-x9z2
  [ "$status" -eq 64 ]
  run dsm doc create --attach research acme-nope
  [ "$status" -eq 1 ]
  run dsm validate
  [ "$status" -eq 0 ]
}

@test "doc create --attach: -n writes nothing; --from the document given, its front matter merged; --replace; --commit; a document's options refused" {
  export _DSM_NOW=1797264000 TZ=UTC
  f=items/acme-x9z2-two.research.md
  # -n: where it would write, nothing written; the checks made (an item, a type)
  run dsm doc create -n --json --attach research acme-x9z2 "Files win."
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.result | "\(.id) \(.path) \(.type) \(.exists)"')" = "acme-x9z2 $HOME/docs/$f research false" ]
  [ ! -e "$f" ]
  run dsm doc create -n --attach research acme-x9z2
  [ "$status" -eq 0 ] && [ "${lines[0]}" = "~/docs/$f" ] && [[ "$output" == *"would write it"* ]]
  [ ! -e "$f" ]
  run dsm doc create -n --attach research acme-nope
  [ "$status" -eq 1 ]
  # --from: the document given, its type, date and the description added to its own front matter
  printf -- '---\ntitle: "Research: two"\n---\n\n# Research: two\n\nThree tools agree.\n' > "$BATS_TEST_TMPDIR/r.md"
  run dsm doc create --attach research acme-x9z2 "Files win." --from "$BATS_TEST_TMPDIR/r.md"
  [ "$status" -eq 0 ] && [ "${lines[0]}" = "~/docs/$f" ]
  [ "$(cat "$f")" = "$(printf -- '---\ntype: research\ntitle: "Research: two"\ndescription: "Files win."\ndate: 2026-12-14\n---\n\n# Research: two\n\nThree tools agree.')" ]
  # there: 73, also -n's; --replace writes over it, -n --replace says so
  run dsm doc create --attach research acme-x9z2 --from "$BATS_TEST_TMPDIR/r.md"
  [ "$status" -eq 73 ]
  run dsm doc create -n --attach research acme-x9z2 --from "$BATS_TEST_TMPDIR/r.md"
  [ "$status" -eq 73 ]
  run dsm doc create -n --json --attach research acme-x9z2 --replace
  [ "$status" -eq 0 ] && [ "$(jf "$output" .result.exists)" = true ]
  # no front matter: one made; one with a description and one given: 64; stdin
  run dsm doc create --attach research acme-x9z2 --replace --from - <<< $'# Again\n\nNew.\n'
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .title, .date]' "$f")" = '["research","Again","2026-12-14"]' ]
  grep -q '^New\.$' "$f"
  run dsm doc create --attach research acme-x9z2 --replace "Given." --from - <<< $'---\ndescription: Its own.\n---\n\n# A\n'
  [ "$status" -eq 64 ]
  run dsm doc create --attach research acme-x9z2 --replace --from - <<< $'---\ntype: review\n---\n\n# A\n'
  [ "$status" -eq 64 ]
  grep -q '^New\.$' "$f"
  # --replace is --from's; a document's own options are not an attachment's
  run dsm doc create --attach research acme-x9z2 --replace
  [ "$status" -eq 64 ]
  for o in "--type note" "--name x.md" "--unit alpha" "--items acme-k3q7"; do
    run dsm doc create --attach review acme-x9z2 $o --from "$BATS_TEST_TMPDIR/r.md"
    [ "$status" -eq 64 ]
  done
  [ ! -e items/acme-x9z2-two.review.md ]
  # --commit: committed, Dsm-Item: its id, --trailer's after; -m its subject
  run dsm doc create --json --attach review acme-x9z2 --description "Holds up." --commit -m "review: two" --trailer "Refs: x" --from - <<< $'# Review: two\n'
  [ "$status" -eq 0 ] && [ -n "$(jf "$output" .result.commit)" ]
  [ "$(last_files)" = "items/acme-x9z2-two.review.md " ]
  [ "$(last_msg)" = "$(printf 'review: two\n\nDsm-Item: acme-x9z2\nRefs: x')" ]
  [ "$(yq --front-matter=extract '.description' items/acme-x9z2-two.review.md)" = "Holds up." ]
  run dsm doc create --attach findings acme-x9z2 -m "x"
  [ "$status" -eq 64 ]
  run dsm validate
  [ "$status" -eq 0 ]
}

@test "migrate --to 2.1: front matter in place, ADRs from their lines, legacy status mapped; --move with links; idempotent" {
  file docs/README.md "# Docs\n"
  file docs/.anfs/store.yml "format: \"2\"\n"
  file docs/adr/acme-003-old.md "# ADR acme-003: Old style\n\n**Status:** Accepted\n**Date:** 2026-11-02\n**Deciders:** Ann, Bob\n\n## Context\n\nOld.\n"
  file docs/notes/eval.md "---\nobjective: Decide on X\nstatus: in progress (half)\n---\n\n# X: an evaluation (2026-10-04)\n\nBody.\n"
  file docs/notes/rules.md "# Rules\n\nFor developers.\n"
  file docs/notes/rules/part.md "# A part of rules, untyped\n"
  file docs/items/acme-x9z2-two.critique.md "---\nstatus: review\n---\n\n# Critique\n\nWritten 2026-12-05.\n"
  file docs/notes/links.md "---\ntype: note\n---\n\n# Links\n\nSee [rules](rules.md) and \`notes/rules.md\`.\n"
  git add -A && git commit -qm more
  run dsm migrate --to 2.1 -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"adr/acme-003-old.md"*"would write"*"type adr, title, date 2026-11-02, status accepted, decision-makers"* ]]
  [ -z "$(git status --porcelain)" ]
  run dsm migrate --to 2.1 --commit --trailer "Dsm-Item: acme-k3q7"
  [ "$status" -eq 0 ]
  [ -z "$(git status --porcelain)" ]
  git log -1 --format=%B | grep -q '^Dsm-Item: acme-k3q7$'
  [ "$(sed -n 1,8p adr/acme-003-old.md)" = "$(printf -- '---\ntype: adr\ntitle: "ADR acme-003: Old style"\ndate: 2026-11-02\nstatus: accepted\ndecision-makers: ["Ann, Bob"]\n---\n')" ]
  grep -q '^\*\*Status:\*\* Accepted$' adr/acme-003-old.md
  [ "$(sed -n 1,6p notes/eval.md)" = "$(printf -- '---\ntype: note\ntitle: "X: an evaluation (2026-10-04)"\nstatus: draft\ndescription: Decide on X\n---')" ]
  [ "$(sed -n 1,5p items/acme-x9z2-two.critique.md)" = "$(printf -- '---\ntype: review\ndate: 2026-12-05\n---\n')" ]
  head -1 notes/rules/part.md | grep -q '^# A part'
  grep -q '^format: "2.1"$' .anfs/store.yml
  run dsm validate
  [ "$status" -eq 0 ]
  # a note retyped a standard moves to standards/ with --move, links to it rewritten
  sed -i.bak 's/^type: note$/type: standard/' notes/rules.md && rm -f notes/*.bak && git commit -qam "rules: a standard"
  run dsm migrate --to 2.1 --move --commit
  [ "$status" -eq 0 ]
  [ -f standards/rules.md ] && [ ! -f notes/rules.md ]
  grep -q '\[rules\](../standards/rules.md)' notes/links.md
  grep -q '`standards/rules.md`' notes/links.md
  [ -z "$(git status --porcelain)" ]
  run dsm migrate --to 2.1
  [[ "$output" == *"every document has its front matter"* ]]
}

@test "ui links: ANFS_DSM_UI_URL set, doc create and --attach print the record's page; show --url; --json url; unset, none" {
  mkdir -p "$HOME/.config/anfs/tools/dsm" && ln -s "$PKG/home/.config/anfs/tools/dsm/dsm.env" "$HOME/.config/anfs/tools/dsm/dsm.env"
  run dsm show acme-k3q7 --url
  [ "$status" -eq 69 ] && [[ "$output" == *"ANFS_DSM_UI_URL is empty"* ]]
  run dsm show acme-k3q7 --json
  [ "$(jf "$output" .url)" = null ]
  run dsm doc create --type note "No link"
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
  [ "$output" = "https://ui.example.ts.net/acme/units/alpha$q" ]
  run dsm show notes/idea.md --url
  [ "$output" = "https://ui.example.ts.net/acme/docs/notes/idea.md$q" ]
  run dsm show items/acme-k3q7-build-the-one.research.md --url
  [ "$output" = "https://ui.example.ts.net/acme/docs/items/acme-k3q7-build-the-one.research.md$q" ]
  run dsm show acme-k3q7 --json
  [ "$(jf "$output" .url)" = "https://ui.example.ts.net/acme/items/acme-k3q7$q" ]
  run dsm show acme-k3q7
  [[ "$output" == *"URL: https://ui.example.ts.net/acme/items/acme-k3q7$q"* ]]
  run dsm list --json
  [ "$(jf "$output" '.[] | select(.id == "acme-x9z2") | .url')" = "https://ui.example.ts.net/acme/items/acme-x9z2$q" ]
  run dsm doc list --json
  [ "$(jf "$output" '.[] | select(.path == "standards/files.md") | .url')" = "https://ui.example.ts.net/acme/docs/standards/files.md$q" ]
  run dsm list --json
  [ "$(jf "$output" '.[] | select(.id == "beta") | .url')" = "https://ui.example.ts.net/acme/units/beta$q" ]
  # doc create, --attach: the path, then the link; --json: url
  run dsm doc create --type note "A linked note"
  [ "${lines[0]}" = "~/docs/notes/a-linked-note.md" ] && [ "${lines[1]}" = "https://ui.example.ts.net/acme/docs/notes/a-linked-note.md$q" ]
  run dsm doc create --type guide "A guide" --json
  [ "$(jf "$output" .result.url)" = "https://ui.example.ts.net/acme/docs/guides/a-guide.md$q" ]
  run dsm doc create --attach review acme-x9z2 "Holds up."
  [ "${lines[1]}" = "https://ui.example.ts.net/acme/docs/items/acme-x9z2-two.review.md$q" ]
  # the environment wins; empty: no link
  ANFS_DSM_UI_URL= run dsm doc create --type note "Quiet"
  [ "${#lines[@]}" -eq 2 ] && [[ "${lines[1]}" == next:* ]]
}
