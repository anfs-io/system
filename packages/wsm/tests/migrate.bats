#!/usr/bin/env bats
# wsm migrate's block step (anfs-98gdy): the old top-level keys into their packages' blocks, as
# text, so the person's comments move with their keys; an id when the file has none; one YAML
# document; a source's skill no source has dropped and said; -n shows each file's diff.
# Run: bats packages/wsm/tests/migrate.bats

load ../../core/tests/not
load ../../core/tests/sections
load helper

bats_require_minimum_version 1.5.0

KERNEL="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

setup() {
  wsm_setup
  unset ANFS_JSON ANFS_COMMIT
  sections_setup
  # the kernel's blocks, their schemas from this checkout (no command of theirs is called)
  local p
  for p in psm dsm pcm pmm agm anfsd rsm cxm hrm; do
    P="anfs/$p" D="$KERNEL/$p" yq -i -p json -o json -I=0 '. += [{"package": strenv(P), "status": "installed", "value": "section.schema.yml", "dir": strenv(D)}]' "$SEC_META"
  done
  mksource acme >/dev/null
  SRC="$BATS_TEST_TMPDIR/srcs/acme/spaces"
}

yml() { cat "$SRC${1:+/$1}/space.yml"; }


@test "the old keys into their blocks, in order, each under its package's comment; the comments move with their keys" {
  space_def acme <<'YML'
id: aaaaaaaaaa
# the repositories: their own comment
repositories:
  - url: git@github.com:acme/docs
stores:
  docs: docs # the docs store
skills:
  # one skill, its comment inside the list
  - repo: owner/skills
    skills: [one]
# the servers
mcp:
  - name: grafana
    command: [mcp-grafana]
approvals: {merge: person}
# the coordinator
coordinator: none
agents:
  maintainer: {harness: h1}
  hooks:
    before-edit:
      guard:
        level: block
#post_merge:
#  acme/kernel: [tests/all]
YML
  run --separate-stderr wsm migrate acme
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$output" == *"skills: into psm.skills"* && "$output" == *"coordinator: into agm.coordinator"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"agents.maintainer: dropped: roles are retired"* && "$output" == *"agents: its coordinator into agm.coordinator, its hooks agm.hooks"* ]] || { echo "$output"; return 1; }
  cat > "$BATS_TEST_TMPDIR/want" <<'YML'
id: aaaaaaaaaa
# the repositories: their own comment
repositories:
  - url: git@github.com:acme/docs

# psm: the agent skills installed in the space
psm:
  skills:
    # one skill, its comment inside the list
    - repo: owner/skills
      skills: [one]

# dsm: the space's document store, its register, the notices it takes
dsm:
  stores:
    docs: docs # the docs store

# agm: the space's coordinator, the routes that wake it, what its agents' sessions get, the hooks around them
agm:
  # the coordinator
  coordinator: {harness: none}
  hooks:
    before-edit:
      guard:
        level: block
  # the servers
  mcp:
    - name: grafana
      command: [mcp-grafana]

# anfsd: what the person is told of, who approves landing a run, what a dispatched run may reach
anfsd:
  approvals: {merge: person}
  #post_merge:
  #  acme/kernel: [tests/all]
YML
  diff -u "$BATS_TEST_TMPDIR/want" "$SRC/space.yml"
  # the new shape validates, and a second run changes nothing
  run wsm validate acme
  [[ "$output" != *"old shape"* ]] || { echo "$output"; return 1; }
  cp "$SRC/space.yml" "$BATS_TEST_TMPDIR/once"
  run --separate-stderr wsm migrate acme
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/once" "$SRC/space.yml"
}

@test "roles are retired: agents:' coordinator and agm.agents' into agm.coordinator, the other entries dropped and said" {
  # the old top-level agents: with its coordinator: into agm.coordinator; a role dropped
  space_def acme <<'YML'
id: eeeeeeeeee
repositories: []
agents:
  # the space's coordinator
  coordinator: {harness: claude, wake: [report.created], budget_usd: 2}
  writer: {harness: claude, run: always}
YML
  run --separate-stderr wsm migrate acme
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$output" == *"agents.writer: dropped: roles are retired (a second standing duty is a child space with its own coordinator; anfs-5biq8)"* ]] || { echo "$output"; return 1; }
  [ "$(yq -o json -I0 '[.agm, has("agents")]' "$SRC/space.yml")" = '[{"coordinator":{"harness":"claude","wake":["report.created"],"budget_usd":2}},false]' ]
  grep -qx "  # the space's coordinator" "$SRC/space.yml"
  run wsm validate acme
  [[ "$output" != *"old shape"* && "$output" != *error* ]] || { echo "$output"; return 1; }
  # an agm block's agents (beside an old key): its coordinator up into agm.coordinator, its roles dropped, its other keys kept
  space_def acme <<'YML'
id: ffffffffff
repositories: []
stores: {docs: docs}
agm:
  agents:
    coordinator: {harness: none}
    watch: {harness: claude}
  mcp:
    - name: grafana
      command: [mcp-grafana]
YML
  run --separate-stderr wsm migrate acme
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$output" == *"agm.agents.watch: dropped: roles are retired"* && "$output" == *"agm.agents: its coordinator into agm.coordinator"* ]] || { echo "$output"; return 1; }
  [ "$(yq -o json -I0 '.agm' "$SRC/space.yml")" = '{"coordinator":{"harness":"none"},"mcp":[{"name":"grafana","command":["mcp-grafana"]}]}' ]
  # a second run changes nothing
  cp "$SRC/space.yml" "$BATS_TEST_TMPDIR/once"
  wsm migrate acme >/dev/null
  cmp "$BATS_TEST_TMPDIR/once" "$SRC/space.yml"
}

@test "-n shows each file's diff and writes nothing" {
  space_def acme <<<$'repositories: []\nstores: {docs: docs}'
  cp "$SRC/space.yml" "$BATS_TEST_TMPDIR/before"
  run --separate-stderr wsm migrate -n acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"--- a/"*"space.yml"* && "$output" == *"+dsm:"* && "$output" == *"-stores: {docs: docs}"* ]]
  cmp "$BATS_TEST_TMPDIR/before" "$SRC/space.yml"
}

@test "a block of commented-out keys only is commented out; a commented-out key no block takes stays at the top" {
  space_def acme <<'YML'
# acme: its head
id: bbbbbbbbbb
repositories:
  - url: git@github.com:acme/ans
#  - url: git@github.com:you/thing
#skills:                   # installed into the space
#  - anfs/pmm-images       # a source's skill
#links:                    # gone
#  - src: ~/somewhere
#containers: [postgres]    # pcm's
# The guard: its own comment
agents:
  hooks:
    before-edit:
      guard: {except: [ans]}
YML
  wsm migrate acme >/dev/null
  cat > "$BATS_TEST_TMPDIR/want" <<'YML'
# acme: its head
id: bbbbbbbbbb
repositories:
  - url: git@github.com:acme/ans
#  - url: git@github.com:you/thing
#links:                    # gone
#  - src: ~/somewhere

# psm: the agent skills installed in the space
#psm:
#  skills:                   # installed into the space
#    - anfs/pmm-images       # a source's skill

# pcm: the containers the space works with
#pcm:
#  containers: [postgres]    # pcm's

# agm: the space's coordinator, the routes that wake it, what its agents' sessions get, the hooks around them
agm:
  # The guard: its own comment
  hooks:
    before-edit:
      guard: {except: [ans]}
YML
  diff -u "$BATS_TEST_TMPDIR/want" "$SRC/space.yml"
}

@test "an id when it has none, one YAML document, and wsm.inherit_skills to psm.inherit" {
  NOID=1 space_def acme <<'YML'
---
repositories:
  - url: git@github.com:acme/x
wsm:
  on_enter: [echo hi]
  inherit_skills: false
YML
  run --separate-stderr wsm migrate acme
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$output" == *"id: "*"(it had none)"* && "$output" == *"wsm.inherit_skills: into psm.inherit"* ]]
  ! grep -q '^---' "$SRC/space.yml"
  [[ "$(yq '.id' "$SRC/space.yml")" =~ ^[a-z2-7]{10}$ ]]
  [ "$(yq -o json -I0 '[.wsm, .psm]' "$SRC/space.yml")" = '[{"on_enter":["echo hi"]},{"inherit":false}]' ]
  [ "$(head -n 1 "$SRC/space.yml" | cut -c1-4)" = "id: " ]
  # two documents (an id: above a ---): one
  space_def acme <<<$'id: cccccccccc\n---\nrepositories: []'
  wsm migrate acme >/dev/null
  [ "$(cat "$SRC/space.yml")" = $'id: cccccccccc\nrepositories: []' ]
}

@test "a source's skill no source has is dropped, and said; one it has stays" {
  local a
  a=$(mksource anfs)
  mkdir -p "$a/skills/ux-design" && printf -- '---\nname: ux-design\n---\n' > "$a/skills/ux-design/SKILL.md"
  space_def acme <<<$'repositories: []\nskills:\n  - anfs/chorus\n  - anfs/ux-design\n  - owner/repo:other'
  run --separate-stderr wsm migrate acme
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [[ "$output" == *"psm.skills: anfs/chorus dropped: no source has it"* ]]
  [ "$(yq -o json -I0 '.psm.skills' "$SRC/space.yml")" = '["anfs/ux-design","owner/repo:other"]' ]
}

@test "what the data would not survive is left as it was, and said" {
  # psm: already there beside skills: two skills: keys would be written: refused
  space_def acme <<<$'id: dddddddddd\nrepositories: []\npsm:\n  skills: [a/b:c]\nskills: [d/e:f]'
  cp "$SRC/space.yml" "$BATS_TEST_TMPDIR/before"
  run --separate-stderr wsm migrate acme
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"its blocks could not be written with its comments kept"* ]]
  cmp "$BATS_TEST_TMPDIR/before" "$SRC/space.yml"
}
