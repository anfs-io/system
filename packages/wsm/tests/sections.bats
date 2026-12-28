#!/usr/bin/env bats
# wsm create and the space-sections contract (lib/anfs/sections.sh, anfs-01amm, anfs-98gdy): every
# package that declares a block of space.yml (meta: section:, keyed by its name) and a command that
# gives it (command: true) gives its block; -i asks (a terminal: the answers piped in with
# _ANFS_TEST_TERMINAL=1), without it each takes the cascade's default or its own; wsm writes the
# blocks in their order, each after a blank line under its package's one-line comment, validates
# and writes once, silent but for what comes next (-v: which package wrote what); conflicts are
# refused with nothing written. wsm sections is the read the ui's wizard calls. Fixture
# contributors and a stub ppm (core/tests/sections.bash); the kernel's own contributors (agm, dsm,
# psm; the others' schemas alone) in the last tests, from this checkout.
# Run: bats packages/wsm/tests/sections.bats

load ../../core/tests/not
load ../../core/tests/sections
load helper

bats_require_minimum_version 1.5.0

setup() {
  wsm_setup
  unset _ANFS_TEST_TERMINAL _ANFS_TEST_GUM ANFS_JSON ANFS_COMMIT
  sections_setup
  mksource acme >/dev/null
  space_def acme <<<'repositories: []'
  mkdir -p "$HOME/.config/anfs/organizations"
  SRC="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  # docsy: its own docs store or the parent's; taggy: a multi, its own default {tags: [base]}
  contributor docsy null \
    '[{"id":"store","type":"select","prompt":"Its document store","default":"parent","choices":[{"value":"parent"},{"value":"own"}]},{"id":"docs","prompt":"Its repository","default":"docs","when":{"store":"own"}}]' \
    'if $a.store == "own" then {"docs": $a.docs} else $d end'
  contributor taggy '{"tags":["base"]}' '[]' \
    'if ($a.tags | length) == 0 then null else {"tags": $a.tags} end'
  # its question's default: the tags of the default in force (the block, a map)
  cat > "$BATS_TEST_TMPDIR/taggy.q" <<'SH'
section_questions() {
  D="${_ANFS_SECTION_DEFAULT:-null}" yq -n -o json -I=0 '[{"id":"tags","type":"multi","prompt":"Tags","default":((strenv(D) | from_json | .tags) // []),"choices":[{"value":"base"},{"value":"web"},{"value":"ops"}]}]'
}
SH
  awk -v f="$BATS_TEST_TMPDIR/taggy.q" 'BEGIN { while ((getline l < f) > 0) o = o l "\n" } /^cli_standard$/ { printf "%s", o } { print }' "$SEC_BIN/taggy" > "$SEC_BIN/taggy.new"
  mv "$SEC_BIN/taggy.new" "$SEC_BIN/taggy" && chmod +x "$SEC_BIN/taggy"
  declares acme/docsy installed "the docs it keeps"
  declares acme/taggy installed "what it is tagged with"
}

yml() { cat "$SRC/$1/space.yml"; }

@test "no -i: each package's default, merged and written once, each block under its comment; silent but for what comes next" {
  run --separate-stderr wsm create acme/marketing
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [ "$output" = "next: wsm install acme/marketing" ]
  [ "$(yq -o json -I=0 '.taggy' "$SRC/marketing/space.yml")" = '{"tags":["base"]}' ]
  # left out: docsy's default is null (the parent's store)
  [ "$(yq '.docsy' "$SRC/marketing/space.yml")" = null ]
  # the rest of the template is there; the block after a blank line, under its package's comment
  [ "$(yq '.repositories | length' "$SRC/marketing/space.yml")" = 0 ]
  grep -B1 -A1 -x '# taggy: what it is tagged with' "$SRC/marketing/space.yml" > "$BATS_TEST_TMPDIR/b"
  [ "$(cat "$BATS_TEST_TMPDIR/b")" = $'\n# taggy: what it is tagged with\ntaggy:' ]
  run wsm validate acme/marketing
  [ "$status" -eq 0 ] && [ "$output" = $'acme/marketing\tok\t-\t-' ] || { echo "$output"; false; }
}

@test "-v says what it wrote, and which package wrote each block, from where" {
  printf 'name: acme\nsections:\n  docsy: {docs: notes}\n' > "$HOME/.config/anfs/organizations/acme.yml"
  run --separate-stderr wsm create -v acme/marketing
  [ "$status" -eq 0 ]
  [[ "$output" == *"created "*"/spaces/marketing/space.yml"* ]]
  [[ "$output" == *"wrote    docsy: by docsy (the default of the organisation acme)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"wrote    taggy: by taggy (taggy's default)"* ]]
  [ "$(yq -o json -I=0 '.docsy' "$SRC/marketing/space.yml")" = '{"docs":"notes"}' ]
}

@test "the cascade: the machine's sections:, the organisation's, then the ancestors', the nearest last" {
  yq -i '.sections.taggy = {"tags": ["machine"]}' "$HOME/.config/anfs/machine.yml"
  wsm create acme/eng >/dev/null
  [ "$(yq -o json -I=0 '.taggy.tags' "$SRC/eng/space.yml")" = '["machine"]' ]
  printf 'name: acme\nsections:\n  taggy: {tags: [org]}\n' > "$HOME/.config/anfs/organizations/acme.yml"
  wsm create acme/ops >/dev/null
  [ "$(yq -o json -I=0 '.taggy.tags' "$SRC/ops/space.yml")" = '["org"]' ]
  # an ancestor's sections: are for the spaces below it (the space itself keeps its own taggy:)
  yq -i '.sections.taggy = {"tags": ["eng"]}' "$SRC/eng/space.yml"
  # sections: is a key of space.yml, by block: no warning
  run wsm validate acme/eng
  [ "$status" -eq 0 ] && [ "$output" = $'acme/eng\tok\t-\t-' ] || { echo "$output"; false; }
  run --separate-stderr wsm create -v acme/eng/web
  [[ "$output" == *"taggy: by taggy (the default of "*"eng/space.yml)"* ]]
  [ "$(yq -o json -I=0 '.taggy.tags' "$SRC/eng/web/space.yml")" = '["eng"]' ]
  # an answer of none leaves the block out
  wsm create acme/eng/api --answers '{"taggy":{"tags":[]}}' >/dev/null
  [ "$(yq '.taggy' "$SRC/eng/api/space.yml")" = null ]
}

@test "-i: each package asks its own questions, in turn, at the terminal" {
  export _ANFS_TEST_TERMINAL=1
  run --separate-stderr wsm create -i acme/marketing <<< $'2\nmktg\n2 3'
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$stderr" == *"Its document store"*"Its repository [docs]"*"Tags"* ]]
  [ "$(yq -o json -I=0 '.docsy' "$SRC/marketing/space.yml")" = '{"docs":"mktg"}' ]
  [ "$(yq -o json -I=0 '.taggy' "$SRC/marketing/space.yml")" = '{"tags":["web","ops"]}' ]
  # no terminal: 77, nothing made
  unset _ANFS_TEST_TERMINAL
  run --separate-stderr wsm create -i acme/sales </dev/null
  [ "$status" -eq 77 ]
  [ ! -e "$SRC/sales" ]
}

@test "--answers: by block, a program's (the ui's) write; an unknown block is refused" {
  run --separate-stderr wsm create acme/marketing --answers '{"docsy":{"store":"own","docs":"d"},"taggy":{"tags":["ops"]}}'
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I=0 '{"s": .docsy, "t": .taggy}' "$SRC/marketing/space.yml")" = '{"s":{"docs":"d"},"t":{"tags":["ops"]}}' ]
  # the blocks in their order: the fixed ones first, then the others by name
  [ "$(grep -E '^[a-z]+:' "$SRC/marketing/space.yml" | cut -d: -f1 | paste -sd, -)" = "id,repositories,docsy,taggy" ]
  run --separate-stderr wsm create acme/sales --answers '{"hats":{}}'
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"no package here gives the block hats:"* ]]
  run --separate-stderr wsm create acme/sales --answers '[1]'
  [ "$status" -eq 64 ]
  [ ! -e "$SRC/sales" ]
}

@test "two packages declaring one block (one name): refused, nothing made" {
  declares other/taggy installed
  run --separate-stderr wsm create acme/marketing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"the block taggy: is declared by "*"taggy and by "*"taggy: one package owns a block"*"nothing done"* ]] || { echo "$stderr"; false; }
  [ ! -e "$SRC/marketing" ]
}

@test "a package may not declare a key wsm writes itself, nor its block; nor answer for another block" {
  local k
  for k in repositories wsm; do
    rm -f "$ANFS_STATE_HOME/sections/declared"
    echo '[]' > "$SEC_META"
    declares "acme/$k" installed
    run --separate-stderr wsm create acme/marketing
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"acme/$k declares the block $k:, which is wsm's own"* ]] || { echo "$k: $stderr"; false; }
    [ ! -e "$SRC/marketing" ]
  done
  echo '[]' > "$SEC_META"
  contributor sneaky null '[]' '{"x": 1}'
  sed -i.bak 's/^cli_standard$/cmd_section_show() { echo "{\\"key\\":\\"taggy\\",\\"value\\":{}}"; }\ncli_standard/' "$SEC_BIN/sneaky"
  declares acme/sneaky installed
  rm -f "$ANFS_STATE_HOME/sections/declared"
  run --separate-stderr wsm create acme/marketing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"sneaky section show answered the block taggy: not sneaky:"* ]] || { echo "$stderr"; false; }
  [ ! -e "$SRC/marketing" ]
}

@test "a package that fails, or a block its schema refuses: nothing written" {
  contributor broken null '[]' '"not a map"'
  declares acme/broken installed
  run --separate-stderr wsm create acme/marketing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/marketing's space.yml, from its tools' sections, does not validate; nothing done"*"broken: is a string: it takes a map"* ]] || { echo "$stderr"; false; }
  [ ! -e "$SRC/marketing/space.yml" ]
  printf '#!/bin/sh\nexit 3\n' > "$SEC_BIN/broken"
  run --separate-stderr wsm create acme/marketing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"broken section show failed (exit 3); nothing done"* ]]
  [ ! -e "$SRC/marketing/space.yml" ]
}

@test "a package with no command: its schema alone, nothing asked of it (wsm create and wsm section list leave it out)" {
  declares acme/quiet installed "what it does" nothing
  run --separate-stderr wsm section list acme/marketing
  [ "$status" -eq 0 ]
  [[ "$output" != *quiet* ]]
  wsm create acme/marketing >/dev/null
  [ "$(yq '.quiet' "$SRC/marketing/space.yml")" = null ]
  # its block is still checked against its schema
  yq -i '.quiet = "x"' "$SRC/marketing/space.yml"
  run wsm validate acme/marketing
  [ "$status" -eq 1 ] && [[ "$output" == *$'error\tquiet\tis a string: it takes a map'* ]] || { echo "$output"; false; }
}

@test "a package with a command that has no section command: its schema alone, its command never asked (anfs-usj6z)" {
  printf '#!/bin/sh\necho "plain: unknown command $1" >&2\nexit 64\n' > "$SEC_BIN/plain"
  chmod +x "$SEC_BIN/plain"
  declares acme/plain installed "what it plans" plain false
  run --separate-stderr wsm section list acme/marketing
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$output" != *plain* ]]
  run --separate-stderr wsm create acme/marketing
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$stderr" != *"unknown command"* ]]
  [ "$(yq '.plain' "$SRC/marketing/space.yml")" = null ]
  [ "$(yq '.taggy.tags[0]' "$SRC/marketing/space.yml")" = base ]
}

@test "--commit: the one space.yml committed, with its blocks" {
  src_git acme
  run --separate-stderr wsm create acme/marketing --commit
  [ "$status" -eq 0 ]
  local s="$BATS_TEST_TMPDIR/srcs/acme"
  [ "$(git -C "$s" show --name-only --format= HEAD)" = spaces/marketing/space.yml ]
  git -C "$s" show HEAD:spaces/marketing/space.yml | grep -q '^taggy:'
}

@test "wsm section list: each block's questions and default, and where the default comes from (a read)" {
  printf 'name: acme\nsections:\n  docsy: {docs: notes}\n' > "$HOME/.config/anfs/organizations/acme.yml"
  run --separate-stderr wsm section list acme/marketing
  [ "$status" -eq 0 ]
  [ "$output" = $'docsy\tdocsy\tthe organisation acme\t{"docs":"notes"}\t2\ntaggy\ttaggy\ttaggy\'s own\t{"tags":["base"]}\t1' ] || { echo "$output"; false; }
  run --separate-stderr wsm section list acme/marketing --json
  [ "$(yq -p json -r '.[0].section.questions[0].prompt + "|" + .[0].package + "|" + .[1].section.questions[0].type' <<< "$output")" = "Its document store|acme/docsy|multi" ]
  [ ! -e "$SRC/marketing" ]
  [ "$(printf '%s' "$(wsm __grant section list acme/x | tr '\0' ' ')")" = "read section list " ]
}

# --- the kernel's own contributors ---------------------------------------------------------------

# Every kernel package that declares a block, as its package.yml declares it (its real schema),
# its command linked when it has one: agm, dsm and psm give their blocks (command: true); anfsd,
# cxm, hrm, pcm, pmm and rsm declare their schemas alone, and the commands of those that have one
# (cxm's has no section command: anfs-usj6z) are never asked
kernel_contributors() {
  local y t d
  echo '[]' > "$SEC_META"
  mkdir -p "$SEC_TRACKER/anfs"
  for y in "$BATS_TEST_DIRNAME"/../../*/package.yml; do
    [ "$(yq -r '.meta.section // ""' "$y")" != "" ] || continue
    d=$(cd "${y%/package.yml}" && pwd) t=${d##*/}
    kernel_declared "$t" "$d"
    if [[ -x "$d/home/.local/bin/$t" ]]; then
      printf '#!/bin/sh\nexec "%s" "$@"\n' "$d/home/.local/bin/$t" > "$SEC_BIN/$t"
      chmod +x "$SEC_BIN/$t"
      printf 'files:\n  - ".local/bin/%s"\n' "$t" > "$SEC_TRACKER/anfs/$t.yml"
    else
      echo 'files: []' > "$SEC_TRACKER/anfs/$t.yml"
    fi
  done
  rm -f "$ANFS_STATE_HOME/sections/declared"
}

@test "the kernel's contributors: their package.yml declare agm, dsm and psm's blocks (the others' schemas alone)" {
  kernel_contributors
  [ "$(yq -p json -r '[.[] | select(.value | test("\"command\":true")) | .package] | join(" ")' "$SEC_META")" = "anfs/agm anfs/dsm anfs/psm" ]
  [ -x "$SEC_BIN/cxm" ]
  run --separate-stderr wsm section list acme/marketing2
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [ "$(cut -f1,2 <<< "$output")" = $'agm\tagm\ndsm\tdsm\npsm\tpsm' ]
  # without -i: none of them writes anything (each defaults to nothing: the space inherits)
  run --separate-stderr wsm create acme/marketing2
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [ "$(yq '[.agm, .anfsd, .cxm, .dsm, .hrm, .pcm, .pmm, .psm, .rsm] | map(select(. != null)) | length' "$SRC/marketing2/space.yml")" = 0 ] || { cat "$SRC/marketing2/space.yml"; false; }
}

@test "the kernel's contributors: wsm create -i marketing2 asks each, in turn, and writes the blocks in their order" {
  kernel_contributors
  mkdir -p "$BATS_TEST_TMPDIR/srcs/acme/skills/brand"
  printf -- '---\nname: brand\ndescription: The brand voice\n---\n' > "$BATS_TEST_TMPDIR/srcs/acme/skills/brand/SKILL.md"
  printf 'name: acme\nsections:\n  agm: {mcp: [{name: crm, url: "https://crm.example/mcp"}]}\n' > "$HOME/.config/anfs/organizations/acme.yml"
  export _ANFS_TEST_TERMINAL=1
  # agm: servers Enter (the organisation's crm); dsm: own, docs; psm: acme/brand
  run --separate-stderr wsm create -i acme/marketing2 <<< $'\n2\n\nacme/brand\n'
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$stderr" != *"agm.agents"* && "$stderr" == *"MCP servers for its agent sessions (agm.mcp)"*"Its document store (dsm.stores)"*"Its document store's repository"*"Skills installed into it (psm.skills)"* ]] || { echo "$stderr"; false; }
  local f="$SRC/marketing2/space.yml"
  [ "$(yq -o json -I=0 '{"a": .agm, "s": .psm, "d": .dsm}' "$f")" = '{"a":{"mcp":[{"name":"crm","url":"https://crm.example/mcp"}]},"s":{"skills":["acme/brand"]},"d":{"stores":{"docs":"docs"}}}' ] || { cat "$f"; false; }
  # wsm's order (psm, dsm, agm), each under its package's comment
  [ "$(grep -E '^# [a-z]+: ' "$f" | cut -d: -f1 | paste -sd, -)" = "# psm,# dsm,# agm" ] || { cat "$f"; false; }
  grep -qx "# dsm: $(yq -r '.title' "$BATS_TEST_DIRNAME/../../dsm/section.schema.yml")" "$f"
  run wsm validate acme/marketing2
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}
