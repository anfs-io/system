#!/usr/bin/env bats
# Repository roles (anfs-49apq): space.yml's repositories take role: docs, register, reference or
# code (the default); docs and register are found up the tree (a space's own, else the nearest
# ancestor's; register at the top falls back to the top's docs), shown by wsm role ls|show and wsm
# show; a repository's id is .anfs/id on its default branch (wsm repo id, lib/anfs/repo.sh);
# wsm validate warns about two YAML documents and the old shape (anfs-pvkbg: role:, policy:,
# dispatch:), which wsm migrate rewrites; a repository's name is the URL's last part, or name:.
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

@test "repo ls: each repository's role (the old shape), code by default; show names each by its name, no roles" {
  run wsm repo ls --json
  [ "$(jq -r '.[] | .repository + "=" + .role' <<< "$output" | sort | paste -sd, -)" = "acme/code=code,acme/docs=docs,acme/team/sub=code" ]
  wsm install acme/team >/dev/null
  run wsm show acme/team --json
  [ "$(jq -r '.repos[0].name' <<< "$output")" = sub ]
  [ "$(jq -r 'has("roles") or has("policy")' <<< "$output")" = false ]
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

@test "repo ls: each repository's name, the URL's last part by default, name: when given" {
  space_def acme <<YML
repositories:
  - url: $DOCS
    name: records
  - url: $CODE
    path: src/code
YML
  run wsm repo ls --json
  [ "$(jq -r '.[] | .repository + "=" + .name' <<< "$output" | sort | paste -sd, -)" = "acme/docs=records,acme/src/code=code,acme/team/sub=sub" ]
}

@test "validate: the new shape is known; the old shape (role:, policy:, dispatch:) and two documents are warnings naming wsm migrate" {
  printf 'id: acmeroot22\nrepositories: [{url: x, name: docs}]\nstores: {docs: docs}\nagents: {hooks: {before-edit: {guard: {level: warn, except: [events]}}}}\nnotices: {demand: [acme/other]}\napprovals: {merge: person}\nrules: [{name: r, on: report.created, wake: maintainer}]\n' > "$SD/space.yml"
  run wsm validate acme
  [ "$status" -eq 0 ] && [[ "$output" == *"ok"* && "$output" != *warning* ]]
  printf 'id: acmeroot22\nguard: {level: block}\n' > "$SD/space.yml"
  run wsm validate acme
  [[ "$output" == *"warning"*"guard: is the old shape: the guard is the before-edit hook's"*"wsm migrate"* ]]
  printf 'id: acmeroot22\n---\nrepositories: [{url: x, role: docs}]\npolicy: {guard: warn, governs: [core]}\ndispatch: [{name: r, on: {type: report.created}, as: maintainer}]\n' > "$SD/space.yml"
  run wsm validate acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning"*"YAML document"* ]]
  [[ "$output" == *"warning"*"role: is the old shape"*"wsm migrate"* ]]
  [[ "$output" == *"warning"*"policy: is the old shape"* ]]
  [[ "$output" == *"warning"*"dispatch: is the old shape of rules:"* ]]
}

@test "migrate: role:, policy:, dispatch: and two documents into the new shape; a subspace's reference into its own guard's except; -n writes nothing" {
  mksource core >/dev/null
  space_def acme <<YML
id: acmeroot22
---
# the space
repositories:
  - url: $DOCS
    role: docs
  - url: $CODE
    role: reference   # read only
# what governs it
policy:
  guard: warn
  governs: [core]
  notices: {demand: [acme/other]}
  approvals: {merge: auto}
dispatch:
  - {name: r, on: {type: report.created}, as: maintainer}
YML
  space_def acme team <<YML
repositories:
  - url: $SUB
    role: reference
YML
  local before; before=$(cat "$SD/space.yml")
  run wsm migrate -n acme/
  [ "$status" -eq 0 ]
  [[ "$output" == *"+stores:"* || "$output" == *"+  docs: docs"* ]]
  [ "$(cat "$SD/space.yml")" = "$before" ]
  run wsm migrate acme/
  [ "$status" -eq 0 ]
  local f="$SD/space.yml"
  [ "$(yq '[document_index] | unique | length' "$f")" = 1 ]
  [ "$(yq -r '.id' "$f")" = acmeroot22 ]
  [ "$(yq -r '.stores.docs' "$f")" = docs ]
  [ "$(yq -r '.agents.hooks."before-edit".guard.level' "$f")" = warn ]
  [ "$(yq -r 'has("guard")' "$f")" = false ]
  # governs: [core] (a source) is a source: entry now; neither also: is written
  [ "$(yq -r '.agents.hooks."before-edit".guard | has("also")' "$f")" = false ]
  [ "$(yq -r '.stores | has("also")' "$f")" = false ]
  [ "$(yq -r '[.repositories[] | select(.source == "core")] | length' "$f")" = 1 ]
  [ "$(yq -r '.agents.hooks."before-edit".guard.except | sort | join(",")' "$f")" = "code" ]
  # a space governs its own repositories (anfs-r43pk): the subspace's reference is its own except
  [ "$(yq -r '.agents.hooks."before-edit".guard.except | join(",")' "$SD/team/space.yml")" = sub ]
  [ "$(yq -r '.notices.demand[0]' "$f")" = acme/other ]
  [ "$(yq -r '.approvals.merge' "$f")" = auto ]
  [ "$(yq -r '.rules[0].wake' "$f")" = maintainer ]
  [ "$(yq -r '.rules[0] | has("as")' "$f")" = false ]
  [ "$(yq -r '. | has("policy") or has("dispatch")' "$f")" = false ]
  [ "$(yq -r '[.repositories[] | has("role")] | any' "$f")" = false ]
  [ "$(yq -r '[.repositories[] | has("role")] | any' "$SD/team/space.yml")" = false ]
  grep -q '^# the space' "$f"
  run wsm validate acme/
  [[ "$output" != *warning* ]]
  # again: nothing to do
  before=$(cat "$f")
  run wsm migrate acme/
  [ "$(cat "$f")" = "$before" ]
  # stores.also, guard.also and links: (anfs-mtsyn): their sources into source: entries (one
  # there already kept), the sources' directory link dropped, an id that is no source dropped and said
  mksource stack >/dev/null
  yq -i '.stores.also = ["core", "stack", "acme/team/sub"] | .guard.also = ["stack", "nope"] | .links = [{"src": "~/.local/share/anfs/sources"}, {"src": "~/.local/share/anfs/sources/stack/anfs", "dest": "st"}]' "$f"
  run wsm migrate acme/
  [ "$status" -eq 0 ]
  [[ "$output" == *"the sources stack (at st) into repositories:"* ]]
  [[ "$output" == *"the sources core: a repositories entry already"* ]]
  [[ "$output" == *"dropped, no source here (anfs source ls): acme/team/sub nope"* ]]
  [[ "$output" == *"links: ~/.local/share/anfs/sources dropped"* ]]
  [ "$(yq -r '. | has("links")' "$f")" = false ]
  [ "$(yq -r '.stores | has("also")' "$f")" = false ]
  [ "$(yq -r 'has("guard")' "$f")" = false ]
  [ "$(yq -r '[.repositories[] | select(has("source")) | .source + "=" + (.path // "")] | join(",")' "$f")" = "core=,stack=st" ]
  run wsm validate acme
  [[ "$output" != *"stores.also"* && "$output" != *"links"* ]]
}

@test "migrate: an except id of a subspace's repository into that subspace's space.yml, key by key; -n shows both diffs; --commit commits each source" {
  mksource other >/dev/null
  space_def acme <<'YML'
id: acmeroot22
# the root's guard
agents:
  hooks:
    before-edit:
      guard:
        level: block
        except: [docs, acme/team/sub, acme/other/x, other/y]
YML
  space_def acme team <<'YML'
id: acmeteam22
# the team
agents: {maintainer: {harness: claude}}
YML
  space_def acme other <<'YML'
id: acmeothr22
agents: {hooks: {before-edit: {guard: warn}}}
YML
  local f="$SD/space.yml" before; before=$(cat "$f")
  run wsm migrate -n acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/team/sub into acme/team's own, as sub"* ]]
  [[ "$output" == *"+        except: [docs, other/y]"* ]]
  [[ "$output" == *"+agents: {maintainer: {harness: claude}, hooks: {before-edit: {guard: {except: [sub]}}}}"* ]] || { echo "$output"; return 1; }
  [ "$(cat "$f")" = "$before" ]
  # a space that is none here: left as it is, said
  [[ "$output" == *"acme: except other/y: no space other here (wsm ls): left as it is"* ]]
  run wsm migrate acme
  [ "$status" -eq 0 ]
  [ "$(yq -r '.agents.hooks."before-edit".guard.except | join(",")' "$f")" = "docs,other/y" ]
  [ "$(yq -r '.agents.hooks."before-edit".guard.level' "$f")" = block ]
  [ "$(yq -r '.agents.hooks."before-edit".guard.except | join(",")' "$SD/team/space.yml")" = sub ]
  [ "$(yq -r '.agents.maintainer.harness' "$SD/team/space.yml")" = claude ]
  grep -q '^# the team' "$SD/team/space.yml"
  # a guard: <level> becomes {level, except}
  [ "$(yq -o=json -I=0 '.agents.hooks."before-edit".guard' "$SD/other/space.yml")" = '{"level":"warn","except":["x"]}' ]
  # again: nothing to do
  before=$(cat "$f")
  run wsm migrate acme
  [ "$(cat "$f")" = "$before" ]
  # --commit: each source's file committed there
  git -C "$BATS_TEST_TMPDIR/srcs/acme" init -q 2>/dev/null || true
  git -C "$BATS_TEST_TMPDIR/srcs/acme" -c user.email=t@t -c user.name=t add -A
  git -C "$BATS_TEST_TMPDIR/srcs/acme" -c user.email=t@t -c user.name=t commit -q -m base
  yq -i '.agents.hooks."before-edit".guard.except += ["acme/team/lib"]' "$f"
  git -C "$BATS_TEST_TMPDIR/srcs/acme" -c user.email=t@t -c user.name=t commit -q -am again
  GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t run wsm migrate --commit acme
  [ "$status" -eq 0 ]
  [ -z "$(git -C "$BATS_TEST_TMPDIR/srcs/acme" status --porcelain)" ] || { git -C "$BATS_TEST_TMPDIR/srcs/acme" status --porcelain; return 1; }
  [ "$(yq -r '.agents.hooks."before-edit".guard.except | join(",")' "$SD/team/space.yml")" = "sub,lib" ]
}

@test "validate: an except naming another space's repository is an error naming that space and wsm migrate; a policy a subspace loosens is said" {
  space_def acme <<'YML'
id: acmeroot22
approvals: {merge: person}
agents: {hooks: {before-edit: {guard: {level: block, except: [docs, acme/team/sub, acme/x]}}}}
YML
  space_def acme team <<'YML'
id: acmeteam22
approvals: {merge: auto, push: auto}
agents: {hooks: {before-edit: {guard: off}}}
YML
  space_def acme team/deep <<'YML'
id: acmedeep22
agents: {hooks: {before-edit: {guard: {level: block, except: [lib]}}}}
YML
  run wsm validate acme/
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme\terror\tagents.hooks.before-edit.guard.except\tacme/team/sub is the subspace acme/team\'s repository, not acme\'s: a space names only its own repositories (a bare name) and acme/team governs its own; it goes in acme/team\'s space.yml (wsm migrate)'* ]] || { echo "$output"; return 1; }
  # an id of its own is its own
  [[ "$output" != *"acme/x is"* ]]
  [[ "$output" == *$'acme/team\twarning\tagents.hooks.before-edit.guard.level\toff is looser than acme\'s block: not applied, block stands (a policy is tightened only; agm help guard)'* ]]
  # anfsd holds to approvals from wsm policy ls (anfs-30w1u): a warning, as the guard's
  [[ "$output" == *$'acme/team\twarning\tapprovals.merge\tauto is looser than acme\'s person: not applied, person stands (a policy is tightened only; wsm policy ls)'* ]]
  # push: no space above states it: the subspace's to state
  [[ "$output" != *"approvals.push"* ]]
  # a subspace tightening, its own except: ok; one below a loosening says nothing of it
  [[ "$output" == *$'acme/team/deep\tok'* ]]
}

@test "policy ls: each space's policies merged down from the root space, tightened only: the value in force, its space, the space's own, its reader" {
  space_def acme <<'YML'
id: acmeroot22
approvals: {merge: person, install: auto}
agents: {hooks: {before-edit: {guard: {level: warn}}}}
YML
  space_def acme team <<'YML'
id: acmeteam22
approvals: {merge: auto, push: auto}
agents: {hooks: {before-edit: {guard: block}}}
YML
  space_def acme team/deep <<'YML'
id: acmedeep22
YML
  run wsm policy ls acme/ --json
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  local j="$output" r
  r() { jq -r --arg s "$1" --arg p "$2" '.[] | select(.space == $s and .field == $p) | [.value, .from, .declared, .by] | map(. // "-") | join(" ")' <<< "$j"; }
  # the root's own; none states push: its reader's default (no value)
  [ "$(r acme approvals.merge)" = "person acme person anfsd" ]
  [ "$(r acme approvals.install)" = "auto acme auto anfsd" ]
  [ "$(r acme approvals.push)" = "- - - anfsd" ]
  [ "$(r acme agents.hooks.before-edit.guard.level)" = "warn acme warn agm" ]
  # a subspace's looser merge is not applied (declared, the root's stands), its push is its own,
  # install is inherited, its tighter guard stands
  [ "$(r acme/team approvals.merge)" = "person acme auto anfsd" ]
  [ "$(r acme/team approvals.push)" = "auto acme/team auto anfsd" ]
  [ "$(r acme/team approvals.install)" = "auto acme - anfsd" ]
  [ "$(r acme/team agents.hooks.before-edit.guard.level)" = "block acme/team block agm" ]
  # one below states nothing: everything inherited, nothing of its own
  [ "$(r acme/team/deep approvals.merge)" = "person acme - anfsd" ]
  [ "$(r acme/team/deep approvals.push)" = "auto acme/team - anfsd" ]
  [ "$(jq -r '.[] | select(.space == "acme/team/deep") | .id' <<< "$j" | sort -u)" = acmedeep22 ]
  # SPEC: one space; the table
  run wsm policy ls acme/team --json
  [ "$(jq -r '[.[].space] | unique | join(",")' <<< "$output")" = acme/team ]
  run wsm policy ls acme/team
  [ "$status" -eq 0 ]
  [[ "$output" == *$'acme/team\tapprovals.merge\tperson\tacme\tauto\tanfsd'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *$'acme/team\tapprovals.install\tauto\tacme\t-\tanfsd'* ]]
}
