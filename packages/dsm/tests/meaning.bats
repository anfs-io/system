#!/usr/bin/env bats
# The store engine asks an item's meaning of its kind's tool (anfs-akuyt, optic; padlock Q1 b): the
# kinds register's tool of the record type of id: engine runs the command its declaration names
# (type:, wim's type show --json), once per store version (cached beside the index); a
# state's category then decides what dsm's rules read as open or closed. No tool: no meaning, and
# the rules needing one are not run. The fixture is store acme's; its tool a stub wim.
# Run: bats packages/dsm/tests/meaning.bats </dev/null

load helper

item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  unset _DSM_ITEM_TYPE
  git init -q -b main "$HOME/docs"
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-one "id: acme-k3q7\ntitle: One\nkind: plan\nstate: triage\nunit_id: alpha\n" "# One\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: Two\nkind: plan\nstate: shipped\nunit_id: alpha\n" "# Two\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  # the kind's tool: a wim that answers its declared command, counting its calls
  cat > "$BATS_TEST_TMPDIR/bin/wim" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$HOME/wim.calls"
[ "$*" = "type show --json" ] || exit 64
printf '{"name":"item","states":[{"name":"triage","category":"open"},{"name":"doing","category":"active"},{"name":"shipped","category":"done"}]}\n'
SH
  chmod +x "$BATS_TEST_TMPDIR/bin/wim"
  cd "$HOME/docs"
}

@test "the kind's tool is asked its declared command, once per store version; a state's category decides" {
  [ "$(command -v wim)" = "$BATS_TEST_TMPDIR/bin/wim" ]
  run dsm validate
  # triage is open: an active item with no name is warned of; shipped is done: not
  [[ "$output" == *$'items/acme-k3q7-one.md\tname\twarn\tno name: an active item'* ]]
  [[ "$output" != *"acme-x9z2-two.md"*"no name"* ]]
  [ "$(cat "$HOME/wim.calls")" = "type show --json" ]
  # the same version: the cache's answer, no call
  run dsm validate
  [ "$(wc -l < "$HOME/wim.calls" | tr -d ' ')" -eq 1 ]
  # the store changed: asked again
  printf '\nMore.\n' >> items/acme-k3q7-one.md && git commit -qam more
  run dsm validate
  [ "$(wc -l < "$HOME/wim.calls" | tr -d ' ')" -eq 2 ]
}

@test "no tool answers: no meaning, the rule that needs one not run; the stub file answers in its place" {
  rm "$BATS_TEST_TMPDIR/bin/wim"
  run dsm validate
  [[ "$output" != *"no name"* ]]
  printf '{"states":[{"name":"triage","category":"done"},{"name":"shipped","category":"open"}]}\n' > "$BATS_TEST_TMPDIR/t.json"
  _DSM_ITEM_TYPE="$BATS_TEST_TMPDIR/t.json" run dsm validate
  [[ "$output" == *"acme-x9z2-two.md"*"no name: an active item"* ]]
  [[ "$output" != *"acme-k3q7-one.md"*"no name"* ]]
}


@test "the id grammar's one definition: dsm store show --json gives it out (id_pattern)" {
  run dsm store show --json
  [ "$status" -eq 0 ]
  p=$(jq -r '.id_pattern // .result.id_pattern' <<< "$output")
  [ "$p" = '^(([a-z][a-z0-9]{0,8}|[a-z][a-z0-9]{10,11})-[0-9a-z]{4,8}|[0-9a-z]{10})$' ]
  # an id of the engine's (thistle, anfs-mdzl4): 10 of 0-9a-z, no prefix; one given before, a
  # <prefix>-<hash>, is still an id (opaque: never read for its store)
  [[ k3j5x9q2ab =~ $p ]] && [[ acme-k3q7 =~ $p ]]
  [[ ! acme-k3 =~ $p ]] && [[ ! k3j5x9q2a =~ $p ]] && [[ ! K3J5X9Q2AB =~ $p ]]
}

@test "the store's rules, declared: each kind's place and the pattern its paths match, the grammars, a version (sagebrush Q5 d)" {
  run dsm store show --json
  [ "$status" -eq 0 ]
  r=$(jq -c '.rules // .result.rules' <<< "$output")
  [ "$(jq -r '.id_pattern' <<< "$r")" = '^(([a-z][a-z0-9]{0,8}|[a-z][a-z0-9]{10,11})-[0-9a-z]{4,8}|[0-9a-z]{10})$' ]
  [ "$(jq -r '.name_pattern' <<< "$r")" = '^[a-z]+(-[a-z]+){0,2}$' ]
  [ "$(jq -r '.id_kind' <<< "$r")" = items ]
  [[ "$(jq -r '.version' <<< "$r")" =~ ^[0-9a-f]{12}$ ]]
  # the items' kind: its place as declared (wim's package.yml), its match the place's, the id group 1
  [ "$(jq -r '.kinds[] | select(.kind == "items") | [.noun, .dir, .place, .id, (.names | join(" ")), .roles.state, .roles.unit] | join(" ")' <<< "$r")" = \
    "item items items/{id}-{slug}.md engine name state unit_id" ]
  m=$(jq -r '.kinds[] | select(.kind == "items") | .match' <<< "$r")
  [[ items/acme-k3q7-one.md =~ $m ]] && [ "${BASH_REMATCH[1]}" = acme-k3q7 ]
  [[ items/acme-k3q7.md =~ $m ]]
  [[ ! items/acme-k3q7-one.research.md =~ $m ]]
  [[ ! units/acme-k3q7-one.md =~ $m ]]
  [[ ! x/items/acme-k3q7-one.md =~ $m ]]
  u=$(jq -r '.kinds[] | select(.kind == "units") | [.place, .id, .match] | join(" ")' <<< "$r")
  # a unit's id is the engine's too; its name its name: (thistle, anfs-mdzl4)
  [ "${u% *}" = "units/{id}-{slug}.md engine" ]
  [[ units/k3j5x9q2ab-alpha.md =~ ${u##* } ]] && [ "${BASH_REMATCH[1]}" = k3j5x9q2ab ]
  [[ ! units/alpha.md =~ ${u##* } ]]
  # the same rules in store list's row and beside the index's version
  run dsm store list --json
  [ "$(jq -c '.[0].rules' <<< "$output")" = "$r" ]
  run dsm index --json
  [ "$status" -eq 0 ]
  [ "$(jq -c '.result.rules' <<< "$output")" = "$r" ]
  [ -n "$(jq -r '.result.version' <<< "$output")" ]
}

@test "the rules' version moves with a declaration; dsm reads the same place (a path's record)" {
  run dsm store show --json
  v=$(jq -r '.rules.version' <<< "$output")
  run dsm record resolve items/acme-k3q7-one.md units/alpha.md --json
  [ "$(jq -r '[.[] | .type] | join(" ")' <<< "$output")" = "items units" ]
  # wim's items placed in work/ (the register's cache, as a package's new declaration would make it)
  cache="$XDG_STATE_HOME/anfs/kinds/declared"
  grep -q 'items/{id}-{slug}.md' "$cache"
  sed -i.bak 's|items/{id}-{slug}\.md|work/{id}-{slug}.md|; s|items/\*\.md|work/*.md|' "$cache"
  mkdir -p work && git mv items/acme-k3q7-one.md work/ && git commit -qm moved
  run dsm store show --json
  [ "$(jq -r '.rules.version' <<< "$output")" != "$v" ]
  [ "$(jq -r '.rules.kinds[] | select(.kind == "items") | .place' <<< "$output")" = "work/{id}-{slug}.md" ]
  m=$(jq -r '.rules.kinds[] | select(.kind == "items") | .match' <<< "$output")
  [[ work/acme-k3q7-one.md =~ $m && ! items/acme-k3q7-one.md =~ $m ]]
  run dsm record resolve work/acme-k3q7-one.md --json
  [ "$(jq -r '.[0].type' <<< "$output")" = items ]
}

@test "the items' directory is the kind's with a meaning (type:), not the first of id: engine (a report's)" {
  # rsm's reports are of id: engine too, and come first in the register (as on a host that has
  # both: the register's order is the packages')
  : > "$XDG_STATE_HOME/anfs/kinds/declared"
  BATS_TEST_TMPDIR=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P) seed_kinds dsm rsm wim
  item acme-r2d2-three "id: acme-r2d2\ntitle: Three\nkind: plan\nstate: triage\nunit_id: alpha\nname: robot\n" "# Three\n\nAfter acme-k3q7 and [two](acme-x9z2-two.md).\n"
  git add -A && git commit -qm three
  run dsm validate
  [[ "$output" != *"xref"*"fail"* ]]
  run dsm show acme-r2d2 --json
  [ "$(jq -r '.type // .result.type' <<< "$output")" = items ]
  [ "$(jq -r '[(.refs // .result.refs)[] | .id] | sort | join(" ")' <<< "$output")" = "acme-k3q7 acme-x9z2" ]
}
