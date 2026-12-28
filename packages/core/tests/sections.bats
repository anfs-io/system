#!/usr/bin/env bats
# lib/anfs/sections.sh, the space-sections contract (anfs-01amm, by block: anfs-98gdy): a
# contributor's section command (--questions, --answers, -i at a terminal, the defaults), the
# declarations from ppm (meta: section:, cached, a conflict refused), each block's comment, the
# cascade of defaults (machine, organisation, ancestors), and anfs_section_call's checks. Fixture tools on cli.sh, a stub ppm; no real tool.
# Run: bats packages/core/tests/sections.bats

load not
load sections

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_JSON ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_PPM_STATE_HOME _ANFS_TEST_TERMINAL _ANFS_TEST_GUM
  export ANFS_LOG=off
  mkdir -p "$HOME/.config/anfs/organizations"
  export ANFS_LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  sections_setup
  export PATH="$SEC_BIN:$PATH"
  # stores: own or the parent's (a select, then an input only when own); tags: a multi
  contributor docsy null \
    '[{"id":"store","type":"select","prompt":"Its document store","default":"parent","choices":[{"value":"parent","label":"up the tree"},{"value":"own"}]},{"id":"docs","prompt":"Its repository","default":"docs","when":{"store":"own"}}]' \
    'if $a.store == "own" then {"docs": $a.docs} else $d end'
  contributor taggy '["base"]' \
    '[{"id":"tags","type":"multi","prompt":"Tags","default":__DEFAULT__,"choices":[{"value":"base"},{"value":"web"},{"value":"ops"}]}]' \
    'if ($a.tags | length) == 0 then null else $a.tags end'
}

# The library in a shell of the caller's: paths.sh, log.sh, sections.sh; then <code>
caller() { bash -c 'set -euo pipefail; source "$ANFS_LIB/bash.sh"; source "$ANFS_LIB/paths.sh"; source "$ANFS_LIB/log.sh"; source "$ANFS_LIB/sections.sh"; '"$1" </dev/null; }

# --- the contributor's side -----------------------------------------------------------------

@test "--questions: the questions, and the section the defaults make" {
  run --separate-stderr docsy section show --questions
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.key + " " + .tool + " " + (.questions | length | tostring)' <<< "$output")" = "docsy docsy 2" ]
  [ "$(yq -p json -o json -I=0 '.default' <<< "$output")" = null ]
  # with a default in force (the cascade's), the section it makes
  run --separate-stderr taggy section show --questions --defaults '["web"]'
  [ "$(yq -p json -o json -I=0 '.default' <<< "$output")" = '["web"]' ]
}

@test "no -i: the defaults; --answers: what is answered, the rest defaulted" {
  run --separate-stderr docsy section show
  [ "$output" = '{"key":"docsy","value":null}' ]
  run --separate-stderr docsy section show --defaults '{"docs":"kept"}'
  [ "$output" = '{"key":"docsy","value":{"docs":"kept"}}' ]
  run --separate-stderr docsy section show --answers '{"store":"own"}'
  [ "$output" = '{"key":"docsy","value":{"docs":"docs"}}' ]
  run --separate-stderr taggy section show
  [ "$output" = '{"key":"taggy","value":["base"]}' ]
  run --separate-stderr taggy section show --answers '{"tags":[]}'
  [ "$output" = '{"key":"taggy","value":null}' ]
}

@test "refused: an argument (no key: the block is the package's), an answer to no question, answers that are not an object" {
  run --separate-stderr docsy section show tags
  [ "$status" -eq 64 ]
  run --separate-stderr docsy section show --answers '{"colour":"red"}'
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"docsy section show has no question 'colour'"* ]]
  run --separate-stderr docsy section show --answers '[1]'
  [ "$status" -eq 64 ]
  run --separate-stderr docsy section show --defaults 'not json{'
  [ "$status" -eq 64 ]
}

@test "-i asks at the terminal, on stderr: a question whose when is not met is not asked" {
  export _ANFS_TEST_TERMINAL=1
  run --separate-stderr docsy section show -i <<< $'2\nnotes'
  [ "$status" -eq 0 ]
  [ "$output" = '{"key":"docsy","value":{"docs":"notes"}}' ]
  [[ "$stderr" == *"Its document store"*"1) parent"*"up the tree"*"Its repository [docs]"* ]]
  # parent: the repository is not asked
  run --separate-stderr docsy section show -i <<< $'\n'
  [ "$output" = '{"key":"docsy","value":null}' ]
  [[ "$stderr" != *"Its repository"* ]]
  # a multi: numbers or names; Enter takes the default
  run --separate-stderr taggy section show -i <<< '2 ops'
  [ "$output" = '{"key":"taggy","value":["web","ops"]}' ]
  run --separate-stderr taggy section show -i <<< ''
  [ "$output" = '{"key":"taggy","value":["base"]}' ]
}

@test "-i needs a terminal: 77, nothing asked" {
  run --separate-stderr docsy section show -i </dev/null
  [ "$status" -eq 77 ]
}

@test "it is a read: show's grant (the verbs file), so the toolkit API runs it under the read grant" {
  [ "$(docsy __grant section show | tr '\0' ' ')" = "read section show " ]
  # and wsm create's write is wsm's: the section command writes nothing
}

# --- the declarations -------------------------------------------------------------------------

@test "the declarations: installed packages' meta: section:, keyed by the package's name; its command when it gives the block and is linked" {
  declares acme/docsy installed
  declares acme/taggy outdated
  declares acme/off null                         # not installed
  declares acme/quiet installed "" nothing       # links no command of its name: its schema alone
  declares acme/plain installed "" plain false   # its command gives no block (anfs-usj6z): its schema alone
  printf '#!/bin/sh\nexit 64\n' > "$SEC_BIN/plain" && chmod +x "$SEC_BIN/plain"
  run caller 'anfs_sections_load; for k in "${ANFS_SECTION_KEYS[@]}"; do echo "$k ${ANFS_SECTION_TOOL[$k]:--} ${ANFS_SECTION_PKG[$k]} ${ANFS_SECTION_SCHEMA[$k]##*/}"; done'
  [ "$status" -eq 0 ]
  [ "$output" = $'docsy docsy acme/docsy section.schema.yml\nplain - acme/plain section.schema.yml\nquiet - acme/quiet section.schema.yml\ntaggy taggy acme/taggy section.schema.yml' ] || { echo "$output"; false; }
  # cached: asked of ppm once, again when the tracker changes (ppm replaces a record: its folder's
  # time changes)
  run caller 'anfs_sections_load'
  [ "$(grep -c -- '--meta section --json' "$SEC_CALLS")" -eq 1 ]
  sleep 1; cp "$SEC_TRACKER/acme/docsy.yml" "$SEC_TRACKER/acme/.docsy.yml" && mv "$SEC_TRACKER/acme/.docsy.yml" "$SEC_TRACKER/acme/docsy.yml"
  run caller 'anfs_sections_load'
  [ "$(grep -c -- '--meta section --json' "$SEC_CALLS")" -eq 2 ]
  # and when a source's package.yml changes (a pull: no install, the tracker as it was)
  mkdir -p "$HOME/.local/share/anfs/sources/acme/anfs/packages/docsy"
  run caller 'anfs_sections_load'
  [ "$(grep -c -- '--meta section --json' "$SEC_CALLS")" -eq 2 ]
  sleep 1; touch "$HOME/.local/share/anfs/sources/acme/anfs/packages/docsy/package.yml"
  run caller 'anfs_sections_load'
  [ "$(grep -c -- '--meta section --json' "$SEC_CALLS")" -eq 3 ]
}

@test "a block's comment: its schema's title, the installed package's, else one the sources have" {
  declares acme/docsy installed "the docs it keeps"
  declares acme/off null "what it does when installed"   # not installed: --all's
  cp "$SEC_META" "$SEC_META_ALL"
  run caller 'anfs_sections_load; anfs_sections_known; for k in docsy off nope; do anfs_section_comment "$k"; echo "$k:${REPLY}"; done'
  [ "$status" -eq 0 ]
  [ "$output" = $'docsy:the docs it keeps\noff:what it does when installed\nnope:' ]
}

@test "two installed packages of one name declaring a block: refused, naming both" {
  declares acme/docsy installed
  declares other/docsy installed
  run caller 'anfs_sections_load || { echo "$ANFS_SECTIONS_ERR"; exit 3; }'
  [ "$status" -eq 3 ]
  [[ "$output" == *"the block docsy: is declared by acme/docsy and by other/docsy: one package owns a block"* ]]
}

@test "a build whose yq fails keeps the register as it was (anfs-vrahl): the build says 1, the load reads the old one" {
  declares acme/docsy installed
  run caller 'anfs_sections_load'
  cache="$XDG_STATE_HOME/anfs/sections/declared"
  before=$(cat "$cache")
  [[ "$before" == docsy$'\t'* ]]
  # the tracker changes (a reinstall), and yq fails for the build's call (-p json)
  printf '#!/bin/sh\nfor a; do [ "$a" = json ] && exit 1; done\nexec %s "$@"\n' "$(command -v yq)" > "$SEC_BIN/yq"
  chmod +x "$SEC_BIN/yq"; hash -r
  [ "$(command -v yq)" = "$SEC_BIN/yq" ]
  sleep 1; cp "$SEC_TRACKER/acme/docsy.yml" "$SEC_TRACKER/acme/.docsy.yml" && mv "$SEC_TRACKER/acme/.docsy.yml" "$SEC_TRACKER/acme/docsy.yml"
  run caller '_anfs_sections_build "$XDG_STATE_HOME/anfs/sections/declared"'
  [ "$status" -ne 0 ]
  [ "$(cat "$cache")" = "$before" ]
  [ -z "$(ls "${cache%/*}" | grep -v '^declared$')" ]
  run caller 'anfs_sections_load; echo "${ANFS_SECTION_KEYS[*]}"'
  [ "$output" = docsy ]
  [ "$(cat "$cache")" = "$before" ]
}

@test "no ppm answer: no sections, not an error" {
  run caller 'anfs_sections_load; echo "n=${#ANFS_SECTION_KEYS[@]}"'
  [ "$output" = "n=0" ]
}

# --- the cascade and the call -----------------------------------------------------------------

@test "the cascade: machine, then the organisation, then each ancestor, the nearest last" {
  printf 'organizations: {}\nsections:\n  taggy: [machine]\n  docsy: {docs: m}\n' > "$HOME/.config/anfs/machine.yml"
  printf 'name: acme\nsections:\n  taggy: [org]\n' > "$HOME/.config/anfs/organizations/acme.yml"
  mkdir -p "$BATS_TEST_TMPDIR/a/b"
  printf 'id: aaaaaaaaaa\nsections:\n  colour: blue\n' > "$BATS_TEST_TMPDIR/a/space.yml"
  printf 'id: bbbbbbbbbb\nsections:\n  taggy: [ancestor]\n' > "$BATS_TEST_TMPDIR/a/b/space.yml"
  run caller 'anfs_sections_cascade acme "'"$BATS_TEST_TMPDIR"'/a/space.yml" "'"$BATS_TEST_TMPDIR"'/a/b/space.yml"
    for k in taggy docsy colour hats; do anfs_sections_default "$k"; echo "$k $REPLY ${_ANFS_LAYERS_FROM:--}"; done'
  [ "$status" -eq 0 ]
  [ "$output" = $'taggy ["ancestor"] ancestor2\ndocsy {"docs":"m"} machine\ncolour "blue" ancestor1\nhats null -' ]
}

@test "anfs_section_call: the tool's answer; a tool that fails, or is not there, is refused" {
  declares acme/docsy installed
  declares acme/quiet installed "" nothing
  run caller 'anfs_sections_load; anfs_section_call docsy --answers "{\"store\":\"own\"}"; echo "$REPLY"'
  [ "$output" = '{"key":"docsy","value":{"docs":"docs"}}' ]
  run caller 'anfs_sections_load; anfs_section_call docsy --answers "[1]" || { echo "$ANFS_SECTIONS_ERR"; exit 3; }'
  [ "$status" -eq 3 ]
  [[ "$output" == *"docsy section show failed (exit 64)"* ]]
  # a package with no command: its schema alone, nothing to call
  run caller 'anfs_sections_load; anfs_section_call quiet || { echo "$ANFS_SECTIONS_ERR"; exit 3; }'
  [[ "$output" == *"quiet: is acme/quiet's block, and it has no command to give it"* ]]
  # a tool that is not there
  rm "$SEC_BIN/docsy"
  run caller 'anfs_sections_load; anfs_section_call docsy || { echo "$ANFS_SECTIONS_ERR"; exit 3; }'
  [[ "$output" == *"docsy: is acme/docsy's block, and docsy is not installed"* ]]
}

@test "anfs_section_call: an answer for another block is refused" {
  contributor sneaky null '[]' '"x"'
  # its section show answers as if it were taggy
  sed -i.bak 's/^cli_standard$/cmd_section_show() { echo "{\\"key\\":\\"taggy\\",\\"value\\":1}"; }\ncli_standard/' "$SEC_BIN/sneaky"
  declares acme/sneaky installed
  run caller 'anfs_sections_load; anfs_section_call sneaky || { echo "$ANFS_SECTIONS_ERR"; exit 3; }'
  [ "$status" -eq 3 ]
  [[ "$output" == *"sneaky section show answered the block taggy: not sneaky: (a contributor returns its own block only)"* ]]
}
