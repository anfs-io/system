#!/usr/bin/env bats
# wsm section set SPACE BLOCK --value JSON (wsm section update): a package's block of a space's
# space.yml set whole (null takes it out), checked against the block's schema as wsm validate checks
# it (the space-sections contract, lib/anfs/sections.sh); a block no installed package declares is
# refused, but taken out with null (a retired one's). Only the block's lines change: the rest of the file, its comments too, stays as written;
# a new block goes where wsm create writes it, under its package's one-line comment. --commit
# commits space.yml, the one path, in the repository the real file is in. Fixture packages and a
# stub ppm (core/tests/sections.bash); dsm's real schema in the last test, from this checkout.
# Run: bats packages/wsm/tests/section-set.bats

load ../../core/tests/sections
load helper

bats_require_minimum_version 1.5.0

setup() {
  wsm_setup
  unset ANFS_JSON ANFS_COMMIT
  sections_setup
  mksource acme >/dev/null
  SRC="$BATS_TEST_TMPDIR/srcs/acme"
  F="$SRC/spaces/marketing/space.yml"
  space_def acme <<<'repositories: []'
  # as wsm create writes one, then edited by hand: comments, a commented-out key, odd spacing
  space_def acme marketing <<'YML'
# acme/marketing: a space
id: mkt2345abc                 # this space's id: never change it
repositories: []
#  - url: git@github.com:you/thing
# Then one block per package

# alpha: the alpha block
alpha:
  colour: blue   # blue, said so

# zulu: the zulu block
zulu:
  colour: green
  # shade: dark

# a note the person keeps at the end
YML
  # wsm's order puts none of them (x-wsm-blocks): the others by name
  declares acme/alpha installed "the alpha block"
  declares acme/mike installed "the mike block"
  declares acme/zulu installed "the zulu block"
  cp "$F" "$BATS_TEST_TMPDIR/before.yml"
}

# The lines of space.yml that differ from before: - taken out, + put in
changed() { diff "$BATS_TEST_TMPDIR/before.yml" "$F" | grep '^[<>]' | sed 's/^< /-/; s/^> /+/'; }

@test "a new block: under its comment, between the blocks wsm's order puts around it; nothing else changes" {
  run --separate-stderr wsm section set acme/marketing mike --value '{"colour":"red"}'
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [[ "$output" == *"acme/marketing: mike"* ]]
  [ "$(yq -o json -I=0 '.mike' "$F")" = '{"colour":"red"}' ]
  [ "$(changed)" = $'+# mike: the mike block\n+mike:\n+  colour: red\n+' ] || { diff "$BATS_TEST_TMPDIR/before.yml" "$F"; false; }
  [ "$(grep -E '^[a-z]+:' "$F" | cut -d: -f1 | paste -sd, -)" = "id,repositories,alpha,mike,zulu" ]
  grep -B1 -A1 -x '# mike: the mike block' "$F" > "$BATS_TEST_TMPDIR/b"
  [ "$(cat "$BATS_TEST_TMPDIR/b")" = $'\n# mike: the mike block\nmike:' ]
  run wsm validate acme/marketing
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "a block wsm's order puts last: at the end of the file" {
  declares acme/zz installed "the zz block"
  run --separate-stderr wsm section set acme/marketing zz --value '{}'
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(tail -n 3 "$F")" = $'\n# zz: the zz block\nzz: {}' ]
  [ "$(changed)" = $'+\n+# zz: the zz block\n+zz: {}' ]
}

@test "an existing block: its lines replaced whole, its comment and every other line kept" {
  run --separate-stderr wsm section set acme/marketing zulu --value '{"colour":"teal","size":"xl"}'
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(yq -o json -I=0 '.zulu' "$F")" = '{"colour":"teal","size":"xl"}' ]
  [ "$(changed)" = $'-  colour: green\n-  # shade: dark\n+  colour: teal\n+  size: xl' ] || { diff "$BATS_TEST_TMPDIR/before.yml" "$F"; false; }
  grep -qx '# a note the person keeps at the end' "$F"
  grep -qx 'id: mkt2345abc                 # this space.s id: never change it' "$F"
}

@test "null takes the block out, with its one-line comment; a block not there: nothing to do" {
  run --separate-stderr wsm section set acme/marketing alpha --value null
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [[ "$output" == *"removed"* ]]
  [ "$(yq '.alpha' "$F")" = null ]
  # four lines out (the comment, the block, one of the blank lines around it), the rest as it was
  [ "$(changed | grep -c .)" = 4 ] && [ -z "$(changed | grep -v '^-')" ] || { diff "$BATS_TEST_TMPDIR/before.yml" "$F"; false; }
  ! grep -q alpha "$F"
  [ "$(sed -n 5,7p "$F")" = $'# Then one block per package\n\n# zulu: the zulu block' ] || { cat "$F"; false; }
  cp "$F" "$BATS_TEST_TMPDIR/before.yml"
  run --separate-stderr wsm section set acme/marketing mike --value null
  [ "$status" -eq 0 ]
  [[ "$output" == *kept* ]]
  [ -z "$(changed)" ]
}

@test "null takes out a block no installed package declares (a retired one's, rsm:); a value for it stays refused" {
  printf '\n# rsm: the reports the space runs\nrsm:\n  reports:\n    - {name: weekly}\n' >> "$F"
  run --separate-stderr wsm section set acme/marketing rsm --value '{"reports":[]}'
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no package installed here declares the block rsm:"* ]] || { echo "$stderr"; false; }
  run --separate-stderr wsm section set acme/marketing rsm --value null
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [[ "$output" == *"removed"* ]]
  [ "$(yq '.rsm' "$F")" = null ]
  [ "$(yq -r '.alpha.colour + " " + .zulu.colour' "$F")" = "blue green" ]
}

@test "a value its schema refuses: the finding, as wsm validate says it; nothing written" {
  run --separate-stderr wsm section set acme/marketing zulu --value '{"colour":3}'
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/marketing: zulu: does not validate against its schema (acme/zulu's); nothing done"*"zulu.colour: is a number: it takes a string"* ]] || { echo "$stderr"; false; }
  [ -z "$(changed)" ]
}

@test "refused: a block no installed package declares (named), wsm's own keys, a value that is no map, no space" {
  run --separate-stderr wsm section set acme/marketing hats --value '{}'
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no package installed here declares the block hats: (the hats package is not installed)"* ]] || { echo "$stderr"; false; }
  local k
  for k in repositories wsm id; do
    run --separate-stderr wsm section set acme/marketing "$k" --value '{}'
    [ "$status" -eq 64 ] && [[ "$stderr" == *"$k: is wsm's own key of space.yml"* ]] || { echo "$k: $stderr"; false; }
  done
  run --separate-stderr wsm section set acme/marketing zulu --value '[1]'
  [ "$status" -eq 64 ] && [[ "$stderr" == *"--value is a JSON map"* ]]
  run --separate-stderr wsm section set acme/marketing zulu --value 'not json'
  [ "$status" -eq 64 ]
  run --separate-stderr wsm section set acme/marketing zulu
  [ "$status" -eq 64 ]
  run --separate-stderr wsm section set acme/nope zulu --value '{}'
  [ "$status" -eq 1 ] && [[ "$stderr" == *"no space acme/nope"* ]]
  [ -z "$(changed)" ]
}

@test "--json: {space, block, value, file, commit}; --commit commits space.yml alone, its message the block's" {
  src_git acme
  # someone else's change in the source, staged and not: left as it is
  echo other > "$SRC/other.txt"
  echo x >> "$SRC/spaces/space.yml"
  git -C "$SRC" add other.txt
  run --separate-stderr wsm section set acme/marketing zulu --value '{"colour":"teal"}' --commit --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  local head; head=$(git -C "$SRC" rev-parse HEAD)
  [ "$(jq -c . <<< "$output")" = "{\"space\":\"acme/marketing\",\"block\":\"zulu\",\"value\":{\"colour\":\"teal\"},\"file\":\"$(cd "$SRC/spaces/marketing" && pwd -P)/space.yml\",\"commit\":\"$head\"}" ] || { echo "$output"; false; }
  [ "$(git -C "$SRC" show --name-only --format=%s HEAD | grep .)" = $'wsm: acme/marketing: zulu set\nspaces/marketing/space.yml' ]
  [ "$(git -C "$SRC" status --porcelain)" = $'A  other.txt\n M spaces/space.yml' ] || { git -C "$SRC" status --porcelain; false; }
  # the same value again: nothing written, no commit
  run --separate-stderr wsm section set acme/marketing zulu --value '{"colour":"teal"}' --commit --json
  [ "$status" -eq 0 ]
  [ "$(jq -r .commit <<< "$output")" = null ]
  [ "$(git -C "$SRC" rev-parse HEAD)" = "$head" ]
  # without --commit: written, and where to commit it said
  run --separate-stderr wsm section set acme/marketing mike --value '{"colour":"red"}'
  [ "$status" -eq 0 ]
  [[ "$output" == *"next: commit it in"* ]] || { echo "$output"; false; }
  [ "$(git -C "$SRC" rev-parse HEAD)" = "$head" ]
}

@test "a space.yml linked from another repository: written there, through the link, and committed there" {
  src_git acme
  local other="$BATS_TEST_TMPDIR/other"
  mkdir -p "$other/spaces/marketing"
  git -C "$other" init -q -b main
  git -C "$other" config user.name tester && git -C "$other" config user.email t@t
  mv "$F" "$other/spaces/marketing/space.yml"
  git -C "$other" add -A && git -C "$other" commit -q -m init
  ln -s "$other/spaces/marketing/space.yml" "$F"
  git -C "$SRC" add -A && git -C "$SRC" commit -q -m link
  local shead; shead=$(git -C "$SRC" rev-parse HEAD)
  run --separate-stderr wsm section set acme/marketing mike --value '{"colour":"red"}' --commit --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ -L "$F" ]
  [ "$(yq -r '.mike.colour' "$other/spaces/marketing/space.yml")" = red ]
  [ "$(jq -r .commit <<< "$output")" = "$(git -C "$other" rev-parse HEAD)" ]
  [ "$(jq -r .file <<< "$output")" = "$(cd "$other/spaces/marketing" && pwd -P)/space.yml" ]
  [ "$(git -C "$other" show --name-only --format= HEAD)" = spaces/marketing/space.yml ]
  [ "$(git -C "$SRC" rev-parse HEAD)" = "$shead" ]
}

@test "dsm's block, against dsm's schema: the stores a store create sets; a key it has not, refused" {
  kernel_blocks dsm
  run --separate-stderr wsm section set acme/marketing dsm --value '{"stores":{"docs":"store"}}'
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(yq -o json -I=0 '.dsm' "$F")" = '{"stores":{"docs":"store"}}' ]
  grep -qx "# dsm: $(yq -r '.title' "$BATS_TEST_DIRNAME/../../dsm/section.schema.yml")" "$F"
  run --separate-stderr wsm section set acme/marketing dsm --value '{"stores":{"bogus":"x"}}'
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"dsm.stores: has no key bogus"* ]] || { echo "$stderr"; false; }
  [ "$(yq -o json -I=0 '.dsm' "$F")" = '{"stores":{"docs":"store"}}' ]
}

@test "section set is section update's short form, a write; its arguments complete" {
  run --separate-stderr wsm section update acme/marketing mike --value '{"colour":"red"}'
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$(wsm __grant section set acme/x | tr '\0' ' ')")" = "write section update " ]
  run wsm __complete section set acme/marketing ''
  [[ "$output" == *mike* && "$output" == *zulu* ]] || { echo "$output"; false; }
}
