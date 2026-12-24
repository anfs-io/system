#!/usr/bin/env bats
# lib/anfs/layers.sh: layers merged lowest first, each value with the layer it comes from; the
# rules (merge, override, replace, union, refuse, tighten: a policy, lib/anfs/policies), values no
# layer states (implied), notes, and the two renderings (YAML with a `# <layer>` comment per
# value; JSON: values, provenance, layers).
# Run: ANFS_TEST_UNSET=<a harness's variable prefix> timeout 120 bats packages/core/tests/layers.bats </dev/null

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
  D="$BATS_TEST_TMPDIR"
  cat > "$D/default.yml" <<'YML'
organizations:
  anfs:
    origin: anfs-io
    resolve: auto
    sources:
      kernel: {origin: system}
  acme: {}
YML
  cat > "$D/machine.yml" <<'YML'
organizations:
  acme: {priority: 3}
  anfs: {resolve: explicit, ui: true}
YML
  source "$LIB/layers.sh"
}

# run <fn...> under set -euo pipefail, as a tool does
L() { bash -c 'set -euo pipefail; source "$0/layers.sh"; eval "$1"' "$LIB" "$1"; }

@test "merge: a map's keys merge, a higher layer's value wins, each value names its layer" {
  run L "anfs_layers_add default --file $D/default.yml
    anfs_layers_add org --json '{\"sources\":{\"tools\":{\"origin\":\"tools\"}}}' --at .organizations.acme
    anfs_layers_add machine --file $D/machine.yml
    anfs_layers_merge
    anfs_layers_yaml"
  [ "$status" -eq 0 ]
  cat > "$D/want" <<'Y'
organizations:
  anfs:
    origin: anfs-io  # default
    resolve: explicit  # machine
    sources:
      kernel:
        origin: system  # default
    ui: true  # machine
  acme:
    sources:
      tools:
        origin: tools  # org
    priority: 3  # machine
Y
  diff <(printf '%s\n' "$output") "$D/want"
  # it is YAML: the comments are comments
  [ "$(yq -r '.organizations.anfs.resolve' <<< "$output")" = explicit ]
}

@test "json: the values typed, the provenance by path, the layers with label and file" {
  run L "anfs_layers_add default --file $D/default.yml
    anfs_layers_add machine --file $D/machine.yml --label machine.yml
    anfs_layers_add none --file $D/missing.yml
    anfs_layers_merge
    anfs_layers_json"
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '.values.organizations.acme' <<< "$output")" = '{"priority":3}' ]
  [ "$(yq -p json -o json -I0 '.values.organizations.anfs.ui' <<< "$output")" = true ]
  [ "$(yq -p json -r '.provenance[".organizations.anfs.resolve"]' <<< "$output")" = machine ]
  [ "$(yq -p json -r '.provenance[".organizations.anfs.origin"]' <<< "$output")" = default ]
  [ "$(yq -p json -o json -I0 '[.layers[] | [.name, .label]]' <<< "$output")" = '[["default","default"],["machine","machine.yml"],["none","none"]]' ]
  [ "$(yq -p json -r '.layers[0].file' <<< "$output")" = "$D/default.yml" ]
  # a missing file states nothing; an empty map stays one until a key fills it
  run L "anfs_layers_add d --json '{\"a\":{}}'; anfs_layers_add m --file $D/missing.yml; anfs_layers_merge; anfs_layers_values"
  [ "$output" = '{"a":{}}' ]
  run L "anfs_layers_add d --json '{\"a\":{}}'; anfs_layers_add m --json '{\"a\":{\"b\":1}}'; anfs_layers_merge; anfs_layers_yaml"
  [ "$output" = $'a:\n  b: 1  # m' ]
}

@test "rules: override a list whole by default; union its items once; replace a map whole" {
  run L "anfs_layers_add low --json '{\"l\":[\"a\",\"b\"],\"u\":[\"a\",\"b\"],\"m\":{\"x\":1,\"y\":2}}'
    anfs_layers_add high --json '{\"l\":[\"c\"],\"u\":[\"b\",\"c\"],\"m\":{\"z\":3}}'
    anfs_layers_rule .u union
    anfs_layers_rule .m replace
    anfs_layers_merge
    anfs_layers_yaml; anfs_layers_values"
  [ "$status" -eq 0 ]
  cat > "$D/want" <<'Y'
l:  # high
  - c
u:
  - a  # low
  - b  # low
  - c  # high
m:  # high
  z: 3
{"l":["c"],"u":["a","b","c"],"m":{"z":3}}
Y
  diff <(printf '%s\n' "$output") "$D/want"
}

@test "rules: a pattern's * is one key; the last rule declared for a path wins" {
  run L "anfs_layers_add low --json '{\"o\":{\"a\":{\"t\":[1]},\"b\":{\"t\":[2]}}}'
    anfs_layers_add high --json '{\"o\":{\"a\":{\"t\":[3]},\"b\":{\"t\":[4]}}}'
    anfs_layers_rule '.o.*.t' union
    anfs_layers_rule .o.b.t override
    anfs_layers_merge
    anfs_layers_values"
  [ "$output" = '{"o":{"a":{"t":[1,3]},"b":{"t":[4]}}}' ]
}

@test "refuse: a higher layer may not change a value; the same value passes; a refused map covers its keys" {
  run L "anfs_layers_add org --json '{\"id\":\"a\",\"p\":{\"k\":1}}' --label organization.yml
    anfs_layers_add space --json '{\"id\":\"b\",\"p\":{\"k\":2,\"n\":3}}' --label space.yml
    anfs_layers_rule .id refuse
    anfs_layers_rule .p refuse
    anfs_layers_merge || { echo \"refused: \$ANFS_LAYERS_ERR\"; anfs_layers_values; }"
  [ "$status" -eq 0 ]
  [[ "$output" == "refused: space.yml may not change ."* ]]
  [[ "$output" == *"organization.yml states it"* ]]
  # a key no lower layer states is no change
  [[ "${lines[-1]}" == '{"id":"a","p":{"k":1,"n":3}}' ]]
  run L "anfs_layers_add org --json '{\"id\":\"a\"}'; anfs_layers_add space --json '{\"id\":\"a\"}'
    anfs_layers_rule .id refuse; anfs_layers_merge; anfs_layers_values"
  [ "$status" -eq 0 ]
  [ "$output" = '{"id":"a"}' ]
}

@test "a null states nothing; another type takes the value's place whole" {
  run L "anfs_layers_add d --json '{\"c\":\"acme-agent\",\"m\":{\"a\":1},\"n\":\"kept\"}'
    anfs_layers_add s --json '{\"c\":{\"harness\":\"acme-agent\",\"arm\":\"task\"},\"m\":\"none\",\"n\":null}' --label space.yml
    anfs_layers_merge
    anfs_layers_yaml; anfs_layers_get .c; echo \"\$REPLY \$ANFS_LAYERS_FROM\"; anfs_layers_get .n; echo \"\$REPLY \$ANFS_LAYERS_FROM\""
  [ "$status" -eq 0 ]
  cat > "$D/want" <<'Y'
c:
  harness: acme-agent  # space.yml
  arm: task  # space.yml
m: none  # space.yml
n: kept  # d
{"harness":"acme-agent","arm":"task"} s
"kept" d
Y
  diff <(printf '%s\n' "$output") "$D/want"
  run L "anfs_layers_add d --json '{\"a\":1}'; anfs_layers_merge; anfs_layers_get .b"
  [ "$status" -eq 1 ]
}

@test "imply: a value no layer states, commented implied (or its label); a stated one is kept" {
  run L "anfs_layers_add machine --json '{\"acme\":{\"priority\":3}}'
    anfs_layers_merge
    anfs_layers_imply .acme.origin '\"acme\"'
    anfs_layers_imply .acme.priority 9
    anfs_layers_imply .acme.ui false \"wsm's default\"
    anfs_layers_yaml; anfs_layers_json"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "acme:" ]
  [ "${lines[1]}" = "  priority: 3  # machine" ]
  [ "${lines[2]}" = "  origin: acme  # implied" ]
  [ "${lines[3]}" = "  ui: false  # wsm's default" ]
  [ "$(yq -p json -r '.provenance[".acme.origin"]' <<< "${lines[4]}")" = implied ]
}

@test "set and note: a caller's own merge, its layers named; - is in the values only; a note on a key" {
  run L "anfs_layers_set .orgs '{}' -
    anfs_layers_key acme.io; p=\".orgs\$REPLY\"
    anfs_layers_note \"\$p\" 'refused: it calls itself acme'
    anfs_layers_set \"\$p.refused\" true -
    anfs_layers_set \"\$p.origin\" '\"acme-io\"' machine
    anfs_layers_set \"\$p.prio\" 2 org
    anfs_layers_yaml; anfs_layers_values; anfs_layers_json"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "orgs:" ]
  [ "${lines[1]}" = '  acme.io:  # refused: it calls itself acme' ]
  [ "${lines[2]}" = "    origin: acme-io  # machine" ]
  [ "${lines[3]}" = "    prio: 2  # org" ]
  [ "${lines[4]}" = '{"orgs":{"acme.io":{"refused":true,"origin":"acme-io","prio":2}}}' ]
  [ "$(yq -p json -o json -I0 '.provenance' <<< "${lines[5]}")" = '{".orgs[\"acme.io\"].origin":"machine",".orgs[\"acme.io\"].prio":"org"}' ]
  # the YAML reads back as the values, the key with a dot quoted
  [ "$(printf '%s\n' "${lines[@]:0:4}" | yq -r '.orgs["acme.io"].origin')" = acme-io ]
}

@test "yaml: a string that reads as another type is quoted; lists of maps; empty ones; keys quoted" {
  cat > "$D/v.json" <<'J'
{"s":"true","n":"3","q":"a: b","e":"","x":"it\"s","l":[{"a":1,"b":["x"]},"y"],"em":{},"el":[],"a b":1}
J
  run L "anfs_layers_add d --file $D/v.json; anfs_layers_merge; anfs_layers_yaml"
  [ "$status" -eq 0 ]
  cat > "$D/want" <<'Y'
s: "true"  # d
n: "3"  # d
q: "a: b"  # d
e: ""  # d
x: "it\"s"  # d
l:  # d
  - a: 1
    b:
      - x
  - y
em: {}  # d
el: []  # d
"a b": 1  # d
Y
  diff <(printf '%s\n' "$output") "$D/want"
  [ "$(yq -o json -I0 '.' <<< "$output")" = '{"s":"true","n":"3","q":"a: b","e":"","x":"it\"s","l":[{"a":1,"b":["x"]},"y"],"em":{},"el":[],"a b":1}' ]
}

@test "errors: an unreadable layer, a bad rule, a bad option, a bad path are 1 with the reason" {
  printf 'a: [\n' > "$D/bad.yml"
  run L "anfs_layers_add d --file $D/bad.yml; anfs_layers_merge || { echo \"\$ANFS_LAYERS_ERR\"; exit 3; }"
  [ "$status" -eq 3 ]
  [[ "$output" == "d: $D/bad.yml cannot be read as YAML" ]]
  run L "anfs_layers_rule .a sometimes || { echo \"\$ANFS_LAYERS_ERR\"; exit 3; }"
  [ "$status" -eq 3 ]
  [[ "$output" == *"not merge, override, replace, union, refuse or tighten"* ]]
  run L "anfs_layers_add d --path x || { echo \"\$ANFS_LAYERS_ERR\"; exit 3; }"
  [ "$status" -eq 3 ]
  run L "anfs_layers_set 'a b' 1 x || { echo \"\$ANFS_LAYERS_ERR\"; exit 3; }"
  [ "$status" -eq 3 ]
  [[ "$output" == *"is not a path"* ]]
  run L "anfs_layers_add d --json '[1]'; anfs_layers_merge || { echo \"\$ANFS_LAYERS_ERR\"; exit 3; }"
  [ "$status" -eq 3 ]
  [ "$output" = "d: not a map" ]
}

@test "reset: nothing kept from before" {
  run L "anfs_layers_add d --json '{\"a\":1}'; anfs_layers_merge; anfs_layers_reset
    anfs_layers_add e --json '{\"b\":2}'; anfs_layers_merge; anfs_layers_json"
  [ "$(yq -p json -o json -I0 '[.values, .provenance, (.layers | length)]' <<< "$output")" = '[{"b":2},{".b":"e"},1]' ]
}

@test "add --file with --json: the JSON is the layer, the file where it was read" {
  run L "anfs_layers_add s --file $D/default.yml --json '{\"a\":1}'; anfs_layers_merge; anfs_layers_json"
  [ "$(yq -p json -o json -I0 '[.values, .layers[0].file]' <<< "$output")" = "[{\"a\":1},\"$D/default.yml\"]" ]
}

@test "pairs: a flat map the caller holds, no yq; with --json and --file layers, one yq each kind, the same merge" {
  run L "p=(x '\"1\"' 'y.z' 2 n null); q=(x '\"3\"')
    anfs_layers_add lo --pairs p
    anfs_layers_add hi --pairs q --at .t
    anfs_layers_add f --json '{\"t\":{\"w\":true}}'
    anfs_layers_add g --json '{\"x\":\"4\"}'
    anfs_layers_add m --file $D/machine.yml
    anfs_layers_merge
    anfs_layers_yaml; anfs_layers_json"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = 'x: "4"  # g' ]
  [ "${lines[1]}" = 'y.z: 2  # lo' ]
  [ "${lines[2]}" = 't:' ]
  [ "${lines[3]}" = '  x: "3"  # hi' ]
  [ "${lines[4]}" = '  w: true  # f' ]
  [ "$(yq -p json -o json -I0 '.provenance' <<< "${lines[-1]}")" = '{".x":"g","[\"y.z\"]":"lo",".t.x":"hi",".t.w":"f",".organizations.acme.priority":"m",".organizations.anfs.resolve":"m",".organizations.anfs.ui":"m"}' ]
  # a map or a list is no pair; a layer that cannot be read is still named, the batch notwithstanding
  run L "p=(k '{\"a\":1}'); anfs_layers_add bad --pairs p"
  [ "$status" -ne 0 ]
  run L "anfs_layers_add a --json '{\"x\":1}'; anfs_layers_add b --json '{nope'; anfs_layers_merge || echo \"\$ANFS_LAYERS_ERR\""
  [ "$output" = "b: its JSON cannot be read" ]
}

@test "tighten: a policy's looser value is not applied and said; a --default layer binds none, an --override one may loosen" {
  run L "anfs_layers_rule .g.level tighten off warn block
    anfs_layers_add md --json '{\"g\":{\"level\":\"block\"}}' --default
    anfs_layers_add root --json '{\"g\":{\"level\":\"warn\"}}'
    anfs_layers_add sub --json '{\"g\":{\"level\":\"off\"}}'
    anfs_layers_add deep --json '{\"g\":{\"level\":\"block\",\"x\":1}}'
    anfs_layers_add deeper --json '{\"g\":{\"level\":\"warn\"}}'
    anfs_layers_merge
    anfs_layers_get .g.level; echo \"\$REPLY \$ANFS_LAYERS_FROM\"
    printf '%s\n' \"\${ANFS_LAYERS_LOOSE[@]}\" | tr '\037' '|'"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = '"block" deep' ]
  [ "${lines[1]}" = '.g.level|sub|"off"|"warn"|root' ]
  [ "${lines[2]}" = '.g.level|deeper|"warn"|"block"|deep' ]
  run L "anfs_layers_rule .g.level tighten off warn block
    anfs_layers_add root --json '{\"g\":{\"level\":\"block\"}}'
    anfs_layers_add sub --json '{\"g\":{\"level\":\"loud\"}}'
    anfs_layers_add over --json '{\"g\":{\"level\":\"off\"}}' --override
    anfs_layers_merge
    anfs_layers_get .g.level; echo \"\$REPLY \$ANFS_LAYERS_FROM \${#ANFS_LAYERS_LOOSE[@]}\""
  [ "$output" = '"off" over 0' ]
  run L "anfs_layers_rule .g tighten off"
  [ "$status" -ne 0 ]
}

@test "policies: lib/anfs/policies, the one place; anfs_layers_policies declares a cascade's own, its prefix taken off" {
  run L "anfs_policies_read; printf '%s\n' \"\${ANFS_POLICIES[@]}\" | tr '\037' '|'"
  [[ "$output" == *'.agents.hooks.before-edit.guard.level|off warn block|agm'* ]]
  [[ "$output" == *'.approvals.merge|auto person|anfsd'* ]]
  run L "anfs_layers_policies .agents.hooks; printf '%s=%s\n' \"\${_ALY_R_PAT[@]}\" \"\${_ALY_R_ORDER[@]}\""
  [ "$output" = $'.before-edit.guard.level=off warn block' ] || [ "${lines[0]}" = '.before-edit.guard.level=off warn block' ]
}
