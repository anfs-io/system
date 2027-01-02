#!/usr/bin/env bats
# wim's reading of the documents: a unit's documents (those naming it, and its items'
# attachments), and dsm document list --kind decision, the units' decisions (### D<n>., and a numbered list under
# ## Decisions), newest first, a superseded one said; the ADRs are dsm decision list's. The fixture
# is dsm's docs.bats's: project acme's.
# Run: bats packages/dsm/tests/item-docs.bats </dev/null

load helper

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/README.md "# Docs\n"
  file docs/store.yml "format: \"5\"\n"
  file docs/records/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\nWhat alpha is.\n\n## Decisions\n\n### D1. Files, not a database\n\n*Decided 2026-12-01 by human:person.*\n\n### D2. Plain files\n\n*Decided 2026-12-10 by human:person; supersedes D1.*\n"
  file docs/records/beta.md "---\ntype: document\nkind: unit\nid: beta\nobjective: The second\nstate: idea\n---\n\n# Beta\n\n## Decisions (with the person, 2026-11-20)\n\n1. **Beta waits.** Not before alpha.\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\n" "# One\n\nThe rules: [the standard](../records/std0000001-files.md).\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: Two\nkind: idea\nstate: draft\nunit_id: beta\n"
  file docs/records/acme-k3q7-build-the-one.research.md "---\ntype: document\nkind: research\ncreated_at: \"2026-12-02T00:00:00+00:00\"\ndescription: \"Files win: three tools agree.\"\n---\n\n# Research: one\n"
  file docs/records/acme-k3q7-build-the-one.review.md "# Review of one\n"
  file docs/records/acme-k3q7-build-the-one.log.md "## 2026-12-15\n\nStarted.\n"
  file docs/records/adr0000001-acme-001-files.md "---\ntype: document\nkind: adr\nid: adr0000001\ntitle: Files\ncreated_at: \"2026-12-03T00:00:00+00:00\"\nstatus: superseded\n---\n\n# ADR acme-001: Files\n"
  file docs/records/adr0000002-acme-002-plain-files.md "---\ntype: document\nkind: adr\nid: adr0000002\ntitle: Plain files\ncreated_at: \"2026-12-11T00:00:00+00:00\"\nstatus: accepted\nsuperseded_ids: [records/adr0000001-acme-001-files.md]\nunit_id: alpha\n---\n\n# ADR acme-002: Plain files\n"
  file docs/records/std0000001-files.md "---\ntype: document\nkind: standard\nid: std0000001\ntitle: Files\nunit_id: alpha\ndecision_ids: [records/adr0000002-acme-002-plain-files.md, records/alpha.md#d2]\nitem_ids: [acme-k3q7]\ndescription: How files are named.\n---\n\n# Files\n\nFor developers: how files are named.\n"
  file docs/records/note000001-idea.md "---\ntype: document\nkind: note\nid: note000001\ntitle: An idea\ntags: [proposal]\n---\n\n# An idea\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
  dsm document render >/dev/null
  git -C "$HOME/docs" commit -qam sync
}

@test "list --kind decision: every unit's D<n> (and a numbered list's), newest first; superseded ones said; dsm asks it of a ref" {
  run dsm document list --kind decision
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$(printf 'D2\t2026-12-10\taccepted\talpha\tPlain files')" ]
  [ "${lines[1]}" = "$(printf 'D1\t2026-12-01\tsuperseded\talpha\tFiles, not a database')" ]
  [ "${lines[2]}" = "$(printf 'D1\t2026-11-20\taccepted\tbeta\tBeta waits')" ]
  [ "${#lines[@]}" -eq 3 ]
  run dsm document list --kind decision --json
  [ "$(jf "$output" 'map(select(.ref == "records/alpha.md#d2"))[0] | "\(.kind) \(.supersedes) \(.line)"')" = 'decision ["records/alpha.md#d1"] 19' ]
  [ "$(jf "$output" 'map(select(.ref == "records/alpha.md#d1"))[0].superseded_by | tojson')" = '["records/alpha.md#d2"]' ]
  # dsm parses no unit's decisions: it asks wim (the units' decisions:, anfs-l2a6f) whether a
  # document's ref is one
  run dsm validate
  [[ "$output" != *"decision_ids"* ]]
  sed -i.bak 's|records/alpha.md#d2|records/alpha.md#d7|' records/std0000001-files.md && rm -f records/std0000001-files.md.bak
  git commit -qam d7
  run dsm validate
  [[ "$output" == *$'records/std0000001-files.md\tref\tfail\tdecision_ids: records/alpha.md#d7 is no ADR or unit decision'* ]]
}

@test "show: a unit's documents, those naming it and its items' attachments; an item's" {
  run dsm item show alpha --json
  [ "$(jf "$output" '.documents | map("\(.path) \(.relation)") | sort | join(", ")')" = "records/acme-k3q7-build-the-one.research.md item, records/acme-k3q7-build-the-one.review.md item, records/adr0000002-acme-002-plain-files.md unit, records/std0000001-files.md unit" ]
  run dsm item show acme-k3q7 --json
  [ "$(jf "$output" '.documents | map("\(.path) \(.kind) \(.relation)") | sort | join(", ")')" = "records/acme-k3q7-build-the-one.research.md research attached, records/acme-k3q7-build-the-one.review.md review attached, records/std0000001-files.md standard names" ]
}
