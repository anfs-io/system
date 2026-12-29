#!/usr/bin/env bats
# dsm: a store's own settings (.anfs/store.yml, FORMAT.md 2.6: planned, priorities, adr), shown by
# dsm store show and checked by dsm validate. The fixture is project acme's: a store and a code repo.
# Run: bats packages/dsm/tests/store-config.bats </dev/null

load helper

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/README.md "# acme\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  repo code
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
}

@test "store.yml: planned, priorities, adr shown by store show; wrong ones and ADR names linted" {
  printf 'planned: [mail, "a b"]\npriorities:\n  1: a small team misses it in week one\n  7: nope\nadr: {dir: adrs, pattern: "[0-9][0-9][0-9][0-9]-*.md"}\n' >> .anfs/store.yml
  mkdir -p adrs
  touch adrs/0002-sessions.md adrs/sessions.md adrs/README.md
  run dsm store show acme
  [[ "$output" == *"Planned:"*"- mail"*"Priorities:"*"P1: a small team misses it in week one"*"ADR directory: $HOME/docs/adrs"* || "$output" == *"ADR directory: ~/docs/adrs"* ]]
  run dsm --json store show acme
  [ "$(jf "$output" '.priorities["1"]')" = "a small team misses it in week one" ]
  [ "$(jf "$output" '.adr.pattern')" = "[0-9][0-9][0-9][0-9]-*.md" ]
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'project\tfail\tplanned: a b: not a repo name'* ]]
  [[ "$output" == *$'project\tfail\tpriorities: 7: a priority is 0-4'* ]]
  [[ "$output" == *$'adrs/sessions.md\tadr\twarn'* ]]
  # (a name the pattern takes: no adr row; the documents' own rules are theirs)
  [[ "$output" != *$'0002-sessions.md\tadr'* && "$output" != *"README"* ]]
  # a planned repo anfs knows now
  printf 'planned: [code]\n' > "$BATS_TEST_TMPDIR/p.yml"
  sed -i.bak '/^planned:/d; /^priorities:/,/^  7:/d' .anfs/store.yml && rm -f .anfs/store.yml.bak
  cat "$BATS_TEST_TMPDIR/p.yml" >> .anfs/store.yml
  run dsm validate
  [[ "$output" == *$'project\twarn\tplanned: code is a repo anfs knows now'* ]]
  [[ "$output" != *"priorities"* ]]
}
