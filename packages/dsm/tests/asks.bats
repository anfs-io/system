#!/usr/bin/env bats
# What the store engine asks of the kinds' tool besides the meaning and the rows (anfs-l2a6f,
# island): the units' decisions (decisions:, wim's list --kind decision --json), whether a ref
# records/<unit>.md#d<n> is one, and the items with their states (list:, wim's list --json), the
# glossary's vocabulary reading the open ones. dsm parses neither. Each once per store version,
# only when needed; no tool: a unit decision's ref is its file's, and every item is read. The
# fixture is store acme's; its tool a stub wim whose answers differ from the files on purpose.
# Run: bats packages/dsm/tests/asks.bats </dev/null

load helper

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/store.yml "format: \"5\"\n"
  # D1 and D2 in the file; the tool knows D1 only: its answer, not the file, decides
  file docs/records/u000000001-alpha.md "---\ntype: unit\nid: u000000001\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Decisions\n\n### D1. One\n\n*Decided 2026-12-01 by human:p.*\n\n### D2. Two\n\n*Decided 2026-12-02 by human:p.*\n"
  # the file says ready, the tool done: not read; the file says done, the tool draft: read
  item acme-k3q7-one "id: acme-k3q7\ntitle: One\nkind: plan\nstate: ready\nunit_id: u000000001\nname: robin\n" "# One\n\nThe resource hub.\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: Two\nkind: plan\nstate: done\nunit_id: u000000001\n" "# Two\n\nThe resource hub.\n"
  file docs/GLOSSARY.md "---\ntype: document\nkind: glossary\ntitle: Glossary\n---\n\n# Glossary\n\nFor developers.\n\n## The store\n\n### Help\n\nThe documentation.\n\n- Avoid: resource hub\n"
  file docs/records/std0000001-files.md "---\ntype: document\nkind: standard\nid: std0000001\ntitle: Files\nunit_id: u000000001\ndecision_ids: [records/u000000001-alpha.md#d1]\n---\n\n# Files\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cat > "$BATS_TEST_TMPDIR/bin/wim" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$HOME/wim.calls"
case "$*" in
  "list --kind decision --json") printf '[{"ref":"records/u000000001-alpha.md#d1","id":"D1"}]\n' ;;
  "list --json") printf '[{"id":"acme-k3q7","state":"done"},{"id":"acme-x9z2","state":"draft"}]\n' ;;
  *) exit 64 ;;
esac
SH
  chmod +x "$BATS_TEST_TMPDIR/bin/wim"
  kinds_tool wim items list=list,--json
  kinds_tool wim units decisions=list,--kind,decision,--json
  cd "$HOME/docs"
}

@test "a unit decision's ref: the units' tool's answer decides, once per store version; an item's state for the vocabulary: the items' tool's" {
  [ "$(command -v wim)" = "$BATS_TEST_TMPDIR/bin/wim" ]
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" != *"decision_ids"* ]]
  # the tool's draft item read, its done one not (whatever their files say)
  [[ "$output" == *$'records/acme-x9z2-two.md\tvocabulary\twarn\tresource hub'* ]]
  [[ "$output" != *"acme-k3q7-one.md"*vocabulary* ]]
  [ "$(sort "$HOME/wim.calls" | tr '\n' ,)" = "list --json,list --kind decision --json," ]
  # the same version: the cache's answers; a ref the tool does not give (D2 is in the file): a fail
  run dsm validate
  [ "$(wc -l < "$HOME/wim.calls")" -eq 2 ]
  sed -i.bak 's|records/u000000001-alpha.md#d1|records/u000000001-alpha.md#D2|' records/std0000001-files.md && rm -f records/std0000001-files.md.bak
  git add -A && git commit -qm d2
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'records/std0000001-files.md\tref\tfail\tdecision_ids: records/u000000001-alpha.md#D2 is no ADR or unit decision'* ]]
  [ "$(wc -l < "$HOME/wim.calls")" -eq 4 ]
}

@test "no ref a unit decision's: the units' tool not asked; no tool: a unit decision's ref is its file's, every item read; the stub files answer in their place" {
  sed -i.bak '/^decision_ids:/d' records/std0000001-files.md && rm -f records/std0000001-files.md.bak
  git add -A && git commit -qm none
  run dsm validate
  [ "$(cat "$HOME/wim.calls")" = "list --json" ]
  rm "$BATS_TEST_TMPDIR/bin/wim"
  ! command -v wim
  printf -- '---\ntype: document\nkind: standard\ntitle: Files\nunit_id: u000000001\ndecision_ids: [records/u000000001-alpha.md#d2, records/u000000001-alpha.md#d9]\n---\n\n# Files\n' > records/std0000001-files.md
  git add -A && git commit -qm refs
  run dsm validate
  # the file is there: either ref holds; both items read
  [[ "$output" != *"decision_ids"* ]]
  [[ "$output" == *$'records/acme-k3q7-one.md\tvocabulary'* && "$output" == *$'records/acme-x9z2-two.md\tvocabulary'* ]]
  printf '[{"ref":"records/u000000001-alpha.md#d2"}]\n' > "$BATS_TEST_TMPDIR/decisions.json"
  printf '[{"id":"acme-k3q7","state":"ready"},{"id":"acme-x9z2","state":"dropped"}]\n' > "$BATS_TEST_TMPDIR/items.json"
  _DSM_DECISIONS="$BATS_TEST_TMPDIR/decisions.json" _DSM_ITEMS="$BATS_TEST_TMPDIR/items.json" run dsm validate
  [[ "$output" == *"decision_ids: records/u000000001-alpha.md#d9 is no ADR or unit decision"* ]]
  [[ "$output" != *"records/u000000001-alpha.md#d2 is no"* ]]
  [[ "$output" == *$'records/acme-k3q7-one.md\tvocabulary'* && "$output" != *$'records/acme-x9z2-two.md\tvocabulary'* ]]
}
