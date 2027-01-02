#!/usr/bin/env bats
# lib/anfs/checks.sh (anfs_check_report: a report's narrative against the facts it was written from;
# rsm's checks moved, beret 1z8u88k7lm, Decided 29) and `anfs report check`, its command. In a
# temp HOME with every XDG_* inside it; the facts are a fixture, dsm fact list --json's shape.
# Run: bats packages/core/tests/checks.bats </dev/null

load not  # not <command>: core/tests/not.bash

bats_require_minimum_version 1.5.0

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_LIB ANFS_CHECK_PLAIN_WORDS $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  LIB="$(cd "$PKG/../../distro/lib/anfs" && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  mkdir -p "$HOME/.local/bin" "$XDG_CONFIG_HOME/anfs"
  ln -s "${LIB%/lib/anfs}/bin/anfs" "$HOME/.local/bin/anfs"
  ANFS="$HOME/.local/bin/anfs"
  printf '%s\n' '{"space":"acme","host":"Box","id_pattern":"^acme-[0-9a-z]{4}$",
    "commits":[{"repo":"app","sha":"16ba33de8221439bade5e63781498e6e42b17e5f","subject":"the api"}],
    "sources":[{"repo":"app"},{"repo":"docs"}],
    "versions":[{"repo":"app","package":"anfs/web","from":"1.0.0","to":"1.1.0"}],
    "events":{"items":[{"subject":null},{"subject":"anfs/tools/ppm"}]},
    "reconcile":{"claims":{"done":[{"id":"acme-d0n1"}]}},
    "docs":{"items_closed":[{"id":"acme-d0n1"}]}}' > "$T/facts.json"
}

report() { printf -- '---\ntype: document\nkind: report\ntitle: W\nsummary: acme-zz99 in the front matter\n---\n\n# W\n\n**Period: 15 Dec 2026 (1.9.9)**\n\n%b\n## Findings\n\n- fff9999 acme-qq11 2.0.0\n' "$1" > "$T/r.md"; }

@test "trace: a commit, version or item of the narrative that is in no fact; the front matter, Period line and appendix are not read" {
  source "$LIB/checks.sh"
  report 'The api (acme-d0n1, 16ba33d) shipped in 1.1.0.\n'
  run --separate-stderr anfs_check_report "$T/r.md" "$T/facts.json" trace
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  report 'The api (acme-zz99, abc1234) shipped in 1.2.0 and 1.1.0.\n'
  run --separate-stderr anfs_check_report "$T/r.md" "$T/facts.json" trace
  [ "$status" -eq 0 ]
  [ "$output" = $'commit\tabc1234 is no commit of the window\nversion\t1.2.0 is in no fact\nitem\tacme-zz99 is in no fact' ]
}

@test "internals: code, paths, addresses, hosts, commits, versions, ids, the facts' repos, packages, tools and host; the plain words pass" {
  source "$LIB/checks.sh"
  report 'The `app` tool and web moved to ~/x and docs/a.md at https://e.x and 10.0.0.1 on box.local; ppm too, Box, core and docs (16ba33d, 1.1.0, acme-d0n1).\n'
  run --separate-stderr anfs_check_report "$T/r.md" "$T/facts.json" internals
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  for f in 'code: `app`' 'path: ~/x' 'path: docs/a.md' 'address: https://e.x' 'address: 10.0.0.1' 'host: box.local' \
    'commit: 16ba33d' 'version: 1.1.0' 'item: acme-d0n1' 'tool or host: web' 'tool or host: ppm'; do
    [[ "$output" == *$'internals\t'"$f"* ]] || { echo "missing: $f"; echo "$output"; false; }
  done
  [[ "$output" != *"tool or host: core"* && "$output" != *"tool or host: docs"* ]]
  # ANFS_CHECK_PLAIN_WORDS: the words a report may use though a repository has the name
  report 'The app and the docs.\n'
  ANFS_CHECK_PLAIN_WORDS=app run --separate-stderr anfs_check_report "$T/r.md" "$T/facts.json" internals
  [ "$output" = $'internals\ttool or host: docs' ]
}

@test "percent, and several checks at once; a check it does not know (64), a file it cannot read (66)" {
  source "$LIB/checks.sh"
  report 'Half done, 50% of it, 3 percent more (abc1234).\n'
  run --separate-stderr anfs_check_report "$T/r.md" "$T/facts.json" "trace,percent"
  [ "$output" = $'commit\tabc1234 is no commit of the window\npercent\t3 percent: say it in words\npercent\t50%: say it in words' ]
  run --separate-stderr anfs_check_report "$T/r.md" "$T/facts.json" "trace,tone"
  [ "$status" -eq 64 ]
  anfs_check_report "$T/r.md" "$T/facts.json" tone || [ "$ANFS_CHECK_WHY" = "tone: no such check (trace, internals, percent)" ]
  run --separate-stderr anfs_check_report "$T/none.md" "$T/facts.json" trace
  [ "$status" -eq 66 ]
}

@test "the id grammar: the facts' id_pattern, else dsm's record id" {
  source "$LIB/checks.sh"
  jq -c 'del(.id_pattern) | .reconcile.claims.done = [{id:"0a1b2c3d4e"}]' "$T/facts.json" > "$T/f2.json"
  report 'Done: 0z1b2c3d4y; not: 9z8y7x6w5v.\n'
  jq -c '.docs.items_closed = [{id:"0z1b2c3d4y"}]' "$T/f2.json" > "$T/f3.json"
  run --separate-stderr anfs_check_report "$T/r.md" "$T/f3.json" trace
  [ "$output" = $'item\t9z8y7x6w5v is in no fact' ]
}

@test "anfs report check: a row each finding, exit 1 with one; --json; --facts required; an unknown check a usage error" {
  report 'The api (acme-d0n1, 16ba33d).\n'
  run --separate-stderr "$ANFS" report check "$T/r.md" --facts "$T/facts.json" --checks trace
  [ "$status" -eq 0 ]
  report 'The `app` (abc1234).\n'
  run --separate-stderr "$ANFS" report check "$T/r.md" --facts "$T/facts.json" --checks trace,internals --json
  [ "$status" -eq 1 ]
  [ "$(jq -r 'map("\(.check):\(.detail)") | join("|")' <<< "$output")" = 'commit:abc1234 is no commit of the window|internals:code: `app`|internals:commit: abc1234|internals:tool or host: app' ]
  run --separate-stderr "$ANFS" report check "$T/r.md" --facts "$T/facts.json"
  [ "$status" -eq 1 ]
  [[ "$output" == *"abc1234 is no commit of the window"* ]]
  run --separate-stderr "$ANFS" report check "$T/r.md"
  [ "$status" -eq 64 ]
  run --separate-stderr "$ANFS" report check "$T/r.md" --facts "$T/facts.json" --checks tone
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"tone: no such check"* ]]
  run --separate-stderr "$ANFS" report check "$T/none.md" --facts "$T/facts.json"
  [ "$status" -eq 66 ]
}
