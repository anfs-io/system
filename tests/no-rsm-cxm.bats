#!/usr/bin/env bats
# rsm and cxm retired (beret, 1z8u88k7lm, stage 4): no `rsm <word>` or `cxm <word>` command (in
# prose, a shell line or an argv, "cxm","gather") and no anfs/rsm or anfs/cxm package named in
# this checkout or the extensions checkout beside it (ANFS_TEST_EXTENSIONS), but in what is
# history: docs/releases/, releases/*/perf.tsv, a ui test's fixtures and a Markdown file's Changes
# section (`## Changes`, `## 11. Changes`, to its end). A block's key (`rsm:`) and a possessive (`rsm's`) are no command:
# the retired blocks' handlers (wsm validate's warning, agm routine migrate) name them.
# packages/rsm, packages/cxm and report-definitions/ are deleted (T026); what is regenerated or
# stage 8's is left out until then (PENDING).
# Run: bats tests/no-rsm-cxm.bats </dev/null

bats_require_minimum_version 1.5.0

# the retired packages and kinds, left out until they are deleted (T026 deleted them: none left);
# this file, the rule's own examples
RETIRED=(tests/no-rsm-cxm.bats)
# not hand-edited here, left out until their step:
# - the SDK's and the models' generated files, vendored into the uis: regenerated from the sdk
#   repo at landing, once rsm and cxm are uninstalled (sdk: bin/export-schema && bin/generate;
#   then containers/ui/bin/vendor-sdk and vendor-model, containers/fleet-ui/bin/vendor-sdk)
# - the ui kit's test fake (anfs-ui-kit's testing/fake_tools.rb, its catalog kinds): the sdk
#   repo's ui-kit, re-vendored (bin/vendor-ui-kit) at the same landing
# - the models' hand-written view of the reports (anfs-model gateway.rb's and the ui tests'
#   ModelSchemas' rsm view): beret stage 8's, with the generic models
PENDING=('containers/*/vendor/anfs-sdk/lib/anfs/sdk/generated' 'containers/ui/vendor/anfs-model/lib/anfs/model/generated'
  'containers/*/vendor/anfs-ui-kit/lib/anfs/ui_kit/testing/fake_tools.rb' 'containers/ui/test/model_schemas.rb')
# history, never rewritten: the release notes, the perf history, a ui test's records copied from a
# store (their titles are the person's words)
HISTORY=(docs/releases 'releases/*/perf.tsv' '**/test/fixtures')
# a command: the word, not part of another (a path, a key, rsm's), then a space and a word (a
# flag is none: `wsm section set <space> rsm --value null` names the block); an argv's first word
# (YAML's [cxm, gather], JSON's ["cxm","gather"]); a package's address. A list of names (rsm, cxm,
# hrm) is none
RE='(^|[^A-Za-z0-9_./-])(rsm|cxm) +[a-z]|\[ *"?(rsm|cxm)"? *, *"?[a-z]|anfs/(rsm|cxm)([^A-Za-z0-9_-]|$)'

setup() {
  CORE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  EXT="${ANFS_TEST_EXTENSIONS:-$CORE/../extensions}"
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
}

# hits <repo> <pathspec>...: each line naming rsm or cxm as a command or a package (path:line:text),
# the retired packages, what is pending, history and a Markdown file's Changes section left out
hits() {
  local repo="$1" x f n rest from
  shift
  local -a ex=()
  for x in "${RETIRED[@]}" "${PENDING[@]}" "${HISTORY[@]}"; do ex+=(":(exclude,glob)$x" ":(exclude,glob)$x/**"); done
  declare -A changes=()
  while IFS= read -r x; do
    f="${x%%:*}" rest="${x#*:}" n="${rest%%:*}"
    if [[ "$f" == *.md ]]; then
      if [[ -z "${changes[$f]+x}" ]]; then
        from=$(grep -nE '^## ([0-9]+\. )?Changes' "$repo/$f" | head -1 | cut -d: -f1)
        changes[$f]="${from:-0}"
      fi
      (( ${changes[$f]} == 0 || n < ${changes[$f]} )) || continue
    fi
    printf '%s\n' "$x"
  done < <(git -C "$repo" grep -nIE "$RE" -- "$@" "${ex[@]}" 2>/dev/null)
}

@test "the docs, skills, stacks and manifests name no rsm or cxm command or package (kernel and extensions)" {
  local -a docs=('*.md' 'skills/**' 'stacks/**' '**/package.yml' '**/README*' 'docs/**' 'routines/**' 'schemas/**'
    ':(exclude)packages/quire/**' ':(exclude,glob)containers/*/vendor/**')
  run hits "$CORE" "${docs[@]}"
  [ -z "$output" ] || { echo "kernel:"; echo "$output"; false; }
  [[ -d "$EXT/.git" || -f "$EXT/.git" ]] || skip "no extensions checkout beside this one (ANFS_TEST_EXTENSIONS)"
  run hits "$EXT" "${docs[@]}"
  [ -z "$output" ] || { echo "extensions:"; echo "$output"; false; }
}

@test "nothing else names one: code, tests, the packages' comments (the generated SDK and models at landing: PENDING)" {
  run hits "$CORE" .
  [ -z "$output" ] || { echo "kernel:"; echo "$output"; false; }
  [[ -d "$EXT/.git" || -f "$EXT/.git" ]] || skip "no extensions checkout beside this one (ANFS_TEST_EXTENSIONS)"
  run hits "$EXT" .
  [ -z "$output" ] || { echo "extensions:"; echo "$output"; false; }
}

@test "the rule itself: a command, an argv and a package are found; a block's key, a possessive and history are not" {
  local r="$BATS_TEST_TMPDIR/r"
  mkdir -p "$r/docs/releases" "$r/releases/x" "$r/containers/ui/vendor/anfs-model/lib/anfs/model/generated" "$r/ui/test/fixtures"
  printf 'run rsm list here\n' > "$r/a.md"
  printf 'run: [cxm, gather]\n' > "$r/b.yml"
  printf '["cxm","gather","--due"]\n' > "$r/c.json"
  printf 'depends: [anfs/rsm]\n' > "$r/d.yml"
  printf 'rsm: {reports: []}\nrsm.reports\nrsm'"'"'s block\nrsm, cxm, hrm\n`rsm`\n' > "$r/ok.md"
  printf '# x\n\n## 11. Changes\n\n- rsm run wrote it\n' > "$r/hist.md"
  printf 'rsm run\n' > "$r/docs/releases/0-1.md"
  printf 'rsm -h\t1\n' > "$r/releases/x/perf.tsv"
  printf 'rsm run\n' > "$r/containers/ui/vendor/anfs-model/lib/anfs/model/generated/rsm.rb"
  printf '"title": "cxm and cqm"\n' > "$r/ui/test/fixtures/docs.json"
  printf 'wsm section set acme rsm --value null\n' > "$r/ok.sh"
  git -C "$r" init -q && git -C "$r" add -A
  run hits "$r" .
  [ "$(cut -d: -f1 <<< "$output" | sort | tr '\n' ' ')" = "a.md b.yml c.json d.yml " ] || { echo "$output"; false; }
}
