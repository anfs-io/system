#!/usr/bin/env bats
# Repository roles (anfs-49apq): space.yml's repositories take role: docs, register, reference or
# code (the default); docs and register are found up the tree (a space's own, else the nearest
# ancestor's; register at the top falls back to the top's docs), shown by wsm role ls|show and wsm
# show; a repository's id is .anfs/id on its default branch (wsm repo id, lib/anfs/repo.sh);
# wsm validate warns about two YAML documents and a top-level approvals: (now policy.approvals).
# Run: bats packages/wsm/tests/roles.bats

load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  SD="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  DOCS=$(mkbare docs) CODE=$(mkbare code) SUB=$(mkbare sub)
  space_def acme <<YML
repositories:
  - url: $DOCS
    role: docs
  - url: $CODE
YML
  space_def acme team <<YML
repositories:
  - url: $SUB
YML
  space_def acme other <<'YML'
repositories: []
YML
}

@test "role ls: docs and register by the tree: own, an ancestor's, the top's docs for register" {
  run wsm role ls --json
  [ "$status" -eq 0 ]
  local j="$output"
  [ "$(jq -r '.[] | select(.space == "acme" and .role == "docs") | .repository + " " + .from' <<< "$j")" = "acme/docs own" ]
  [ "$(jq -r '.[] | select(.space == "acme" and .role == "register") | .repository + " " + .from' <<< "$j")" = "acme/docs default" ]
  [ "$(jq -r '.[] | select(.space == "acme/team" and .role == "docs") | .repository + " " + .from' <<< "$j")" = "acme/docs acme" ]
  [ "$(jq -r '.[] | select(.space == "acme/other" and .role == "register") | .repository' <<< "$j")" = acme/docs ]
  # each row names the space's parent (null at the top): a reader walks the tree up by it
  [ "$(jq -r '.[] | select(.role == "docs") | .space + "<" + (.parent // "-")' <<< "$j" | LC_ALL=C sort | paste -sd, -)" = "acme/other<acme,acme/team<acme,acme<-" ]
  run wsm role ls --role=docs --columns=space,repository
  [[ "$output" == *$'acme/team\tacme/docs'* ]]
  run wsm role show docs acme/team --json
  [ "$(jq -r '.repository + " " + .from' <<< "$output")" = "acme/docs acme" ]
  # a child's own docs wins
  space_def acme team <<YML
repositories:
  - url: $SUB
    role: docs
YML
  run wsm role show docs acme/team --json
  [ "$(jq -r '.repository + " " + .from' <<< "$output")" = "acme/team/sub own" ]
  run wsm role show nope acme
  [ "$status" -eq 64 ]
}

@test "repo ls: each repository's role, code by default; show lists the space's roles" {
  run wsm repo ls --json
  [ "$(jq -r '.[] | .repository + "=" + .role' <<< "$output" | sort | paste -sd, -)" = "acme/code=code,acme/docs=docs,acme/team/sub=code" ]
  wsm install acme/team >/dev/null
  run wsm show acme/team --json
  [ "$(jq -r '.roles[] | select(.role == "docs") | .repository + " " + .from' <<< "$output")" = "acme/docs acme" ]
}

@test "repo id: no id, --new writes one (never changes it), uncommitted until committed; then ok" {
  wsm install acme >/dev/null
  local d="$HOME/spaces/acme/docs"
  run wsm repo id acme/docs
  [ "$status" -eq 0 ] && [[ "$output" == *"acme/docs"$'\t'"no id"* ]]
  run wsm repo id --new acme/docs
  [ "$status" -eq 0 ] && [[ "$output" == *"commit it in"* ]]
  local id; id=$(cat "$d/.anfs/id")
  [[ "$id" =~ ^[a-z2-7]{10}$ ]]
  run wsm repo id acme/docs
  [[ "$output" == *"uncommitted"* ]]
  run wsm repo id --new acme/docs
  [ "$(cat "$d/.anfs/id")" = "$id" ]
  git -C "$d" -c user.email=t@t -c user.name=t add .anfs/id
  git -C "$d" -c user.email=t@t -c user.name=t commit -q -m id -- .anfs/id
  run wsm repo id acme/docs --json
  [ "$(jq -r '.[0].status + " " + .[0].id' <<< "$output")" = "ok $id" ]
}

@test "validate: two YAML documents and a top-level approvals: are warnings; policy: is known" {
  printf 'id: acmeroot22\n---\nrepositories: []\napprovals: {merge: person}\n' > "$SD/space.yml"
  run wsm validate acme
  [[ "$output" == *"warning"*"YAML document"* ]]
  [[ "$output" == *"warning"*"approvals"*"policy"* ]]
  printf 'id: acmeroot22\nrepositories: []\npolicy:\n  approvals: {merge: person}\n  guard: warn\n  governs: [core]\n' > "$SD/space.yml"
  run wsm validate acme
  [ "$status" -eq 0 ] && [[ "$output" == *"ok"* && "$output" != *warning* ]]
  printf 'id: acmeroot22\nrepositories: []\npolicy: {guard: strict}\n' > "$SD/space.yml"
  run wsm validate acme
  [ "$status" -eq 1 ] && [[ "$output" == *"policy.guard"* ]]
}
