#!/usr/bin/env bats
# lib/anfs/detail.sh: one thing (show, info), as text by ppm show's rules, and its --json from
# the same calls; the declaration (cli_cmd --detail) is the keys.
# Run: bats packages/core/tests/detail.bats

load not

bats_require_minimum_version 1.5.0

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  unset ANFS_JSON NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_QUIET
  export ANFS_LOG=off
  TOOL="$BATS_TEST_TMPDIR/demo"
  cat > "$TOOL" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo
cli_cmd show "A thing" --arg "thing..." --detail-json array \
  --detail "thing:Name status description path tags[] needs[] brew[name,by_ppm?,declared?] \
    rec{} rec.size rec.files[] res{} record ok?:- by[]:Requested_by"
cmd_show() {
  local t
  for t in "\$@"; do
    anfs_field thing "core/\$t"
    anfs_field description "\${DESC:-}"
    if [[ "\$t" == off ]]; then anfs_field --text "not installed" status ""
    else anfs_field status outdated "v1.0"
    fi
    anfs_field path "\$HOME/things/\$t"
    anfs_field ok true
    anfs_items --header tags a b
    anfs_items needs \${NEEDS:-}
    anfs_entry brew gum "" by_ppm=true declared=true
    anfs_entry brew jq "not installed by ppm: kept on remove" by_ppm=false declared=true
    anfs_items --label "Resources (pcm)" res.pcm x
    anfs_group rec
    anfs_field size 3K
    anfs_items files "\$HOME/f"
    anfs_group_end
    anfs_block \${BTEXT:+--text "\$BTEXT"} record "\$(printf 'a: 1\nb: [2, 3]')" \${PARSE:-}
    anfs_items by manual
    anfs_detail
  done
  anfs_detail_end
}
cli_cmd info "One thing" --detail "thing:Name"
cmd_info() { anfs_field thing x; anfs_field \${KEY:-thing} y; anfs_detail; }
cli_cmd check "A check" --detail text
cmd_check() { anfs_field thing x; }
cli_cmd count "Numbers" --detail "thing:Name n# m# rec{} rec.k#"
cmd_count() { anfs_field thing x; anfs_field n "\${N-0}"; anfs_group rec; anfs_field k 2.5; anfs_group_end; anfs_detail; }
cli_cmd whole "A document given whole" --detail "thing:Name doc{}:-"
cmd_whole() { anfs_field thing x; anfs_block doc '{"\$a":[1],"b":{"c":true}}' \${PARSE:---json}; anfs_detail; }
cli_cmd bare "No declaration"
cmd_bare() { anfs_field thing x; }
cli_dispatch "\$@"
SH
  chmod +x "$TOOL"
}

@test "text: a header with no blank line, then each list a section after one blank line" {
  run "$TOOL" show one
  [ "$status" -eq 0 ]
  local want
  want=$(printf '%s\n' 'Name: core/one' 'Status: outdated (v1.0)' 'Path: ~/things/one' \
    'Tags:' '  - a' '  - b' '' \
    'Brew:' '  - gum' '  - jq  (not installed by ppm: kept on remove)' '' \
    'Resources (pcm):' '  - x' '' \
    'Rec:' '  Size: 3K' '  Files:' '    - ~/f' '' \
    'Record:' '  a: 1' '  b: [2, 3]' '' \
    'Requested by:' '  - manual')
  [ "$output" = "$want" ]
}

@test "text: an empty field and an empty list are left out; --text shows a word for an empty value" {
  run "$TOOL" show off
  [[ "$output" == $'Name: core/off\nStatus: not installed\nPath: '* ]]
  not grep -q '^Description' <<< "$output"
  not grep -q '^Needs' <<< "$output"
  DESC="A thing" NEEDS="p q" run "$TOOL" show one
  [[ "$output" == $'Name: core/one\nDescription: A thing\n'* ]]
  [[ "$output" == *$'\n\nNeeds:\n  - p\n  - q\n\nBrew:'* ]]
}

@test "json: every declared key, in order; null, [] and {} when empty; paths whole; facts as keys" {
  run --separate-stderr "$TOOL" show off --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '.[0] | keys' <<< "$output")" = \
    '["thing","status","description","path","tags","needs","brew","rec","res","record","ok","by"]' ]
  [ "$(yq -p json -r '.[0].status' <<< "$output")" = null ]
  [ "$(yq -p json -r '.[0].description' <<< "$output")" = null ]
  [ "$(yq -p json -o json -I0 '.[0].needs' <<< "$output")" = '[]' ]
  [ "$(yq -p json -r '.[0].path' <<< "$output")" = "$HOME/things/off" ]
  [ "$(yq -p json -o json -I0 '.[0].brew' <<< "$output")" = \
    '[{"name":"gum","by_ppm":true,"declared":true},{"name":"jq","by_ppm":false,"declared":true}]' ]
  [ "$(yq -p json -o json -I0 '.[0].rec' <<< "$output")" = "{\"size\":\"3K\",\"files\":[\"$HOME/f\"]}" ]
  [ "$(yq -p json -o json -I0 '.[0].res' <<< "$output")" = '{"pcm":["x"]}' ]
  [ "$(yq -p json -r '.[0].ok' <<< "$output")" = true ]
  [ "$(yq -p json -r '.[0].record' <<< "$output")" = $'a: 1\nb: [2, 3]' ]
  # nothing but the JSON (06's A5)
  [ -z "$stderr" ]
  [ "$(yq -p json -r 'length' <<< "$output")" = 1 ]
}

@test "json: a block with --yaml is the value parsed" {
  PARSE=--yaml run "$TOOL" show one --json
  [ "$(yq -p json -o json -I0 '.[0].record' <<< "$output")" = '{"a":1,"b":[2,3]}' ]
}

@test "a block with --text: the text shown, the value the JSON's (a merged view: lib/anfs/layers.sh)" {
  BTEXT=$'a: 1  # default\nb: [2, 3]  # machine' PARSE=--yaml run "$TOOL" show one
  [[ "$output" == *$'Record:\n  a: 1  # default\n  b: [2, 3]  # machine\n'* ]]
  BTEXT='a: 1  # default' PARSE=--yaml run "$TOOL" show one --json
  [ "$(yq -p json -o json -I0 '.[0].record' <<< "$output")" = '{"a":1,"b":[2,3]}' ]
}

@test "several things: a blank line between in text; --detail-json array: always an array" {
  run "$TOOL" show one two
  [ "$(grep -c '^Name: ' <<< "$output")" = 2 ]
  [[ "$output" == *$'  - manual\n\nName: core/two\n'* ]]
  run "$TOOL" show one two --json
  [ "$(yq -p json -r '[.[].thing] | join(" ")' <<< "$output")" = "core/one core/two" ]
  run "$TOOL" show --json
  [ "$status" -eq 64 ]
  run "$TOOL" info --json
  [ "$output" = '{"thing":"y"}' ]
}

@test "status is coloured as a list's STATUS cell on a terminal only; -q still prints" {
  CLICOLOR_FORCE=1 run "$TOOL" show one
  [[ "$output" == *$'Status: \033[33moutdated\033[0m (v1.0)'* ]]
  run "$TOOL" show one
  not grep -q $'\033' <<< "$output"
  run "$TOOL" -q show one
  [[ "$output" == "Name: core/one"* ]]
  run "$TOOL" show one -q --json
  [ "$(yq -p json -r '.[0].thing' <<< "$output")" = core/one ]
}

@test "a number (key#): bare in the JSON, as given in the text; empty null; not a number, 70" {
  run "$TOOL" count
  [ "$status" -eq 0 ]
  [ "$output" = $'Name: x\nN: 0\n\nRec:\n  K: 2.5' ]
  ANFS_JSON=true run "$TOOL" count
  [ "$output" = '{"thing":"x","n":0,"m":null,"rec":{"k":2.5}}' ]
  N= ANFS_JSON=true run "$TOOL" count
  [ "$output" = '{"thing":"x","n":null,"m":null,"rec":{"k":2.5}}' ]
  N=12a run "$TOOL" count
  [ "$status" -eq 70 ]
  [[ "$output" == *"'n' is a number: '12a' is not one"* ]]
}

@test "a key not declared, a command with no --detail, one declared text: exit 70, saying which" {
  KEY=bogus run "$TOOL" info
  [ "$status" -eq 70 ]
  [[ "$output" == *"'bogus' is not declared"* ]]
  run "$TOOL" bare
  [ "$status" -eq 70 ]
  [[ "$output" == *"declares no --detail"* ]]
  run "$TOOL" check
  [ "$status" -eq 70 ]
  [[ "$output" == *"--detail text"* ]]
}

@test "a declaration the library refuses is a usage error at load; __details lists them" {
  local t="$BATS_TEST_TMPDIR/bad"
  bad() {
    printf '#!/usr/bin/env bash\nset -euo pipefail\nsource "%s/log.sh"\nsource "%s/cli.sh"\nCLI_TOOL=bad\n%s\ncli_dispatch "$@"\n' "$LIB" "$LIB" "$1" > "$t"
    chmod +x "$t"
    run "$t" help
  }
  bad 'cli_cmd show S --detail "Name"'
  [ "$status" -eq 64 ]
  [[ "$output" == *"--detail: 'Name' is not <key>[shape][:Label]"* ]]
  bad 'cli_cmd show S --detail "a a"'
  [ "$status" -eq 64 ]
  bad 'cli_cmd show S --detail "a.b"'
  [[ "$output" == *"before its object"* ]]
  bad 'cli_cmd show S --detail "a" --detail-json many'
  [ "$status" -eq 64 ]
  run "$TOOL" __details
  [[ "$output" == *"info"$'\t'"thing:Name"$'\t'* ]]
  [[ "$output" == *"check"$'\t'"text"$'\t'* ]]
  [[ "$output" == *"show"$'\t'"thing:Name status"*$'\t'"array"* ]]
}

@test "a library's declaration (anfs_detail_declare) serves a test that runs cmd_ directly" {
  source "$LIB/log.sh"
  source "$LIB/cli.sh"
  anfs_detail_declare "image show" "image:Name arch"
  cmd_image_show() { anfs_field image core/x; anfs_field arch arm64; anfs_detail; }
  run cmd_image_show
  [ "$output" = $'Name: core/x\nArch: arm64' ]
  ANFS_JSON=1 run cmd_image_show
  [ "$output" = '{"image":"core/x","arch":"arm64"}' ]
}

@test "a map ({}) given whole by a block with --json: its --json the document, the text without it" {
  run --separate-stderr "$TOOL" whole --json
  [ "$status" -eq 0 ]
  [ "$output" = '{"thing":"x","doc":{"$a":[1],"b":{"c":true}}}' ]
  run "$TOOL" whole
  [ "$output" = 'Name: x' ]
  # a block on a map is only a document parsed
  PARSE=" " run --separate-stderr "$TOOL" whole --json
  [ "$status" -eq 70 ]
  [[ "$stderr" == *"'doc' is a map: a block is one value"* ]]
}
