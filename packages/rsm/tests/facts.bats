#!/usr/bin/env bats
# rsm fact list: the claims, the evidence and the reconcile of an entry's window, gathered with no AI
# from fixture git repos (helper.bash's acme). Run: bats packages/rsm/tests/facts.bats </dev/null

load helper
setup() { rsm_setup; acme; }

facts() { rsm fact list weekly-summary --json --since "2026-12-15 00:00 +08" "$@"; }

@test "the window: --since and --until, local, with the zone; the default end is now" {
  run facts
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.window.start) \(.window.end) \(.window.tz)"')" = "2026-12-15T00:00:00+08:00 2026-12-15T06:00:00+08:00 +08" ]
  run rsm fact list weekly-summary --json --since 2026-12-15T01:30Z --until '2026-12-15 12:00'
  [ "$(jf "$output" '"\(.window.start) \(.window.end)"')" = "2026-12-15T09:30:00+08:00 2026-12-15T12:00:00+08:00" ]
  run rsm fact list weekly-summary --since yesterday
  [ "$status" -eq 64 ]
  [[ "$output" == *"--since yesterday: not a time"* ]]
}

@test "the first window starts at the setting since: (7d), the repos are the space's and its store" {
  run rsm fact list weekly-summary --json
  [ "$(jf "$output" .window.start)" = "2026-12-08T06:00:00+08:00" ]
  [ "$(jf "$output" '.sources | map("\(.repo):\(.commits)") | join(" ")')" = "app:3 docs:3" ]
}

@test "claims: done, added, decisions, waits; evidence grouped by the trailer" {
  run facts
  [ "$(jf "$output" '.reconcile.claims.done | map("\(.id)=\(.commits | join(","))") | join(" ")')" = "acme-d0n1=app $(git -C "$HOME/spaces/acme/app" log -1 --format=%h --grep='the api') acme-n0ev=" ]
  [ "$(jf "$output" '.reconcile.claims.added | map(.id) | join(" ")')" = acme-w41t ]
  [ "$(jf "$output" '.reconcile.claims.decisions')" = 1 ]
  [ "$(jf "$output" '.waits | map("\(.id) \(.text)") | join("|")')" = "acme-w41t **Needs the person:** the key, from their vault." ]
  [ "$(jf "$output" '.groups[0] | "\(.group) \(.inferred) \(.commits | length)"')" = "acme-d0n1 false 2" ]
}

@test "the items added and closed are wim stats show's, over the window exactly (padlock Q14: wim counts, rsm reads)" {
  run facts
  [ "$(jf "$output" '.docs.status')" = ok ]
  local stats
  stats=$(cd "$HOME/spaces/acme/docs" && wim stats show --since 2026-12-15T00:00:00+08:00 --until 2026-12-15T05:59:59+08:00 --json)
  [ "$(jf "$output" '[.docs.items_added[].id] | join(" ")')" = "$(jf "$stats" '[.created[].id] | join(" ")')" ]
  [ "$(jf "$output" '[.docs.items_closed[] | "\(.id):\(.state)"] | join(" ")')" = "$(jf "$stats" '[(.done + .dropped)[] | "\(.id):\(.state)"] | join(" ")')" ]
  [ -n "$(jf "$output" '.docs.items_closed[0].id // ""')" ]
  # wim stats show failing: the claims none, and the source says why
  mkdir -p "$HOME/fail"
  printf '#!/usr/bin/env bash\n[ "$1" = stats ] && exit 1\nexec "%s" "$@"\n' "$HOME/.local/bin/wim" > "$HOME/fail/wim"
  chmod +x "$HOME/fail/wim"
  PATH="$HOME/fail:$PATH" run facts
  [ "$(jf "$output" '"\(.docs.status) \(.docs.items_added | length)"')" = "wim stats show failed 0" ]
}

@test "the reconcile: a claim with no evidence (blocking), untrailered commits (minor); the counted scores" {
  run facts
  [ "$(jf "$output" '.reconcile.findings | map("\(.severity) \(.check) \(.subject)") | join("|")')" = "blocking claim acme-n0ev|minor untrailered app" ]
  [ "$(jf "$output" '.reconcile.counts | "\(.claims) \(.backed) \(.commits) \(.trailered)"')" = "2 1 3 2" ]
  [ "$(jf "$output" '.reconcile.scores | "\(.claim_accuracy) \(.coverage) \(.docs_accuracy) \(.misses)"')" = "0.5 0.67 null 0" ]
}

@test "evidence from before the window counts; an unknown trailer and an undocumented item are findings" {
  commit_at spaces/acme/app -1800 "$(printf 'the cli, early\n\nDsm-Item: acme-n0ev')" src/cli.rb 'cli\n'
  commit_at spaces/acme/app 6000 "$(printf 'typo\n\nDsm-Item: acme-zzzz')" src/x.rb 'x\n'
  run rsm fact list weekly-summary --json --since "2026-12-15 00:00 +08" --until "2026-12-15 06:00 +08"
  [ "$(jf "$output" '.reconcile.findings | map("\(.severity) \(.check) \(.subject)") | join("|")')" = "minor untrailered app|minor unknown-item acme-zzzz|minor undocumented acme-n0ev" ]
  [ "$(jf "$output" '.reconcile.scores.claim_accuracy')" = 1 ]
}

@test "the trailers are read as dsm reads them (dsm git history ls: any trailer paragraph): a Dsm-Item: line above the last names its item" {
  commit_at spaces/acme/app 6000 "$(printf 'the cli\n\nDsm-Item: acme-n0ev\n\nCo-Authored-By: someone <s@example.com>')" src/cli.rb 'cli\n'
  commit_at spaces/acme/app 6100 "$(printf 'the cli, again\n\nDsm-Item: acme-n0ev\nCo-Authored-By: someone <s@example.com>')" src/cli2.rb 'cli\n'
  run rsm fact list weekly-summary --json --since "2026-12-15 00:00 +08" --until "2026-12-15 06:00 +08"
  [ "$(jf "$output" '.commits | map(select(.repo == "app")) | map("\(.subject):\(.trailer):\(.group):\(.inferred)") | join("|")')" = \
    "the api:acme-d0n1:acme-d0n1:false|a fix with no item:null:null:false|the cli:acme-n0ev:acme-n0ev:false|the cli, again:acme-n0ev:acme-n0ev:false" ]
  # the evidence is dsm's too: both back the claim
  [ "$(jf "$output" '.evidence["acme-n0ev"] | map(.files[0]) | join(",")')" = "src/cli2.rb,src/cli.rb" ]
}

@test "an entry's severity and repos: settings; a repo it names that the space has not is a usage error" {
  file spaces/acme/space.yml 'repositories: []\ndsm:\n  stores:\n    docs: docs\nrsm:\n  reports:\n    - {name: w, report: weekly-summary, repos: [docs], severity: {claim: minor}}\n    - {name: bad, report: weekly-summary, repos: [nope]}\n'
  run rsm fact list w --json --since "2026-12-15 00:00 +08"
  [ "$(jf "$output" '.sources | map(.repo) | join(" ")')" = docs ]
  [ "$(jf "$output" '.reconcile.findings | map("\(.severity) \(.check)") | join("|")')" = "minor claim|minor claim" ]
  run rsm fact list bad --since "2026-12-15 00:00 +08"
  [ "$status" -eq 64 ]
  [[ "$output" == *"repos: nope is none of the store's repos"* ]]
  run rsm fact list none-such
  [ "$status" -eq 1 ]
  [[ "$output" == *"no entry of acme's rsm.reports, and no report definition of that name"* ]]
}

@test "versions: each package's and stack's version bump in the window, from ppm's and stm's git history list" {
  commit_at spaces/acme/app 1000 "web 1.0.0" packages/web/package.yml 'version: 1.0.0\n'
  commit_at spaces/acme/app 2000 "web 1.1.0, a file" packages/web/package.yml 'version: 1.1.0\n' packages/web/f 'f\n'
  commit_at spaces/acme/app 2500 "web's file" packages/web/f 'g\n'
  commit_at spaces/acme/app 3000 "a stack" stacks/s/stack.yml 'version: 0.1.0\n'
  run facts
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.versions | map("\(.repo) \(.package) \(.file) \(.from) \(.to)") | join("|")')" = \
    "app web packages/web/package.yml null 1.0.0|app web packages/web/package.yml 1.0.0 1.1.0|app stacks/s stacks/s/stack.yml null 0.1.0" ]
  [ "$(jf "$output" '.versions[1].sha')" = "$(git -C "$HOME/spaces/acme/app" log -1 --format=%h --grep='web 1.1.0' | cut -c1-7)" ]
}

@test "text for a person" {
  run rsm fact list weekly-summary --since "2026-12-15 00:00 +08"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Window: 2026-12-15T00:00:00+08:00 → 2026-12-15T06:00:00+08:00"* ]]
  [[ "$output" == *"blocking claim acme-n0ev"* ]]
  [[ "$output" == *"Scores: claim accuracy 0.5, coverage 0.67"* ]]
}

@test "activity: the space's window with no entry and no reconcile (cxm reads it); --repos narrows" {
  run rsm activity show --json --since "2026-12-15 00:00 +08"
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.window.start) \(.window.end)"')" = "2026-12-15T00:00:00+08:00 2026-12-15T06:00:00+08:00" ]
  [ "$(jf "$output" '.sources | map("\(.repo):\(.commits)") | join(" ")')" = "app:2 docs:1" ]
  [ "$(jf "$output" 'has("reconcile") or has("entry")')" = false ]
  [ "$(jf "$output" '.groups[0].group')" = acme-d0n1 ]
  run rsm activity show --json --since "2026-12-15 00:00 +08" --repos app
  [ "$(jf "$output" '.sources | map(.repo) | join(" ")')" = "app docs" ]
  run rsm activity show --since 2026-12-15
  [ "$status" -eq 0 ]
  [[ "$output" == *"Space: acme"* ]]
  run rsm activity show --since 2026-12-16 --until 2026-12-15
  [ "$status" -eq 64 ]
}

@test "narrowed to code repos (--repos, an entry's repos:): the items are theirs, by their commits or their repo_names; the others are in no fact (anfs-5a2ey)" {
  code_repo acme lib
  local s=spaces/acme/docs
  # acme-l1b0 done by a commit in lib; acme-r3po done with none, naming app (repo_names)
  commit_at "$s" 7300 "$(printf 'more done\n\nDsm-Item: acme-l1b0')" \
    records/acme-l1b0-the-lib.md "$(item acme-l1b0 'The secret lib' plan done 'unit_id: core\n')" \
    records/acme-r3po-the-app-doc.md "$(item acme-r3po 'The app doc' plan done 'unit_id: core\nrepo_names: [app]\n')"
  commit_at spaces/acme/lib 3000 "$(printf 'the lib\n\nDsm-Item: acme-l1b0')" src/lib.rb 'lib\n'
  run rsm fact list weekly-summary --json --since "2026-12-15 00:00 +08" --until "2026-12-15 06:00 +08" --repos app
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(jf "$output" '.sources | map(.repo) | join(" ")')" = "app docs" ]
  [ "$(jf "$output" '.reconcile.claims.done | map(.id) | sort | join(" ")')" = "acme-d0n1 acme-r3po" ]
  # the claim the reconcile judges is the app's (acme-r3po names it), never acme-n0ev's
  [ "$(jf "$output" '.reconcile.findings | map("\(.severity) \(.check) \(.subject)") | join("|")')" = "blocking claim acme-r3po|minor untrailered app" ]
  # no other item's title in any fact
  [[ "$output" != *"The secret lib"* && "$output" != *"The CLI"* && "$output" != *"acme-n0ev"* && "$output" != *"acme-l1b0"* ]] || { echo "$output"; false; }
  [ "$(jf "$output" '.scope.items | join(" ")')" = "acme-d0n1 acme-r3po" ]
  # a clone's path names it too (vrm's gate gives the parts' checkouts)
  run rsm fact list weekly-summary --json --since "2026-12-15 00:00 +08" --until "2026-12-15 06:00 +08" --repos "$HOME/spaces/acme/app"
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.reconcile.claims.done | map(.id) | sort | join(" ")')" = "acme-d0n1 acme-r3po" ]
  # not narrowed: every item, as before
  run rsm fact list weekly-summary --json --since "2026-12-15 00:00 +08" --until "2026-12-15 06:00 +08"
  [ "$(jf "$output" '.reconcile.claims.done | map(.id) | sort | join(" ")')" = "acme-d0n1 acme-l1b0 acme-n0ev acme-r3po" ]
  [ "$(jf "$output" 'has("scope")')" = false ]
  run rsm fact list weekly-summary --since "2026-12-15 00:00 +08" --repos "$BATS_TEST_TMPDIR"
  [ "$status" -eq 64 ]
}

@test "narrowed to code repos with an open plan in scope: its open items and counts, no jq failure (5c0c3bb6)" {
  local s=spaces/acme/docs
  # acme-0app: an open plan of the app's (repo_names), so in the narrowed scope
  commit_at "$s" 7300 "$(printf 'the app plan\n\nDsm-Item: acme-0app')" \
    records/acme-0app-the-app-plan.md "$(item acme-0app 'The app plan' plan draft 'unit_id: core\nrepo_names: [app]\n')"
  run rsm fact list weekly-summary --json --since "2026-12-15 00:00 +08" --until "2026-12-15 06:00 +08" --repos app
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(jf "$output" '.docs.open_items | map("\(.id) \(.kind)") | join(" ")')" = "acme-0app plan" ]
  [ "$(jf "$output" '.docs.open_counts | to_entries | map("\(.key)=\(.value)") | join(" ")')" = "plan=1" ]
  # a jq that fails putting the facts together: rsm says so and exits non-zero, never 0 with none
  local real; real=$(command -v jq)
  printf '#!/usr/bin/env bash\ncase "$*" in *"with_entries(select(.key | ours))"*) echo "jq: error: injected" >&2; exit 5 ;; esac\nexec %q "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/jq"
  chmod +x "$BATS_TEST_TMPDIR/bin/jq"; hash -r
  [ "$(command -v jq)" = "$BATS_TEST_TMPDIR/bin/jq" ]
  run rsm fact list weekly-summary --json --since "2026-12-15 00:00 +08" --until "2026-12-15 06:00 +08" --repos app
  [ "$status" -ne 0 ] || { echo "$output"; false; }
  [[ "$output" == *"the facts could not be"* ]] || { echo "$output"; false; }
}
