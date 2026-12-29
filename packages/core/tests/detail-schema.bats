#!/usr/bin/env bats
# cli_cmd --detail-schema <key>=<function> (cli.sh, methods.sh's _am_detail_given): a {} key's JSON
# Schema in the toolkit API given by the tool's function, called for __schema only, never on a run;
# a function that fails leaves the open object and a warning, __schema still one object; a
# declaration that names no {} key, or is not <key>=<function>, is refused at load.
# Run: _ANFS_TEST_UNSET=<a harness's variable prefix> timeout 120 /opt/homebrew/bin/bats packages/core/tests/detail-schema.bats </dev/null

load not

bats_require_minimum_version 1.5.0

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  unset ANFS_JSON NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_QUIET
  export ANFS_LOG=off CALLED="$BATS_TEST_TMPDIR/called"
  TOOL="$BATS_TEST_TMPDIR/demo"
  cat > "$TOOL" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo
cli_cmd show "A thing" --arg "thing" --detail "thing:Name fields{} rest{}" \
  --detail-schema fields=_demo_fields
_demo_fields() {
  echo called >> "\$CALLED"
  [[ -z "\${FAIL:-}" ]] || return 1
  if [[ -n "\${OUT:-}" ]]; then printf '%s\n' "\$OUT"; return 0; fi
  printf '%s\n' '{"type":"object","properties":{"id":{"type":"string"},"tags":{"type":"array","items":{"type":"string"}}}}'
}
cmd_show() { anfs_field thing "\$1"; anfs_field fields.id x; anfs_detail; }
cli_dispatch "\$@"
SH
  chmod +x "$TOOL"
}

# The result schema of demo.show, from __schema
result() { "$TOOL" __schema | jq -c '.methods[] | select(.name == "demo.show") | .result.schema'; }

@test "the key's schema is the function's, under the key; another {} stays the open object" {
  run --separate-stderr result
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "$(jq -c '.properties.fields' <<< "$output")" = \
    '{"type":"object","properties":{"id":{"type":"string"},"tags":{"type":"array","items":{"type":"string"}}}}' ]
  [ "$(jq -c '.properties.rest' <<< "$output")" = '{"type":"object","additionalProperties":true}' ]
  [ "$(jq -c '.properties.thing' <<< "$output")" = '{"type":["string","null"]}' ]
}

@test "the function is called for __schema only, never on a run" {
  run --separate-stderr "$TOOL" show one --json
  [ "$status" -eq 0 ]
  [ "$output" = '{"thing":"one","fields":{"id":"x"},"rest":{}}' ]
  [ ! -e "$CALLED" ]
  run "$TOOL" show one
  [ ! -e "$CALLED" ]
  "$TOOL" __schema >/dev/null
  [ "$(wc -l < "$CALLED")" -eq 1 ]
}

@test "a function that fails, or prints no object: the open object and a warning; __schema one object" {
  FAIL=1 run --separate-stderr "$TOOL" __schema
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"demo: __schema: show's fields: its schema (_demo_fields) failed: an open object"* ]]
  [ "$(jq -c '.methods[] | select(.name == "demo.show") | .result.schema.properties.fields' <<< "$output")" = \
    '{"type":"object","additionalProperties":true}' ]
  [ "$(jq -r 'type' <<< "$output")" = object ]
  OUT="not json" run --separate-stderr "$TOOL" __schema
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"its schema (_demo_fields) failed"* ]]
  [ "$(jq -c '.methods[] | select(.name == "demo.show") | .result.schema.properties.fields' <<< "$output")" = \
    '{"type":"object","additionalProperties":true}' ]
}

@test "refused at load: not <key>=<function>, or a key that is no {} of its --detail" {
  local bad="$BATS_TEST_TMPDIR/bad" decl
  for decl in "fields" "Fields=x" "thing=_f" "nope=_f"; do
    cat > "$bad" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=bad
cli_cmd show "A thing" --detail "thing:Name fields{}" --detail-schema "$decl"
cmd_show() { :; }
cli_dispatch "\$@"
SH
    chmod +x "$bad"
    run --separate-stderr "$bad" show
    [ "$status" -ne 0 ]
    [[ "$stderr" == *"--detail-schema"* ]]
  done
}
