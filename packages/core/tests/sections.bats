#!/usr/bin/env bats
# lib/anfs/sections.sh, the space-sections contract (anfs-01amm): a contributor's section command
# (--questions, --answers, -i at a terminal, the defaults), the declarations from ppm (meta:
# sections:, cached, a conflict refused), the cascade of defaults (machine, organisation,
# ancestors), and anfs_section_call's checks. Fixture tools on cli.sh, a stub ppm; no real tool.
# Run: bats packages/core/tests/sections.bats

load not
load sections

unset ANFS_WORK ANFS_WORK_SAID
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_JSON ANFS_STATE_HOME ANFS_CONFIG_HOME PPM_STATE_HOME ANFS_TEST_TERMINAL ANFS_TEST_GUM
  export ANFS_LOG=off
  mkdir -p "$HOME/.config/anfs/organizations"
  export ANFS_LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  sections_setup
  export PATH="$SEC_BIN:$PATH"
  # stores: own or the parent's (a select, then an input only when own); tags: a multi
  contributor docsy stores null \
    '[{"id":"store","type":"select","prompt":"Its docs store","default":"parent","choices":[{"value":"parent","label":"up the tree"},{"value":"own"}]},{"id":"docs","prompt":"Its repository","default":"docs","when":{"store":"own"}}]' \
    'if $a.store == "own" then {"docs": $a.docs} else $d end'
  contributor taggy tags '["base"]' \
    '[{"id":"tags","type":"multi","prompt":"Tags","default":__DEFAULT__,"choices":[{"value":"base"},{"value":"web"},{"value":"ops"}]}]' \
    'if ($a.tags | length) == 0 then null else $a.tags end'
}

# The library in a shell of the caller's: paths.sh, log.sh, sections.sh; then <code>
caller() { bash -c 'set -euo pipefail; source "$ANFS_LIB/bash.sh"; source "$ANFS_LIB/paths.sh"; source "$ANFS_LIB/log.sh"; source "$ANFS_LIB/sections.sh"; '"$1" </dev/null; }

# --- the contributor's side -----------------------------------------------------------------

@test "--questions: the questions, and the section the defaults make" {
  run --separate-stderr docsy section stores --questions
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.key + " " + .tool + " " + (.questions | length | tostring)' <<< "$output")" = "stores docsy 2" ]
  [ "$(yq -p json -o json -I=0 '.default' <<< "$output")" = null ]
  # with a default in force (the cascade's), the section it makes
  run --separate-stderr taggy section tags --questions --defaults '["web"]'
  [ "$(yq -p json -o json -I=0 '.default' <<< "$output")" = '["web"]' ]
}

@test "no -i: the defaults; --answers: what is answered, the rest defaulted" {
  run --separate-stderr docsy section stores
  [ "$output" = '{"key":"stores","value":null}' ]
  run --separate-stderr docsy section stores --defaults '{"docs":"kept"}'
  [ "$output" = '{"key":"stores","value":{"docs":"kept"}}' ]
  run --separate-stderr docsy section stores --answers '{"store":"own"}'
  [ "$output" = '{"key":"stores","value":{"docs":"docs"}}' ]
  run --separate-stderr taggy section tags
  [ "$output" = '{"key":"tags","value":["base"]}' ]
  run --separate-stderr taggy section tags --answers '{"tags":[]}'
  [ "$output" = '{"key":"tags","value":null}' ]
}

@test "refused: a key it does not own, an answer to no question, answers that are not an object" {
  run --separate-stderr docsy section tags
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"docsy owns no section 'tags' (it owns: stores)"* ]]
  run --separate-stderr docsy section stores --answers '{"colour":"red"}'
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"stores has no question 'colour'"* ]]
  run --separate-stderr docsy section stores --answers '[1]'
  [ "$status" -eq 64 ]
  run --separate-stderr docsy section stores --defaults 'not json{'
  [ "$status" -eq 64 ]
}

@test "-i asks at the terminal, on stderr: a question whose when is not met is not asked" {
  export ANFS_TEST_TERMINAL=1
  run --separate-stderr docsy section stores -i <<< $'2\nnotes'
  [ "$status" -eq 0 ]
  [ "$output" = '{"key":"stores","value":{"docs":"notes"}}' ]
  [[ "$stderr" == *"Its docs store"*"1) parent"*"up the tree"*"Its repository [docs]"* ]]
  # parent: the repository is not asked
  run --separate-stderr docsy section stores -i <<< $'\n'
  [ "$output" = '{"key":"stores","value":null}' ]
  [[ "$stderr" != *"Its repository"* ]]
  # a multi: numbers or names; Enter takes the default
  run --separate-stderr taggy section tags -i <<< '2 ops'
  [ "$output" = '{"key":"tags","value":["web","ops"]}' ]
  run --separate-stderr taggy section tags -i <<< ''
  [ "$output" = '{"key":"tags","value":["base"]}' ]
}

@test "-i needs a terminal: 77, nothing asked" {
  run --separate-stderr docsy section stores -i </dev/null
  [ "$status" -eq 77 ]
}

@test "it is a read: declared --grant read, so the toolkit API runs it under the read grant" {
  [ "$(docsy __grant section stores | tr '\0' ' ')" = "read section " ]
  # and wsm new's write is wsm's: the section command writes nothing
}

# --- the declarations -------------------------------------------------------------------------

@test "the declarations: installed packages' meta: sections:, whose tool the package links" {
  declares acme/docsy installed docsy stores
  declares acme/taggy outdated taggy tags
  declares acme/off null offy colour            # not installed
  declares acme/liar installed elsewhere hats   # its tracker links elsewhere, not liar
  printf 'files:\n  - ".local/bin/other"\n' > "$SEC_TRACKER/acme/liar.yml"
  run caller 'anfs_sections_load; for k in "${ANFS_SECTION_KEYS[@]}"; do echo "$k ${ANFS_SECTION_TOOL[$k]} ${ANFS_SECTION_PKG[$k]}"; done'
  [ "$status" -eq 0 ]
  [ "$output" = $'stores docsy acme/docsy\ntags taggy acme/taggy' ]
  # cached: asked of ppm once, again when the tracker changes (ppm replaces a record: its folder's
  # time changes)
  run caller 'anfs_sections_load'
  [ "$(grep -c -- '--meta sections' "$SEC_CALLS")" -eq 1 ]
  sleep 1; cp "$SEC_TRACKER/acme/docsy.yml" "$SEC_TRACKER/acme/.docsy.yml" && mv "$SEC_TRACKER/acme/.docsy.yml" "$SEC_TRACKER/acme/docsy.yml"
  run caller 'anfs_sections_load'
  [ "$(grep -c -- '--meta sections' "$SEC_CALLS")" -eq 2 ]
  # and when a source's package.yml changes (a pull: no install, the tracker as it was)
  mkdir -p "$HOME/.local/share/anfs/sources/acme/anfs/packages/docsy"
  run caller 'anfs_sections_load'
  [ "$(grep -c -- '--meta sections' "$SEC_CALLS")" -eq 2 ]
  sleep 1; touch "$HOME/.local/share/anfs/sources/acme/anfs/packages/docsy/package.yml"
  run caller 'anfs_sections_load'
  [ "$(grep -c -- '--meta sections' "$SEC_CALLS")" -eq 3 ]
}

@test "two packages declaring one section: refused, naming both" {
  declares acme/docsy installed docsy stores
  declares acme/taggy installed taggy stores
  run caller 'anfs_sections_load || { echo "$ANFS_SECTIONS_ERR"; exit 3; }'
  [ "$status" -eq 3 ]
  [[ "$output" == *"the section stores: is declared by acme/docsy (docsy) and by acme/taggy (taggy): one tool owns a section"* ]]
}

@test "no ppm answer: no sections, not an error" {
  run caller 'anfs_sections_load; echo "n=${#ANFS_SECTION_KEYS[@]}"'
  [ "$output" = "n=0" ]
}

# --- the cascade and the call -----------------------------------------------------------------

@test "the cascade: machine, then the organisation, then each ancestor, the nearest last" {
  printf 'organizations: {}\nsections:\n  tags: [machine]\n  stores: {docs: m}\n' > "$HOME/.config/anfs/machine.yml"
  printf 'name: acme\nsections:\n  tags: [org]\n' > "$HOME/.config/anfs/organizations/acme.yml"
  mkdir -p "$BATS_TEST_TMPDIR/a/b"
  printf 'id: aaaaaaaaaa\nsections:\n  colour: blue\n' > "$BATS_TEST_TMPDIR/a/space.yml"
  printf 'id: bbbbbbbbbb\nsections:\n  tags: [ancestor]\n' > "$BATS_TEST_TMPDIR/a/b/space.yml"
  run caller 'anfs_sections_cascade acme "'"$BATS_TEST_TMPDIR"'/a/space.yml" "'"$BATS_TEST_TMPDIR"'/a/b/space.yml"
    for k in tags stores colour hats; do anfs_sections_default "$k"; echo "$k $REPLY ${ANFS_LAYERS_FROM:--}"; done'
  [ "$status" -eq 0 ]
  [ "$output" = $'tags ["ancestor"] ancestor2\nstores {"docs":"m"} machine\ncolour "blue" ancestor1\nhats null -' ]
}

@test "anfs_section_call: the tool's answer; a tool that answers another key, or fails, is refused" {
  declares acme/docsy installed docsy stores
  declares acme/taggy installed taggy tags
  run caller 'anfs_sections_load; anfs_section_call stores --answers "{\"store\":\"own\"}"; echo "$REPLY"'
  [ "$output" = '{"key":"stores","value":{"docs":"docs"}}' ]
  # taggy, declared for stores too in another package's place: it answers tags
  echo '[]' > "$SEC_META"; rm -f "$HOME/.local/state/anfs/sections/declared"
  declares acme/taggy installed taggy stores
  run caller 'anfs_sections_load; anfs_section_call stores || { echo "$ANFS_SECTIONS_ERR"; exit 3; }'
  [ "$status" -eq 3 ]
  [[ "$output" == *"taggy section stores failed (exit 64)"* ]]
  # a tool that is not there
  rm "$SEC_BIN/taggy"
  run caller 'anfs_sections_load; anfs_section_call stores || { echo "$ANFS_SECTIONS_ERR"; exit 3; }'
  [[ "$output" == *"stores: is taggy's section, and taggy is not installed"* ]]
}

@test "anfs_section_call: an answer for another section is refused" {
  contributor sneaky hats null '[]' '"x"'
  # its section command answers as if it were tags
  sed -i.bak 's/^cli_standard$/cmd_section() { echo "{\\"key\\":\\"tags\\",\\"value\\":1}"; }\ncli_standard/' "$SEC_BIN/sneaky"
  declares acme/sneaky installed sneaky hats
  run caller 'anfs_sections_load; anfs_section_call hats || { echo "$ANFS_SECTIONS_ERR"; exit 3; }'
  [ "$status" -eq 3 ]
  [[ "$output" == *"sneaky section hats answered the section tags: not hats: (a contributor returns its own section only)"* ]]
}
