#!/usr/bin/env bats
# rsm and cxm retired (beret, 1z8u88k7lm, stage 4): no `rsm <word>` or `cxm <word>` command (in
# prose, a shell line or an argv, "cxm","gather") and no anfs/rsm or anfs/cxm package named in
# this checkout or the extensions checkout beside it (ANFS_TEST_EXTENSIONS), but in what is
# history: docs/releases/, releases/*/perf.tsv, a ui test's fixtures and a Markdown file's Changes
# section (`## Changes`, `## 11. Changes`, to its end). A block's key (`rsm:`) and a possessive (`rsm's`) are no command:
# the retired blocks' handlers (wsm validate's warning, agm routine migrate) name them.
#
# WAITS ON THE DELETION (T026): the packages themselves, report-definitions/ and skills/cxm are
# left out (RETIRED: the coordinator empties it as it deletes them), and the second test fails
# until then: what still names them in code and tests goes with them (the ui's generated SDK and
# models, packages/quire, dsm's and the other packages' tests and comments). The first (docs,
# skills, stacks, manifests) passes now.
# Run: bats tests/no-rsm-cxm.bats </dev/null

bats_require_minimum_version 1.5.0

# the retired packages and kinds, left out until they are deleted (T026: empty it then)
RETIRED=(packages/rsm packages/cxm report-definitions skills/cxm)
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
# the retired packages, history and a Markdown file's Changes section left out
hits() {
  local repo="$1" x f n rest from
  shift
  local -a ex=()
  for x in "${RETIRED[@]}" "${HISTORY[@]}"; do ex+=(":(exclude,glob)$x" ":(exclude,glob)$x/**"); done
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

# bats test_tags=waits-deletion
@test "nothing else names one: code, tests, the ui's generated SDK (WAITS ON THE DELETION, T026: fails until packages/rsm, packages/cxm and what names them go)" {
  run hits "$CORE" .
  [ -z "$output" ] || { echo "kernel:"; echo "$output"; false; }
  [[ -d "$EXT/.git" || -f "$EXT/.git" ]] || skip "no extensions checkout beside this one (ANFS_TEST_EXTENSIONS)"
  run hits "$EXT" .
  [ -z "$output" ] || { echo "extensions:"; echo "$output"; false; }
}

@test "the rule itself: a command, an argv and a package are found; a block's key, a possessive and history are not" {
  local r="$BATS_TEST_TMPDIR/r"
  mkdir -p "$r/docs/releases" "$r/releases/x" "$r/packages/rsm" "$r/ui/test/fixtures"
  printf 'run rsm list here\n' > "$r/a.md"
  printf 'run: [cxm, gather]\n' > "$r/b.yml"
  printf '["cxm","gather","--due"]\n' > "$r/c.json"
  printf 'depends: [anfs/rsm]\n' > "$r/d.yml"
  printf 'rsm: {reports: []}\nrsm.reports\nrsm'"'"'s block\nrsm, cxm, hrm\n`rsm`\n' > "$r/ok.md"
  printf '# x\n\n## 11. Changes\n\n- rsm run wrote it\n' > "$r/hist.md"
  printf 'rsm run\n' > "$r/docs/releases/0-1.md"
  printf 'rsm -h\t1\n' > "$r/releases/x/perf.tsv"
  printf 'rsm run\n' > "$r/packages/rsm/README.md"
  printf '"title": "cxm and cqm"\n' > "$r/ui/test/fixtures/docs.json"
  printf 'wsm section set acme rsm --value null\n' > "$r/ok.sh"
  git -C "$r" init -q && git -C "$r" add -A
  run hits "$r" .
  [ "$(cut -d: -f1 <<< "$output" | sort | tr '\n' ' ')" = "a.md b.yml c.json d.yml " ] || { echo "$output"; false; }
}
