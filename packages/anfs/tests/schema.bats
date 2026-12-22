#!/usr/bin/env bats
# lib/anfs/schema.sh: anfs_schema_check, a YAML file checked against a JSON Schema written in YAML
# (the subset its header names), findings in the reader's words; and failing closed on input that
# is not one plain YAML value (anfs-io/docs anfs-m1y4f, the audits' D): two documents, a key
# twice, anchors and aliases, control characters, tags, an empty or shapeless schema.
# Run: ANFS_TEST_UNSET=<a harness's variable prefix> timeout 120 bats packages/anfs/tests/schema.bats </dev/null

load not

bats_require_minimum_version 1.5.0

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd -P)"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  mkdir -p "$HOME"
  export ANFS_LOG=off
  SCHEMA="$BATS_TEST_TMPDIR/thing.schema.yml"
  F="$BATS_TEST_TMPDIR/thing.yml"
  cat > "$SCHEMA" <<'YML'
type: object
additionalProperties: false
properties:
  name: {type: string, pattern: '^[a-z]+$', description: The thing's name. More.}
  kind: {type: string, enum: [a, b]}
  label: {type: string, minLength: 1}
  tags: {type: array, minItems: 1, items: {type: string}}
  size: {type: number}
  old: {type: string, deprecated: true, description: Gone; say size instead.}
  parts:
    type: object
    required: [id]
    properties:
      id: {type: integer}
  open:
    type: object
    properties:
      known: {type: string}
  groups:
    type: object
    propertyNames: {pattern: '^[a-z]+$'}
    additionalProperties: {type: array, items: {type: string}}
YML
}

# check <yaml> [root]: anfs_schema_check of <yaml> (written to F) in a fresh bash, strict mode;
# prints rc=<n> and one "<path> <level> <message>" line a finding
check() {
  printf '%s\n' "$1" > "$F"
  run bash -c 'set -euo pipefail
    source "$1/schema.sh"
    rc=0; anfs_schema_check "$2" "$3" "$4" thing || rc=$?
    echo "rc=$rc"
    for i in ${ANFS_SCHEMA_F_PATH[@]+"${!ANFS_SCHEMA_F_PATH[@]}"}; do
      echo "${ANFS_SCHEMA_F_PATH[$i]} ${ANFS_SCHEMA_F_LEVEL[$i]} ${ANFS_SCHEMA_F_MSG[$i]}"
    done' _ "$LIB" "$SCHEMA" "$F" "${2:-.}" </dev/null
  [ "$status" -eq 0 ]
}

@test "a well-formed file has no findings; an absent root is nothing to check" {
  check $'name: abc\nkind: a\ntags: [x]\nsize: 2\nparts: {id: 1}\nopen: {known: y}\ngroups: {g: [x]}'
  [ "$output" = "rc=0" ]
  check $'other: 1' .thing
  [ "$output" = "rc=0" ]
  check $'thing:' .thing
  [ "$output" = "rc=0" ]
}

@test "the reader's words: a closed map's unknown key, a type, enum, pattern, minLength, minItems, required, deprecated, propertyNames; an open map's unknown key is a warning" {
  check $'name: ABC\nkind: c\nlabel: ""\ntags: []\nsize: x\nold: y\nparts: {}\nopen: {extra: 1}\ngroups: {G1: [x]}\nnope: 1'
  [[ "$output" == "rc=0"* ]]
  [[ "$output" == *"thing error has no key nope (it takes "*"size"* ]]
  [[ "$(grep "has no key nope" <<< "$output")" != *old* ]]   # a deprecated key is not offered
  [[ "$output" == *"thing.name error 'ABC' is not valid (The thing's name)"* ]]
  [[ "$output" == *"thing.kind error c is not one of a, b"* ]]
  [[ "$output" == *"thing.label error is empty"* ]]
  [[ "$output" == *"thing.tags error is empty: it takes at least 1"* ]]
  [[ "$output" == *"thing.size error is a string: it takes a number"* ]]
  [[ "$output" == *"thing.old error is gone: Gone; say size instead."* ]]
  [[ "$output" == *"thing.parts.id error is required"* ]]
  [[ "$output" == *"thing.open.extra warning is not a key the schema knows"* ]]
  [[ "$output" == *"thing.groups.G1 error 'G1' is not a valid name"* ]]
}

@test "not YAML: 1, said" {
  check $'name: [abc'
  [[ "$output" == "rc=1"$'\n'"thing error is not valid YAML"* ]]
}

@test "a missing, empty or shapeless schema checks nothing: 1, said" {
  check $'name: abc'
  rm -f "$SCHEMA"
  check $'name: abc'
  [[ "$output" == "rc=1"$'\n'"thing error its schema is missing or not readable"* ]]
  : > "$SCHEMA"
  check $'name: abc'
  [[ "$output" == "rc=1"$'\n'"thing error its schema is missing or not readable"* ]]
  echo '# nothing' > "$SCHEMA"
  check $'name: abc'
  [[ "$output" == "rc=1"* ]]
}

@test "below the root: a null is an error, a tag is an error, a key that would read as a path is an error" {
  check $'name:\nparts: {id: 1}'
  [[ "$output" == *"thing.name error is empty (null)"* ]]
  check $'name: !!binary aGk=\nkind: !foo a'
  [[ "$output" == *"thing.name error has the tag !!binary"* ]]
  [[ "$output" == *"thing.kind error has the tag !foo"* ]]
  check $'groups: {"a.b": [x], "c d": [y], "e*": [z], "f[0]": [w]}'
  for k in a.b 'c d' 'e*' 'f[0]'; do
    [[ "$output" == *"error '$k' is not a key here"* ]]
  done
}

@test "fail closed: more than one document is refused, not its first read" {
  check $'name: abc\n---\nname: ABC'
  [ "$output" = "rc=1"$'\n'"thing error the file holds more than one YAML document (---): a reader of one sees only the first; make it one" ]
}

@test "fail closed: a key twice, at the top or below, is refused" {
  check $'name: abc\nname: ABC'
  [[ "$output" == "rc=1"$'\n'"thing error a key is given twice in one map"* ]]
  check $'parts:\n  id: 1\n  id: x'
  [[ "$output" == "rc=1"$'\n'"thing error a key is given twice in one map"* ]]
}

@test "fail closed: anchors, aliases and merge keys are refused (an alias's value is never checked)" {
  check $'groups: &g {g: [x]}\nopen: *g'
  [[ "$output" == "rc=1"$'\n'"thing error holds YAML anchors or aliases"* ]]
  check $'x: &v {extra: 1}\nopen:\n  <<: *v\n  known: y'
  [[ "$output" == "rc=1"$'\n'"thing error holds YAML anchors or aliases"* ]]
  check $'name: &n abc'
  [[ "$output" == "rc=1"$'\n'"thing error holds YAML anchors or aliases"* ]]
}

@test "fail closed: a control character in a key or a value is refused; a tab or a newline in a value is not" {
  check $'name: "a\\x1fb"'
  [[ "$output" == "rc=1"$'\n'"thing error a key or a value holds a control character"* ]]
  check $'groups: {"a\\x01": [x]}'
  [[ "$output" == "rc=1"$'\n'"thing error a key or a value holds a control character"* ]]
  check $'label: "a\\tb\\nc"'
  [ "$output" = "rc=0" ]
}

@test "no temporary file: 1, said, never a silent pass" {
  printf 'name: ABC\n' > "$F"
  run bash -c 'set -euo pipefail; source "$1/schema.sh"; export TMPDIR="$4/none"
    rc=0; anfs_schema_check "$2" "$3" . thing || rc=$?; echo "rc=$rc ${ANFS_SCHEMA_F_MSG[*]}"' _ "$LIB" "$SCHEMA" "$F" "$BATS_TEST_TMPDIR" </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == "rc=1 could not be checked: no temporary file"* ]]
}
