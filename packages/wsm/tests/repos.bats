#!/usr/bin/env bats
# A space's repositories: a repository's id is .anfs/id on its default branch (wsm repo show,
# lib/anfs/repo.sh); its name the URL's last part, or name:; no role (anfs-98gdy: the docs store is
# dsm.stores, by name). wsm validate knows the new shape and errs on the old (role:, policy:,
# dispatch:, guard:), which wsm migrate rewrites: its older steps, then the blocks; what agm finds
# wrong in its block is an error, and a policy a subspace loosens is said; wsm policy ls merges the
# policies down the tree.
# Run: bats packages/wsm/tests/repos.bats

load ../../core/tests/sections
load helper
setup() {
  wsm_setup
  # agm checks its block (agm:) for wsm validate and wsm policy ls (agm __section_check); the
  # kernel's blocks declared installed, their schemas from this checkout (kernel_blocks)
  sections_setup
  kernel_blocks psm dsm agm anfsd
  mkdir -p "$HOME/.local/bin"
  ln -s "$BATS_TEST_DIRNAME/../../agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  mksource acme >/dev/null
  SD="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  DOCS=$(mkbare docs) CODE=$(mkbare code) SUB=$(mkbare sub)
  space_def acme <<YML
repositories:
  - url: $DOCS
  - url: $CODE
dsm: {stores: {docs: docs}}
YML
  space_def acme team <<YML
repositories:
  - url: $SUB
YML
  space_def acme other <<'YML'
repositories: []
YML
}

@test "repo ls: no role (the docs store is dsm.stores); show names each by its name, no roles" {
  run wsm repo ls --json
  [ "$(jq -r '[.[] | has("role")] | any' <<< "$output")" = false ]
  [ "$(jq -r '.[] | .repository + "=" + .name' <<< "$output" | sort | paste -sd, -)" = "acme/code=code,acme/docs=docs,acme/team/sub=sub" ]
  wsm install acme/team >/dev/null
  run wsm show acme/team --json
  [ "$(jq -r '.repos[0].name' <<< "$output")" = sub ]
  [ "$(jq -r 'has("roles") or has("policy")' <<< "$output")" = false ]
  run wsm role ls
  [ "$status" -eq 64 ]
}

@test "repo id: no id, --new writes one (never changes it), uncommitted until committed; then ok" {
  wsm install acme >/dev/null
  local d="$ORGS/acme/spaces/docs"
  run wsm repo show acme/docs
  [ "$status" -eq 0 ] && [[ "$output" == *"acme/docs"$'\t'"no id"* ]]
  run wsm repo show --new acme/docs
  [ "$status" -eq 0 ] && [[ "$output" == *"commit it in"* ]]
  local id; id=$(cat "$d/.anfs/id")
  [[ "$id" =~ ^[a-z2-7]{10}$ ]]
  run wsm repo show acme/docs
  [[ "$output" == *"uncommitted"* ]]
  run wsm repo show --new acme/docs
  [ "$(cat "$d/.anfs/id")" = "$id" ]
  git -C "$d" -c user.email=t@t -c user.name=t add .anfs/id
  git -C "$d" -c user.email=t@t -c user.name=t commit -q -m id -- .anfs/id
  run wsm repo show acme/docs --json
  [ "$(jq -r '.[0].status + " " + .[0].id' <<< "$output")" = "ok $id" ]
}

@test "repo create writes no id into the clone it makes (its identity is its entry, 43zj1tmiuo Q3): repo show says none" {
  wsm install acme/other >/dev/null
  local url; url=$(mkbare fresh)
  run wsm repo create acme/other fresh --url "$url"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  local d="$ORGS/acme/spaces/other/fresh"
  [ -d "$d/.git" ] && [ ! -e "$d/.anfs" ]
  [ -z "$(git -C "$d" status --porcelain)" ]
  [ "$(yq -r '.repositories[0].url' "$SD/other/space.yml")" = "$url" ]
  run wsm repo show acme/other/fresh
  [ "$status" -eq 0 ] && [[ "$output" == "acme/other/fresh"$'\t'"no id"* ]] || { echo "$output"; false; }
}

@test "repo path: a space and a repo's path in it, its id, or a path in the active space; cd's line; both complete (anfs-glxb9)" {
  run wsm repo path acme/docs
  [ "$status" -eq 69 ] && [[ "$output" == *"its space acme is not installed here"* ]]
  wsm install acme >/dev/null
  local d="$ORGS/acme/spaces/docs"
  run wsm repo path acme docs
  [ "$status" -eq 0 ] && [ "$output" = "$d" ]
  run wsm repo path acme/docs
  [ "$status" -eq 0 ] && [ "$output" = "$d" ]
  cd "$d"
  run wsm repo path code
  [ "$status" -eq 0 ] && [ "$output" = "$ORGS/acme/spaces/code" ]
  run wsm repo path nope
  [ "$status" -eq 1 ] && [[ "$output" == *"no repository 'nope' (nor acme/nope)"* ]]
  run wsm repo cd acme docs
  [ "$status" -eq 69 ] && [[ "$output" == *'cd "$(wsm repo path acme docs)"'* ]]
  run wsm __complete repo cd ""
  [[ "$output" == *acme/docs* && "$output" == *acme/code* ]]
  run wsm __complete repo cd acme ""
  [ "$(printf '%s\n' "$output" | sort | paste -sd, -)" = code,docs ]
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

@test "validate: the new shape is known; the old shape (role:, policy:, dispatch:, guard:) is an error naming wsm migrate; two documents a warning" {
  printf 'id: acmeroot22\nrepositories: [{url: x, name: docs}]\ndsm: {stores: {docs: docs}, notices: {demand: [acme/other]}}\nagm: {hooks: {before-edit: {guard: {level: warn, except: [events]}}}}\nanfsd: {approvals: {merge: person}, routes: [{name: r, on: report.created, wake: maintainer}]}\n' > "$SD/space.yml"
  run wsm validate acme
  [ "$status" -eq 0 ] && [ "$output" = $'acme\tok\t-\t-' ] || { echo "$output"; false; }
  printf 'id: acmeroot22\nguard: {level: block}\n' > "$SD/space.yml"
  run wsm validate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *$'error\tguard\tguard: is the old shape: agm.hooks.before-edit.guard now (wsm migrate)'* ]] || { echo "$output"; false; }
  printf 'id: acmeroot22\n---\nrepositories: [{url: x, role: docs}]\npolicy: {guard: warn, governs: [core]}\ndispatch: [{name: r, on: {type: report.created}, as: maintainer}]\n' > "$SD/space.yml"
  run wsm validate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"warning"*"YAML document"* ]]
  [[ "$output" == *"error"*"role: is the old shape"*"wsm migrate"* ]]
  [[ "$output" == *"error"*"policy: is the old shape"*"wsm migrate"* ]]
  [[ "$output" == *"error"*"dispatch: is the old shape: anfsd.routes now (wsm migrate)"* ]]
}

@test "migrate: role:, policy:, dispatch: and two documents into the blocks; the guard's parts (agm's) dropped and said; -n writes nothing" {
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
  [[ "$output" == *"+dsm:"* && "$output" == *"+    docs: docs"* ]] || { echo "$output"; false; }
  [ "$(cat "$SD/space.yml")" = "$before" ]
  run wsm migrate acme/
  [ "$status" -eq 0 ]
  # the guard is agm's section: policy's guard and a reference role are dropped, said
  [[ "$output" == *"policy.guard dropped"*"agm help hooks"* ]]
  [[ "$output" == *"role: reference (code) dropped"* && "$output" == *"role: reference (sub) dropped"* ]]
  local f="$SD/space.yml"
  [ "$(yq '[document_index] | unique | length' "$f")" = 1 ]
  [ "$(yq -r '.id' "$f")" = acmeroot22 ]
  [ "$(yq -r '.dsm.stores.docs' "$f")" = docs ]
  [ "$(yq -r 'has("guard") or has("agents") or has("agm") or has("stores")' "$f")" = false ]
  [ "$(yq -r 'has("agents") or has("agm")' "$SD/team/space.yml")" = false ]
  # governs: [core] (a source) is a source: entry now; neither also: is written
  [ "$(yq -r '.dsm.stores | has("also")' "$f")" = false ]
  [ "$(yq -r '[.repositories[] | select(.source == "core")] | length' "$f")" = 1 ]
  [ "$(yq -r '.dsm.notices.demand[0]' "$f")" = acme/other ]
  [ "$(yq -r '.anfsd.approvals.merge' "$f")" = auto ]
  [ "$(yq -r '.anfsd.routes[0].wake' "$f")" = maintainer ]
  [ "$(yq -r '.anfsd.routes[0] | has("as")' "$f")" = false ]
  [ "$(yq -r '. | has("policy") or has("dispatch") or has("notices") or has("approvals") or has("rules")' "$f")" = false ]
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
  [ "$(yq -r 'has("stores") or has("guard")' "$f")" = false ]
  # the dsm block already there keeps its stores, and its comment is written once
  [ "$(yq -r '.dsm.stores.docs' "$f")" = docs ] || { echo "$output"; cat "$f"; false; }
  [ "$(grep -c '# dsm:' "$f")" -eq 1 ]
  [ "$(yq -r '[.repositories[] | select(has("source")) | .source + "=" + (.path // "")] | join(",")' "$f")" = "core=,stack=st" ]
  run wsm validate acme
  [[ "$output" != *"stores.also"* && "$output" != *"links"* ]]
}

@test "validate: what agm finds wrong in its block is an error (an except naming another space's repository names that space); a policy a subspace loosens is said" {
  space_def acme <<'YML'
id: acmeroot22
anfsd: {approvals: {merge: person}}
agm: {hooks: {before-edit: {guard: {level: block, except: [docs, acme/team/sub, acme/x]}}}}
YML
  space_def acme team <<'YML'
id: acmeteam22
anfsd: {approvals: {merge: auto, push: auto}}
agm: {hooks: {before-edit: {guard: off}, idle: {bogus: 1}}}
YML
  space_def acme team/deep <<'YML'
id: acmedeep22
agm: {hooks: {before-edit: {guard: {level: block, except: [lib]}}}}
YML
  run wsm validate acme/
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme\terror\tagm.hooks.before-edit.guard.except\tacme/team/sub is the child space acme/team\'s repository, not acme\'s: a space names only its own repositories (a bare name) and acme/team governs its own; it goes in acme/team\'s space.yml'* ]] || { echo "$output"; return 1; }
  # an id of its own is its own
  [[ "$output" != *"acme/x is"* ]]
  # whatever else agm finds wrong in its block
  [[ "$output" == *$'acme/team\terror\tagm.hooks.idle.bogus\tnot an action'* ]]
  [[ "$output" == *$'acme/team\twarning\tagm.hooks.before-edit.guard.level\toff is looser than acme\'s block: not applied, block stands (a policy is tightened only; agm help guard)'* ]]
  # anfsd holds to anfsd.approvals from wsm policy ls (anfs-30w1u): a warning, as the guard's
  [[ "$output" == *$'acme/team\twarning\tanfsd.approvals.merge\tauto is looser than acme\'s person: not applied, person stands (a policy is tightened only; wsm policy ls)'* ]]
  # push: no space above states it: the subspace's to state
  [[ "$output" != *"anfsd.approvals.push"* ]]
  # a subspace tightening, its own except: ok; one below a loosening says nothing of it
  [[ "$output" == *$'acme/team/deep\tok'* ]]
}

@test "policy ls: each space's policies merged down from the root space, tightened only: the value in force, its space, the space's own, its reader" {
  space_def acme <<'YML'
id: acmeroot22
anfsd: {approvals: {merge: person, install: auto}}
agm: {hooks: {before-edit: {guard: {level: warn}}}}
YML
  space_def acme team <<'YML'
id: acmeteam22
anfsd: {approvals: {merge: auto, push: auto}}
agm: {hooks: {before-edit: {guard: block}}}
YML
  space_def acme team/deep <<'YML'
id: acmedeep22
YML
  run wsm policy ls acme/ --json
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  local j="$output" r
  r() { jq -r --arg s "$1" --arg p "$2" '.[] | select(.space == $s and .field == $p) | [.value, .from, .declared, .by] | map(. // "-") | join(" ")' <<< "$j"; }
  # the root's own; none states push: its reader's default (no value)
  [ "$(r acme anfsd.approvals.merge)" = "person acme person anfsd" ]
  [ "$(r acme anfsd.approvals.install)" = "auto acme auto anfsd" ]
  [ "$(r acme anfsd.approvals.push)" = "- - - anfsd" ]
  [ "$(r acme agm.hooks.before-edit.guard.level)" = "warn acme warn agm" ]
  # a subspace's looser merge is not applied (declared, the root's stands), its push is its own,
  # install is inherited, its tighter guard stands
  [ "$(r acme/team anfsd.approvals.merge)" = "person acme auto anfsd" ]
  [ "$(r acme/team anfsd.approvals.push)" = "auto acme/team auto anfsd" ]
  [ "$(r acme/team anfsd.approvals.install)" = "auto acme - anfsd" ]
  [ "$(r acme/team agm.hooks.before-edit.guard.level)" = "block acme/team block agm" ]
  # one below states nothing: everything inherited, nothing of its own
  [ "$(r acme/team/deep anfsd.approvals.merge)" = "person acme - anfsd" ]
  [ "$(r acme/team/deep anfsd.approvals.push)" = "auto acme/team - anfsd" ]
  [ "$(jq -r '.[] | select(.space == "acme/team/deep") | .id' <<< "$j" | sort -u)" = acmedeep22 ]
  # SPEC: one space; the table
  run wsm policy ls acme/team --json
  [ "$(jq -r '[.[].space] | unique | join(",")' <<< "$output")" = acme/team ]
  run wsm policy ls acme/team
  [ "$status" -eq 0 ]
  [[ "$output" == *$'acme/team\tanfsd.approvals.merge\tperson\tacme\tauto\tanfsd'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *$'acme/team\tanfsd.approvals.install\tauto\tacme\t-\tanfsd'* ]]
}

@test "repo ls: each clone's git status as before, and none asked when --columns names no STATUS or ahead (jersey anfs-6deiy)" {
  wsm install acme acme/team >/dev/null
  # git, each status logged
  local real; real=$(command -v git)
  mkdir -p "$BATS_TEST_TMPDIR/gitlog"
  printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ "$a" != status ]] || echo "$*" >> "%s"; done\nexec "%s" "$@"\n' \
    "$BATS_TEST_TMPDIR/gitlog/status" "$real" > "$BATS_TEST_TMPDIR/gitlog/git"
  chmod +x "$BATS_TEST_TMPDIR/gitlog/git"
  local plain; plain=$(wsm repo ls --json)
  PATH="$BATS_TEST_TMPDIR/gitlog:$PATH" run wsm repo ls --json
  [ "$output" = "$plain" ]
  [ "$(jq -r '[.[] | select(.space == "acme" or .space == "acme/team") | .status] | join(" ")' <<< "$output")" = "clean clean clean" ]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/gitlog/status")" -eq 3 ]
  rm "$BATS_TEST_TMPDIR/gitlog/status"
  PATH="$BATS_TEST_TMPDIR/gitlog:$PATH" run wsm repo ls --json --columns repository,dir,space,path
  [ "$(jq -r '.[0] | keys | join(",")' <<< "$output")" = "dir,path,repository,space" ]
  [ "$(jq -r '[.[] | select(.space == "acme") | .dir] | join(" ")' <<< "$output")" = "$ORGS/acme/spaces/docs $ORGS/acme/spaces/code" ]
  [ ! -e "$BATS_TEST_TMPDIR/gitlog/status" ]
}
