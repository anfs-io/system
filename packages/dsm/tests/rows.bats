#!/usr/bin/env bats
# The store engine parses no feature catalog (anfs-1vgw0, bangle; FORMAT.md 2.7): what a trailer's
# <unit>#<slug> counts for it asks the units' tool by their declaration (rows:, wim's list --kind feature
# --json), once per store version (cached beside the index) and only when a ref is a row's. No
# tool: a row's slug counts as itself. The fixture is store acme's; its tool a stub wim.
# Run: bats packages/dsm/tests/rows.bats </dev/null

load helper

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }
code_commit() { git -C "$HOME/code" commit -q --allow-empty -m "$(printf '%s\n\nDsm-Item: %s' "$1" "$2")"; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  repo code
  # the catalog as a person writes it: dsm reads none of it; the stub's answer is the rows
  file docs/records/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Features\n\n| P | Feature | Item |\n|---|---|---|\n| P1 | Login | acme-k3q7 |\n| P2 | Search | |\n"
  item acme-k3q7-one "id: acme-k3q7\ntitle: One\nkind: plan\nstate: ready\nunit_id: alpha\nname: robin\n" "# One\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  code_commit "by the item" acme-k3q7
  code_commit "by its row" "alpha#login"
  code_commit "by a row with no item" "alpha#search"
  code_commit "by no row" "alpha#gone"
  # the units' tool: a wim that answers its declared command, counting its calls
  cat > "$BATS_TEST_TMPDIR/bin/wim" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$HOME/wim.calls"
[ "$*" = "list --kind feature --json" ] || exit 64
printf '[{"item_id":"acme-k3q7","unit_id":"alpha","slug":"alpha#login"},{"item_id":"","unit_id":"alpha","slug":"alpha#search"}]\n'
SH
  chmod +x "$BATS_TEST_TMPDIR/bin/wim"
  kinds_tool wim units rows=list,--kind,feature,--json
  cd "$HOME/docs"
}

items_by_subject() { jf "$1" '[.[] | select(.repository == "code") | "\(.subject):\(.items | join("+"))"] | sort | join(",")'; }

@test "a row's ref: its item, asked of the units' tool once per store version; a row with no item, its slug; no row, none" {
  [ "$(command -v wim)" = "$BATS_TEST_TMPDIR/bin/wim" ]
  run dsm git history ls --json
  [ "$status" -eq 0 ]
  [ "$(items_by_subject "$output")" = "by a row with no item:alpha#search,by its row:acme-k3q7,by no row:,by the item:acme-k3q7,init:" ]
  [ "$(cat "$HOME/wim.calls")" = "list --kind feature --json" ]
  # the item's commits are its row's too; a row is found as its item
  run dsm git history ls --json acme-k3q7
  [ "$(jf "$output" 'map(select(.repository == "code") | .subject) | sort | join(",")')" = "by its row,by the item" ]
  run dsm git history ls --json alpha#login
  [ "$(jf "$output" 'map(select(.repository == "code") | .subject) | sort | join(",")')" = "by its row,by the item" ]
  # the same version: the cache's answer, no call; a new one: asked again
  run dsm git history ls --json
  [ "$(wc -l < "$HOME/wim.calls")" -eq 1 ]
  printf '\n' >> records/alpha.md && git add -A && git commit -qm "the catalog changed"
  run dsm git history ls --json
  [ "$(wc -l < "$HOME/wim.calls")" -eq 2 ]
}

@test "no ref a row's (validate, show): the units' tool not asked; no tool: a row's slug counts as itself; the stub file answers in its place" {
  rm -f "$HOME/wim.calls"
  run dsm validate
  run dsm show acme-k3q7
  [ "$status" -eq 0 ]
  [ ! -f "$HOME/wim.calls" ]
  rm "$BATS_TEST_TMPDIR/bin/wim"
  ! command -v wim
  run dsm git history ls --json
  [ "$(items_by_subject "$output")" = "by a row with no item:alpha#search,by its row:alpha#login,by no row:alpha#gone,by the item:acme-k3q7,init:" ]
  printf '[{"item_id":"acme-k3q7","slug":"alpha#login"}]\n' > "$BATS_TEST_TMPDIR/rows.json"
  _DSM_ROWS="$BATS_TEST_TMPDIR/rows.json" run dsm git history ls --json
  [ "$(items_by_subject "$output")" = "by a row with no item:,by its row:acme-k3q7,by no row:,by the item:acme-k3q7,init:" ]
}
