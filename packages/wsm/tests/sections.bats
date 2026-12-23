#!/usr/bin/env bats
# wsm new and the space-sections contract (lib/anfs/sections.sh, anfs-01amm): every tool that
# declares a section of space.yml gives its part; -i asks (a terminal: the answers piped in with
# ANFS_TEST_TERMINAL=1), without it each takes the cascade's default or its own; wsm merges,
# validates and writes once, silent but for what comes next (-v: which tool wrote what);
# conflicts are refused with nothing written. wsm sections is the read the ui's wizard calls.
# Fixture contributors and a stub ppm (anfs/tests/sections.bash); the kernel's own contributors
# (dsm, psm, wsm, agm) in the last tests, from this checkout.
# Run: bats packages/wsm/tests/sections.bats

load ../../anfs/tests/not
load ../../anfs/tests/sections
load helper

bats_require_minimum_version 1.5.0

setup() {
  wsm_setup
  unset ANFS_TEST_TERMINAL ANFS_TEST_GUM ANFS_JSON ANFS_COMMIT
  sections_setup
  mksource acme >/dev/null
  space_def acme <<<'repositories: []'
  mkdir -p "$HOME/.config/anfs/organizations"
  SRC="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  # stores: its own docs store or the parent's; tags: a multi, its own default [base]
  contributor docsy stores null \
    '[{"id":"store","type":"select","prompt":"Its docs store","default":"parent","choices":[{"value":"parent"},{"value":"own"}]},{"id":"docs","prompt":"Its repository","default":"docs","when":{"store":"own"}}]' \
    'if $a.store == "own" then {"docs": $a.docs} else $d end'
  contributor taggy tags '["base"]' \
    '[{"id":"tags","type":"multi","prompt":"Tags","default":__DEFAULT__,"choices":[{"value":"base"},{"value":"web"},{"value":"ops"}]}]' \
    'if ($a.tags | length) == 0 then null else $a.tags end'
  declares acme/docsy installed docsy stores
  declares acme/taggy installed taggy tags
}

yml() { cat "$SRC/$1/space.yml"; }

@test "no -i: each tool's default, merged and written once; silent but for what comes next" {
  run --separate-stderr wsm new acme/marketing
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [ "$output" = "next: wsm install acme/marketing" ]
  [ "$(yq -o json -I=0 '.tags' "$SRC/marketing/space.yml")" = '["base"]' ]
  # left out: docsy's default is null (the parent's store)
  [ "$(yq '.stores' "$SRC/marketing/space.yml")" = null ]
  # the rest of the template is there, and the file validates
  [ "$(yq '.repositories | length' "$SRC/marketing/space.yml")" = 0 ]
  grep -q "^# Each tool's section" "$SRC/marketing/space.yml"
  run wsm validate acme/marketing
  [ "$status" -eq 0 ]
}

@test "-v says what it wrote, and which tool wrote each section, from where" {
  printf 'name: acme\nsections:\n  stores: {docs: notes}\n' > "$HOME/.config/anfs/organizations/acme.yml"
  run --separate-stderr wsm new -v acme/marketing
  [ "$status" -eq 0 ]
  [[ "$output" == *"created "*"/spaces/marketing/space.yml"* ]]
  [[ "$output" == *"wrote    stores: by docsy (the default of the organisation acme)"* ]]
  [[ "$output" == *"wrote    tags: by taggy (taggy's default)"* ]]
  [ "$(yq -o json -I=0 '.stores' "$SRC/marketing/space.yml")" = '{"docs":"notes"}' ]
}

@test "the cascade: the machine's sections:, the organisation's, then the ancestors', the nearest last" {
  yq -i '.sections.tags = ["machine"]' "$HOME/.config/anfs/machine.yml"
  wsm new acme/eng >/dev/null
  [ "$(yq -o json -I=0 '.tags' "$SRC/eng/space.yml")" = '["machine"]' ]
  printf 'name: acme\nsections:\n  tags: [org]\n' > "$HOME/.config/anfs/organizations/acme.yml"
  wsm new acme/ops >/dev/null
  [ "$(yq -o json -I=0 '.tags' "$SRC/ops/space.yml")" = '["org"]' ]
  # an ancestor's sections: are for the spaces below it (the space itself keeps its own tags:)
  yq -i '.sections.tags = ["eng"]' "$SRC/eng/space.yml"
  # sections: is a key of space.yml: no warning (the fixture's tags: is none, and warned of)
  run wsm validate acme/eng
  [ "$status" -eq 0 ]
  [[ "$output" == *"tags"* && "$output" != *"sections"* ]]
  run --separate-stderr wsm new -v acme/eng/web
  [[ "$output" == *"tags: by taggy (the default of ~/"*"eng/space.yml)"* ]] || [[ "$output" == *"tags: by taggy (the default of "*"eng/space.yml)"* ]]
  [ "$(yq -o json -I=0 '.tags' "$SRC/eng/web/space.yml")" = '["eng"]' ]
  # an answer of none leaves the key out
  wsm new acme/eng/api --answers '{"tags":{"tags":[]}}' >/dev/null
  [ "$(yq '.tags' "$SRC/eng/api/space.yml")" = null ]
}

@test "-i: each tool asks its own questions, in turn, at the terminal" {
  export ANFS_TEST_TERMINAL=1
  run --separate-stderr wsm new -i acme/marketing <<< $'2\nmktg\n2 3'
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$stderr" == *"Its docs store"*"Its repository [docs]"*"Tags"* ]]
  [ "$(yq -o json -I=0 '.stores' "$SRC/marketing/space.yml")" = '{"docs":"mktg"}' ]
  [ "$(yq -o json -I=0 '.tags' "$SRC/marketing/space.yml")" = '["web","ops"]' ]
  # no terminal: 77, nothing made
  unset ANFS_TEST_TERMINAL
  run --separate-stderr wsm new -i acme/sales </dev/null
  [ "$status" -eq 77 ]
  [ ! -e "$SRC/sales" ]
}

@test "--answers: by section, a program's (the ui's) write; an unknown section is refused" {
  run --separate-stderr wsm new acme/marketing --answers '{"stores":{"store":"own","docs":"d"},"tags":{"tags":["ops"]}}'
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I=0 '{"s": .stores, "t": .tags}' "$SRC/marketing/space.yml")" = '{"s":{"docs":"d"},"t":["ops"]}' ]
  run --separate-stderr wsm new acme/sales --answers '{"hats":{}}'
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"no tool here owns the section hats:"* ]]
  run --separate-stderr wsm new acme/sales --answers '[1]'
  [ "$status" -eq 64 ]
  [ ! -e "$SRC/sales" ]
}

@test "two tools declaring one section: refused, nothing made" {
  contributor tagger tags null '[]' '["x"]'
  declares acme/tagger installed tagger tags
  run --separate-stderr wsm new acme/marketing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"the section tags: is declared by acme/taggy (taggy) and by acme/tagger (tagger): one tool owns a section"*"nothing done"* ]]
  [ ! -e "$SRC/marketing" ]
}

@test "a tool may not declare a key wsm writes itself, nor answer for another section" {
  contributor repo repositories null '[]' '[]'
  declares acme/repo installed repo repositories
  run --separate-stderr wsm new acme/marketing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/repo declares the section repositories:, which is wsm's own"* ]]
  [ ! -e "$SRC/marketing" ]
}

@test "a tool that fails, or a section the schema refuses: nothing written" {
  contributor broken skills null '[]' '"not a list"'
  declares acme/broken installed broken skills
  run --separate-stderr wsm new acme/marketing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/marketing's space.yml, from its tools' sections, does not validate; nothing done"*"skills: is a string: it takes a list"* ]]
  [ ! -e "$SRC/marketing/space.yml" ]
  printf '#!/bin/sh\nexit 3\n' > "$SEC_BIN/broken"
  run --separate-stderr wsm new acme/marketing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"broken section skills failed (exit 3); nothing done"* ]]
  [ ! -e "$SRC/marketing/space.yml" ]
}

@test "--commit: the one space.yml committed, with its sections" {
  src_git acme
  run --separate-stderr wsm new acme/marketing --commit
  [ "$status" -eq 0 ]
  local s="$BATS_TEST_TMPDIR/srcs/acme"
  [ "$(git -C "$s" show --name-only --format= HEAD)" = spaces/marketing/space.yml ]
  git -C "$s" show HEAD:spaces/marketing/space.yml | grep -q '^tags:'
}

@test "wsm sections: each section's questions and default, and where the default comes from (a read)" {
  printf 'name: acme\nsections:\n  stores: {docs: notes}\n' > "$HOME/.config/anfs/organizations/acme.yml"
  run --separate-stderr wsm sections acme/marketing
  [ "$status" -eq 0 ]
  [ "$output" = $'stores\tdocsy\tthe organisation acme\t{"docs":"notes"}\t2\ntags\ttaggy\ttaggy\'s own\t["base"]\t1' ]
  run --separate-stderr wsm sections acme/marketing --json
  [ "$(yq -p json -r '.[0].section.questions[0].prompt + "|" + .[0].package + "|" + .[1].section.questions[0].type' <<< "$output")" = "Its docs store|acme/docsy|multi" ]
  [ ! -e "$SRC/marketing" ]
  [ "$(printf '%s' "$(wsm __grant sections acme/x | tr '\0' ' ')")" = "read sections " ]
}

# --- the kernel's own contributors ---------------------------------------------------------------

# dsm, psm, wsm and agm from this checkout, declared as their package.yml declare them
kernel_contributors() {
  local t p
  echo '[]' > "$SEC_META"
  for t in dsm psm wsm agm; do
    p="$BATS_TEST_DIRNAME/../../$t/home/.local/bin/$t"
    printf '#!/bin/sh\nexec "%s" "$@"\n' "$(cd "${p%/*}" && pwd)/$t" > "$SEC_BIN/$t"
    chmod +x "$SEC_BIN/$t"
    declares "anfs/$t" installed "$t" "$(yq -r '.meta.sections | keys | .[0]' "$BATS_TEST_DIRNAME/../../$t/package.yml")"
  done
  rm -f "$ANFS_STATE_HOME/sections/declared"
}

@test "the kernel's contributors: their package.yml declare agents, mcp, skills and stores" {
  kernel_contributors
  run --separate-stderr wsm sections acme/marketing2
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [ "$(cut -f1,2 <<< "$output")" = $'agents\tagm\nmcp\twsm\nskills\tpsm\nstores\tdsm' ]
  # without -i: none of them writes anything (each defaults to nothing: the space inherits)
  run --separate-stderr wsm new acme/marketing2
  [ "$status" -eq 0 ]
  [ "$(yq '[.agents, .mcp, .skills, .stores] | map(select(. != null)) | length' "$SRC/marketing2/space.yml")" = 0 ]
}

@test "the kernel's contributors: wsm new -i marketing2 asks each, in turn" {
  kernel_contributors
  mkdir -p "$BATS_TEST_TMPDIR/srcs/acme/skills/brand"
  printf -- '---\nname: brand\ndescription: The brand voice\n---\n' > "$BATS_TEST_TMPDIR/srcs/acme/skills/brand/SKILL.md"
  printf 'name: acme\nsections:\n  mcp: [{name: crm, url: "https://crm.example/mcp"}]\n' > "$HOME/.config/anfs/organizations/acme.yml"
  export ANFS_TEST_TERMINAL=1
  # agents: none; mcp: Enter (the organisation's crm); skills: acme/brand; stores: own, docs
  run --separate-stderr wsm new -i acme/marketing2 <<< $'-\n\nacme/brand\n2\n'
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  echo "$stderr" > "$BATS_TEST_TMPDIR/asked"
  [[ "$stderr" == *"Agents it runs (agents:)"*"MCP servers for its agent sessions (mcp:)"*"Skills installed into it (skills:)"*"Its docs store (stores:)"*"Its docs store's repository"* ]]
  [ "$(yq -o json -I=0 '{"a": .agents, "m": .mcp, "s": .skills, "d": .stores}' "$SRC/marketing2/space.yml")" = '{"a":null,"m":[{"name":"crm","url":"https://crm.example/mcp"}],"s":["acme/brand"],"d":{"docs":"docs"}}' ]
  run wsm validate acme/marketing2
  [ "$status" -eq 0 ]
}
